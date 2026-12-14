# tools/env/tests/WingetBootstrap.Tests.ps1 —— Bootstrap 第 0.5 步（确保 winget）
# 只用 mock 覆盖分支：不联网、不调用 winget、不执行 Add-AppxPackage。
BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WingetBootstrap.psm1') -Force
}

Describe 'Winget Bootstrap · 包与依赖构造' {
    It '固定版本 1.30.320 的 bundle 与依赖 zip URL' {
        $package = Get-WingetBootstrapPackage -Architecture 'x64'
        $package.Version | Should -BeExactly '1.30.320'
        $package.BundleUrl | Should -BeExactly 'https://github.com/microsoft/winget-cli/releases/download/v1.30.320/Microsoft.DesktopAppInstaller_8wekyb3d8bbwe.msixbundle'
        $package.DependenciesUrl | Should -BeExactly 'https://github.com/microsoft/winget-cli/releases/download/v1.30.320/DesktopAppInstaller_Dependencies.zip'
        $package.MinimumBundleBytes | Should -BeGreaterThan 50MB
        $package.MinimumDependenciesBytes | Should -BeGreaterThan 50MB
    }

    It 'PROCESSOR_ARCHITECTURE 映射：ARM64 → arm64，其余 → x64' {
        Get-WingetBootstrapArchitecture -ProcessorArchitecture 'ARM64' | Should -BeExactly 'arm64'
        Get-WingetBootstrapArchitecture -ProcessorArchitecture 'AMD64' | Should -BeExactly 'x64'
        Get-WingetBootstrapArchitecture -ProcessorArchitecture 'X86' | Should -BeExactly 'x64'
    }

    It 'x64 依赖按 VCLibs → UWPDesktop → WindowsAppRuntime 顺序选择' {
        $dependencies = @(Get-WingetBootstrapDependency -Architecture 'x64')
        $dependencies.Count | Should -Be 3
        $dependencies[0].Name | Should -BeExactly 'Microsoft.VCLibs.140.00'
        $dependencies[1].Name | Should -BeExactly 'Microsoft.VCLibs.140.00.UWPDesktop'
        $dependencies[2].Name | Should -BeExactly 'Microsoft.WindowsAppRuntime.1.8'
        $dependencies.Order | Should -Be @(1, 2, 3)
        $dependencies[0].FilePattern | Should -BeExactly 'Microsoft.VCLibs.140.00_*_x64.appx'
        $dependencies[1].FilePattern | Should -BeExactly 'Microsoft.VCLibs.140.00.UWPDesktop_*_x64.appx'
        $dependencies[2].FilePattern | Should -BeExactly 'Microsoft.WindowsAppRuntime.1.8_*_x64.appx'
    }

    It 'arm64 依赖选择 arm64 的 appx' {
        $dependencies = @(Get-WingetBootstrapDependency -Architecture 'arm64')
        $dependencies.Count | Should -Be 3
        foreach ($dependency in $dependencies) {
            $dependency.FilePattern | Should -Match '_arm64\.appx$'
        }
    }

    It '手动命令是一行，包含 bundle、依赖 zip、按架构解压与 Add-AppxPackage' {
        $command = Get-WingetBootstrapManualCommand -Architecture 'x64'
        $command | Should -Not -Match "`n"
        $command | Should -Match 'Microsoft\.DesktopAppInstaller_8wekyb3d8bbwe\.msixbundle'
        $command | Should -Match 'DesktopAppInstaller_Dependencies\.zip'
        $command | Should -Match '\$d\\deps\\x64\\\*\.appx'
        $command | Should -Match 'Add-AppxPackage'
    }
}

Describe 'Winget Bootstrap · 下载校验与错误码' {
    It '扩展名或大小不符合要求时校验失败' {
        $path = Join-Path $TestDrive 'winget.msixbundle'
        Set-Content -LiteralPath $path -Value 'stub'
        Test-WingetBootstrapDownload -Path $path -ExpectedExtension '.msixbundle' -MinimumBytes 1 | Should -BeTrue
        Test-WingetBootstrapDownload -Path $path -ExpectedExtension '.zip' -MinimumBytes 1 | Should -BeFalse
        Test-WingetBootstrapDownload -Path $path -ExpectedExtension '.msixbundle' -MinimumBytes 1024 | Should -BeFalse
        Test-WingetBootstrapDownload -Path (Join-Path $TestDrive 'missing.msixbundle') -ExpectedExtension '.msixbundle' -MinimumBytes 1 | Should -BeFalse
    }

    It '从异常消息提取 HRESULT' {
        $exception = [System.Exception]::new('Deployment failed with HRESULT: 0x80073D02, because another installation is in progress.')
        $record = [System.Management.Automation.ErrorRecord]::new($exception, 'Appx', 'NotSpecified', $null)
        Get-WingetBootstrapErrorCode -ErrorRecord $record | Should -BeExactly '0x80073D02'
    }

    It '已安装（0x80073CFB）视为成功，占用（0x80073D02）标记 InUse' {
        Mock -ModuleName WingetBootstrap Add-AppxPackage { throw 'Deployment failed with HRESULT: 0x80073CFB, the package is already installed.' }
        $already = Invoke-WingetBootstrapAppx -Path 'C:\fake\a.appx'
        $already.Success | Should -BeTrue
        $already.AlreadyInstalled | Should -BeTrue

        Mock -ModuleName WingetBootstrap Add-AppxPackage { throw 'Deployment failed with HRESULT: 0x80073D02, packages in use.' }
        $inUse = Invoke-WingetBootstrapAppx -Path 'C:\fake\a.appx'
        $inUse.Success | Should -BeFalse
        $inUse.InUse | Should -BeTrue
    }
}

Describe 'Winget Bootstrap · 依赖安装' {
    BeforeEach {
        $global:WingetDependencyTest = @{
            Installed = @()
            Installs  = [System.Collections.ArrayList]@()
        }
        Mock -ModuleName WingetBootstrap Test-WingetBootstrapDependency {
            param($Dependency)
            return ($global:WingetDependencyTest.Installed -contains $Dependency.Name)
        }
        Mock -ModuleName WingetBootstrap Resolve-WingetBootstrapDependencyPath {
            param($Dependency, $Directory)
            return (Join-Path $Directory ($Dependency.FilePattern -replace '\*', '14.0'))
        }
        Mock -ModuleName WingetBootstrap Install-WingetBootstrapPackage {
            param($Path, $Attempts)
            $null = $global:WingetDependencyTest.Installs.Add((Split-Path -Path $Path -Leaf))
            return [pscustomobject]@{ Success = $true; AlreadyInstalled = $false; DependencyIssue = $false; InUse = $false; Code = ''; Message = ''; Attempts = 1 }
        }
    }

    AfterEach {
        Remove-Variable -Name WingetDependencyTest -Scope Global -ErrorAction Ignore
    }

    It '已安装的依赖跳过，缺失的按顺序安装' {
        $global:WingetDependencyTest.Installed = @('Microsoft.VCLibs.140.00')
        $results = @(Install-WingetBootstrapDependencySet -Directory 'C:\fake\deps' -Architecture 'x64')

        $results.Count | Should -Be 3
        $results[0].Skipped | Should -BeTrue
        $results[1].Skipped | Should -BeFalse
        $results[2].Skipped | Should -BeFalse
        $global:WingetDependencyTest.Installs.Count | Should -Be 2
        $global:WingetDependencyTest.Installs[0] | Should -Match 'Microsoft\.VCLibs\.140\.00\.UWPDesktop_'
        $global:WingetDependencyTest.Installs[1] | Should -Match 'Microsoft\.WindowsAppRuntime\.1\.8_'
    }

    It '全部缺失时三个依赖按 VCLibs → UWPDesktop → WindowsAppRuntime 顺序安装' {
        $results = @(Install-WingetBootstrapDependencySet -Directory 'C:\fake\deps' -Architecture 'x64')

        $results.Count | Should -Be 3
        @($results | Where-Object { $_.Success }).Count | Should -Be 3
        $global:WingetDependencyTest.Installs.Count | Should -Be 3
        $global:WingetDependencyTest.Installs[0] | Should -Match 'Microsoft\.VCLibs\.140\.00_'
        $global:WingetDependencyTest.Installs[1] | Should -Match 'Microsoft\.VCLibs\.140\.00\.UWPDesktop_'
        $global:WingetDependencyTest.Installs[2] | Should -Match 'Microsoft\.WindowsAppRuntime\.1\.8_'
    }

    It '解压目录里按架构与文件名配置解析依赖包' {
        $root = Join-Path $TestDrive 'deps'
        $x64 = Join-Path $root 'x64'
        New-Item -ItemType Directory -Path $x64 -Force | Out-Null
        $expected = Join-Path $x64 'Microsoft.VCLibs.140.00.UWPDesktop_14.0.33728.0_x64.appx'
        Set-Content -LiteralPath $expected -Value 'stub'
        Set-Content -LiteralPath (Join-Path $x64 'Microsoft.VCLibs.140.00_14.0.33519.0_x64.appx') -Value 'stub'

        $dependency = (Get-WingetBootstrapDependency -Architecture 'x64')[1]
        $resolved = Resolve-WingetBootstrapDependencyPath -Dependency $dependency -Directory $root
        $resolved | Should -BeExactly $expected

        $missing = (Get-WingetBootstrapDependency -Architecture 'arm64')[0]
        Resolve-WingetBootstrapDependencyPath -Dependency $missing -Directory $root | Should -BeNullOrEmpty
    }
}

Describe 'Winget Bootstrap · 安装重试' {
    It 'Add-AppxPackage 报告占用时重试一次' {
        $global:WingetInstallQueue = [System.Collections.Queue]::new()
        $global:WingetInstallQueue.Enqueue([pscustomobject]@{ Success = $false; AlreadyInstalled = $false; DependencyIssue = $false; InUse = $true; Code = '0x80073D02'; Message = 'in use' })
        $global:WingetInstallQueue.Enqueue([pscustomobject]@{ Success = $true; AlreadyInstalled = $false; DependencyIssue = $false; InUse = $false; Code = ''; Message = '' })
        Mock -ModuleName WingetBootstrap Invoke-WingetBootstrapAppx {
            param($Path)
            return $global:WingetInstallQueue.Dequeue()
        }

        $result = Install-WingetBootstrapPackage -Path 'C:\fake\a.appx' -Attempts 2
        $result.Success | Should -BeTrue
        $result.Attempts | Should -Be 2

        Remove-Variable -Name WingetInstallQueue -Scope Global -ErrorAction Ignore
    }
}

Describe 'Winget Bootstrap · 确保 winget 分支' {
    BeforeEach {
        $global:WingetTest = @{
            Winget              = $false
            AppInstaller        = $false
            WaitResult          = $true
            Version             = 'v1.30.320'
            Calls               = [System.Collections.ArrayList]@()
            InstallResults      = [System.Collections.ArrayList]@()
            DependencyResults   = @()
        }

        Mock -ModuleName WingetBootstrap Test-WingetBootstrapCommand {
            param($Name)
            if ($Name -eq 'winget') { return [bool]$global:WingetTest.Winget }
            return $false
        }
        Mock -ModuleName WingetBootstrap Test-WingetBootstrapAppInstaller {
            return [bool]$global:WingetTest.AppInstaller
        }
        Mock -ModuleName WingetBootstrap Get-WingetBootstrapVersion {
            $null = $global:WingetTest.Calls.Add('version')
            return [string]$global:WingetTest.Version
        }
        Mock -ModuleName WingetBootstrap Sync-WingetBootstrapPath {
            $null = $global:WingetTest.Calls.Add('sync')
        }
        Mock -ModuleName WingetBootstrap Add-WingetBootstrapWindowsAppsPath {
            $null = $global:WingetTest.Calls.Add('windowsapps')
        }
        Mock -ModuleName WingetBootstrap Wait-WingetBootstrapCommand {
            $null = $global:WingetTest.Calls.Add('wait')
            return [bool]$global:WingetTest.WaitResult
        }
        Mock -ModuleName WingetBootstrap Save-WingetBootstrapDownload {
            param($Url, $Destination, $ExpectedExtension, $MinimumBytes)
            $null = $global:WingetTest.Calls.Add('download:' + (Split-Path -Path $Destination -Leaf))
            Set-Content -LiteralPath $Destination -Value 'stub'
        }
        Mock -ModuleName WingetBootstrap Expand-WingetBootstrapZip {
            param($ZipPath, $Destination)
            $null = $global:WingetTest.Calls.Add('expand')
        }
        Mock -ModuleName WingetBootstrap Install-WingetBootstrapPackage {
            param($Path, $Attempts)
            $null = $global:WingetTest.Calls.Add('install:' + (Split-Path -Path $Path -Leaf))
            if ($global:WingetTest.InstallResults.Count -gt 0) {
                $next = $global:WingetTest.InstallResults[0]
                $global:WingetTest.InstallResults.RemoveAt(0)
                return $next
            }
            return [pscustomobject]@{ Success = $true; AlreadyInstalled = $false; DependencyIssue = $false; InUse = $false; Code = ''; Message = ''; Attempts = 1 }
        }
        Mock -ModuleName WingetBootstrap Install-WingetBootstrapDependencySet {
            param($Directory, $Architecture)
            $null = $global:WingetTest.Calls.Add('dependencies')
            return $global:WingetTest.DependencyResults
        }
        Mock -ModuleName WingetBootstrap Invoke-WingetBootstrapSourceUpdate {
            $null = $global:WingetTest.Calls.Add('source-update')
            return 0
        }
    }

    AfterEach {
        Remove-Variable -Name WingetTest -Scope Global -ErrorAction Ignore
    }

    It '已有 winget 时直接跳过，不下载任何文件' {
        $global:WingetTest.Winget = $true
        $messages = [System.Collections.ArrayList]@()
        $result = Invoke-WingetBootstrapEnsure -Progress { param($m) $null = $messages.Add($m) }

        $result.Ready | Should -BeTrue
        $result.Mode | Should -BeExactly 'existing'
        $result.Version | Should -BeExactly 'v1.30.320'
        @($global:WingetTest.Calls | Where-Object { $_ -like 'download:*' }).Count | Should -Be 0
        @($global:WingetTest.Calls | Where-Object { $_ -like 'install:*' }).Count | Should -Be 0
        ($messages -join "`n") | Should -Match 'winget 已就绪'
    }

    It '已有 App Installer 但别名未生效时只刷新 PATH，不重新安装' {
        $global:WingetTest.AppInstaller = $true
        $result = Invoke-WingetBootstrapEnsure

        $result.Ready | Should -BeTrue
        $result.Mode | Should -BeExactly 'path'
        $global:WingetTest.Calls | Should -Contain 'sync'
        $global:WingetTest.Calls | Should -Contain 'windowsapps'
        @($global:WingetTest.Calls | Where-Object { $_ -like 'download:*' }).Count | Should -Be 0
        @($global:WingetTest.Calls | Where-Object { $_ -like 'install:*' }).Count | Should -Be 0
    }

    It 'App Installer 已存在但刷新后仍无别名时给出明确原因' {
        $global:WingetTest.AppInstaller = $true
        $global:WingetTest.WaitResult = $false
        $result = Invoke-WingetBootstrapEnsure

        $result.Ready | Should -BeFalse
        $result.Mode | Should -BeExactly 'none'
        $result.Detail | Should -Match '别名'
        @($global:WingetTest.Calls | Where-Object { $_ -like 'download:*' }).Count | Should -Be 0
    }

    It '缺 winget 时下载并安装 App Installer，随后刷新 PATH 与 source' {
        $messages = [System.Collections.ArrayList]@()
        $result = Invoke-WingetBootstrapEnsure -Progress { param($m) $null = $messages.Add($m) }

        $result.Ready | Should -BeTrue
        $result.Mode | Should -BeExactly 'appx'
        $calls = @($global:WingetTest.Calls)
        $calls | Should -Contain 'download:DesktopAppInstaller-1.30.320.msixbundle'
        $calls | Should -Contain 'install:DesktopAppInstaller-1.30.320.msixbundle'
        $calls | Should -Contain 'sync'
        $calls | Should -Contain 'windowsapps'
        $calls | Should -Contain 'source-update'
        $calls.IndexOf('install:DesktopAppInstaller-1.30.320.msixbundle') | Should -BeLessThan $calls.IndexOf('sync')
        ($messages -join "`n") | Should -Match '未检测到 winget'
        ($messages -join "`n") | Should -Match 'winget 已就绪'
    }

    It 'bundle 报依赖错误时下载依赖，安装成功后重试 bundle' {
        $global:WingetTest.InstallResults.Add([pscustomobject]@{
            Success = $false; AlreadyInstalled = $false; DependencyIssue = $true; InUse = $false; Code = '0x80073CF3'; Message = 'dependency validation failed'; Attempts = 1
        })
        $global:WingetTest.DependencyResults = @(
            [pscustomobject]@{ Name = 'Microsoft.VCLibs.140.00'; Order = 1; Path = 'a'; Skipped = $false; Success = $true; Code = ''; Message = '' }
            [pscustomobject]@{ Name = 'Microsoft.VCLibs.140.00.UWPDesktop'; Order = 2; Path = 'b'; Skipped = $false; Success = $true; Code = ''; Message = '' }
            [pscustomobject]@{ Name = 'Microsoft.WindowsAppRuntime.1.8'; Order = 3; Path = 'c'; Skipped = $false; Success = $true; Code = ''; Message = '' }
        )

        $result = Invoke-WingetBootstrapEnsure

        $result.Ready | Should -BeTrue
        $result.Mode | Should -BeExactly 'appx'
        @($result.Dependencies).Count | Should -Be 3
        $calls = @($global:WingetTest.Calls)
        $calls.IndexOf('download:DesktopAppInstaller-1.30.320.msixbundle') | Should -BeLessThan $calls.IndexOf('download:DesktopAppInstaller-Dependencies-1.30.320.zip')
        $calls.IndexOf('download:DesktopAppInstaller-Dependencies-1.30.320.zip') | Should -BeLessThan $calls.IndexOf('dependencies')
        @($calls | Where-Object { $_ -eq 'install:DesktopAppInstaller-1.30.320.msixbundle' }).Count | Should -Be 2
    }

    It '依赖安装失败时不重试 bundle，并保留失败依赖信息' {
        $global:WingetTest.InstallResults.Add([pscustomobject]@{
            Success = $false; AlreadyInstalled = $false; DependencyIssue = $true; InUse = $false; Code = '0x80073CF3'; Message = 'dependency validation failed'; Attempts = 1
        })
        $global:WingetTest.DependencyResults = @(
            [pscustomobject]@{ Name = 'Microsoft.WindowsAppRuntime.1.8'; Order = 3; Path = 'c'; Skipped = $false; Success = $false; Code = '0x80073CF9'; Message = 'failed' }
        )

        $result = Invoke-WingetBootstrapEnsure

        $result.Ready | Should -BeFalse
        $result.Detail | Should -Match '依赖安装失败'
        $result.Detail | Should -Match 'Microsoft\.WindowsAppRuntime\.1\.8'
        @($global:WingetTest.Calls | Where-Object { $_ -eq 'install:DesktopAppInstaller-1.30.320.msixbundle' }).Count | Should -Be 1
    }

    It '安装失败时返回失败与可复制手动命令' {
        $global:WingetTest.InstallResults.Add([pscustomobject]@{
            Success = $false; AlreadyInstalled = $false; DependencyIssue = $false; InUse = $false; Code = '0x80073CF9'; Message = 'deployment failed'; Attempts = 1
        })
        $messages = [System.Collections.ArrayList]@()
        $result = Invoke-WingetBootstrapEnsure -Progress { param($m) $null = $messages.Add($m) }

        $result.Ready | Should -BeFalse
        $result.Mode | Should -BeExactly 'none'
        $result.Detail | Should -Match '0x80073CF9'
        $result.ManualCommand | Should -Match 'Microsoft\.DesktopAppInstaller_8wekyb3d8bbwe\.msixbundle'
        $result.ManualCommand | Should -Match 'DesktopAppInstaller_Dependencies\.zip'
        $result.ManualCommand | Should -Match 'Add-AppxPackage'
        ($messages -join "`n") | Should -Match 'App Installer 安装失败'
    }
}

Describe 'Winget Bootstrap · source 初始化' {
    BeforeEach {
        $global:WingetSourceTest = @{
            Codes = [System.Collections.Queue]::new()
            Calls = [System.Collections.ArrayList]@()
        }
        Mock -ModuleName WingetBootstrap Invoke-WingetBootstrapWingetCommand {
            param($Arguments, $TimeoutSeconds)
            $null = $global:WingetSourceTest.Calls.Add(($Arguments -join ' '))
            if ($global:WingetSourceTest.Codes.Count -gt 0) {
                return [int]$global:WingetSourceTest.Codes.Dequeue()
            }
            return 0
        }
    }

    AfterEach {
        Remove-Variable -Name WingetSourceTest -Scope Global -ErrorAction Ignore
    }

    It 'source update 命令行不含 --accept-source-agreements' {
        $arguments = @(Get-WingetBootstrapSourceUpdateArgumentList)
        $arguments[0] | Should -BeExactly 'source'
        $arguments[1] | Should -BeExactly 'update'
        $arguments | Should -Not -Contain '--accept-source-agreements'
        $arguments | Should -Contain '--disable-interactivity'
    }

    It 'source reset 使用 --force，且同样不含接受协议参数' {
        $arguments = @(Get-WingetBootstrapSourceResetArgumentList)
        $arguments[0] | Should -BeExactly 'source'
        $arguments[1] | Should -BeExactly 'reset'
        $arguments | Should -Contain '--force'
        $arguments | Should -Not -Contain '--accept-source-agreements'
    }

    It 'source update 成功时不重置源' {
        $code = Invoke-WingetBootstrapSourceUpdate
        $code | Should -Be 0
        @($global:WingetSourceTest.Calls).Count | Should -Be 1
        $global:WingetSourceTest.Calls[0] | Should -BeExactly 'source update --disable-interactivity'
    }

    It 'source update 失败时先 reset --force 再 update' {
        $global:WingetSourceTest.Codes.Enqueue(1)
        $global:WingetSourceTest.Codes.Enqueue(0)
        $global:WingetSourceTest.Codes.Enqueue(0)

        $code = Invoke-WingetBootstrapSourceUpdate
        $code | Should -Be 0
        $calls = @($global:WingetSourceTest.Calls)
        $calls.Count | Should -Be 3
        $calls[0] | Should -BeExactly 'source update --disable-interactivity'
        $calls[1] | Should -BeExactly 'source reset --force --disable-interactivity'
        $calls[2] | Should -BeExactly 'source update --disable-interactivity'
    }

    It 'reset 也失败时不再重试 update，返回 reset 退出码' {
        $global:WingetSourceTest.Codes.Enqueue(1)
        $global:WingetSourceTest.Codes.Enqueue(2)

        $code = Invoke-WingetBootstrapSourceUpdate
        $code | Should -Be 2
        @($global:WingetSourceTest.Calls).Count | Should -Be 2
    }
}

Describe 'Winget Bootstrap · 脚本接线' {
    It 'Bootstrap.ps1 在依赖计划前调用 WingetBootstrap 模块' {
        $bootstrapPath = Join-Path $PSScriptRoot '..\..\Bootstrap.ps1'
        $text = Get-Content -LiteralPath $bootstrapPath -Raw
        $text | Should -Match 'env\\WingetBootstrap\.psm1'
        $text | Should -Match 'Invoke-WingetBootstrapEnsure'
        $wingetIndex = $text.IndexOf('Invoke-WingetBootstrapEnsure')
        $stateIndex = $text.IndexOf('Get-TerminalEnvState')
        $wingetIndex | Should -BeGreaterThan 0
        $stateIndex | Should -BeGreaterThan $wingetIndex
    }
}
