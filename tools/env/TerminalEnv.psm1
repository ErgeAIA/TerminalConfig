# tools/env/TerminalEnv.psm1 —— 终端环境检测与计划（只读）
# 阶段 1：detect + plan + verify，不安装、不修改宿主文件。
Set-StrictMode -Version Latest

$script:EnvDir      = $PSScriptRoot
$script:RepoRoot   = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$script:Manifest   = Join-Path $PSScriptRoot 'deps.json'
$script:Ps7Guid    = '{574e775e-4f2a-5b96-ac1e-a2962a402336}'

function Get-NestedValue {
    param($InputObject, [string[]]$Path)
    $current = $InputObject
    foreach ($name in $Path) {
        if ($null -eq $current) { return $null }
        $prop = $current.PSObject.Properties[$name]
        if (-not $prop) { return $null }
        $current = $prop.Value
    }
    return $current
}

function Expand-EnvToken {
    [CmdletBinding()]
    param([AllowNull()][string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return $Text }
    $map = [ordered]@{
        '%REPO%'         = $script:RepoRoot
        '%USERPROFILE%'  = $env:USERPROFILE
        '%DOCUMENTS%'    = [Environment]::GetFolderPath('MyDocuments')
        '%LOCALAPPDATA%' = $env:LOCALAPPDATA
    }
    $result = $Text
    foreach ($key in $map.Keys) { $result = $result.Replace($key, $map[$key]) }
    return [Environment]::ExpandEnvironmentVariables($result)
}

function Resolve-NormalizedPath {
    param([AllowNull()][string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
    try { return ([IO.Path]::GetFullPath($Path)).TrimEnd('\', '/') }
    catch { return $Path.TrimEnd('\', '/') }
}

function ConvertTo-VersionOrNull {
    param([AllowNull()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    try { return [version]$Text.Trim() } catch { return $null }
}

function Get-CommandVersionFromOutput {
    param([string]$Output, [string]$Pattern)
    if ([string]::IsNullOrWhiteSpace($Output)) { return $null }
    $regex = if ($Pattern) { $Pattern } else { '(\d+(?:\.\d+){1,3})' }
    $match = [regex]::Match($Output, $regex)
    if (-not $match.Success) { return $null }
    return ConvertTo-VersionOrNull $match.Groups[1].Value
}

function Invoke-CommandCapture {
    param([string]$Target, [object[]]$Arguments = @())
    $command = Get-Command $Target -ErrorAction Ignore
    if (-not $command) { return $null }
    $global:LASTEXITCODE = 0
    $output = if ($Arguments -and @($Arguments).Count -gt 0) {
        & $Target @Arguments 2>$null | Out-String
    } else {
        & $Target 2>$null | Out-String
    }
    return [pscustomobject]@{ Output = [string]$output; ExitCode = $LASTEXITCODE }
}

function ConvertTo-DetectResult {
    param(
        [string]$State,
        [string]$Detected = '',
        [string]$Expected = '',
        [string]$Detail = ''
    )
    [pscustomobject]@{
        State    = $State
        Detected = $Detected
        Expected = $Expected
        Detail   = $Detail
    }
}

function Test-CommandDependency {
    param($Detect, [bool]$IsRequired)
    $target = Expand-EnvToken $Detect.target
    if (-not (Get-Command $target -ErrorAction Ignore)) {
        $state = if ($IsRequired) { 'Missing' } else { 'OptionalMissing' }
        return ConvertTo-DetectResult -State $state -Expected $target -Detail '命令不在 PATH'
    }

    $argList = @()
    $detectArgs = Get-NestedValue $Detect @('args')
    if ($detectArgs) { $argList = @($detectArgs | ForEach-Object { Expand-EnvToken ([string]$_) }) }
    $run = Invoke-CommandCapture -Target $target -Arguments $argList
    if (-not $run) {
        return ConvertTo-DetectResult -State 'Unknown' -Expected $target -Detail '命令存在但无法执行'
    }

    $version = Get-CommandVersionFromOutput -Output $run.Output -Pattern (Get-NestedValue $Detect @('versionPattern'))
    $min = ConvertTo-VersionOrNull (Get-NestedValue $Detect @('minVersion'))
    $detected = if ($version) { $version.ToString() } else { ($run.Output -split "`r?`n")[0].Trim() }

    if ($run.ExitCode -ne 0) {
        return ConvertTo-DetectResult -State 'Misconfigured' -Detected $detected -Expected $target -Detail "命令退出码 $($run.ExitCode)"
    }
    if ($min -and (-not $version -or $version -lt $min)) {
        return ConvertTo-DetectResult -State 'Outdated' -Detected $detected -Expected ">= $min" -Detail '版本低于清单要求'
    }
    return ConvertTo-DetectResult -State 'Ok' -Detected $detected -Expected $target
}

function Test-FontDependency {
    param($Detect, [bool]$IsRequired)
    Add-Type -AssemblyName System.Drawing -ErrorAction Ignore
    $families = (New-Object System.Drawing.Text.InstalledFontCollection).Families
    $hit = $families | Where-Object { $_.Name -eq $Detect.target } | Select-Object -First 1
    if ($hit) {
        return ConvertTo-DetectResult -State 'Ok' -Detected $hit.Name -Expected $Detect.target
    }
    $state = if ($IsRequired) { 'Missing' } else { 'OptionalMissing' }
    return ConvertTo-DetectResult -State $state -Expected $Detect.target -Detail '字体未注册'
}

function Test-PathDependency {
    param($Detect, [bool]$IsRequired)
    $target = Expand-EnvToken $Detect.target
    if (Test-Path -LiteralPath $target) {
        return ConvertTo-DetectResult -State 'Ok' -Detected $target -Expected $target
    }
    $state = if ($IsRequired) { 'Missing' } else { 'OptionalMissing' }
    return ConvertTo-DetectResult -State $state -Expected $target -Detail '路径不存在'
}

function Test-ModuleDependency {
    param($Dependency, $Detect, [bool]$IsRequired)
    $modules = @(Get-Module -ListAvailable -Name $Detect.target -ErrorAction Ignore)
    if ($modules.Count -eq 0) {
        $state = if ($IsRequired) { 'Missing' } else { 'OptionalMissing' }
        $detail = if ($Dependency.id -eq 'psfzf') { '当前会话看不到 PSFzf；若配置链接缺失，先运行 tools\Deploy.ps1' } else { '模块未安装或不在 PSModulePath' }
        return ConvertTo-DetectResult -State $state -Expected $Detect.target -Detail $detail
    }
    $best = $modules | Sort-Object Version -Descending | Select-Object -First 1
    $min = ConvertTo-VersionOrNull $Detect.minVersion
    if ($min -and $best.Version -lt $min) {
        return ConvertTo-DetectResult -State 'Outdated' -Detected $best.Version.ToString() -Expected ">= $min" -Detail '模块版本过低'
    }
    return ConvertTo-DetectResult -State 'Ok' -Detected $best.Version.ToString() -Expected $Detect.target
}

function Test-LinkDependency {
    param($Detect, [bool]$IsRequired)
    $target = Expand-EnvToken $Detect.target
    $expected = Resolve-NormalizedPath (Expand-EnvToken $Detect.expected)
    $item = Get-Item -LiteralPath $target -Force -ErrorAction Ignore
    if (-not $item) {
        $state = if ($IsRequired) { 'Missing' } else { 'OptionalMissing' }
        return ConvertTo-DetectResult -State $state -Expected $expected -Detail '链接不存在'
    }
    if ($item.LinkType -notin @('Junction', 'SymbolicLink')) {
        return ConvertTo-DetectResult -State 'Misconfigured' -Detected $target -Expected $expected -Detail '存在同名真实文件/目录，不是链接'
    }
    $rawTarget = @($item.Target)[0]
    $actual = $rawTarget
    if ($rawTarget -and -not [IO.Path]::IsPathRooted($rawTarget)) {
        $actual = Join-Path (Split-Path $target -Parent) $rawTarget
    }
    if ((Resolve-NormalizedPath $actual) -eq $expected) {
        return ConvertTo-DetectResult -State 'Ok' -Detected $actual -Expected $expected
    }
    return ConvertTo-DetectResult -State 'Misconfigured' -Detected $actual -Expected $expected -Detail '链接指向了别处'
}

function Test-WtSettingsDependency {
    param($Detect, [bool]$IsRequired)
    $target = Expand-EnvToken $Detect.target
    if (-not (Test-Path -LiteralPath $target)) {
        $state = if ($IsRequired) { 'Missing' } else { 'OptionalMissing' }
        return ConvertTo-DetectResult -State $state -Expected $target -Detail '未找到 Windows Terminal 设置文件'
    }
    try {
        $json = Get-Content -LiteralPath $target -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        return ConvertTo-DetectResult -State 'Misconfigured' -Detected $target -Expected $target -Detail 'settings.json 含注释或格式无法解析'
    }

    $ps7Guid = if ($Detect.ps7Guid) { $Detect.ps7Guid } else { $script:Ps7Guid }
    $expectedFont = if ($Detect.expectedFont) { $Detect.expectedFont } else { 'JetBrainsMono NF' }
    $profiles = Get-NestedValue $json @('profiles', 'list')
    $ps7Profile = @($profiles) | Where-Object {
        (Get-NestedValue $_ @('guid')) -eq $ps7Guid -or (Get-NestedValue $_ @('source')) -eq 'Windows.Terminal.PowershellCore'
    } | Select-Object -First 1

    $issues = @()
    if (-not $ps7Profile) {
        $issues += '缺少 PowerShell 7 profile'
    } elseif ((Get-NestedValue $json @('defaultProfile')) -ne (Get-NestedValue $ps7Profile @('guid'))) {
        $issues += '默认 profile 不是 PowerShell 7'
    }
    $face = Get-NestedValue $json @('profiles', 'defaults', 'font', 'face')
    if ($face -ne $expectedFont) {
        $issues += "默认字体不是 $expectedFont（当前：$(if ($face) { $face } else { '未设置' })）"
    }

    if ($issues.Count -gt 0) {
        return ConvertTo-DetectResult -State 'Misconfigured' -Detected $target -Expected $target -Detail ($issues -join '；')
    }
    return ConvertTo-DetectResult -State 'Ok' -Detected $target -Expected $target
}

function Test-Verification {
    param($Dependency, $Result)
    $verifyProp = $Dependency.PSObject.Properties['verify']
    if (-not $verifyProp -or -not $verifyProp.Value) { return $Result }
    # 检测已失败的项没有可自检的安装，直接沿用原状态；否则 Missing 会被覆盖成 Misconfigured。
    if ($Result.State -ne 'Ok') { return $Result }
    $verify = $verifyProp.Value

    if ($verify.type -eq 'command-output') {
        $target = Expand-EnvToken $verify.target
        $argList = @()
        if ($verify.args) { $argList = @($verify.args | ForEach-Object { Expand-EnvToken ([string]$_) }) }
        $run = Invoke-CommandCapture -Target $target -Arguments $argList
        if (-not $run -or $run.ExitCode -ne 0 -or [string]::IsNullOrWhiteSpace($run.Output)) {
            $code = if ($run) { $run.ExitCode } else { '未执行' }
            return ConvertTo-DetectResult -State 'Misconfigured' -Detected $Result.Detected -Expected $Result.Expected -Detail "功能自检失败（退出码 $code）"
        }
    } elseif ($verify.type -eq 'psfzf-import') {
        $target = if ($verify.target) { Expand-EnvToken $verify.target } else { 'pwsh' }
        $probe = "Import-Module PSFzf -ErrorAction Stop; (Get-Module PSFzf).Version.ToString()"
        $run = Invoke-CommandCapture -Target $target -Arguments @('-NoProfile', '-NonInteractive', '-Command', $probe)
        if (-not $run -or $run.ExitCode -ne 0 -or [string]::IsNullOrWhiteSpace($run.Output)) {
            return ConvertTo-DetectResult -State 'Misconfigured' -Detected $Result.Detected -Expected $Result.Expected -Detail 'PSFzf 导入失败（通常是 fzf 缺失或模块链接未生效）'
        }
    }
    return $Result
}

function Test-TerminalDependency {
    [CmdletBinding()]
    param($Dependency)
    $detect = $Dependency.detect
    $isRequired = [bool]$Dependency.required
    $result = switch ($detect.type) {
        'command'  { Test-CommandDependency  -Detect $detect -IsRequired $isRequired }
        'font'     { Test-FontDependency     -Detect $detect -IsRequired $isRequired }
        'path'     { Test-PathDependency     -Detect $detect -IsRequired $isRequired }
        'module'   { Test-ModuleDependency   -Dependency $Dependency -Detect $detect -IsRequired $isRequired }
        'link'     { Test-LinkDependency     -Detect $detect -IsRequired $isRequired }
        'wtSettings' { Test-WtSettingsDependency -Detect $detect -IsRequired $isRequired }
        default {
            ConvertTo-DetectResult -State 'Unknown' -Expected $detect.type -Detail "未知检测类型：$($detect.type)"
        }
    }
    return Test-Verification -Dependency $Dependency -Result $result
}

function Get-TerminalEnvCatalog {
    [CmdletBinding()]
    param([string]$Path = $script:Manifest)
    if (-not (Test-Path -LiteralPath $Path)) { throw "依赖清单不存在：$Path" }
    $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    return ($raw | ConvertFrom-Json)
}

function Get-TerminalEnvState {
    [CmdletBinding()]
    param([string]$ManifestPath = $script:Manifest)
    $catalog = Get-TerminalEnvCatalog -Path $ManifestPath
    foreach ($dep in $catalog.dependencies) {
        $result = Test-TerminalDependency -Dependency $dep
        $repairType = Get-NestedValue $dep @('repair', 'type')
        [pscustomobject]@{
            Id         = $dep.id
            Name       = $dep.name
            Purpose    = $dep.purpose
            Required   = [bool]$dep.required
            Scope      = $dep.scope
            Admin      = [bool]$dep.admin
            WingetId   = Get-NestedValue $dep @('wingetId')
            RepairType = $repairType
            State      = $result.State
            Detected   = $result.Detected
            Expected   = $result.Expected
            Detail     = $result.Detail
        }
    }
}

function ConvertTo-TerminalEnvPlan {
    [CmdletBinding()]
    param([object[]]$State)
    $actions = foreach ($item in $State) {
        $action = 'None'
        $detail = ''
        switch ($item.State) {
            'Ok' { }
            'OptionalMissing' {
                $action = 'Skip'
                $detail = '可选依赖，未安装不影响核心功能'
            }
            'Missing' {
                if ($item.WingetId) {
                    $action = 'Install'
                    $detail = "winget install --id $($item.WingetId) --exact"
                } elseif ($item.RepairType -eq 'deploy') {
                    $action = 'Repair'
                    $detail = '运行 tools\Deploy.ps1 重建链接'
                } elseif ($item.RepairType -eq 'bootstrap-settings') {
                    $action = 'Configure'
                    $detail = '运行 tools\Bootstrap.ps1 写入 Windows Terminal 设置'
                } else {
                    $action = 'Manual'
                    $detail = $item.Detail
                }
            }
            'Outdated' {
                if ($item.WingetId) {
                    $action = 'Upgrade'
                    $detail = "winget upgrade --id $($item.WingetId) --exact"
                } else {
                    $action = 'Manual'
                    $detail = $item.Detail
                }
            }
            'Misconfigured' {
                if ($item.RepairType -eq 'deploy') {
                    $action = 'Repair'
                    $detail = '运行 tools\Deploy.ps1 重建链接'
                } elseif ($item.RepairType -eq 'bootstrap-settings') {
                    $action = 'Configure'
                    $detail = '运行 tools\Bootstrap.ps1 重新写入 Windows Terminal 设置'
                } else {
                    $action = 'Manual'
                    $detail = $item.Detail
                }
            }
            default {
                $action = 'Manual'
                $detail = $item.Detail
            }
        }
        [pscustomobject]@{
            Id       = $item.Id
            Name     = $item.Name
            Required = $item.Required
            Action   = $action
            Detail   = $detail
        }
    }

    $requiredIssues = @($State | Where-Object { $_.Required -and $_.State -ne 'Ok' })
    [pscustomobject]@{
        Actions = @($actions | Where-Object { $_.Action -ne 'None' })
        Summary = [pscustomobject]@{
            Total          = @($State).Count
            Healthy        = @($State | Where-Object { $_.State -eq 'Ok' }).Count
            OptionalSkipped = @($State | Where-Object { $_.State -eq 'OptionalMissing' }).Count
            RequiredIssues = $requiredIssues.Count
            NeedsAction    = @($actions | Where-Object { $_.Action -ne 'None' }).Count
        }
    }
}

function Get-TerminalEnvExitCode {
    [CmdletBinding()]
    param([object[]]$State)
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) { return 3 }
    $requiredIssues = @($State | Where-Object { $_.Required -and $_.State -ne 'Ok' })
    if ($requiredIssues.Count -eq 0) { return 0 }
    $autoFixable = @($requiredIssues | Where-Object { $_.WingetId -or $_.RepairType })
    if ($autoFixable.Count -gt 0) { return 1 }
    return 2
}

function Get-TerminalEnvInfo {
    [CmdletBinding()]
    param()
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Ignore
    $osCaption = if ($os.Caption) { "$($os.Caption) $($os.Version)" } else { [Environment]::OSVersion.VersionString }
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    [pscustomobject]@{
        ComputerName = $env:COMPUTERNAME
        User         = $env:USERNAME
        OS           = $osCaption
        Pwsh         = $PSVersionTable.PSVersion.ToString()
        IsAdmin      = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        RepoRoot     = $script:RepoRoot
        GeneratedAt  = (Get-Date).ToString('o')
    }
}

Export-ModuleMember -Function Get-TerminalEnvCatalog, Get-TerminalEnvState, ConvertTo-TerminalEnvPlan, Get-TerminalEnvExitCode, Get-TerminalEnvInfo, Test-TerminalDependency, Expand-EnvToken, ConvertTo-VersionOrNull, Resolve-NormalizedPath
