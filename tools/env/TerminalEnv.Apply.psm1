# tools/env/TerminalEnv.Apply.psm1 —— 终端环境执行 / 修复（阶段 2）
# 由 tools/Invoke-EnvSetup.ps1 与 tools/Bootstrap.ps1 复用；模块内不直接扮演面向用户的 UI。
# 所有动作都经 ShouldProcess，支持 -WhatIf；执行结果写入 %LOCALAPPDATA%\TerminalConfig\logs\setup-*.jsonl。
Set-StrictMode -Version Latest

$script:EnvDir   = $PSScriptRoot
$script:RepoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$script:Deploy   = Join-Path $script:RepoRoot 'tools\Deploy.ps1'
$script:LogDir   = Join-Path $env:LOCALAPPDATA 'TerminalConfig\logs'
$script:Ps7Guid  = '{574e775e-4f2a-5b96-ac1e-a2962a402336}'

# 调用方（Invoke-EnvSetup / Bootstrap）已先导入检测模块；单独导入本模块时兜底加载一次。
# 注意不要用 -Force：那会把已全局导入的检测模块降级为本模块的嵌套模块，导致上层命令消失。
$terminalEnvLoaded = Get-Command Get-TerminalEnvState -ErrorAction Ignore
if (-not $terminalEnvLoaded) {
    Import-Module (Join-Path $PSScriptRoot 'TerminalEnv.psm1')
}

function Get-EnvObjectValue {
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

function Get-ItemValue {
    param($Object, [string]$Name)
    if ($null -eq $Object) { return $null }
    $prop = $Object.PSObject.Properties[$Name]
    if ($prop) { return $prop.Value }
    return $null
}

function Get-ManifestDependency {
    param([string]$Id)
    $catalog = Get-TerminalEnvCatalog
    return @($catalog.dependencies | Where-Object { $_.id -eq $Id }) | Select-Object -First 1
}

function Get-TerminalEnvLogPath {
    [CmdletBinding()]
    param(
        [string]$Directory = $script:LogDir,
        [datetime]$Time = (Get-Date)
    )
    return Join-Path $Directory ('setup-{0}.jsonl' -f $Time.ToString('yyyyMMdd-HHmmss'))
}

function Write-EnvLog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)]$Entry
    )
    $directory = Split-Path $Path -Parent
    if ($directory -and -not (Test-Path -LiteralPath $directory)) {
        New-Item -ItemType Directory -Path $directory -Force | Out-Null
    }
    $line = $Entry | ConvertTo-Json -Compress -Depth 8
    Add-Content -LiteralPath $Path -Value $line -Encoding UTF8
}

function Sync-TerminalEnvPath {
    [CmdletBinding()]
    param()
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = (@($machine, $user) | Where-Object { $_ }) -join ';'
}

function Test-TerminalEnvAdmin {
    [CmdletBinding()]
    param()
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-WingetArgumentList {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('install', 'upgrade')][string]$Kind,
        [Parameter(Mandatory)][string]$WingetId
    )
    $arguments = @(
        $Kind,
        '--id', $WingetId,
        '--exact',
        '--source', 'winget',
        '--silent',
        '--disable-interactivity',
        '--accept-package-agreements',
        '--accept-source-agreements'
    )
    if ($Kind -eq 'upgrade') { $arguments += '--include-unknown' }
    return $arguments
}

function Invoke-WingetProcess {
    param(
        [string[]]$Arguments,
        [int]$TimeoutSeconds = 900
    )
    $command = Get-Command winget -ErrorAction Ignore
    if (-not $command) {
        return [pscustomobject]@{ ExitCode = 127; Output = '未找到 winget'; TimedOut = $false }
    }
    $stdout = [IO.Path]::GetTempFileName()
    $stderr = [IO.Path]::GetTempFileName()
    try {
        $process = Start-Process -FilePath $command.Source -ArgumentList $Arguments -NoNewWindow -PassThru `
            -RedirectStandardOutput $stdout -RedirectStandardError $stderr
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            try { $process.Kill() } catch { Write-Verbose "无法结束 winget 进程：$($_.Exception.Message)" }
            return [pscustomobject]@{ ExitCode = 124; Output = "执行超时（${TimeoutSeconds}s）"; TimedOut = $true }
        }
        $parts = @()
        foreach ($file in @($stdout, $stderr)) {
            if (Test-Path -LiteralPath $file) {
                $text = Get-Content -LiteralPath $file -Raw -ErrorAction Ignore
                if ($text) { $parts += $text.Trim() }
            }
        }
        return [pscustomobject]@{ ExitCode = $process.ExitCode; Output = ($parts -join [Environment]::NewLine); TimedOut = $false }
    } catch {
        return [pscustomobject]@{ ExitCode = 128; Output = "启动 winget 失败：$($_.Exception.Message)"; TimedOut = $false }
    } finally {
        Remove-Item -LiteralPath $stdout, $stderr -Force -ErrorAction Ignore
    }
}

function Get-OutputTail {
    param([string]$Text, [int]$Lines = 3)
    if ([string]::IsNullOrWhiteSpace($Text)) { return '' }
    $all = @($Text -split "`r?`n" | Where-Object { $_.Trim() })
    if ($all.Count -eq 0) { return '' }
    $tail = ($all | Select-Object -Last $Lines) -join ' / '
    if ($tail.Length -gt 300) { $tail = $tail.Substring($tail.Length - 300) }
    return $tail
}

function Invoke-WingetPackageAction {
    param(
        [Parameter(Mandatory)][ValidateSet('install', 'upgrade')][string]$Kind,
        [Parameter(Mandatory)][string]$WingetId,
        [int]$MaxAttempts = 2
    )
    $arguments = Get-WingetArgumentList -Kind $Kind -WingetId $WingetId
    $attempt = 0
    $last = $null
    while ($attempt -lt $MaxAttempts) {
        $attempt++
        $last = Invoke-WingetProcess -Arguments $arguments
        if ($last.ExitCode -eq 0) { break }
        if ($attempt -lt $MaxAttempts) { Start-Sleep -Seconds 2 }
    }
    return [pscustomobject]@{
        ExitCode = $last.ExitCode
        Output   = $last.Output
        Attempts = $attempt
    }
}

function Invoke-PwshScript {
    param([string]$Path)
    $pwsh = Join-Path $PSHOME 'pwsh.exe'
    if (-not (Test-Path -LiteralPath $pwsh)) { $pwsh = 'pwsh' }
    $output = & $pwsh -NoProfile -NonInteractive -File $Path 2>&1 | Out-String
    $code = $LASTEXITCODE
    return [pscustomobject]@{ ExitCode = $code; Output = $output.Trim() }
}

function Set-TerminalWtConfig {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)][string]$Path,
        [string]$Ps7Guid = $script:Ps7Guid,
        [string]$ExpectedFont = 'JetBrainsMono NF'
    )
    $result = [pscustomobject]@{
        Changed = $false
        Blocked = $false
        WhatIf  = $false
        Message = ''
        Backup  = $null
    }

    if (-not (Test-Path -LiteralPath $Path)) {
        $result.Blocked = $true
        $result.Message = '未找到 Windows Terminal 设置文件'
        return $result
    }
    try {
        $json = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        $result.Blocked = $true
        $result.Message = 'settings.json 含注释或格式无法解析'
        return $result
    }

    $profiles = Get-EnvObjectValue $json @('profiles')
    if (-not $profiles) {
        $result.Blocked = $true
        $result.Message = 'settings.json 缺少 profiles 节点'
        return $result
    }

    $changes = @()
    $ps7Profile = @(Get-EnvObjectValue $json @('profiles', 'list')) |
        Where-Object {
            (Get-EnvObjectValue $_ @('guid')) -eq $Ps7Guid -or (Get-EnvObjectValue $_ @('source')) -eq 'Windows.Terminal.PowershellCore'
        } |
        Select-Object -First 1

    if (-not $ps7Profile) {
        $result.Message = 'WT 配置中没有 PowerShell 7 profile，无法设置默认 profile'
    } elseif ((Get-EnvObjectValue $json @('defaultProfile')) -ne (Get-EnvObjectValue $ps7Profile @('guid'))) {
        $changes += '默认 profile → PowerShell 7'
    }

    if (-not $profiles.PSObject.Properties['defaults']) {
        $profiles | Add-Member -NotePropertyName defaults -NotePropertyValue ([PSCustomObject]@{})
    }
    $defaults = $profiles.defaults
    if (-not $defaults.PSObject.Properties['font']) {
        $defaults | Add-Member -NotePropertyName font -NotePropertyValue ([PSCustomObject]@{})
    }
    $face = Get-EnvObjectValue $json @('profiles', 'defaults', 'font', 'face')
    if (-not $face) {
        $changes += "默认字体 → $ExpectedFont"
    } elseif ($face -ne $ExpectedFont) {
        $result.Blocked = $true
        $result.Message = "默认字体已是 '$face'，不覆盖用户选择（需要 Nerd 字形请手动改为 $ExpectedFont）"
        return $result
    }

    if ($changes.Count -eq 0) {
        $result.Message = '已符合要求，未改动'
        return $result
    }

    if (-not $PSCmdlet.ShouldProcess($Path, "写入 Windows Terminal 设置：$($changes -join '；')")) {
        $result.WhatIf = $true
        $result.Message = '未写入（WhatIf）'
        return $result
    }

    if ($ps7Profile -and (Get-EnvObjectValue $json @('defaultProfile')) -ne (Get-EnvObjectValue $ps7Profile @('guid'))) {
        $json.defaultProfile = Get-EnvObjectValue $ps7Profile @('guid')
    }
    $defaults.font | Add-Member -NotePropertyName face -NotePropertyValue $ExpectedFont -Force

    $backup = $Path + '.bak-' + (Get-Date -Format 'yyyyMMdd-HHmmss')
    Copy-Item -LiteralPath $Path -Destination $backup -Force
    $text = $json | ConvertTo-Json -Depth 100
    [IO.File]::WriteAllText($Path, $text, (New-Object System.Text.UTF8Encoding($false)))

    $result.Changed = $true
    $result.Backup = $backup
    $result.Message = "已写入：$($changes -join '；')（备份：$backup）"
    return $result
}

function Test-ActionVerification {
    param($Item)
    $dependency = Get-ManifestDependency -Id $Item.Id
    if (-not $dependency) { return $null }
    $check = Test-TerminalDependency -Dependency $dependency
    return ($check.State -eq 'Ok')
}

function Invoke-TerminalEnvAction {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)]$Action,
        [Parameter(Mandatory)]$Item
    )
    $started = Get-Date
    $result = [pscustomobject]@{
        Id         = $Action.Id
        Name       = $Action.Name
        Action     = $Action.Action
        Status     = 'Skipped'
        Message    = ''
        ExitCode   = $null
        Verified   = $null
        DurationMs = 0
    }

    try {
        switch ($Action.Action) {
            'Install' {
                $wingetId = Get-ItemValue $Item 'WingetId'
                if (-not $wingetId) {
                    $result.Status = 'Manual'
                    $result.Message = '清单未提供 winget 包 ID'
                    break
                }
                if ((Get-ItemValue $Item 'Admin') -and -not (Test-TerminalEnvAdmin)) {
                    $result.Status = 'Manual'
                    $result.Message = '需要管理员权限：请以管理员身份重跑，或手动安装'
                    break
                }
                if (-not $PSCmdlet.ShouldProcess($Action.Name, "winget install --id $wingetId --exact")) {
                    $result.Status = 'WhatIf'
                    $result.Message = '未执行（WhatIf）'
                    break
                }
                $run = Invoke-WingetPackageAction -Kind 'install' -WingetId $wingetId
                $result.ExitCode = $run.ExitCode
                Sync-TerminalEnvPath
                if ($run.ExitCode -eq 0) {
                    $result.Status = 'Succeeded'
                    $result.Message = "已安装 $wingetId（尝试 $($run.Attempts) 次）"
                    $result.Verified = Test-ActionVerification -Item $Item
                    if ($result.Verified -eq $false) {
                        $result.Message += '；安装后检测尚未通过，可能需新开终端'
                    }
                } else {
                    $result.Status = 'Failed'
                    $result.Message = "winget 退出码 $($run.ExitCode)：$(Get-OutputTail $run.Output)"
                }
            }
            'Upgrade' {
                $wingetId = Get-ItemValue $Item 'WingetId'
                if (-not $wingetId) {
                    $result.Status = 'Manual'
                    $result.Message = '清单未提供 winget 包 ID'
                    break
                }
                if ((Get-ItemValue $Item 'Admin') -and -not (Test-TerminalEnvAdmin)) {
                    $result.Status = 'Manual'
                    $result.Message = '需要管理员权限：请以管理员身份重跑，或手动升级'
                    break
                }
                if (-not $PSCmdlet.ShouldProcess($Action.Name, "winget upgrade --id $wingetId --exact")) {
                    $result.Status = 'WhatIf'
                    $result.Message = '未执行（WhatIf）'
                    break
                }
                $run = Invoke-WingetPackageAction -Kind 'upgrade' -WingetId $wingetId
                $result.ExitCode = $run.ExitCode
                Sync-TerminalEnvPath
                if ($run.ExitCode -eq 0) {
                    $result.Status = 'Succeeded'
                    $result.Message = "已升级 $wingetId（尝试 $($run.Attempts) 次）"
                    $result.Verified = Test-ActionVerification -Item $Item
                    if ($result.Verified -eq $false) {
                        $result.Message += '；升级后检测尚未通过，可能需新开终端'
                    }
                } else {
                    $result.Status = 'Failed'
                    $result.Message = "winget 退出码 $($run.ExitCode)：$(Get-OutputTail $run.Output)"
                }
            }
            'Repair' {
                $repairType = Get-ItemValue $Item 'RepairType'
                if ($repairType -eq 'deploy') {
                    if (-not $PSCmdlet.ShouldProcess($Action.Name, '运行 tools\Deploy.ps1 重建链接')) {
                        $result.Status = 'WhatIf'
                        $result.Message = '未执行（WhatIf）'
                        break
                    }
                    $run = Invoke-PwshScript -Path $script:Deploy
                    $result.ExitCode = $run.ExitCode
                    if ($run.ExitCode -eq 0) {
                        $result.Status = 'Succeeded'
                        $result.Message = 'Deploy.ps1 已执行（退出码 0）'
                        $result.Verified = Test-ActionVerification -Item $Item
                        if ($result.Verified -eq $false) { $result.Message += '；复检未通过，请查看 Deploy 输出' }
                        if ($run.Output) { $result.Message += "；$(Get-OutputTail $run.Output 2)" }
                    } else {
                        $result.Status = 'Failed'
                        $result.Message = "Deploy.ps1 退出码 $($run.ExitCode)：$(Get-OutputTail $run.Output)"
                    }
                    break
                }
                if ($repairType -eq 'bootstrap-settings') {
                    $dependency = Get-ManifestDependency -Id $Action.Id
                    if (-not $dependency) {
                        $result.Status = 'Manual'
                        $result.Message = '清单中找不到该配置项'
                        break
                    }
                    $target = Expand-EnvToken (Get-EnvObjectValue $dependency @('detect', 'target'))
                    $guid = Get-EnvObjectValue $dependency @('detect', 'ps7Guid')
                    if (-not $guid) { $guid = $script:Ps7Guid }
                    $font = Get-EnvObjectValue $dependency @('detect', 'expectedFont')
                    if (-not $font) { $font = 'JetBrainsMono NF' }
                    $wt = Set-TerminalWtConfig -Path $target -Ps7Guid $guid -ExpectedFont $font
                    $result.Message = $wt.Message
                    if ($wt.WhatIf) { $result.Status = 'WhatIf' }
                    elseif ($wt.Blocked) { $result.Status = 'Manual' }
                    else { $result.Status = 'Succeeded' }
                    break
                }
                $result.Status = 'Manual'
                $result.Message = '未知修复方式'
            }
            'Configure' {
                $dependency = Get-ManifestDependency -Id $Action.Id
                if (-not $dependency) {
                    $result.Status = 'Manual'
                    $result.Message = '清单中找不到该配置项'
                    break
                }
                $target = Expand-EnvToken (Get-EnvObjectValue $dependency @('detect', 'target'))
                $guid = Get-EnvObjectValue $dependency @('detect', 'ps7Guid')
                if (-not $guid) { $guid = $script:Ps7Guid }
                $font = Get-EnvObjectValue $dependency @('detect', 'expectedFont')
                if (-not $font) { $font = 'JetBrainsMono NF' }
                $wt = Set-TerminalWtConfig -Path $target -Ps7Guid $guid -ExpectedFont $font
                $result.Message = $wt.Message
                if ($wt.WhatIf) { $result.Status = 'WhatIf' }
                elseif ($wt.Blocked) { $result.Status = 'Manual' }
                else { $result.Status = 'Succeeded' }
            }
            'Manual' {
                $result.Status = 'Manual'
                $result.Message = if ($Action.Detail) { $Action.Detail } else { '需要人工处理' }
            }
            'Skip' {
                $result.Status = 'Skipped'
                $result.Message = '可选依赖，本次不安装'
            }
            default {
                $result.Status = 'Manual'
                $result.Message = "未知动作：$($Action.Action)"
            }
        }
    } catch {
        $result.Status = 'Failed'
        $result.Message = "异常：$($_.Exception.Message)"
    }

    $result.DurationMs = [int]((Get-Date) - $started).TotalMilliseconds
    return $result
}

function Invoke-TerminalEnvPlan {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)][object[]]$State,
        [Parameter(Mandatory)][object[]]$Actions,
        [string]$LogPath
    )
    if (-not $LogPath) { $LogPath = Get-TerminalEnvLogPath }

    $results = [System.Collections.Generic.List[object]]::new()
    $deployResult = $null

    foreach ($action in $Actions) {
        $item = @($State | Where-Object { $_.Id -eq $action.Id }) | Select-Object -First 1
        if (-not $item) { continue }

        $isDeploy = ((Get-ItemValue $item 'RepairType') -eq 'deploy') -and ($action.Action -eq 'Repair')
        if ($isDeploy -and $null -ne $deployResult) {
            $result = $deployResult.PSObject.Copy()
            $result.Id = $action.Id
            $result.Name = $action.Name
            $result.Message = "复用 Deploy.ps1 结果：$($deployResult.Message)"
        } else {
            $result = Invoke-TerminalEnvAction -Action $action -Item $item
            if ($isDeploy) { $deployResult = $result }
        }

        $results.Add($result)

        if (-not $WhatIfPreference) {
            $entry = [pscustomobject]@{
                at         = (Get-Date).ToString('o')
                id         = $result.Id
                name       = $result.Name
                action     = $result.Action
                status     = $result.Status
                message    = $result.Message
                exitCode   = $result.ExitCode
                verified   = $result.Verified
                durationMs = $result.DurationMs
            }
            Write-EnvLog -Path $LogPath -Entry $entry
        }
    }

    return [pscustomobject]@{
        LogPath = $LogPath
        Results = @($results)
    }
}

function Edit-TerminalEnvSelection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string[]]$Ids,
        [string[]]$Selected = @(),
        [AllowEmptyString()][string]$InputLine = ''
    )
    $result = [pscustomobject]@{
        Selected = @($Selected)
        Cancel   = $false
        Invalid  = @()
    }

    $text = if ($InputLine) { $InputLine.Trim().ToLowerInvariant() } else { '' }
    if (-not $text) { return $result }
    if ($text -eq 'q') {
        $result.Cancel = $true
        return $result
    }
    if ($text -eq 'a') {
        $result.Selected = @($Ids)
        return $result
    }
    if ($text -eq 'n') {
        $result.Selected = @()
        return $result
    }

    $numbers = [System.Collections.Generic.HashSet[int]]::new()
    $invalid = [System.Collections.Generic.List[string]]::new()
    foreach ($token in @($text -split '[,\s]+' | Where-Object { $_ })) {
        if ($token -match '^(\d+)-(\d+)$') {
            $start = [int]$Matches[1]
            $end = [int]$Matches[2]
            if ($start -gt $end) {
                $swap = $start
                $start = $end
                $end = $swap
            }
            foreach ($number in $start..$end) { [void]$numbers.Add($number) }
        } elseif ($token -match '^\d+$') {
            [void]$numbers.Add([int]$token)
        } else {
            $invalid.Add($token)
        }
    }

    $newSelected = @($Selected)
    foreach ($number in ($numbers | Sort-Object)) {
        if ($number -lt 1 -or $number -gt $Ids.Count) {
            $invalid.Add([string]$number)
            continue
        }
        $id = $Ids[$number - 1]
        if ($newSelected -contains $id) {
            $newSelected = @($newSelected | Where-Object { $_ -ne $id })
        } else {
            $newSelected = @($newSelected + $id)
        }
    }

    $result.Selected = @($newSelected)
    $result.Invalid = @($invalid)
    return $result
}

Export-ModuleMember -Function Get-TerminalEnvLogPath, Write-EnvLog, Sync-TerminalEnvPath, Test-TerminalEnvAdmin, Get-WingetArgumentList, Set-TerminalWtConfig, Invoke-TerminalEnvAction, Invoke-TerminalEnvPlan, Edit-TerminalEnvSelection
