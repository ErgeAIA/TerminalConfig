# tools/env/PwshBootstrap.psm1 —— Bootstrap 第 0 步：确保 PowerShell 7（可测试）
# 版本固定在 7.6.11（LTS，2026-12-08 发布），来源：
#   https://github.com/PowerShell/PowerShell/releases/tag/v7.6.11
#   https://learn.microsoft.com/powershell/scripting/install/powershell-support-lifecycle
# 运行时只访问上述固定下载 URL，不调用 GitHub API，避免鉴权与限流。
# 免管理员回退：MSI 因权限失败（1603/1625/1620）且当前会话非提升时，
# 把官方 ZIP 解压到 %LOCALAPPDATA%\Microsoft\PowerShell\7 并写入用户 PATH，不弹 UAC。
Set-StrictMode -Version Latest

Import-Module (Join-Path $PSScriptRoot 'BootstrapCommon.psm1') -Force

$script:PwshVersion = '7.6.11'
$script:ReleaseBase = 'https://github.com/PowerShell/PowerShell/releases/download/v{0}' -f $script:PwshVersion
$script:HashesAsset = 'hashes.sha256'
$script:HashesUrl = '{0}/{1}' -f $script:ReleaseBase, $script:HashesAsset
$script:DownloadTimeoutSeconds = 120
$script:InstallerTimeoutSeconds = 900
$script:PermissionExitCodes = @(1603, 1625, 1620)

function Get-PwshBootstrapArchitecture {
    [CmdletBinding()]
    param([string]$ProcessorArchitecture = $env:PROCESSOR_ARCHITECTURE)

    if ($ProcessorArchitecture -eq 'ARM64') { return 'arm64' }
    return 'x64'
}

function Get-PwshBootstrapPackage {
    [CmdletBinding()]
    param([ValidateSet('x64', 'arm64')][string]$Architecture = (Get-PwshBootstrapArchitecture))

    $baseName = 'PowerShell-{0}-win-{1}' -f $script:PwshVersion, $Architecture
    return [pscustomobject]@{
        Version        = $script:PwshVersion
        Architecture   = $Architecture
        MsiFileName    = '{0}.msi' -f $baseName
        ZipFileName    = '{0}.zip' -f $baseName
        MsiUrl         = '{0}/{1}.msi' -f $script:ReleaseBase, $baseName
        ZipUrl         = '{0}/{1}.zip' -f $script:ReleaseBase, $baseName
        HashesUrl      = $script:HashesUrl
        ZipDestination = Join-Path $env:LOCALAPPDATA 'Microsoft\PowerShell\7'
    }
}

function Get-PwshBootstrapMsiArgumentList {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$MsiPath)

    return @('/i', $MsiPath, '/qn', '/norestart', 'ADD_PATH=1')
}

function Get-PwshBootstrapManualCommand {
    [CmdletBinding()]
    param([ValidateSet('x64', 'arm64')][string]$Architecture = (Get-PwshBootstrapArchitecture))

    $package = Get-PwshBootstrapPackage -Architecture $Architecture
    return 'iwr "{0}" -OutFile "$env:TEMP\pwsh.msi"; Start-Process msiexec -ArgumentList ''/i'',"$env:TEMP\pwsh.msi",''/qn'',''/norestart'',''ADD_PATH=1'' -Wait' -f $package.MsiUrl
}

function Test-PwshBootstrapCommand {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Name)

    return [bool](Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue)
}

function Test-PwshBootstrapElevated {
    [CmdletBinding()]
    param()

    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Sync-PwshBootstrapPath {
    [CmdletBinding()]
    param()

    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = (@($machine, $user) | Where-Object { $_ }) -join ';'
}

function Invoke-PwshBootstrapWinget {
    [CmdletBinding()]
    param()

    $command = Get-Command winget -CommandType Application -ErrorAction SilentlyContinue
    if (-not $command) { return 127 }

    $arguments = @(
        'install', '--id', 'Microsoft.PowerShell', '--exact', '--source', 'winget',
        '--silent', '--disable-interactivity', '--accept-package-agreements', '--accept-source-agreements'
    )
    $process = Start-Process -FilePath $command.Source -ArgumentList $arguments -NoNewWindow -PassThru
    if (-not $process.WaitForExit($script:InstallerTimeoutSeconds * 1000)) {
        try { $process.Kill() } catch { Write-Verbose "无法结束 winget：$($_.Exception.Message)" }
        return 124
    }
    return $process.ExitCode
}

function Save-PwshBootstrapDownload {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Url,
        [Parameter(Mandatory)][string]$Destination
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
        Invoke-WebRequest -Uri $Url -OutFile $Destination -UseBasicParsing -TimeoutSec $script:DownloadTimeoutSeconds
    } catch {
        # 下载中断时清掉半截文件，避免后续误把残留当作有效下载。
        Remove-Item -LiteralPath $Destination -Force -ErrorAction Ignore
        throw
    } finally {
        $ProgressPreference = $previous
    }
    return $Destination
}

function Install-PwshBootstrapMsi {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$MsiPath)

    $msiexec = Join-Path $env:SystemRoot 'System32\msiexec.exe'
    $arguments = Get-PwshBootstrapMsiArgumentList -MsiPath $MsiPath
    $process = Start-Process -FilePath $msiexec -ArgumentList $arguments -PassThru
    if (-not $process.WaitForExit($script:InstallerTimeoutSeconds * 1000)) {
        try { $process.Kill() } catch { Write-Verbose "无法结束 msiexec：$($_.Exception.Message)" }
        return 124
    }
    return $process.ExitCode
}

function Expand-PwshBootstrapZip {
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

function Add-PwshBootstrapUserPath {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Directory)

    # 交给公共模块：读取原始注册表值（保留 %VAR% 与 REG_EXPAND_SZ），不重排、不吞空段。
    return Add-BootstrapUserPath -Directory $Directory
}

function Invoke-PwshBootstrapEnsure7 {
    [CmdletBinding()]
    param([scriptblock]$Progress = {})

    if (-not $Progress) { $Progress = {} }
    $package = Get-PwshBootstrapPackage
    $manual = Get-PwshBootstrapManualCommand -Architecture $package.Architecture
    $report = { param([string]$Message) & $Progress $Message }
    $result = [pscustomobject]@{
        Ready         = $false
        Mode          = 'none'
        ExitCode      = 0
        Package       = $package
        ManualCommand = $manual
        Detail        = ''
    }

    if (Test-PwshBootstrapCommand -Name 'pwsh') {
        & $report 'PowerShell 7 已就绪'
        $result.Ready = $true
        $result.Mode = 'existing'
        return $result
    }

    if ($env:OS -ne 'Windows_NT') {
        & $report '当前系统不是 Windows，无法自动安装 PowerShell 7'
        $result.Detail = '非 Windows 系统'
        return $result
    }

    # 分支 1：有 winget 时保持原行为（winget 安装失败再回退到 MSI）。
    $wingetCode = -1
    if (Test-PwshBootstrapCommand -Name 'winget') {
        & $report '未检测到 PowerShell 7，先用 winget 安装 Microsoft.PowerShell ...'
        $wingetCode = Invoke-PwshBootstrapWinget
        $result.ExitCode = $wingetCode
        Sync-PwshBootstrapPath
        if (Test-PwshBootstrapCommand -Name 'pwsh') {
            & $report 'PowerShell 7 已通过 winget 安装'
            $result.Ready = $true
            $result.Mode = 'winget'
            return $result
        }
        & $report ('winget 安装未生效（退出码 {0}），改用官方 MSI 下载安装 ...' -f $wingetCode)
    } else {
        & $report '未检测到 winget，改用官方 MSI 下载安装 ...'
    }

    # 分支 2：下载官方 MSI 静默安装。
    $hashText = $null
    $hashPath = Get-BootstrapTempFilePath -Extension '.sha256'
    try {
        & $report ('下载校验文件 {0}' -f $package.HashesUrl)
        Save-PwshBootstrapDownload -Url $package.HashesUrl -Destination $hashPath
        $hashText = Read-BootstrapTextFile -Path $hashPath
    } catch {
        & $report ('SHA-256 校验文件不可用，本次跳过校验（未校验）：{0}' -f $_.Exception.Message)
    } finally {
        Remove-Item -LiteralPath $hashPath -Force -ErrorAction Ignore
    }

    $msiPath = Get-BootstrapTempFilePath -Extension '.msi'
    $msiCode = -1
    try {
        & $report ('下载 {0}' -f $package.MsiUrl)
        Save-PwshBootstrapDownload -Url $package.MsiUrl -Destination $msiPath
        $expectedHash = Get-BootstrapHashFromText -Text $hashText -FileName $package.MsiFileName
        if (-not $expectedHash) {
            & $report '未取得 MSI 的 SHA-256 摘要，跳过校验（未校验）'
        } else {
            $actualHash = Get-BootstrapFileHash -Path $msiPath
            if ($actualHash -ne $expectedHash) {
                throw ('SHA-256 校验失败：{0}（期望 {1}，实际 {2}）' -f $package.MsiFileName, $expectedHash, $actualHash)
            }
            & $report 'MSI SHA-256 校验通过'
        }
        & $report '静默安装 MSI（/qn /norestart ADD_PATH=1）...'
        $msiCode = Install-PwshBootstrapMsi -MsiPath $msiPath
        $result.ExitCode = $msiCode
        Sync-PwshBootstrapPath
        if (Test-PwshBootstrapCommand -Name 'pwsh') {
            & $report 'PowerShell 7 已通过 MSI 安装'
            $result.Ready = $true
            $result.Mode = 'msi'
            return $result
        }
        & $report ('MSI 安装未生效（退出码 {0}）' -f $msiCode)
    } catch {
        $result.Detail = $_.Exception.Message
        & $report ('MSI 下载或安装失败：{0}' -f $_.Exception.Message)
    } finally {
        Remove-Item -LiteralPath $msiPath -Force -ErrorAction Ignore
    }

    # 分支 3：非提升会话且 MSI 因权限失败时，走免管理员 ZIP 回退。
    if (-not (Test-PwshBootstrapElevated) -and $script:PermissionExitCodes -contains $msiCode) {
        & $report ('当前会话非管理员，MSI 返回 {0}；改用免管理员 ZIP 解压到用户目录 ...' -f $msiCode)
        $zipPath = Get-BootstrapTempFilePath -Extension '.zip'
        try {
            & $report ('下载 {0}' -f $package.ZipUrl)
            Save-PwshBootstrapDownload -Url $package.ZipUrl -Destination $zipPath
            $expectedHash = Get-BootstrapHashFromText -Text $hashText -FileName $package.ZipFileName
            if (-not $expectedHash) {
                & $report '未取得 ZIP 的 SHA-256 摘要，跳过校验（未校验）'
            } else {
                $actualHash = Get-BootstrapFileHash -Path $zipPath
                if ($actualHash -ne $expectedHash) {
                    throw ('SHA-256 校验失败：{0}（期望 {1}，实际 {2}）' -f $package.ZipFileName, $expectedHash, $actualHash)
                }
                & $report 'ZIP SHA-256 校验通过'
            }
            Expand-PwshBootstrapZip -ZipPath $zipPath -Destination $package.ZipDestination
            Add-PwshBootstrapUserPath -Directory $package.ZipDestination
            Sync-PwshBootstrapPath
            if (Test-PwshBootstrapCommand -Name 'pwsh') {
                & $report ('PowerShell 7 已解压到 {0} 并写入用户 PATH（免管理员回退）' -f $package.ZipDestination)
                $result.Ready = $true
                $result.Mode = 'zip'
                return $result
            }
            & $report 'ZIP 回退后仍未找到 pwsh'
        } catch {
            $result.Detail = $_.Exception.Message
            & $report ('ZIP 回退失败：{0}' -f $_.Exception.Message)
        } finally {
            Remove-Item -LiteralPath $zipPath -Force -ErrorAction Ignore
        }
    }

    if ($result.Detail) { & $report $result.Detail }
    & $report 'PowerShell 7 安装失败，请按手动命令安装后重跑'
    return $result
}

Export-ModuleMember -Function Get-PwshBootstrapArchitecture, Get-PwshBootstrapPackage, Get-PwshBootstrapManualCommand, Get-PwshBootstrapMsiArgumentList, Invoke-PwshBootstrapEnsure7
