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
        $package.BundleDigestUrl | Should -BeExactly 'https://github.com/microsoft/winget-cli/releases/download/v1.30.320/Microsoft.DesktopAppInstaller_8wekyb3d8bbwe.txt'
        $package.DependenciesDigestUrl | Should -BeExactly 'https://github.com/microsoft/winget-cli/releases/download/v1.30.320/DesktopAppInstaller_Dependencies.txt'
        $package.DependenciesManifestUrl | Should -BeExactly 'https://github.com/microsoft/winget-cli/releases/download/v1.30.320/DesktopAppInstaller_Dependencies.json'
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
        $dependencies[0].MinimumVersion | Should -BeExactly '14.0.33519.0'
        $dependencies[1].MinimumVersion | Should -BeExactly '14.0.33728.0'
        $dependencies[2].MinimumVersion | Should -BeExactly '8000.616.304.0'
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

Describe 'Winget Bootstrap · 依赖版本下限' {
    BeforeEach {
        $global:WingetVersionTest = @{
            Present  = $false
            Versions = @()
        }
        Mock -ModuleName WingetBootstrap Get-AppxPackage {
            param($Name)
            if (-not $global:WingetVersionTest.Present) { return @() }
            return @($global:WingetVersionTest.Versions | ForEach-Object {
                [pscustomobject]@{ Name = $Name; Version = $_ }
            })
        }
    }

    AfterEach {
        Remove-Variable -Name WingetVersionTest -Scope Global -ErrorAction Ignore
    }

    It '已装版本低于下限时仍需安装，并写明已装与要求版本' {
        $global:WingetVersionTest.Present = $true
        $global:WingetVersionTest.Versions = @('14.0.30000.0')
        $dependency = (Get-WingetBootstrapDependency -Architecture 'x64')[0]

        $state = Get-WingetBootstrapDependencyState -Dependency $dependency
        $state.Satisfied | Should -BeFalse
        $state.Detail | Should -BeExactly '已装 14.0.30000.0，低于要求 14.0.33519.0'
    }

    It '已装版本等于下限时跳过' {
        $global:WingetVersionTest.Present = $true
        $global:WingetVersionTest.Versions = @('14.0.33519.0')
        $dependency = (Get-WingetBootstrapDependency -Architecture 'x64')[0]

        (Get-WingetBootstrapDependencyState -Dependency $dependency).Satisfied | Should -BeTrue
    }

    It '已装版本高于下限时跳过' {
        $global:WingetVersionTest.Present = $true
        $global:WingetVersionTest.Versions = @('14.0.40000.0')
        $dependency = (Get-WingetBootstrapDependency -Architecture 'x64')[0]

        (Get-WingetBootstrapDependencyState -Dependency $dependency).Satisfied | Should -BeTrue
    }

    It '同包多版本时按最高版本比较' {
        $global:WingetVersionTest.Present = $true
        $global:WingetVersionTest.Versions = @('14.0.30000.0', '14.0.33519.0')
        $dependency = (Get-WingetBootstrapDependency -Architecture 'x64')[0]

        (Get-WingetBootstrapDependencyState -Dependency $dependency).Satisfied | Should -BeTrue
    }

    It '固定文件名模式命中发布方真实资产名' {
        $root = Join-Path $TestDrive 'real-deps'
        $x64 = Join-Path $root 'x64'
        New-Item -ItemType Directory -Path $x64 -Force | Out-Null
        $names = @(
            'Microsoft.VCLibs.140.00_14.0.33519.0_x64.appx'
            'Microsoft.VCLibs.140.00.UWPDesktop_14.0.33728.0_x64.appx'
            'Microsoft.WindowsAppRuntime.1.8_8000.616.304.0_x64.appx'
        )
        foreach ($name in $names) { Set-Content -LiteralPath (Join-Path $x64 $name) -Value 'stub' }

        $dependencies = @(Get-WingetBootstrapDependency -Architecture 'x64')
        for ($index = 0; $index -lt $dependencies.Count; $index++) {
            Resolve-WingetBootstrapDependencyPath -Dependency $dependencies[$index] -Directory $root |
                Should -BeExactly (Join-Path $x64 $names[$index])
        }
    }
}

Describe 'Winget Bootstrap · 依赖版本清单' {
    It '从 dependencies 数组读取包名与版本' {
        $json = '{"dependencies":[{"name":"Microsoft.VCLibs.140.00","version":"14.0.33519.0"}]}'
        $versions = ConvertFrom-WingetBootstrapDependencyManifest -Json $json
        $versions['Microsoft.VCLibs.140.00'] | Should -BeExactly '14.0.33519.0'
    }

    It '从根对象映射读取包名到版本' {
        $json = '{"Microsoft.WindowsAppRuntime.1.8":"8000.616.304.0"}'
        $versions = ConvertFrom-WingetBootstrapDependencyManifest -Json $json
        $versions['Microsoft.WindowsAppRuntime.1.8'] | Should -BeExactly '8000.616.304.0'
    }

    It '无效 JSON 或空内容返回空表，不抛异常' {
        (ConvertFrom-WingetBootstrapDependencyManifest -Json 'not json').Count | Should -Be 0
        (ConvertFrom-WingetBootstrapDependencyManifest -Json '').Count | Should -Be 0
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

    It '下载抛异常时也清理半截文件' {
        $path = Join-Path $TestDrive 'partial.msixbundle'
        Set-Content -LiteralPath $path -Value 'partial'
        Mock -ModuleName WingetBootstrap Invoke-WebRequest { throw 'network down' }

        { Save-WingetBootstrapDownload -Url 'https://example.invalid/a.msixbundle' -Destination $path `
                -ExpectedExtension '.msixbundle' -MinimumBytes 1 } | Should -Throw
        Test-Path -LiteralPath $path | Should -BeFalse
    }
}

Describe 'Winget Bootstrap · 依赖安装' {
    BeforeEach {
        $global:WingetDependencyTest = @{
            Installed = @()
            Installs  = [System.Collections.ArrayList]@()
            Floors    = @{}
        }
        Mock -ModuleName WingetBootstrap Get-WingetBootstrapDependencyState {
            param($Dependency, $MinimumVersion)
            $global:WingetDependencyTest.Floors[$Dependency.Name] = [string]$MinimumVersion
            $installed = $global:WingetDependencyTest.Installed -contains $Dependency.Name
            return [pscustomobject]@{
                Satisfied        = [bool]$installed
                Installed        = [bool]$installed
                InstalledVersion = if ($installed) { '14.0.33519.0' } else { '' }
                MinimumVersion   = [string]$MinimumVersion
                Detail           = if ($installed) { '已装 14.0.33519.0，满足要求' } else { '未安装' }
            }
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

    It '传入的版本清单下限覆盖内置常量' {
        $global:WingetDependencyTest.Installed = @('Microsoft.VCLibs.140.00')
        $minimumVersions = @{ 'Microsoft.VCLibs.140.00' = '99.0.0.0' }
        $null = Install-WingetBootstrapDependencySet -Directory 'C:\fake\deps' -Architecture 'x64' -MinimumVersions $minimumVersions

        $global:WingetDependencyTest.Floors['Microsoft.VCLibs.140.00'] | Should -BeExactly '99.0.0.0'
        $global:WingetDependencyTest.Floors['Microsoft.VCLibs.140.00.UWPDesktop'] | Should -BeExactly '14.0.33728.0'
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
        $bundleBytes = [Text.Encoding]::UTF8.GetBytes('stub-bundle')
        $dependenciesBytes = [Text.Encoding]::UTF8.GetBytes('stub-deps')
        $sha = [Security.Cryptography.SHA256]::Create()
        try {
            $bundleHash = ([BitConverter]::ToString($sha.ComputeHash($bundleBytes))).Replace('-', '').ToLowerInvariant()
            $dependenciesHash = ([BitConverter]::ToString($sha.ComputeHash($dependenciesBytes))).Replace('-', '').ToLowerInvariant()
        } finally {
            $sha.Dispose()
        }

        $global:WingetTest = @{
            Winget                     = $false
            AppInstaller                = $false
            WaitResult                  = $true
            Version                     = 'v1.30.320'
            Calls                       = [System.Collections.ArrayList]@()
            Destinations                = [System.Collections.ArrayList]@()
            InstallResults              = [System.Collections.ArrayList]@()
            DependencyResults           = @()
            BundleBytes                 = $bundleBytes
            DependenciesBytes           = $dependenciesBytes
            BundleHash                  = $bundleHash
            DependenciesHash            = $dependenciesHash
            BundleHashMismatch          = $false
            DependenciesHashMismatch    = $false
            DigestFails                 = $false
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
            $null = $global:WingetTest.Calls.Add("download:$Url")
            $null = $global:WingetTest.Destinations.Add($Destination)
            if ($Url -like '*.txt') {
                if ($global:WingetTest.DigestFails) { throw '摘要文件下载失败' }
                $hash = if ($Url -like '*Dependencies.txt') {
                    if ($global:WingetTest.DependenciesHashMismatch) { '0' * 64 } else { $global:WingetTest.DependenciesHash }
                } else {
                    if ($global:WingetTest.BundleHashMismatch) { '0' * 64 } else { $global:WingetTest.BundleHash }
                }
                [IO.File]::WriteAllText($Destination, $hash, [Text.Encoding]::UTF8)
                return
            }
            if ($Url -like '*.json') {
                [IO.File]::WriteAllText($Destination, '{}', [Text.Encoding]::UTF8)
                return
            }
            if ($Url -like '*.zip') {
                [IO.File]::WriteAllBytes($Destination, $global:WingetTest.DependenciesBytes)
                return
            }
            [IO.File]::WriteAllBytes($Destination, $global:WingetTest.BundleBytes)
        }
        Mock -ModuleName WingetBootstrap Expand-WingetBootstrapZip {
            param($ZipPath, $Destination)
            $null = $global:WingetTest.Calls.Add('expand')
            New-Item -ItemType Directory -Path $Destination -Force | Out-Null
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
            param($Directory, $Architecture, $MinimumVersions)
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
        $package = Get-WingetBootstrapPackage

        $result.Ready | Should -BeTrue
        $result.Mode | Should -BeExactly 'appx'
        $calls = @($global:WingetTest.Calls)
        $calls | Should -Contain "download:$($package.BundleDigestUrl)"
        $calls | Should -Contain "download:$($package.BundleUrl)"
        $installCalls = @($calls | Where-Object { $_ -like 'install:bootstrap-*.msixbundle' })
        $installCalls.Count | Should -Be 1
        $calls | Should -Contain 'sync'
        $calls | Should -Contain 'windowsapps'
        $calls | Should -Contain 'source-update'
        $calls.IndexOf("download:$($package.BundleDigestUrl)") | Should -BeLessThan $calls.IndexOf("download:$($package.BundleUrl)")
        $calls.IndexOf($installCalls[0]) | Should -BeLessThan $calls.IndexOf('sync')
        ($messages -join "`n") | Should -Match '未检测到 winget'
        ($messages -join "`n") | Should -Match 'SHA-256 校验通过'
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
        $package = Get-WingetBootstrapPackage

        $result.Ready | Should -BeTrue
        $result.Mode | Should -BeExactly 'appx'
        @($result.Dependencies).Count | Should -Be 3
        $calls = @($global:WingetTest.Calls)
        $calls.IndexOf("download:$($package.BundleUrl)") | Should -BeLessThan $calls.IndexOf("download:$($package.DependenciesDigestUrl)")
        $calls.IndexOf("download:$($package.DependenciesDigestUrl)") | Should -BeLessThan $calls.IndexOf("download:$($package.DependenciesUrl)")
        $calls.IndexOf("download:$($package.DependenciesUrl)") | Should -BeLessThan $calls.IndexOf('dependencies')
        @($calls | Where-Object { $_ -like 'install:bootstrap-*.msixbundle' }).Count | Should -Be 2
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
        @($global:WingetTest.Calls | Where-Object { $_ -like 'install:bootstrap-*.msixbundle' }).Count | Should -Be 1
    }

    It 'bundle SHA-256 不匹配时立即中止安装并清理下载文件' {
        $global:WingetTest.BundleHashMismatch = $true
        $result = Invoke-WingetBootstrapEnsure

        $result.Ready | Should -BeFalse
        $result.Detail | Should -Match 'SHA-256 校验失败'
        @($global:WingetTest.Calls | Where-Object { $_ -like 'install:*' }).Count | Should -Be 0
        $downloaded = @($global:WingetTest.Destinations)
        $downloaded.Count | Should -Be 2
        foreach ($path in $downloaded) {
            Test-Path -LiteralPath $path | Should -BeFalse
        }
    }

    It '摘要文件下载失败时继续安装并记录未校验' {
        $global:WingetTest.DigestFails = $true
        $messages = [System.Collections.ArrayList]@()
        $result = Invoke-WingetBootstrapEnsure -Progress { param($m) $null = $messages.Add($m) }

        $result.Ready | Should -BeTrue
        $result.Mode | Should -BeExactly 'appx'
        ($messages -join "`n") | Should -Match '未校验'
    }

    It '依赖 zip SHA-256 不匹配时中止依赖安装' {
        $global:WingetTest.InstallResults.Add([pscustomobject]@{
            Success = $false; AlreadyInstalled = $false; DependencyIssue = $true; InUse = $false; Code = '0x80073CF3'; Message = 'dependency validation failed'; Attempts = 1
        })
        $global:WingetTest.DependenciesHashMismatch = $true
        $result = Invoke-WingetBootstrapEnsure

        $result.Ready | Should -BeFalse
        $result.Detail | Should -Match 'SHA-256 校验失败'
        $global:WingetTest.Calls | Should -Not -Contain 'dependencies'
        $global:WingetTest.Calls | Should -Not -Contain 'expand'
    }

    It '每次安装使用不同的临时文件名' {
        $null = Invoke-WingetBootstrapEnsure
        $first = @($global:WingetTest.Destinations | Where-Object { $_ -like '*.msixbundle' })
        $global:WingetTest.Destinations.Clear()
        $global:WingetTest.Calls.Clear()
        $null = Invoke-WingetBootstrapEnsure
        $second = @($global:WingetTest.Destinations | Where-Object { $_ -like '*.msixbundle' })

        $first.Count | Should -Be 1
        $second.Count | Should -Be 1
        $first[0] | Should -Not -BeExactly $second[0]
        $first[0] | Should -Match 'bootstrap-[0-9a-f]{32}\.msixbundle$'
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

Describe 'Winget Bootstrap · 别名等待策略' {
    It '默认等待 30 秒级，间隔可配置' {
        $setting = Get-WingetBootstrapAliasWaitSetting
        $setting.TimeoutSeconds | Should -BeGreaterOrEqual 30
        $setting.IntervalSeconds | Should -BeGreaterThan 0
        $setting.IntervalSeconds | Should -BeLessThan $setting.TimeoutSeconds
    }

    It '命令已存在时立即返回 True' {
        Mock -ModuleName WingetBootstrap Test-WingetBootstrapCommand { return $true }
        Wait-WingetBootstrapCommand -Name 'winget' -TimeoutSeconds 30 -IntervalSeconds 2 | Should -BeTrue
    }

    It '超时为 0 且命令缺失时立即返回 False' {
        Mock -ModuleName WingetBootstrap Test-WingetBootstrapCommand { return $false }
        Wait-WingetBootstrapCommand -Name 'winget' -TimeoutSeconds 0 -IntervalSeconds 1 | Should -BeFalse
    }
}

Describe 'Winget Bootstrap · 命令探测只认 Application' {
    It '同名函数或别名不会被误判为已安装' {
        function global:tc-winget-fake-command { 'stub' }
        Set-Alias -Name tc-winget-fake-alias -Value Get-Date -Scope Global
        try {
            Test-WingetBootstrapCommand -Name 'tc-winget-fake-command' | Should -BeFalse
            Test-WingetBootstrapCommand -Name 'tc-winget-fake-alias' | Should -BeFalse
        } finally {
            Remove-Item -Path 'Function:\tc-winget-fake-command' -ErrorAction Ignore
            Remove-Item -Path 'Alias:\tc-winget-fake-alias' -ErrorAction Ignore
        }
    }

    It 'PATH 中的可执行文件仍能命中' {
        $directory = Join-Path $TestDrive 'bin'
        New-Item -ItemType Directory -Path $directory -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $directory 'tc-winget-fake-tool.cmd') -Value '@echo off'
        $previous = $env:PATH
        $env:PATH = $directory + ';' + $previous
        try {
            Test-WingetBootstrapCommand -Name 'tc-winget-fake-tool' | Should -BeTrue
        } finally {
            $env:PATH = $previous
        }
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
