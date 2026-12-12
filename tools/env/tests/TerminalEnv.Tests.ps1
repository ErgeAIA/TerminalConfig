BeforeAll {
    $modulePath = Join-Path (Split-Path $PSScriptRoot -Parent) 'TerminalEnv.psm1'
    Import-Module $modulePath -Force
}

Describe '依赖清单' {
    It '能加载且条目唯一' {
        $catalog = Get-TerminalEnvCatalog
        $catalog.schemaVersion | Should -Be 1
        $ids = @($catalog.dependencies | ForEach-Object { $_.id })
        $ids.Count | Should -BeGreaterThan 0
        ($ids | Select-Object -Unique).Count | Should -Be $ids.Count
    }

    It '每项都有 id / name / purpose / detect / required' {
        foreach ($dep in (Get-TerminalEnvCatalog).dependencies) {
            $dep.id | Should -Not -BeNullOrEmpty
            $dep.name | Should -Not -BeNullOrEmpty
            $dep.purpose | Should -Not -BeNullOrEmpty
            $dep.detect | Should -Not -BeNullOrEmpty
            $dep.PSObject.Properties.Name | Should -Contain 'required'
            $dep.PSObject.Properties.Name | Should -Contain 'purpose'
        }
    }

    It '用途都是一句话（不超过 90 字，含可选工具的安装命令）' {
        foreach ($dep in (Get-TerminalEnvCatalog).dependencies) {
            $dep.purpose.Length | Should -BeLessOrEqual 90
        }
    }
}

Describe '工具函数' {
    It '展开 %REPO% 占位符' {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
        Expand-EnvToken '%REPO%\PowerShell' | Should -Be (Join-Path $repoRoot 'PowerShell')
    }

    It '解析版本号，非法值返回 null' {
        (ConvertTo-VersionOrNull '0.26.1').ToString() | Should -Be '0.26.1'
        ConvertTo-VersionOrNull 'not-a-version' | Should -BeNullOrEmpty
    }

    It '归一化路径去掉尾部分隔符' {
        Resolve-NormalizedPath 'C:\Temp\' | Should -Be 'C:\Temp'
    }
}

Describe '计划映射' {
    BeforeAll {
        function ConvertTo-TestState {
            param(
                [string]$Id,
                [string]$State,
                [bool]$Required = $true,
                [AllowNull()][string]$WingetId = $null,
                [AllowNull()][string]$RepairType = $null
            )
            [pscustomobject]@{
                Id = $Id; Name = $Id; Required = $Required; WingetId = $WingetId
                RepairType = $RepairType; State = $State; Detail = ''; Detected = ''; Expected = ''
            }
        }
    }

    It '缺失且有 wingetId → Install' {
        $plan = ConvertTo-TerminalEnvPlan -State @((ConvertTo-TestState -Id 'a' -State 'Missing' -WingetId 'Vendor.Pkg'))
        $plan.Actions[0].Action | Should -Be 'Install'
    }

    It '缺失且 repair=deploy → Repair' {
        $plan = ConvertTo-TerminalEnvPlan -State @((ConvertTo-TestState -Id 'a' -State 'Missing' -RepairType 'deploy'))
        $plan.Actions[0].Action | Should -Be 'Repair'
    }

    It '漂移且 repair=bootstrap-settings → Configure' {
        $plan = ConvertTo-TerminalEnvPlan -State @((ConvertTo-TestState -Id 'a' -State 'Misconfigured' -RepairType 'bootstrap-settings'))
        $plan.Actions[0].Action | Should -Be 'Configure'
    }

    It '版本低且有 wingetId → Upgrade' {
        $plan = ConvertTo-TerminalEnvPlan -State @((ConvertTo-TestState -Id 'a' -State 'Outdated' -WingetId 'Vendor.Pkg'))
        $plan.Actions[0].Action | Should -Be 'Upgrade'
    }

    It '可选未装 → Skip；健康项不进 Actions' {
        $plan = ConvertTo-TerminalEnvPlan -State @(
            (ConvertTo-TestState -Id 'opt' -State 'OptionalMissing' -Required $false),
            (ConvertTo-TestState -Id 'ok' -State 'Ok')
        )
        $plan.Actions.Count | Should -Be 1
        $plan.Actions[0].Action | Should -Be 'Skip'
    }

    It '未知状态 → Manual' {
        $plan = ConvertTo-TerminalEnvPlan -State @((ConvertTo-TestState -Id 'a' -State 'Unknown'))
        $plan.Actions[0].Action | Should -Be 'Manual'
    }
}

Describe '退出码' {
    BeforeAll {
        function ConvertTo-TestState {
            param([string]$State, [bool]$Required = $true, [AllowNull()][string]$WingetId = $null, [AllowNull()][string]$RepairType = $null)
            [pscustomobject]@{
                Id = 'x'; Name = 'x'; Required = $Required; WingetId = $WingetId
                RepairType = $RepairType; State = $State; Detail = ''; Detected = ''; Expected = ''
            }
        }
    }

    It '全部健康 → 0' {
        Get-TerminalEnvExitCode -State @((ConvertTo-TestState -State 'Ok')) | Should -Be 0
    }

    It '必装缺失且可自动修复 → 1' {
        Get-TerminalEnvExitCode -State @((ConvertTo-TestState -State 'Missing' -WingetId 'Vendor.Pkg')) | Should -Be 1
    }

    It '必装缺失但只能人工 → 2' {
        Get-TerminalEnvExitCode -State @((ConvertTo-TestState -State 'Missing')) | Should -Be 2
    }

    It '只有可选缺失 → 0' {
        Get-TerminalEnvExitCode -State @((ConvertTo-TestState -State 'OptionalMissing' -Required $false)) | Should -Be 0
    }
}

Describe '检测器' {
    BeforeAll {
        $tempRoot = Join-Path ([IO.Path]::GetTempPath()) ("TerminalEnvTests-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null
    }

    AfterAll {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction Ignore
    }

    It 'path 检测：存在 → Ok，缺失 → Missing' {
        $file = Join-Path $tempRoot 'exists.txt'
        Set-Content -LiteralPath $file -Value 'x'
        $ok = Test-TerminalDependency -Dependency ([pscustomobject]@{
            id = 'p'; required = $true; detect = [pscustomobject]@{ type = 'path'; target = $file }
        })
        $ok.State | Should -Be 'Ok'

        $missing = Test-TerminalDependency -Dependency ([pscustomobject]@{
            id = 'p'; required = $true; detect = [pscustomobject]@{ type = 'path'; target = (Join-Path $tempRoot 'nope.txt') }
        })
        $missing.State | Should -Be 'Missing'
    }

    It 'command 检测：pwsh 存在 → Ok，伪命令 → Missing' {
        $ok = Test-TerminalDependency -Dependency ([pscustomobject]@{
            id = 'c'; required = $true
            detect = [pscustomobject]@{ type = 'command'; target = 'pwsh'; args = @('--version'); versionPattern = '(\d+\.\d+\.\d+)' }
        })
        $ok.State | Should -Be 'Ok'

        $missing = Test-TerminalDependency -Dependency ([pscustomobject]@{
            id = 'c'; required = $true
            detect = [pscustomobject]@{ type = 'command'; target = 'definitely-not-a-command-xyz'; args = @() }
        })
        $missing.State | Should -Be 'Missing'
    }

    It '功能自检只对检测通过的项执行：缺失命令保持 Missing' {
        $dep = [pscustomobject]@{
            id = 'v'; required = $true
            detect = [pscustomobject]@{ type = 'command'; target = 'definitely-not-a-command-xyz'; args = @() }
            verify = [pscustomobject]@{ type = 'command-output'; target = 'definitely-not-a-command-xyz'; args = @() }
        }
        (Test-TerminalDependency -Dependency $dep).State | Should -Be 'Missing'
    }

    It 'link 检测：指向期望目录 → Ok，指向别处 → Misconfigured' {
        $targetDir = Join-Path $tempRoot 'target'
        $otherDir = Join-Path $tempRoot 'other'
        New-Item -ItemType Directory -Path $targetDir, $otherDir -Force | Out-Null
        $link = Join-Path $tempRoot 'link'

        New-Item -ItemType Junction -Path $link -Target $targetDir | Out-Null
        $ok = Test-TerminalDependency -Dependency ([pscustomobject]@{
            id = 'l'; required = $true
            detect = [pscustomobject]@{ type = 'link'; target = $link; expected = $targetDir }
        })
        $ok.State | Should -Be 'Ok'

        $bad = Test-TerminalDependency -Dependency ([pscustomobject]@{
            id = 'l'; required = $true
            detect = [pscustomobject]@{ type = 'link'; target = $link; expected = $otherDir }
        })
        $bad.State | Should -Be 'Misconfigured'
    }

    It 'wtSettings 检测：正确配置 → Ok，字体不符 → Misconfigured' {
        $settings = Join-Path $tempRoot 'settings.json'
        $guid = '{574e775e-4f2a-5b96-ac1e-a2962a402336}'
        $json = [pscustomobject]@{
            defaultProfile = $guid
            profiles = [pscustomobject]@{
                defaults = [pscustomobject]@{ font = [pscustomobject]@{ face = 'JetBrainsMono NF' } }
                list = @([pscustomobject]@{ guid = $guid; name = 'PowerShell'; source = 'Windows.Terminal.PowershellCore' })
            }
        }
        $json | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $settings -Encoding UTF8

        $ok = Test-TerminalDependency -Dependency ([pscustomobject]@{
            id = 'w'; required = $true
            detect = [pscustomobject]@{ type = 'wtSettings'; target = $settings; ps7Guid = $guid; expectedFont = 'JetBrainsMono NF' }
        })
        $ok.State | Should -Be 'Ok'

        $json.profiles.defaults.font.face = 'Consolas'
        $json | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $settings -Encoding UTF8
        $bad = Test-TerminalDependency -Dependency ([pscustomobject]@{
            id = 'w'; required = $true
            detect = [pscustomobject]@{ type = 'wtSettings'; target = $settings; ps7Guid = $guid; expectedFont = 'JetBrainsMono NF' }
        })
        $bad.State | Should -Be 'Misconfigured'
    }
}
