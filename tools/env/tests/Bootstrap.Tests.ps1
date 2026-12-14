# tools/env/tests/Bootstrap.Tests.ps1 —— Bootstrap 第 0 步（确保 PowerShell 7）
# 只用 mock 覆盖分支：不联网、不调用 winget、不执行 msiexec。
BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\PwshBootstrap.psm1') -Force
}

Describe 'Bootstrap · PowerShell 7 安装包构造（DEC-059）' {
    It 'x64 资源 URL 指向固定 LTS 版本 7.6.11' {
        $package = Get-PwshBootstrapPackage -Architecture 'x64'
        $package.Version | Should -BeExactly '7.6.11'
        $package.MsiUrl | Should -BeExactly 'https://github.com/PowerShell/PowerShell/releases/download/v7.6.11/PowerShell-7.6.11-win-x64.msi'
        $package.ZipUrl | Should -BeExactly 'https://github.com/PowerShell/PowerShell/releases/download/v7.6.11/PowerShell-7.6.11-win-x64.zip'
    }

    It 'arm64 选择 arm64 资源' {
        $package = Get-PwshBootstrapPackage -Architecture 'arm64'
        $package.MsiUrl | Should -Match 'PowerShell-7\.6\.11-win-arm64\.msi$'
        $package.ZipUrl | Should -Match 'PowerShell-7\.6\.11-win-arm64\.zip$'
    }

    It 'PROCESSOR_ARCHITECTURE 映射：ARM64 → arm64，其余 → x64' {
        Get-PwshBootstrapArchitecture -ProcessorArchitecture 'ARM64' | Should -BeExactly 'arm64'
        Get-PwshBootstrapArchitecture -ProcessorArchitecture 'AMD64' | Should -BeExactly 'x64'
        Get-PwshBootstrapArchitecture -ProcessorArchitecture 'X86' | Should -BeExactly 'x64'
    }

    It 'MSI 静默参数包含 /qn /norestart ADD_PATH=1' {
        $package = Get-PwshBootstrapPackage -Architecture 'x64'
        $package.MsiSwitches | Should -Contain '/qn'
        $package.MsiSwitches | Should -Contain '/norestart'
        $package.MsiSwitches | Should -Contain 'ADD_PATH=1'
    }

    It '手动命令可直接执行，包含 MSI URL、msiexec 与 ADD_PATH' {
        $command = Get-PwshBootstrapManualCommand -Architecture 'x64'
        $command | Should -Match 'PowerShell-7\.6\.11-win-x64\.msi'
        $command | Should -Match 'msiexec'
        $command | Should -Match 'ADD_PATH=1'
        $command | Should -Match 'Invoke-WebRequest|iwr'
    }
}

Describe 'Bootstrap · 确保 PowerShell 7 分支（DEC-059）' {
    BeforeEach {
        $global:BootstrapTest = @{
            Pwsh         = $false
            Winget       = $false
            WingetCode   = 1
            Elevated     = $false
            MsiCode      = 0
            MsiSucceeds  = $false
            Calls        = [System.Collections.ArrayList]@()
        }

        Mock -ModuleName PwshBootstrap Test-PwshBootstrapCommand {
            param($Name)
            if ($Name -eq 'pwsh') { return [bool]$global:BootstrapTest.Pwsh }
            if ($Name -eq 'winget') { return [bool]$global:BootstrapTest.Winget }
            return $false
        }
        Mock -ModuleName PwshBootstrap Test-PwshBootstrapElevated {
            return [bool]$global:BootstrapTest.Elevated
        }
        Mock -ModuleName PwshBootstrap Sync-PwshBootstrapPath {
            $null = $global:BootstrapTest.Calls.Add('sync')
        }
        Mock -ModuleName PwshBootstrap Invoke-PwshBootstrapWinget {
            $null = $global:BootstrapTest.Calls.Add('winget')
            if ($global:BootstrapTest.WingetCode -eq 0) { $global:BootstrapTest.Pwsh = $true }
            return [int]$global:BootstrapTest.WingetCode
        }
        Mock -ModuleName PwshBootstrap Save-PwshBootstrapDownload {
            param($Url, $Destination)
            $null = $global:BootstrapTest.Calls.Add("download:$Url")
            Set-Content -LiteralPath $Destination -Value 'stub'
        }
        Mock -ModuleName PwshBootstrap Install-PwshBootstrapMsi {
            param($MsiPath)
            $null = $global:BootstrapTest.Calls.Add('msi')
            if ($global:BootstrapTest.MsiSucceeds) { $global:BootstrapTest.Pwsh = $true }
            return [int]$global:BootstrapTest.MsiCode
        }
        Mock -ModuleName PwshBootstrap Expand-PwshBootstrapZip {
            param($ZipPath, $Destination)
            $null = $global:BootstrapTest.Calls.Add('zip')
            $global:BootstrapTest.Pwsh = $true
        }
        Mock -ModuleName PwshBootstrap Add-PwshBootstrapUserPath {
            $null = $global:BootstrapTest.Calls.Add('userpath')
        }
    }

    AfterEach {
        Remove-Variable -Name BootstrapTest -Scope Global -ErrorAction Ignore
    }

    It '已有 pwsh 时跳过安装，不调用任何安装器' {
        $global:BootstrapTest.Pwsh = $true
        $result = Invoke-PwshBootstrapEnsure7
        $result.Ready | Should -BeTrue
        $result.Mode | Should -BeExactly 'existing'
        @($global:BootstrapTest.Calls).Count | Should -Be 0
    }

    It '缺 winget 时下载官方 MSI 并静默安装' {
        $global:BootstrapTest.MsiSucceeds = $true
        $messages = [System.Collections.ArrayList]@()
        $result = Invoke-PwshBootstrapEnsure7 -Progress { param($m) $null = $messages.Add($m) }

        $result.Ready | Should -BeTrue
        $result.Mode | Should -BeExactly 'msi'
        $global:BootstrapTest.Calls | Should -Not -Contain 'winget'
        $global:BootstrapTest.Calls | Should -Contain 'download:https://github.com/PowerShell/PowerShell/releases/download/v7.6.11/PowerShell-7.6.11-win-x64.msi'
        $global:BootstrapTest.Calls | Should -Contain 'msi'
        ($messages -join "`n") | Should -Match '未检测到 winget'
    }

    It '有 winget 时保持原行为，winget 成功则不下载 MSI' {
        $global:BootstrapTest.Winget = $true
        $global:BootstrapTest.WingetCode = 0
        $result = Invoke-PwshBootstrapEnsure7

        $result.Ready | Should -BeTrue
        $result.Mode | Should -BeExactly 'winget'
        $global:BootstrapTest.Calls | Should -Contain 'winget'
        @($global:BootstrapTest.Calls | Where-Object { $_ -like 'download:*' }).Count | Should -Be 0
        $global:BootstrapTest.Calls | Should -Not -Contain 'msi'
    }

    It 'winget 安装失败时回退到 MSI' {
        $global:BootstrapTest.Winget = $true
        $global:BootstrapTest.WingetCode = 1
        $global:BootstrapTest.MsiSucceeds = $true
        $result = Invoke-PwshBootstrapEnsure7

        $result.Ready | Should -BeTrue
        $result.Mode | Should -BeExactly 'msi'
        $calls = @($global:BootstrapTest.Calls)
        $calls.IndexOf('winget') | Should -BeLessThan $calls.IndexOf('msi')
    }

    It '非管理员且 MSI 返回 1603 时走免管理员 ZIP 回退' {
        $global:BootstrapTest.MsiCode = 1603
        $messages = [System.Collections.ArrayList]@()
        $result = Invoke-PwshBootstrapEnsure7 -Progress { param($m) $null = $messages.Add($m) }

        $result.Ready | Should -BeTrue
        $result.Mode | Should -BeExactly 'zip'
        $global:BootstrapTest.Calls | Should -Contain 'zip'
        $global:BootstrapTest.Calls | Should -Contain 'userpath'
        $global:BootstrapTest.Calls | Should -Contain 'download:https://github.com/PowerShell/PowerShell/releases/download/v7.6.11/PowerShell-7.6.11-win-x64.zip'
        ($messages -join "`n") | Should -Match '免管理员'
    }

    It '管理员会话下 1603 不做 ZIP 回退' {
        $global:BootstrapTest.MsiCode = 1603
        $global:BootstrapTest.Elevated = $true
        $result = Invoke-PwshBootstrapEnsure7

        $result.Ready | Should -BeFalse
        $result.Mode | Should -BeExactly 'none'
        $global:BootstrapTest.Calls | Should -Not -Contain 'zip'
    }

    It 'MSI 失败且非权限码时不做 ZIP 回退，返回手动命令' {
        $global:BootstrapTest.MsiCode = 1602
        $result = Invoke-PwshBootstrapEnsure7

        $result.Ready | Should -BeFalse
        $result.Mode | Should -BeExactly 'none'
        $global:BootstrapTest.Calls | Should -Not -Contain 'zip'
        $result.ManualCommand | Should -Match 'PowerShell-7\.6\.11-win-x64\.msi'
        $result.ManualCommand | Should -Match 'msiexec'
    }

    It '全部失败时手动命令包含固定版本 URL 与 ADD_PATH' {
        $global:BootstrapTest.Winget = $true
        $global:BootstrapTest.WingetCode = 1
        $global:BootstrapTest.MsiCode = 1
        $result = Invoke-PwshBootstrapEnsure7

        $result.Ready | Should -BeFalse
        $result.ManualCommand | Should -Match 'https://github\.com/PowerShell/PowerShell/releases/download/v7\.6\.11/'
        $result.ManualCommand | Should -Match 'ADD_PATH=1'
    }
}

Describe 'Bootstrap · 脚本接线（DEC-059）' {
    It 'Bootstrap.ps1 第 0 步调用 PwshBootstrap 模块' {
        $bootstrapPath = Join-Path $PSScriptRoot '..\..\Bootstrap.ps1'
        $text = Get-Content -LiteralPath $bootstrapPath -Raw
        $text | Should -Match 'env\\PwshBootstrap\.psm1'
        $text | Should -Match 'Invoke-PwshBootstrapEnsure7'
        $text | Should -Match 'exit 2'
    }
}
