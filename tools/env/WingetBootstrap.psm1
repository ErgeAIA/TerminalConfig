# tools/env/WingetBootstrap.psm1 —— Bootstrap 第 0.5 步：确保 winget（可测试）
# 版本固定在 winget-cli v1.30.320（2026-12-14 查询 GitHub Releases 得到的最新稳定版），来源：
#   https://github.com/microsoft/winget-cli/releases/tag/v1.30.320
#   assets：Microsoft.DesktopAppInstaller_8wekyb3d8bbwe.msixbundle
#           DesktopAppInstaller_Dependencies.zip（含 VCLibs 与 Windows App Runtime 的按架构 appx）
# 运行时只访问上述固定 GitHub 下载 URL，不调用 GitHub API、不需要鉴权。
# 安装方式：Add-AppxPackage 按用户注册，不需要管理员、不弹 UAC。
# 依赖只在 bundle 报 0x80073CF3（依赖/冲突校验失败）时才下载并安装，已安装的框架跳过。
# 幂等：winget 可用时零下载；App Installer 已注册但别名未生效时只刷新 PATH。
Set-StrictMode -Version Latest

Import-Module (Join-Path $PSScriptRoot 'BootstrapCommon.psm1') -Force

$script:WingetVersion = '1.30.320'
$script:ReleaseBase = 'https://github.com/microsoft/winget-cli/releases/download/v1.30.320'
$script:BundleAsset = 'Microsoft.DesktopAppInstaller_8wekyb3d8bbwe.msixbundle'
$script:DependenciesAsset = 'DesktopAppInstaller_Dependencies.zip'
$script:DependenciesManifestAsset = 'DesktopAppInstaller_Dependencies.json'
$script:BundleDigestAsset = [IO.Path]::GetFileNameWithoutExtension($script:BundleAsset) + '.txt'
$script:DependenciesDigestAsset = [IO.Path]::GetFileNameWithoutExtension($script:DependenciesAsset) + '.txt'
$script:DownloadTimeoutSeconds = 120
$script:VersionTimeoutSeconds = 30
$script:SourceUpdateTimeoutSeconds = 180
$script:AliasWaitTimeoutSeconds = 30
$script:AliasWaitIntervalSeconds = 2
$script:MinimumBundleBytes = 100MB
$script:MinimumDependenciesBytes = 80MB
$script:AppInstallerPackageName = 'Microsoft.DesktopAppInstaller'
$script:AlreadyInstalledCodes = @('0x80073CFB', '0x80073D06')
$script:InUseCode = '0x80073D02'
$script:DependencyCode = '0x80073CF3'
$script:InstallAttempts = 2
$script:DependencyMinimumVersions = @{
    'Microsoft.VCLibs.140.00'            = '14.0.33519.0'
    'Microsoft.VCLibs.140.00.UWPDesktop' = '14.0.33728.0'
    'Microsoft.WindowsAppRuntime.1.8'    = '8000.616.304.0'
}

function Get-WingetBootstrapArchitecture {
    [CmdletBinding()]
    param([string]$ProcessorArchitecture = $env:PROCESSOR_ARCHITECTURE)

    if ($ProcessorArchitecture -eq 'ARM64') { return 'arm64' }
    return 'x64'
}

function Get-WingetBootstrapWindowsAppsDirectory {
    [CmdletBinding()]
    param()

    if (-not $env:LOCALAPPDATA) { return $null }
    return Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps'
}

function Get-WingetBootstrapPackage {
    [CmdletBinding()]
    param([ValidateSet('x64', 'arm64')][string]$Architecture = (Get-WingetBootstrapArchitecture))

    return [pscustomobject]@{
        Version                 = $script:WingetVersion
        Architecture            = $Architecture
        BundleUrl               = '{0}/{1}' -f $script:ReleaseBase, $script:BundleAsset
        DependenciesUrl         = '{0}/{1}' -f $script:ReleaseBase, $script:DependenciesAsset
        DependenciesManifestUrl = '{0}/{1}' -f $script:ReleaseBase, $script:DependenciesManifestAsset
        BundleDigestUrl         = '{0}/{1}' -f $script:ReleaseBase, $script:BundleDigestAsset
        DependenciesDigestUrl   = '{0}/{1}' -f $script:ReleaseBase, $script:DependenciesDigestAsset
        MinimumBundleBytes      = $script:MinimumBundleBytes
        MinimumDependenciesBytes = $script:MinimumDependenciesBytes
    }
}

function Get-WingetBootstrapDependency {
    [CmdletBinding()]
    param([ValidateSet('x64', 'arm64')][string]$Architecture = (Get-WingetBootstrapArchitecture))

    # 数组顺序即安装顺序：先 VC++ 运行库，再 UWPDesktop 变体，最后 Windows App Runtime。
    return @(
        [pscustomobject]@{
            Name           = 'Microsoft.VCLibs.140.00'
            Architecture   = $Architecture
            FilePattern    = 'Microsoft.VCLibs.140.00_*_{0}.appx' -f $Architecture
            MinimumVersion = $script:DependencyMinimumVersions['Microsoft.VCLibs.140.00']
            Order          = 1
        }
        [pscustomobject]@{
            Name           = 'Microsoft.VCLibs.140.00.UWPDesktop'
            Architecture   = $Architecture
            FilePattern    = 'Microsoft.VCLibs.140.00.UWPDesktop_*_{0}.appx' -f $Architecture
            MinimumVersion = $script:DependencyMinimumVersions['Microsoft.VCLibs.140.00.UWPDesktop']
            Order          = 2
        }
        [pscustomobject]@{
            Name           = 'Microsoft.WindowsAppRuntime.1.8'
            Architecture   = $Architecture
            FilePattern    = 'Microsoft.WindowsAppRuntime.1.8_*_{0}.appx' -f $Architecture
            MinimumVersion = $script:DependencyMinimumVersions['Microsoft.WindowsAppRuntime.1.8']
            Order          = 3
        }
    )
}

function Get-WingetBootstrapManualCommand {
    [CmdletBinding()]
    param([ValidateSet('x64', 'arm64')][string]$Architecture = (Get-WingetBootstrapArchitecture))

    $package = Get-WingetBootstrapPackage -Architecture $Architecture
    $template = '$d="$env:TEMP\winget-setup"; New-Item -ItemType Directory -Path $d -Force | Out-Null; ' +
        'iwr ''{0}'' -OutFile "$d\winget.msixbundle"; ' +
        'iwr ''{1}'' -OutFile "$d\deps.zip"; ' +
        'Expand-Archive "$d\deps.zip" "$d\deps" -Force; ' +
        'Get-ChildItem "$d\deps\{2}\*.appx" | ForEach-Object {{ Add-AppxPackage $_.FullName }}; ' +
        'Add-AppxPackage "$d\winget.msixbundle"'
    return $template -f $package.BundleUrl, $package.DependenciesUrl, $Architecture
}

function Test-WingetBootstrapCommand {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Name)

    return [bool](Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue)
}

function Test-WingetBootstrapAppInstaller {
    [CmdletBinding()]
    param()

    try {
        $packages = @(Get-AppxPackage -Name $script:AppInstallerPackageName -ErrorAction Stop)
        return $packages.Count -gt 0
    } catch {
        Write-Verbose "无法查询 App Installer：$($_.Exception.Message)"
        return $false
    }
}

function ConvertTo-WingetBootstrapVersion {
    [CmdletBinding()]
    param([AllowNull()][AllowEmptyString()][string]$Text)

    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    try { return [version]$Text } catch { return $null }
}

function Get-WingetBootstrapDependencyState {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Dependency,
        [AllowEmptyString()][string]$MinimumVersion
    )

    $floor = $MinimumVersion
    if (-not $floor -and $Dependency.PSObject.Properties['MinimumVersion']) {
        $floor = [string]$Dependency.MinimumVersion
    }

    $state = [pscustomobject]@{
        Satisfied        = $false
        Installed        = $false
        InstalledVersion = ''
        MinimumVersion   = [string]$floor
        Detail           = ''
    }

    try {
        $packages = @(Get-AppxPackage -Name $Dependency.Name -ErrorAction Stop)
    } catch {
        Write-Verbose "无法查询依赖 $($Dependency.Name)：$($_.Exception.Message)"
        $state.Detail = "无法查询已安装版本：$($_.Exception.Message)"
        return $state
    }

    if ($packages.Count -eq 0) {
        $state.Detail = '未安装'
        return $state
    }

    $state.Installed = $true
    $installedVersion = $null
    foreach ($package in $packages) {
        $candidate = ConvertTo-WingetBootstrapVersion -Text ([string]$package.Version)
        if (-not $candidate) { continue }
        if ($null -eq $installedVersion -or $candidate -gt $installedVersion) { $installedVersion = $candidate }
    }
    if ($installedVersion) {
        $state.InstalledVersion = $installedVersion.ToString()
    } else {
        $state.InstalledVersion = [string]$packages[0].Version
    }

    $minimum = ConvertTo-WingetBootstrapVersion -Text $floor
    if ($minimum -and $installedVersion -and $installedVersion -lt $minimum) {
        $state.Detail = '已装 {0}，低于要求 {1}' -f $state.InstalledVersion, $floor
        return $state
    }

    $state.Satisfied = $true
    if ($minimum) {
        $state.Detail = '已装 {0}，满足要求 {1}' -f $state.InstalledVersion, $floor
    } else {
        $state.Detail = '已装 {0}' -f $state.InstalledVersion
    }
    return $state
}

function Test-WingetBootstrapDependency {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Dependency)

    return [bool](Get-WingetBootstrapDependencyState -Dependency $Dependency).Satisfied
}

function ConvertFrom-WingetBootstrapDependencyManifest {
    [CmdletBinding()]
    param([AllowNull()][AllowEmptyString()][string]$Json)

    $versions = @{}
    if ([string]::IsNullOrWhiteSpace($Json)) { return $versions }
    try {
        $data = $Json | ConvertFrom-Json -ErrorAction Stop
    } catch {
        Write-Verbose "依赖版本清单不是有效 JSON：$($_.Exception.Message)"
        return $versions
    }
    if ($null -eq $data) { return $versions }

    $items = @()
    if ($data -is [System.Collections.IEnumerable] -and $data -isnot [string]) {
        $items = @($data)
    } elseif ($data.PSObject.Properties['dependencies']) {
        $items = @($data.dependencies)
    } else {
        foreach ($property in $data.PSObject.Properties) {
            if ($property.Value -is [string] -and $property.Name -like 'Microsoft.*') {
                $versions[$property.Name] = $property.Value
            }
        }
        return $versions
    }

    foreach ($item in $items) {
        if ($null -eq $item -or -not $item.PSObject.Properties) { continue }
        $name = $null
        $version = $null
        foreach ($property in $item.PSObject.Properties) {
            if ($property.Value -isnot [string]) { continue }
            if ($property.Name -match '^(name|packageName|package|id)$') { $name = $property.Value }
            elseif ($property.Name -match '^(version|minimumVersion|minVersion)$') { $version = $property.Value }
        }
        if ($name -and $version) { $versions[$name] = $version }
    }
    return $versions
}

function Test-WingetBootstrapDownload {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$ExpectedExtension,
        [Parameter(Mandatory)][long]$MinimumBytes
    )

    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    $item = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    if (-not $item) { return $false }
    if ($item.Extension -ne $ExpectedExtension) { return $false }
    if ($item.Length -lt $MinimumBytes) { return $false }
    return $true
}

function Sync-WingetBootstrapPath {
    [CmdletBinding()]
    param()

    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = (@($machine, $user) | Where-Object { $_ }) -join ';'
}

function Add-WingetBootstrapWindowsAppsPath {
    [CmdletBinding()]
    param([string]$Directory = (Get-WingetBootstrapWindowsAppsDirectory))

    if (-not $Directory) { return }
    $normalized = $Directory.TrimEnd('\')

    $session = @($env:Path -split ';' | Where-Object { $_ } | ForEach-Object { $_.TrimEnd('\') })
    if ($session -notcontains $normalized) {
        $env:Path = (@($env:Path, $normalized) | Where-Object { $_ }) -join ';'
    }

    # 持久用户 PATH 交给公共模块：保留 %VAR% 原文、原类型与空段，已包含时不写。
    return Add-BootstrapUserPath -Directory $normalized
}

function Save-WingetBootstrapDownload {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Url,
        [Parameter(Mandatory)][string]$Destination,
        [Parameter(Mandatory)][string]$ExpectedExtension,
        [Parameter(Mandatory)][long]$MinimumBytes
    )

    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    } catch {
        Write-Verbose "无法设置 TLS 1.2：$($_.Exception.Message)"
    }

    $directory = Split-Path -Path $Destination -Parent
    if ($directory -and -not (Test-Path -LiteralPath $directory)) {
        New-Item -ItemType Directory -Path $directory -Force | Out-Null
    }

    $previous = $ProgressPreference
    $ProgressPreference = 'SilentlyContinue'
    try {
        Invoke-WebRequest -Uri $Url -OutFile $Destination -UseBasicParsing -TimeoutSec $script:DownloadTimeoutSeconds -MaximumRedirection 10
    } catch {
        # 下载抛异常时也要清掉半截文件（不只校验失败路径）。
        Remove-Item -LiteralPath $Destination -Force -ErrorAction Ignore
        throw
    } finally {
        $ProgressPreference = $previous
    }

    if (-not (Test-WingetBootstrapDownload -Path $Destination -ExpectedExtension $ExpectedExtension -MinimumBytes $MinimumBytes)) {
        Remove-Item -LiteralPath $Destination -Force -ErrorAction Ignore
        throw "下载校验失败：$Url（期望扩展名 $ExpectedExtension，至少 $MinimumBytes 字节）"
    }
    return $Destination
}

function Expand-WingetBootstrapZip {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ZipPath,
        [Parameter(Mandatory)][string]$Destination
    )

    if (-not (Test-Path -LiteralPath $Destination)) {
        New-Item -ItemType Directory -Path $Destination -Force | Out-Null
    }
    Expand-Archive -LiteralPath $ZipPath -DestinationPath $Destination -Force
    return $Destination
}

function Get-WingetBootstrapErrorCode {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$ErrorRecord)

    $text = [string]$ErrorRecord.Exception.Message
    if ($text -match '0x8[0-9A-Fa-f]{7}') {
        return '0x' + $Matches[0].Substring(2).ToUpperInvariant()
    }
    $hresult = 0
    if ($ErrorRecord.Exception.PSObject.Properties['HResult']) {
        $hresult = [int]$ErrorRecord.Exception.HResult
    }
    if ($hresult -ne 0) {
        return ('0x{0:X8}' -f $hresult)
    }
    return ''
}

function Invoke-WingetBootstrapAppx {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)

    $result = [pscustomobject]@{
        Success          = $false
        AlreadyInstalled = $false
        DependencyIssue  = $false
        InUse            = $false
        Code             = ''
        Message          = ''
    }

    try {
        Add-AppxPackage -Path $Path -ErrorAction Stop
        $result.Success = $true
        return $result
    } catch {
        $result.Code = Get-WingetBootstrapErrorCode -ErrorRecord $_
        $result.Message = $_.Exception.Message
        if ($script:AlreadyInstalledCodes -contains $result.Code) {
            $result.Success = $true
            $result.AlreadyInstalled = $true
        } elseif ($result.Code -eq $script:InUseCode) {
            $result.InUse = $true
        } elseif ($result.Code -eq $script:DependencyCode) {
            $result.DependencyIssue = $true
        }
        return $result
    }
}

function Install-WingetBootstrapPackage {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [int]$Attempts = $script:InstallAttempts
    )

    $attempt = 0
    $last = $null
    if ($Attempts -lt 1) { $Attempts = 1 }
    while ($attempt -lt $Attempts) {
        $attempt++
        $last = Invoke-WingetBootstrapAppx -Path $Path
        if ($last.Success) { break }
        if ($last.InUse -and $attempt -lt $Attempts) {
            Start-Sleep -Seconds 2
            continue
        }
        break
    }

    return [pscustomobject]@{
        Success          = [bool]$last.Success
        AlreadyInstalled = [bool]$last.AlreadyInstalled
        DependencyIssue  = [bool]$last.DependencyIssue
        InUse            = [bool]$last.InUse
        Code             = [string]$last.Code
        Message          = [string]$last.Message
        Attempts         = $attempt
    }
}

function Resolve-WingetBootstrapDependencyPath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Dependency,
        [Parameter(Mandatory)][string]$Directory
    )

    $architectureDirectory = Join-Path $Directory $Dependency.Architecture
    if (-not (Test-Path -LiteralPath $architectureDirectory)) { return $null }
    $file = @(Get-ChildItem -LiteralPath $architectureDirectory -Filter $Dependency.FilePattern -File -ErrorAction SilentlyContinue) |
        Select-Object -First 1
    if (-not $file) { return $null }
    return $file.FullName
}

function Install-WingetBootstrapDependencySet {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Directory,
        [ValidateSet('x64', 'arm64')][string]$Architecture = (Get-WingetBootstrapArchitecture),
        [hashtable]$MinimumVersions = @{}
    )

    $results = [System.Collections.Generic.List[object]]::new()
    foreach ($dependency in (Get-WingetBootstrapDependency -Architecture $Architecture)) {
        $entry = [pscustomobject]@{
            Name        = $dependency.Name
            Order       = $dependency.Order
            Path        = ''
            Skipped     = $false
            Success     = $false
            Code        = ''
            Message     = ''
            Detail      = ''
        }

        $floor = $dependency.MinimumVersion
        if ($MinimumVersions -and $MinimumVersions.ContainsKey($dependency.Name)) {
            $floor = [string]$MinimumVersions[$dependency.Name]
        }
        $state = Get-WingetBootstrapDependencyState -Dependency $dependency -MinimumVersion $floor
        $entry.Detail = $state.Detail

        if ($state.Satisfied) {
            $entry.Skipped = $true
            $entry.Success = $true
            $results.Add($entry)
            continue
        }

        $path = Resolve-WingetBootstrapDependencyPath -Dependency $dependency -Directory $Directory
        if (-not $path) {
            $entry.Code = 'missing-file'
            $entry.Message = "依赖包缺失：$($dependency.FilePattern)"
            $results.Add($entry)
            continue
        }

        $entry.Path = $path
        $install = Install-WingetBootstrapPackage -Path $path
        $entry.Success = $install.Success
        $entry.Code = $install.Code
        $entry.Message = $install.Message
        $results.Add($entry)
    }

    return @($results)
}

function Get-WingetBootstrapVersion {
    [CmdletBinding()]
    param([int]$TimeoutSeconds = $script:VersionTimeoutSeconds)

    $command = Get-Command winget -CommandType Application -ErrorAction SilentlyContinue
    if (-not $command) { return $null }

    $stdout = [IO.Path]::GetTempFileName()
    $stderr = [IO.Path]::GetTempFileName()
    try {
        $process = Start-Process -FilePath $command.Source -ArgumentList @('--version') -NoNewWindow -PassThru `
            -RedirectStandardOutput $stdout -RedirectStandardError $stderr
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            try { $process.Kill() } catch { Write-Verbose "无法结束 winget：$($_.Exception.Message)" }
            return $null
        }
        $text = (Get-Content -LiteralPath $stdout -Raw -ErrorAction Ignore)
        if (-not $text) { return $null }
        return $text.Trim()
    } catch {
        Write-Verbose "读取 winget 版本失败：$($_.Exception.Message)"
        return $null
    } finally {
        Remove-Item -LiteralPath $stdout, $stderr -Force -ErrorAction Ignore
    }
}

function Get-WingetBootstrapAliasWaitSetting {
    [CmdletBinding()]
    param()

    return [pscustomobject]@{
        TimeoutSeconds  = $script:AliasWaitTimeoutSeconds
        IntervalSeconds = $script:AliasWaitIntervalSeconds
    }
}

function Wait-WingetBootstrapCommand {
    [CmdletBinding()]
    param(
        [string]$Name = 'winget',
        [int]$TimeoutSeconds = $script:AliasWaitTimeoutSeconds,
        [int]$IntervalSeconds = $script:AliasWaitIntervalSeconds
    )

    if ($IntervalSeconds -lt 1) { $IntervalSeconds = 1 }
    $deadline = [DateTime]::UtcNow.AddSeconds([Math]::Max(0, $TimeoutSeconds))
    while ($true) {
        if (Test-WingetBootstrapCommand -Name $Name) { return $true }
        if ([DateTime]::UtcNow -ge $deadline) { return $false }
        Start-Sleep -Seconds $IntervalSeconds
    }
}

function Get-WingetBootstrapSourceUpdateArgumentList {
    [CmdletBinding()]
    param()

    # winget 1.30.320 的 source update 只接受源相关选项；--accept-source-agreements
    # 属于 install/upgrade，传给 source update 会报「无法识别参数名称」。
    return @('source', 'update', '--disable-interactivity')
}

function Get-WingetBootstrapSourceResetArgumentList {
    [CmdletBinding()]
    param()

    return @('source', 'reset', '--force', '--disable-interactivity')
}

function Invoke-WingetBootstrapWingetCommand {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string[]]$Arguments,
        [int]$TimeoutSeconds = $script:SourceUpdateTimeoutSeconds
    )

    $command = Get-Command winget -CommandType Application -ErrorAction SilentlyContinue
    if (-not $command) { return 127 }

    try {
        $process = Start-Process -FilePath $command.Source -ArgumentList $Arguments -NoNewWindow -PassThru
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            try { $process.Kill() } catch { Write-Verbose "无法结束 winget：$($_.Exception.Message)" }
            return 124
        }
        return $process.ExitCode
    } catch {
        Write-Verbose "winget $($Arguments -join ' ') 失败：$($_.Exception.Message)"
        return 128
    }
}

function Invoke-WingetBootstrapSourceUpdate {
    [CmdletBinding()]
    param([int]$TimeoutSeconds = $script:SourceUpdateTimeoutSeconds)

    $updateArguments = Get-WingetBootstrapSourceUpdateArgumentList
    $code = Invoke-WingetBootstrapWingetCommand -Arguments $updateArguments -TimeoutSeconds $TimeoutSeconds
    if ($code -eq 0) { return 0 }

    # 新装 winget 的源可能尚未初始化：按官方支持的方式先重置源，再更新一次。
    Write-Verbose "winget source update 退出码 $code，尝试重置源后重试"
    $resetCode = Invoke-WingetBootstrapWingetCommand -Arguments (Get-WingetBootstrapSourceResetArgumentList) -TimeoutSeconds $TimeoutSeconds
    if ($resetCode -ne 0) { return $resetCode }
    return Invoke-WingetBootstrapWingetCommand -Arguments $updateArguments -TimeoutSeconds $TimeoutSeconds
}

function Invoke-WingetBootstrapEnsure {
    [CmdletBinding()]
    param([scriptblock]$Progress = {})

    if (-not $Progress) { $Progress = {} }
    $package = Get-WingetBootstrapPackage
    $manual = Get-WingetBootstrapManualCommand -Architecture $package.Architecture
    $report = { param([string]$Message) & $Progress $Message }
    $result = [pscustomobject]@{
        Ready         = $false
        Mode          = 'none'
        Version       = ''
        ExitCode      = $null
        Detail        = ''
        Package       = $package
        Dependencies  = @()
        ManualCommand = $manual
    }

    if (Test-WingetBootstrapCommand -Name 'winget') {
        $version = Get-WingetBootstrapVersion
        $display = if ($version) { $version } else { '版本未知' }
        & $report ('winget 已就绪（{0}）' -f $display)
        $result.Ready = $true
        $result.Mode = 'existing'
        $result.Version = [string]$version
        return $result
    }

    if ($env:OS -ne 'Windows_NT') {
        & $report '当前系统不是 Windows，无法自动安装 winget'
        $result.Detail = '非 Windows 系统'
        return $result
    }

    if (Test-WingetBootstrapAppInstaller) {
        & $report '已检测到 App Installer，刷新 PATH 后重试 winget ...'
        Sync-WingetBootstrapPath
        Add-WingetBootstrapWindowsAppsPath
        if (Wait-WingetBootstrapCommand -Name 'winget') {
            $version = Get-WingetBootstrapVersion
            $display = if ($version) { $version } else { '版本未知' }
            & $report ('winget 已就绪（{0}）' -f $display)
            $result.Ready = $true
            $result.Mode = 'path'
            $result.Version = [string]$version
            return $result
        }
        $result.Detail = 'App Installer 已注册，但 winget 别名未生效（可在“设置 → 应用 → 应用执行别名”中启用）'
        & $report $result.Detail
        return $result
    }

    & $report ('未检测到 winget，安装 App Installer（{0}）...' -f $script:WingetVersion)
    $bundlePath = Get-BootstrapTempFilePath -Extension '.msixbundle'
    $dependenciesPath = Get-BootstrapTempFilePath -Extension '.zip'
    $dependenciesDirectory = Get-BootstrapTempFilePath

    try {
        # 发布方为两个资产各提供一个 64 字节 SHA-256 摘要文件；拿不到时打警告继续（未校验）。
        $bundleHash = $null
        $bundleDigestPath = Get-BootstrapTempFilePath -Extension '.txt'
        try {
            & $report ('下载校验文件 {0}' -f $package.BundleDigestUrl)
            Save-WingetBootstrapDownload -Url $package.BundleDigestUrl -Destination $bundleDigestPath `
                -ExpectedExtension '.txt' -MinimumBytes 32
            $bundleHash = Get-BootstrapHashFromText -Text (Read-BootstrapTextFile -Path $bundleDigestPath)
            if (-not $bundleHash) { & $report 'bundle 的 SHA-256 摘要无法解析，跳过校验（未校验）' }
        } catch {
            & $report ('bundle 校验文件不可用，跳过校验（未校验）：{0}' -f $_.Exception.Message)
        } finally {
            Remove-Item -LiteralPath $bundleDigestPath -Force -ErrorAction Ignore
        }

        & $report ('下载 {0}' -f $package.BundleUrl)
        Save-WingetBootstrapDownload -Url $package.BundleUrl -Destination $bundlePath `
            -ExpectedExtension '.msixbundle' -MinimumBytes $package.MinimumBundleBytes
        if ($bundleHash) {
            $actualHash = Get-BootstrapFileHash -Path $bundlePath
            if ($actualHash -ne $bundleHash) {
                throw ('SHA-256 校验失败：{0}（期望 {1}，实际 {2}）' -f $script:BundleAsset, $bundleHash, $actualHash)
            }
            & $report 'bundle SHA-256 校验通过'
        }

        & $report '安装 App Installer（Add-AppxPackage，按用户安装，无需管理员）...'
        $install = Install-WingetBootstrapPackage -Path $bundlePath

        if (-not $install.Success -and $install.DependencyIssue) {
            & $report '缺少运行库依赖，安装 VCLibs 与 Windows App Runtime ...'

            $dependenciesHash = $null
            $dependenciesDigestPath = Get-BootstrapTempFilePath -Extension '.txt'
            try {
                & $report ('下载校验文件 {0}' -f $package.DependenciesDigestUrl)
                Save-WingetBootstrapDownload -Url $package.DependenciesDigestUrl -Destination $dependenciesDigestPath `
                    -ExpectedExtension '.txt' -MinimumBytes 32
                $dependenciesHash = Get-BootstrapHashFromText -Text (Read-BootstrapTextFile -Path $dependenciesDigestPath)
                if (-not $dependenciesHash) { & $report '依赖 zip 的 SHA-256 摘要无法解析，跳过校验（未校验）' }
            } catch {
                & $report ('依赖校验文件不可用，跳过校验（未校验）：{0}' -f $_.Exception.Message)
            } finally {
                Remove-Item -LiteralPath $dependenciesDigestPath -Force -ErrorAction Ignore
            }

            Save-WingetBootstrapDownload -Url $package.DependenciesUrl -Destination $dependenciesPath `
                -ExpectedExtension '.zip' -MinimumBytes $package.MinimumDependenciesBytes
            if ($dependenciesHash) {
                $actualHash = Get-BootstrapFileHash -Path $dependenciesPath
                if ($actualHash -ne $dependenciesHash) {
                    throw ('SHA-256 校验失败：{0}（期望 {1}，实际 {2}）' -f $script:DependenciesAsset, $dependenciesHash, $actualHash)
                }
                & $report '依赖 zip SHA-256 校验通过'
            }

            # 发布方若提供依赖版本清单，优先采用其下限；拿不到不算失败，回退内置常量。
            $minimumVersions = @{}
            $manifestPath = Get-BootstrapTempFilePath -Extension '.json'
            try {
                Save-WingetBootstrapDownload -Url $package.DependenciesManifestUrl -Destination $manifestPath `
                    -ExpectedExtension '.json' -MinimumBytes 2
                $minimumVersions = ConvertFrom-WingetBootstrapDependencyManifest -Json (Read-BootstrapTextFile -Path $manifestPath)
            } catch {
                & $report ('依赖版本清单不可用，使用内置下限：{0}' -f $_.Exception.Message)
            } finally {
                Remove-Item -LiteralPath $manifestPath -Force -ErrorAction Ignore
            }

            Expand-WingetBootstrapZip -ZipPath $dependenciesPath -Destination $dependenciesDirectory
            $dependencies = @(Install-WingetBootstrapDependencySet -Directory $dependenciesDirectory -Architecture $package.Architecture -MinimumVersions $minimumVersions)
            $result.Dependencies = $dependencies
            $failedDependencies = @($dependencies | Where-Object { -not $_.Success })
            if ($failedDependencies.Count -gt 0) {
                $result.Detail = '依赖安装失败：' + (($failedDependencies | ForEach-Object {
                    '{0}（{1}）' -f $_.Name, $(if ($_.Code) { $_.Code } else { '未知错误' })
                }) -join '；')
            } else {
                & $report '依赖已就绪，重试安装 App Installer ...'
                $install = Install-WingetBootstrapPackage -Path $bundlePath
            }
        }

        if (-not $install.Success) {
            if (-not $result.Detail) {
                $codeText = if ($install.Code) { $install.Code } else { '未知错误' }
                $result.Detail = 'App Installer 安装失败（{0}）：{1}' -f $codeText, $install.Message
            }
            & $report $result.Detail
            return $result
        }

        Sync-WingetBootstrapPath
        Add-WingetBootstrapWindowsAppsPath
        if (-not (Wait-WingetBootstrapCommand -Name 'winget')) {
            $result.Detail = 'App Installer 已注册，但 winget 别名未生效；请新开终端后重跑，或在“设置 → 应用 → 应用执行别名”中启用'
            & $report $result.Detail
            return $result
        }

        $version = Get-WingetBootstrapVersion
        $display = if ($version) { $version } else { '版本未知' }
        & $report ('winget 已就绪（{0}）' -f $display)
        $result.ExitCode = Invoke-WingetBootstrapSourceUpdate
        $result.Ready = $true
        $result.Mode = 'appx'
        $result.Version = [string]$version
        return $result
    } catch {
        $result.Detail = $_.Exception.Message
        & $report ('安装 App Installer 失败：{0}' -f $_.Exception.Message)
        return $result
    } finally {
        Remove-Item -LiteralPath $bundlePath, $dependenciesPath -Force -ErrorAction Ignore
        Remove-Item -LiteralPath $dependenciesDirectory -Recurse -Force -ErrorAction Ignore
    }
}

Export-ModuleMember -Function Get-WingetBootstrapArchitecture, Get-WingetBootstrapWindowsAppsDirectory, Get-WingetBootstrapPackage, Get-WingetBootstrapDependency, Get-WingetBootstrapManualCommand, Test-WingetBootstrapCommand, Test-WingetBootstrapAppInstaller, Test-WingetBootstrapDependency, Get-WingetBootstrapDependencyState, ConvertFrom-WingetBootstrapDependencyManifest, Test-WingetBootstrapDownload, Sync-WingetBootstrapPath, Add-WingetBootstrapWindowsAppsPath, Save-WingetBootstrapDownload, Expand-WingetBootstrapZip, Get-WingetBootstrapErrorCode, Invoke-WingetBootstrapAppx, Install-WingetBootstrapPackage, Resolve-WingetBootstrapDependencyPath, Install-WingetBootstrapDependencySet, Get-WingetBootstrapVersion, Get-WingetBootstrapAliasWaitSetting, Wait-WingetBootstrapCommand, Get-WingetBootstrapSourceUpdateArgumentList, Get-WingetBootstrapSourceResetArgumentList, Invoke-WingetBootstrapWingetCommand, Invoke-WingetBootstrapSourceUpdate, Invoke-WingetBootstrapEnsure
