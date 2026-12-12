#Requires -Version 7.0
<#
.SYNOPSIS
  可选现代 CLI 工具链（eza / ripgrep / fd / delta / bottom / nvitop）的单测。

.DESCRIPTION
  覆盖四层：
    - deps.json 六项均为可选且可检测，未装映射为 Skip、不影响退出码；
    - tools.modern-cli 分组校验与默认启用；
    - ll / la / lt 在无 eza 时回退、有 eza 时使用 eza 参数（PATH 桩）；
    - 监控后端偏好纯函数（有/无 btm、nvitop），不启动 TUI。
#>
BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
    $script:DepsPath = Join-Path $script:RepoRoot 'tools\env\deps.json'
    $script:ManifestPath = Join-Path $script:RepoRoot 'tools\profile\groups.json'
    $script:HelpPath = Join-Path $script:RepoRoot 'tools\profile\help.json'
    $script:GroupsModule = Join-Path $script:RepoRoot 'PowerShell\Modules\TerminalConfig.Groups\TerminalConfig.Groups.psm1'
    $script:ProfileModule = Join-Path $script:RepoRoot 'PowerShell\Modules\TerminalConfig.Profile\TerminalConfig.Profile.psd1'
    $script:EnvModule = Join-Path (Split-Path $PSScriptRoot -Parent) 'TerminalEnv.psm1'

    Import-Module $script:EnvModule -Force
    Import-Module $script:GroupsModule -Force
    Import-Module $script:ProfileModule -Force

    $script:Deps = Get-Content -LiteralPath $script:DepsPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:Manifest = Get-ProfileManifest -ManifestPath $script:ManifestPath -HelpPath $script:HelpPath
    $script:ModernIds = @('eza', 'ripgrep', 'fd', 'delta', 'bottom', 'nvitop')
}

Describe '可选现代 CLI 依赖清单' {
    It '<Id> 已登记为可选依赖且检测合法' -TestCases @(
        @{ Id = 'eza'; Winget = 'eza-community.eza' }
        @{ Id = 'ripgrep'; Winget = 'BurntSushi.ripgrep.MSVC' }
        @{ Id = 'fd'; Winget = 'sharkdp.fd' }
        @{ Id = 'delta'; Winget = 'dandavison.delta' }
        @{ Id = 'bottom'; Winget = 'Clement.bottom' }
        @{ Id = 'nvitop'; Winget = $null }
    ) {
        param($Id, $Winget)

        $dep = @($script:Deps.dependencies | Where-Object { "$($_.id)" -eq $Id })
        $dep.Count | Should -Be 1
        $dep[0].required | Should -BeFalse
        $dep[0].scope | Should -Be 'user'
        $dep[0].admin | Should -BeFalse
        "$($dep[0].detect.type)" | Should -Be 'command'
        @($dep[0].detect.args) | Should -Contain '--version'
        "$($dep[0].detect.versionPattern)" | Should -Not -BeNullOrEmpty
        "$($dep[0].purpose)" | Should -Not -BeNullOrEmpty
        if ($Winget) {
            "$($dep[0].wingetId)" | Should -Be $Winget
        }
        else {
            $dep[0].PSObject.Properties.Name | Should -Not -Contain 'wingetId'
        }
    }

    It '未装可选项映射为 Skip 且退出码不受影响' {
        function ConvertTo-TestState {
            param([string]$Id, [string]$WingetId)
            [pscustomobject]@{
                Id = $Id; Name = $Id; Required = $false; WingetId = $WingetId
                RepairType = $null; State = 'OptionalMissing'; Detail = ''; Detected = ''; Expected = ''
            }
        }

        $states = foreach ($id in $script:ModernIds) {
            $dep = @($script:Deps.dependencies | Where-Object { "$($_.id)" -eq $id })[0]
            $winget = if ($dep.PSObject.Properties['wingetId']) { "$($dep.wingetId)" } else { $null }
            ConvertTo-TestState -Id $id -WingetId $winget
        }

        $plan = ConvertTo-TerminalEnvPlan -State @($states)
        $plan.Actions.Count | Should -Be 6
        @($plan.Actions | Where-Object { "$($_.Action)" -ne 'Skip' }).Count | Should -Be 0
        Get-TerminalEnvExitCode -State @($states) | Should -Be 0
    }
}

Describe 'tools.modern-cli 分组' {
    It '清单校验通过且组声明符合约定' {
        $issues = Test-GroupManifest -ManifestPath $script:ManifestPath -DepsPath $script:DepsPath -HelpPath $script:HelpPath
        @($issues).Count | Should -Be 0

        $group = @($script:Manifest.groups | Where-Object { "$($_.id)" -eq 'tools.modern-cli' })[0]
        $group | Should -Not -BeNullOrEmpty
        "$($group.kind)" | Should -Be 'function'
        "$($group.load)" | Should -Be 'lazy'
        $group.default | Should -BeTrue
        @($group.shells) | Should -Contain 'pwsh'
        @($group.shells) | Should -Contain 'bash'
        @($group.requires).Count | Should -Be 0
        (@($group.items | ForEach-Object { "$($_.name)" }) -join ',') | Should -Be 'll,la,lt'
    }

    It '默认计划中该组为 loaded' {
        $selection = [pscustomobject]@{ Disabled = @(); Enabled = @(); Source = 'test'; Warning = '' }
        $plan = Get-ProfilePlan -Manifest $script:Manifest -Selection $selection -Shell @('pwsh')
        @($plan.Groups | Where-Object { $_.Id -eq 'tools.modern-cli' })[0].Status | Should -Be 'loaded'

        $bashPlan = Get-ProfilePlan -Manifest $script:Manifest -Selection $selection -Shell @('bash')
        @($bashPlan.Groups | Where-Object { $_.Id -eq 'tools.modern-cli' })[0].Status | Should -Be 'loaded'
    }
}

Describe 'eza 列表函数（ll / la / lt）' {
    BeforeAll {
        function New-ErgeTestBin {
            param([string[]]$Names = @())
            $dir = Join-Path $TestDrive ("bin-{0}" -f ([guid]::NewGuid().ToString('N')))
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            foreach ($name in $Names) {
                $content = "@echo off`r`necho EZA %*`r`n"
                [System.IO.File]::WriteAllText((Join-Path $dir "$name.cmd"), $content, [System.Text.UTF8Encoding]::new($false))
            }
            return $dir
        }

        $script:ListTarget = Join-Path $TestDrive 'list-target'
        New-Item -ItemType Directory -Path $script:ListTarget -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $script:ListTarget 'a.txt'), 'x')
    }

    It '无 eza 时 ll / la / lt 不报错，且 ll 回退为文件列表' {
        $oldPath = $env:PATH
        $bin = New-ErgeTestBin
        try {
            $env:PATH = $bin
            { Invoke-ErgeLl $script:ListTarget } | Should -Not -Throw
            { Invoke-ErgeLa $script:ListTarget } | Should -Not -Throw
            { Invoke-ErgeLt $script:ListTarget } | Should -Not -Throw
            $out = @(Invoke-ErgeLl $script:ListTarget)
            @($out | Where-Object { "$($_.Name)" -eq 'a.txt' }).Count | Should -Be 1
        }
        finally { $env:PATH = $oldPath }
    }

    It '无参数调用时以当前目录为目标（有 eza 桩）' {
        $oldPath = $env:PATH
        $bin = New-ErgeTestBin -Names @('eza')
        try {
            $env:PATH = $bin
            Push-Location $script:ListTarget
            $ll = (Invoke-ErgeLl | Out-String)
            $la = (Invoke-ErgeLa | Out-String)
            $lt = (Invoke-ErgeLt | Out-String)
            # 目标必须是 "."，不能是空参数
            $ll | Should -Match 'EZA --long --all --git --group-directories-first --color=auto \.'
            $la | Should -Match 'EZA --all --group-directories-first --color=auto \.'
            $lt | Should -Match 'EZA --tree --level=2 --group-directories-first --color=auto \.'
        }
        finally {
            Pop-Location
            $env:PATH = $oldPath
        }
    }

    It '无参数调用时列出当前目录（无 eza）' {
        $oldPath = $env:PATH
        $bin = New-ErgeTestBin
        try {
            $env:PATH = $bin
            Push-Location $script:ListTarget
            foreach ($name in @('ll', 'la', 'lt')) {
                $out = @(switch ($name) {
                        'll' { Invoke-ErgeLl }
                        'la' { Invoke-ErgeLa }
                        'lt' { Invoke-ErgeLt }
                    })
                @($out | Where-Object { "$($_.Name)" -eq 'a.txt' }).Count | Should -Be 1 -Because "$name 应列出当前目录"
            }
        }
        finally {
            Pop-Location
            $env:PATH = $oldPath
        }
    }

    It '有 eza 时 ll / la / lt 使用 eza 参数' {
        $oldPath = $env:PATH
        $bin = New-ErgeTestBin -Names @('eza')
        try {
            $env:PATH = $bin
            $ll = (Invoke-ErgeLl $script:ListTarget | Out-String)
            $la = (Invoke-ErgeLa $script:ListTarget | Out-String)
            $lt = (Invoke-ErgeLt $script:ListTarget | Out-String)

            $ll | Should -Match 'EZA --long --all --git --group-directories-first --color=auto'
            $la | Should -Match 'EZA --all --group-directories-first --color=auto'
            $lt | Should -Match 'EZA --tree --level=2 --group-directories-first --color=auto'
            # 回归：路径必须作为一个参数传入，不能被逐字符拆开
            $ll | Should -Match ([regex]::Escape($script:ListTarget))
            $la | Should -Match ([regex]::Escape($script:ListTarget))
            $lt | Should -Match ([regex]::Escape($script:ListTarget))
        }
        finally { $env:PATH = $oldPath }
    }
}

Describe '监控后端偏好（纯函数）' {
    It 'sysmon 有 btm 时选 btm，否则回退 legacy' {
        Resolve-ErgeMonitorBackend -Kind 'sysmon' -Available @() | Should -Be 'legacy'
        Resolve-ErgeMonitorBackend -Kind 'sysmon' -Available @('btm') | Should -Be 'btm'
        Resolve-ErgeMonitorBackend -Kind 'sysmon' -Available @('nvitop') | Should -Be 'legacy'
    }

    It 'vram-watch 有 nvitop 时选 nvitop，否则回退 legacy' {
        Resolve-ErgeMonitorBackend -Kind 'vram-watch' -Available @() | Should -Be 'legacy'
        Resolve-ErgeMonitorBackend -Kind 'vram-watch' -Available @('nvitop') | Should -Be 'nvitop'
        Resolve-ErgeMonitorBackend -Kind 'vram-watch' -Available @('btm') | Should -Be 'legacy'
    }
}
