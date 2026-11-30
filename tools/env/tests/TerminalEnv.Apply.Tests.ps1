BeforeAll {
    $modulePath = Join-Path (Split-Path $PSScriptRoot -Parent) 'TerminalEnv.Apply.psm1'
    Import-Module $modulePath -Force
}

Describe 'winget 参数构造' {
    It 'install 带齐幂等与协议参数' {
        $arguments = Get-WingetArgumentList -Kind install -WingetId 'Junegunn.fzf'
        $arguments[0] | Should -Be 'install'
        $arguments | Should -Contain '--exact'
        $arguments | Should -Contain '--source'
        $arguments | Should -Contain '--silent'
        $arguments | Should -Contain '--disable-interactivity'
        $arguments | Should -Contain '--accept-package-agreements'
        $arguments | Should -Contain '--accept-source-agreements'
        ($arguments -join ' ') | Should -Match '--id Junegunn\.fzf'
    }

    It 'upgrade 额外包含 --include-unknown' {
        (Get-WingetArgumentList -Kind upgrade -WingetId 'Sharkdp.Bat') | Should -Contain '--include-unknown'
    }
}

Describe '清单选择解析' {
    BeforeAll {
        $ids = @('a', 'b', 'c', 'd')
    }

    It '空输入保持原选择' {
        $edit = Edit-TerminalEnvSelection -Ids $ids -Selected @('a', 'b') -InputLine ''
        ($edit.Selected -join ',') | Should -Be 'a,b'
        $edit.Cancel | Should -BeFalse
    }

    It 'a 全选，n 全不选，q 取消' {
        ((Edit-TerminalEnvSelection -Ids $ids -Selected @() -InputLine 'a').Selected -join ',') | Should -Be 'a,b,c,d'
        ((Edit-TerminalEnvSelection -Ids $ids -Selected @('a') -InputLine 'n').Selected -join ',') | Should -Be ''
        (Edit-TerminalEnvSelection -Ids $ids -Selected @('a') -InputLine 'q').Cancel | Should -BeTrue
    }

    It '编号与区间切换，已选中的再输入会取消' {
        $edit = Edit-TerminalEnvSelection -Ids $ids -Selected @('a', 'b') -InputLine '2,3-4'
        ($edit.Selected | Sort-Object) -join ',' | Should -Be 'a,c,d'
    }

    It '越界与非法 token 记录到 Invalid 且不改选择' {
        $edit = Edit-TerminalEnvSelection -Ids $ids -Selected @('a') -InputLine '9,x'
        ($edit.Selected -join ',') | Should -Be 'a'
        $edit.Invalid | Should -Contain '9'
        $edit.Invalid | Should -Contain 'x'
    }
}

Describe 'Windows Terminal 设置写入' {
    BeforeAll {
        $tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('TerminalEnvApply-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null
        $script:guid = '{574e775e-4f2a-5b96-ac1e-a2962a402336}'

        function New-WtSettingsFile {
            param([string]$Name, [hashtable]$Payload)
            $path = Join-Path $tempRoot $Name
            $Payload | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $path -Encoding UTF8
            return $path
        }
    }

    AfterAll {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction Ignore
    }

    It '补上默认 profile 与字体并生成备份' {
        $path = New-WtSettingsFile -Name 'patch.json' -Payload @{
            defaultProfile = '{11111111-1111-1111-1111-111111111111}'
            profiles       = @{
                defaults = @{}
                list     = @(@{ guid = $script:guid; name = 'PowerShell'; source = 'Windows.Terminal.PowershellCore' })
            }
        }
        $result = Set-TerminalWtConfig -Path $path -Ps7Guid $script:guid -ExpectedFont 'JetBrainsMono NF'
        $result.Changed | Should -BeTrue
        $result.Backup | Should -Not -BeNullOrEmpty
        Test-Path -LiteralPath $result.Backup | Should -BeTrue

        $json = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
        $json.defaultProfile | Should -Be $script:guid
        $json.profiles.defaults.font.face | Should -Be 'JetBrainsMono NF'
    }

    It '已符合要求时 Changed=false' {
        $path = New-WtSettingsFile -Name 'ok.json' -Payload @{
            defaultProfile = $script:guid
            profiles       = @{
                defaults = @{ font = @{ face = 'JetBrainsMono NF' } }
                list     = @(@{ guid = $script:guid; name = 'PowerShell' })
            }
        }
        $result = Set-TerminalWtConfig -Path $path -Ps7Guid $script:guid -ExpectedFont 'JetBrainsMono NF'
        $result.Changed | Should -BeFalse
        $result.Blocked | Should -BeFalse
    }

    It '含注释或无法解析时拒绝改写' {
        $path = Join-Path $tempRoot 'comment.json'
        Set-Content -LiteralPath $path -Value '{ "defaultProfile": "x" // comment' -Encoding UTF8
        $result = Set-TerminalWtConfig -Path $path -Ps7Guid $script:guid
        $result.Blocked | Should -BeTrue
        $result.Changed | Should -BeFalse
    }

    It '字体已是用户自定义值时不覆盖' {
        $path = New-WtSettingsFile -Name 'custom-font.json' -Payload @{
            defaultProfile = $script:guid
            profiles       = @{
                defaults = @{ font = @{ face = 'Consolas' } }
                list     = @(@{ guid = $script:guid; name = 'PowerShell' })
            }
        }
        $result = Set-TerminalWtConfig -Path $path -Ps7Guid $script:guid -ExpectedFont 'JetBrainsMono NF'
        $result.Blocked | Should -BeTrue
        $result.Changed | Should -BeFalse
        (Get-Content -LiteralPath $path -Raw | ConvertFrom-Json).profiles.defaults.font.face | Should -Be 'Consolas'
    }
}

Describe '执行器与日志' {
    BeforeAll {
        $tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('TerminalEnvApplyLog-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null

        function New-TestAction {
            param([string]$Id, [string]$Action, [string]$Detail = '')
            [pscustomobject]@{ Id = $Id; Name = $Id; Action = $Action; Detail = $Detail; Required = $true }
        }
        function New-TestItem {
            param([string]$Id, [AllowNull()][string]$RepairType = $null, [AllowNull()][string]$WingetId = $null, [bool]$Admin = $false)
            [pscustomobject]@{
                Id = $Id; Name = $Id; WingetId = $WingetId; Admin = $Admin; RepairType = $RepairType
                State = 'Missing'; Detected = ''; Expected = ''; Detail = ''
            }
        }
    }

    AfterAll {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction Ignore
    }

    It 'Manual 动作只返回需人工，不执行任何命令' {
        $result = Invoke-TerminalEnvAction -Action (New-TestAction -Id 'x' -Action 'Manual' -Detail '请手动安装') -Item (New-TestItem 'x')
        $result.Status | Should -Be 'Manual'
        $result.Message | Should -Be '请手动安装'
    }

    It 'WhatIf 下不调用 winget' {
        InModuleScope TerminalEnv.Apply {
            Mock Invoke-WingetPackageAction { throw '不应执行 winget' }
            $result = Invoke-TerminalEnvAction -Action ([pscustomobject]@{ Id = 'x'; Name = 'x'; Action = 'Install'; Detail = '' }) `
                -Item ([pscustomobject]@{ Id = 'x'; Name = 'x'; WingetId = 'Vendor.Pkg'; Admin = $false; RepairType = $null }) -WhatIf
            $result.Status | Should -Be 'WhatIf'
            Should -Invoke Invoke-WingetPackageAction -Times 0 -Exactly
        }
    }

    It '多个链接修复只运行一次 Deploy.ps1' {
        InModuleScope TerminalEnv.Apply {
            Mock Invoke-PwshScript { [pscustomobject]@{ ExitCode = 0; Output = 'deploy ok' } }
            Mock Test-ActionVerification { $true }
            $state = @(
                [pscustomobject]@{ Id = 'l1'; Name = 'l1'; RepairType = 'deploy'; WingetId = $null; Admin = $false; State = 'Missing'; Detected = ''; Expected = ''; Detail = '' },
                [pscustomobject]@{ Id = 'l2'; Name = 'l2'; RepairType = 'deploy'; WingetId = $null; Admin = $false; State = 'Missing'; Detected = ''; Expected = ''; Detail = '' }
            )
            $actions = @(
                [pscustomobject]@{ Id = 'l1'; Name = 'l1'; Action = 'Repair'; Detail = '' },
                [pscustomobject]@{ Id = 'l2'; Name = 'l2'; Action = 'Repair'; Detail = '' }
            )
            $log = Join-Path ([IO.Path]::GetTempPath()) ('envplan-' + [guid]::NewGuid().ToString('N') + '.jsonl')
            try {
                $outcome = Invoke-TerminalEnvPlan -State $state -Actions $actions -LogPath $log
                $outcome.Results.Count | Should -Be 2
                $outcome.Results[0].Status | Should -Be 'Succeeded'
                $outcome.Results[1].Status | Should -Be 'Succeeded'
                Should -Invoke Invoke-PwshScript -Times 1 -Exactly
            } finally {
                Remove-Item -LiteralPath $log -Force -ErrorAction Ignore
            }
        }
    }

    It '日志按 JSONL 追加且可解析' {
        $log = Join-Path $tempRoot 'run.jsonl'
        Write-EnvLog -Path $log -Entry ([pscustomobject]@{ id = 'a'; status = 'Succeeded' })
        Write-EnvLog -Path $log -Entry ([pscustomobject]@{ id = 'b'; status = 'Failed' })

        $lines = @(Get-Content -LiteralPath $log)
        $lines.Count | Should -Be 2
        ($lines[0] | ConvertFrom-Json).id | Should -Be 'a'
        ($lines[1] | ConvertFrom-Json).status | Should -Be 'Failed'
    }

    It '日志文件名带时间戳' {
        $path = Get-TerminalEnvLogPath -Directory $tempRoot -Time ([datetime]'2026-11-30 10:20:30')
        (Split-Path $path -Leaf) | Should -Be 'setup-20261130-102030.jsonl'
    }
}
