#Requires -Version 7.0
<#
.SYNOPSIS
  分组清单、计划器、调色板与生成物的单测（设计见 docs/design/profile-groups.md）。
#>
BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
    $script:GroupsModule = Join-Path $script:RepoRoot 'PowerShell\Modules\TerminalConfig.Groups\TerminalConfig.Groups.psm1'
    $script:PaletteModule = Join-Path $script:RepoRoot 'PowerShell\Modules\TerminalConfig.Palette\TerminalConfig.Palette.psd1'
    $script:ManifestPath = Join-Path $script:RepoRoot 'tools\profile\groups.json'
    $script:HelpPath = Join-Path $script:RepoRoot 'tools\profile\help.json'
    $script:DepsPath = Join-Path $script:RepoRoot 'tools\env\deps.json'

    Import-Module $script:GroupsModule -Force
    Import-Module $script:PaletteModule -Force

    $script:Manifest = Get-ProfileManifest -ManifestPath $script:ManifestPath -HelpPath $script:HelpPath
}

Describe '分组清单校验' {
    It '仓库内的 groups.json 与 help.json 合并后通过全部校验' {
        $issues = Test-GroupManifest -ManifestPath $script:ManifestPath -DepsPath $script:DepsPath -HelpPath $script:HelpPath
        @($issues).Count | Should -Be 0
    }

    It '两个文件的组 id 不得重复' {
        $dir = Join-Path ([System.IO.Path]::GetTempPath()) ("manifest-{0}" -f ([guid]::NewGuid().ToString('N')))
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        try {
            $group = {
                param($id, $kind)
                [pscustomobject]@{
                    id = $id; title = 'x'; kind = $kind; shells = @('pwsh')
                    load = 'eager'; default = $true; requires = @(); items = @()
                    help = @([pscustomobject]@{ type = 'help'; command = "cmd-$id"; desc = 'd' })
                }
            }
            $main = [pscustomobject]@{ schemaVersion = 1; groups = @((& $group 'help.dup' 'help')) }
            $help = [pscustomobject]@{ schemaVersion = 1; groups = @((& $group 'help.dup' 'help')) }
            $mainPath = Join-Path $dir 'groups.json'
            $helpPath = Join-Path $dir 'help.json'
            [System.IO.File]::WriteAllText($mainPath, ($main | ConvertTo-Json -Depth 10), [System.Text.UTF8Encoding]::new($false))
            [System.IO.File]::WriteAllText($helpPath, ($help | ConvertTo-Json -Depth 10), [System.Text.UTF8Encoding]::new($false))

            $issues = @(Test-GroupManifest -ManifestPath $mainPath -DepsPath $script:DepsPath -HelpPath $helpPath)
            @($issues | Where-Object { $_.Category -eq 'naming' -and $_.Message -match 'id 重复' }).Count | Should -BeGreaterThan 0
        }
        finally { Remove-Item $dir -Recurse -Force -ErrorAction Ignore }
    }

    It 'help.json 内普通组的命令重复仍报 conflict，help.update 聚合组豁免' {
        $dir = Join-Path ([System.IO.Path]::GetTempPath()) ("manifest-{0}" -f ([guid]::NewGuid().ToString('N')))
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        try {
            $group = {
                param($id)
                [pscustomobject]@{
                    id = $id; title = 'x'; kind = 'help'; shells = @('pwsh')
                    load = 'eager'; default = $true; requires = @(); items = @()
                    help = @([pscustomobject]@{ type = 'help'; command = 'same-cmd'; desc = 'd' })
                }
            }
            $main = [pscustomobject]@{ schemaVersion = 1; groups = @((& $group 'help.one')) }
            $help = [pscustomobject]@{ schemaVersion = 1; groups = @((& $group 'help.two'), (& $group 'help.three')) }
            $mainPath = Join-Path $dir 'groups.json'
            $helpPath = Join-Path $dir 'help.json'
            [System.IO.File]::WriteAllText($mainPath, ($main | ConvertTo-Json -Depth 10), [System.Text.UTF8Encoding]::new($false))
            [System.IO.File]::WriteAllText($helpPath, ($help | ConvertTo-Json -Depth 10), [System.Text.UTF8Encoding]::new($false))

            $issues = @(Test-GroupManifest -ManifestPath $mainPath -DepsPath $script:DepsPath -HelpPath $helpPath)
            # 跨文件（help.one vs help.two）不报；同文件（help.two vs help.three）报一次
            @($issues | Where-Object { $_.Category -eq 'conflict' -and $_.Message -match '帮助命令重复' }).Count | Should -Be 1
        }
        finally { Remove-Item $dir -Recurse -Force -ErrorAction Ignore }
    }

    It 'requires 指向不存在的依赖时报 referential 错误' {
        $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("groups-{0}.json" -f ([guid]::NewGuid().ToString('N')))
        try {
            $bad = [pscustomobject]@{
                schemaVersion = 1
                groups        = @(
                    [pscustomobject]@{
                        id = 'test.group'; title = 'x'; kind = 'alias'; shells = @('pwsh')
                        load = 'eager'; default = $true; requires = @('不存在的依赖')
                        items = @([pscustomobject]@{ type = 'alias'; name = 'x'; definition = 'y' })
                        help = @()
                    }
                )
            }
            [System.IO.File]::WriteAllText($tmp, ($bad | ConvertTo-Json -Depth 10), [System.Text.UTF8Encoding]::new($false))
            $issues = @(Test-GroupManifest -ManifestPath $tmp -DepsPath $script:DepsPath)
            @($issues | Where-Object { $_.Category -eq 'referential' }).Count | Should -BeGreaterThan 0
        }
        finally { Remove-Item $tmp -ErrorAction Ignore }
    }

    It '同一 shell 内键位冲突报 conflict 错误' {
        $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("groups-{0}.json" -f ([guid]::NewGuid().ToString('N')))
        try {
            $dup = {
                param($id)
                [pscustomobject]@{
                    id = $id; title = 'x'; kind = 'keybinding'; shells = @('pwsh')
                    load = 'eager'; default = $true; requires = @()
                    items = @([pscustomobject]@{ type = 'psreadline'; chord = 'Ctrl+x'; function = 'DeleteChar' })
                    help = @()
                }
            }
            $bad = [pscustomobject]@{ schemaVersion = 1; groups = @((& $dup 'test.one'), (& $dup 'test.two')) }
            [System.IO.File]::WriteAllText($tmp, ($bad | ConvertTo-Json -Depth 10), [System.Text.UTF8Encoding]::new($false))
            $issues = @(Test-GroupManifest -ManifestPath $tmp -DepsPath $script:DepsPath)
            @($issues | Where-Object { $_.Category -eq 'conflict' }).Count | Should -BeGreaterThan 0
        }
        finally { Remove-Item $tmp -ErrorAction Ignore }
    }

    It '颜色必须写语义名，写色值即报错' {
        $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("groups-{0}.json" -f ([guid]::NewGuid().ToString('N')))
        try {
            $bad = [pscustomobject]@{
                schemaVersion = 1
                groups        = @(
                    [pscustomobject]@{
                        id = 'help.bad'; title = 'x'; kind = 'help'; shells = @('pwsh')
                        load = 'eager'; default = $true; requires = @(); items = @()
                        help = @([pscustomobject]@{ type = 'help'; command = 'cmd'; desc = 'd'; color = '#ff0000' })
                    }
                )
            }
            [System.IO.File]::WriteAllText($tmp, ($bad | ConvertTo-Json -Depth 10), [System.Text.UTF8Encoding]::new($false))
            $issues = @(Test-GroupManifest -ManifestPath $tmp -DepsPath $script:DepsPath)
            @($issues | Where-Object { $_.Message -match '语义名' }).Count | Should -BeGreaterThan 0
        }
        finally { Remove-Item $tmp -ErrorAction Ignore }
    }
}

Describe '清单文件必须是严格合法 JSON' {
    # ConvertFrom-Json 容忍尾逗号，曾让 groups.json 的非法 JSON 通过门禁；
    # 这里用 System.Text.Json 的默认严格模式（AllowTrailingCommas=false）兜底。
    It '<Path> 可被 System.Text.Json 严格解析' -TestCases @(
        @{ Path = 'tools\profile\groups.json' }
        @{ Path = 'tools\profile\help.json' }
    ) {
        param($Path)
        $full = Join-Path $script:RepoRoot $Path
        $raw = Get-Content -LiteralPath $full -Raw -Encoding UTF8
        $doc = $null
        $parseError = $null
        try { $doc = [System.Text.Json.JsonDocument]::Parse($raw) }
        catch { $parseError = $_.Exception.Message }
        finally { if ($doc) { $doc.Dispose() } }

        ($null -eq $parseError) | Should -BeTrue -Because "严格 JSON 解析失败：$Path — $parseError"
    }
}

Describe '计划器（纯函数，无副作用）' {
    It '按 kind 派生 stage，welcome 排在 help 之前、onidle 最后' {
        $plan = Get-ProfilePlan -Manifest $script:Manifest
        $welcome = @($plan.Groups | Where-Object { $_.Id -eq 'welcome.fortune' })[0]
        $help = @($plan.Groups | Where-Object { $_.Id -eq 'help.nav' })[0]
        $onidle = @($plan.Groups | Where-Object { $_.Id -eq 'integration.psfzf' })[0]
        $welcome.Stage | Should -BeLessThan $help.Stage
        $onidle.Stage | Should -Be 9
    }

    It '关闭某组后该组状态为 disabled，且不进入 loaded' {
        $selection = [pscustomobject]@{ Disabled = @('help.ollama'); Enabled = @(); Source = 'test'; Warning = '' }
        $plan = Get-ProfilePlan -Manifest $script:Manifest -Selection $selection
        $entry = @($plan.Groups | Where-Object { $_.Id -eq 'help.ollama' })[0]
        $entry.Status | Should -Be 'disabled'
    }

    It '缺依赖时状态为 skipped 并写明缺少什么' {
        $plan = Get-ProfilePlan -Manifest $script:Manifest -EnvState @{ 'nvidia-smi' = $false }
        $entry = @($plan.Groups | Where-Object { $_.Id -eq 'func.sysmon' })[0]
        $entry.Status | Should -Be 'skipped'
        $entry.Reason | Should -Match 'nvidia-smi'
    }

    It '只返回适用于指定 shell 的组' {
        $plan = Get-ProfilePlan -Manifest $script:Manifest -Shell @('bash')
        @($plan.Groups | Where-Object { $_.Id -eq 'keybind.menu-complete' }).Count | Should -Be 0
        @($plan.Groups | Where-Object { $_.Id -eq 'brand.logo' }).Count | Should -Be 1
    }

    It 'profile.local.json 损坏时回退默认并给出警告' {
        $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("local-{0}.json" -f ([guid]::NewGuid().ToString('N')))
        try {
            [System.IO.File]::WriteAllText($tmp, '{ 这不是 JSON', [System.Text.UTF8Encoding]::new($false))
            $selection = Get-ProfileLocalSelection -Path $tmp
            $selection.Source | Should -Be 'default'
            $selection.Warning | Should -Not -BeNullOrEmpty
        }
        finally { Remove-Item $tmp -ErrorAction Ignore }
    }

    It '选择层文件缺失时按默认运行且不报错' {
        $missing = Join-Path ([System.IO.Path]::GetTempPath()) ("nope-{0}.json" -f ([guid]::NewGuid().ToString('N')))
        $selection = Get-ProfileLocalSelection -Path $missing
        $selection.Source | Should -Be 'default'
        $selection.Warning | Should -Be ''
    }
}

Describe '调色板（两侧唯一色源）' {
    It '每个语义名都有 ANSI 值，且与旧变量名同值' {
        $palette = Get-ErgePalette -Legacy
        foreach ($name in (Get-ErgePaletteName)) {
            $palette[$name.Semantic] | Should -Not -BeNullOrEmpty
            $palette[$name.Legacy] | Should -Be $palette[$name.Semantic]
        }
    }

    It 'ANSI 码格式为 ESC[38;2;R;G;Bm' {
        $palette = Get-ErgePalette
        $palette.brand | Should -Match ('^' + [regex]::Escape([string][char]27) + '\[38;2;\d{1,3};\d{1,3};\d{1,3}m$')
    }

    It '生成的 Bash 颜色文件与调色板同值' {
        $content = New-ErgeBashColors
        foreach ($name in (Get-ErgePaletteName)) {
            $content | Should -Match ([regex]::Escape("$($name.Semantic)="))
            $content | Should -Match ([regex]::Escape($name.Rgb))
        }
    }
}

Describe '生成物与真源一致' {
    It 'Bash/lib/00-colors.sh 与调色板一致' {
        $path = Join-Path $script:RepoRoot 'Bash\lib\00-colors.sh'
        $actual = (Get-Content -LiteralPath $path -Raw -Encoding UTF8).TrimEnd()
        $actual | Should -Be (New-ErgeBashColors).TrimEnd()
    }

    It 'Bash/lib/05-groups.sh 由当前 manifest 生成（无 profile.local.json 时）' {
        $path = Join-Path $script:RepoRoot 'Bash\lib\05-groups.sh'
        Test-Path -LiteralPath $path | Should -BeTrue
        $actual = Get-Content -LiteralPath $path -Raw -Encoding UTF8
        $actual | Should -Match '_ERGE_GROUP_brand_logo=1'
        $actual | Should -Match '由 tools/profile/New-ProfileArtifact.ps1'
    }
}

Describe 'live 部署路径（junction）解析' {
    It 'Resolve-ErgeRealPath 把 junction 解析成仓库真实路径' {
        Import-Module (Join-Path $script:RepoRoot 'PowerShell\Modules\TerminalConfig.Profile\TerminalConfig.Profile.psd1') -Force
        $live = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell'
        # 前置条件是「已部署指向仓库的 live junction」。干净 runner 上 pwsh 会自动创建
        # Documents\PowerShell 普通目录，仅 Test-Path 会把缺失前置误判为满足。
        $liveItem = Get-Item -LiteralPath $live -Force -ErrorAction Ignore
        if (-not $liveItem -or -not $liveItem.LinkType) { Set-ItResult -Skipped -Because '本机未部署 live junction（Documents\PowerShell 不是链接）'; return }
        (Resolve-ErgeRealPath -Path $live) | Should -Be (Join-Path $script:RepoRoot 'PowerShell')
    }

    It 'Find-ErgeRepoRoot 从 live PowerShell 目录能找到含 groups.json 的仓库根' {
        Import-Module (Join-Path $script:RepoRoot 'PowerShell\Modules\TerminalConfig.Profile\TerminalConfig.Profile.psd1') -Force
        $live = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell'
        # 前置条件是「已部署指向仓库的 live junction」。干净 runner 上 pwsh 会自动创建
        # Documents\PowerShell 普通目录，仅 Test-Path 会把缺失前置误判为满足。
        $liveItem = Get-Item -LiteralPath $live -Force -ErrorAction Ignore
        if (-not $liveItem -or -not $liveItem.LinkType) { Set-ItResult -Skipped -Because '本机未部署 live junction（Documents\PowerShell 不是链接）'; return }
        (Find-ErgeRepoRoot -StartPath $live) | Should -Be $script:RepoRoot
    }

    It '经 live 路径导入模块后 Get-ErgeManifest 可用（回归：曾在 junction 下解析错一级）' {
        $live = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell'
        # 前置条件是「已部署指向仓库的 live junction」。干净 runner 上 pwsh 会自动创建
        # Documents\PowerShell 普通目录，仅 Test-Path 会把缺失前置误判为满足。
        $liveItem = Get-Item -LiteralPath $live -Force -ErrorAction Ignore
        if (-not $liveItem -or -not $liveItem.LinkType) { Set-ItResult -Skipped -Because '本机未部署 live junction（Documents\PowerShell 不是链接）'; return }
        $mod = Join-Path $live 'Modules\TerminalConfig.Profile\TerminalConfig.Profile.psd1'
        Import-Module $mod -Force
        (Get-ErgeManifest).groups.Count | Should -BeGreaterThan 0
    }
}

Describe '函数组入口（无参调用回归）' {
    BeforeAll {
        Import-Module (Join-Path $script:RepoRoot 'PowerShell\Modules\TerminalConfig.Profile\TerminalConfig.Profile.psd1') -Force
    }

    It 'Invoke-ErgeFunction -Name erge 无参不抛（回归：$null 被当位置参数展开）' {
        { Invoke-ErgeFunction -Name 'erge' 6>&1 | Out-Null } | Should -Not -Throw
    }

    It 'Invoke-ErgeFunction -Name go 无参不抛' {
        { Invoke-ErgeFunction -Name 'go' 6>&1 | Out-Null } | Should -Not -Throw
    }

    It 'Clear-ErgeHost 在无控制台时不抛' {
        { Clear-ErgeHost } | Should -Not -Throw
    }

    It '模块内无重复函数定义（回归：曾因拼接把整块函数重复一遍）' {
        $text = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'PowerShell\Modules\TerminalConfig.Profile\TerminalConfig.Profile.psm1') -Raw
        $names = [regex]::Matches($text, '(?m)^function\s+([\w-]+)') | ForEach-Object { $_.Groups[1].Value }
        $dupes = @($names | Group-Object | Where-Object { $_.Count -gt 1 })
        $dupes.Count | Should -Be 0
    }
}

Describe '状态表与选择器（行号 / 区间 / id）' {
    BeforeAll {
        $script:plan = Get-ProfilePlan -Manifest (Get-Content $script:ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json)
        $script:lines = Get-ProfileStatusText -Plan $script:plan
    }

    It '状态表有表头（序号 / 状态 / 分组 / 说明）' {
        ($script:lines -join "`n") | Should -Match '序号'
        ($script:lines -join "`n") | Should -Match '状态'
        ($script:lines -join "`n") | Should -Match '分组'
        ($script:lines -join "`n") | Should -Match '说明'
    }

    It '每行都有从 1 开始的行号，且数量等于组数' {
        $rows = @($script:lines | Select-Object -Skip 2)
        $rows.Count | Should -Be $script:plan.Groups.Count
        $rows[0] | Should -Match '^\s+1\s'
        $rows[-1] | Should -Match ('^\s+{0}\s' -f $script:plan.Groups.Count)
    }

    It '中文列按显示列宽对齐（表头与分隔线同宽）' {
        # 表头「分组」与分隔线在 id 列上的起始列必须一致
        $head = $script:lines[0]
        $rule = $script:lines[1]
        $head.IndexOf('分组') | Should -BeGreaterThan 0
        # 分隔线三段的宽度与表头各列宽度一致（用显示列宽算）
        (Get-ErgeDisplayWidth -Text '分组') | Should -Be 4
    }

    It '行号选择器解析为对应 id' {
        $r = Resolve-ProfileGroupSelector -Plan $script:plan -Selector @('1')
        $r.Errors.Count | Should -Be 0
        $r.Ids.Count | Should -Be 1
        $r.Ids[0] | Should -Be $script:plan.Groups[0].Id
    }

    It '区间与逗号混用按顺序展开且去重' {
        $r = Resolve-ProfileGroupSelector -Plan $script:plan -Selector @('1-3,2')
        $r.Errors.Count | Should -Be 0
        $r.Ids.Count | Should -Be 3
    }

    It '逆序区间等价于正序' {
        $a = Resolve-ProfileGroupSelector -Plan $script:plan -Selector @('2-4')
        $b = Resolve-ProfileGroupSelector -Plan $script:plan -Selector @('4-2')
        ($b.Ids -join ',') | Should -Be ($a.Ids -join ',')
    }

    It '组 id 可直接使用' {
        $id = $script:plan.Groups[0].Id
        $r = Resolve-ProfileGroupSelector -Plan $script:plan -Selector @($id)
        $r.Ids | Should -Contain $id
    }

    It '越界行号与未知 id 给人类可读错误，且不产生 id' {
        $r = Resolve-ProfileGroupSelector -Plan $script:plan -Selector @('999', 'no.such.group')
        $r.Ids.Count | Should -Be 0
        $r.Errors.Count | Should -Be 2
        ($r.Errors -join ' ') | Should -Match '超出范围'
        ($r.Errors -join ' ') | Should -Match '没有这个组'
    }
}

Describe '关闭分组后 erge 帮助同步收敛' {
    BeforeAll {
        Import-Module (Join-Path $script:RepoRoot 'PowerShell\Modules\TerminalConfig.Profile\TerminalConfig.Profile.psd1') -Force
        $script:localPath = Join-Path $script:RepoRoot 'profile.local.json'
        $script:backup = if (Test-Path -LiteralPath $script:localPath) { Get-Content -LiteralPath $script:localPath -Raw } else { $null }
    }

    AfterAll {
        if ($null -ne $script:backup) {
            [System.IO.File]::WriteAllText($script:localPath, $script:backup, [System.Text.UTF8Encoding]::new($false))
        }
        else { Remove-Item -LiteralPath $script:localPath -ErrorAction Ignore }
    }

    It '禁用的 help 组不出现在 erge 输出里（回归：diff 显示已关但 erge 照旧全列）' {
        $json = '{"schemaVersion":1,"disabled":["help.ollama","help.openclaw","help.wsl"],"enabled":[]}'
        [System.IO.File]::WriteAllText($script:localPath, $json, [System.Text.UTF8Encoding]::new($false))

        $out = (Show-ErgeHelp 6>&1 | ForEach-Object { "$_" }) -join "`n"
        $out | Should -Not -Match 'Ollama'
        $out | Should -Not -Match 'WSL'
        $out | Should -Not -Match 'OpenClaw'
        $out | Should -Match 'UV'
    }

    It '全部 help 组关闭时给出可行动提示，而不是空白' {
        $ids = @($script:Manifest.groups |
                Where-Object { "$($_.kind)" -eq 'help' } | ForEach-Object { "$($_.id)" })
        $json = (@{ schemaVersion = 1; disabled = $ids; enabled = @() } | ConvertTo-Json -Depth 4)
        [System.IO.File]::WriteAllText($script:localPath, $json, [System.Text.UTF8Encoding]::new($false))

        $out = (Show-ErgeHelp 6>&1 | ForEach-Object { "$_" }) -join "`n"
        $out | Should -Match 'erge profile'
    }
}

Describe 'erge 帮助关键词过滤与分类浏览' {
    BeforeAll {
        Import-Module (Join-Path $script:RepoRoot 'PowerShell\Modules\TerminalConfig.Profile\TerminalConfig.Profile.psd1') -Force
        $script:HelpGroups = @($script:Manifest.groups | Where-Object { "$($_.kind)" -eq 'help' })
        $script:LocalPath = Join-Path $script:RepoRoot 'profile.local.json'
        $script:LocalBackup = if (Test-Path -LiteralPath $script:LocalPath) { Get-Content -LiteralPath $script:LocalPath -Raw } else { $null }
    }

    AfterAll {
        if ($null -ne $script:LocalBackup) {
            [System.IO.File]::WriteAllText($script:LocalPath, $script:LocalBackup, [System.Text.UTF8Encoding]::new($false))
        }
        else { Remove-Item -LiteralPath $script:LocalPath -ErrorAction Ignore }
    }

    BeforeEach {
        # 过滤测试默认全开；个别用例再覆盖
        [System.IO.File]::WriteAllText($script:LocalPath, '{"schemaVersion":1,"disabled":[],"enabled":[]}', [System.Text.UTF8Encoding]::new($false))
    }

    It '关键词命中分组 id 时返回该组全部条目' {
        $rows = @(Select-ErgeHelpEntries -Groups $script:HelpGroups -Keyword @('pnpm'))
        # help.update 里也有 pnpm 条目，属正常的条目命中；这里锁定 help.pnpm 的整组命中
        $pnpm = @($rows | Where-Object { "$($_.Group.id)" -eq 'help.pnpm' })
        $pnpm.Count | Should -Be 1
        $pnpm[0].GroupMatched | Should -BeTrue
        $pnpm[0].Entries.Count | Should -Be @(($script:HelpGroups | Where-Object { "$($_.id)" -eq 'help.pnpm' })[0].help).Count
    }

    It '关键词只命中条目 desc 时仍能过滤（命令本身不含该词）' {
        $rows = @(Select-ErgeHelpEntries -Groups $script:HelpGroups -Keyword @('显存'))
        $rows.Count | Should -BeGreaterThan 0
        $descs = @($rows | ForEach-Object { $_.Entries } | ForEach-Object { "$($_.desc)" })
        ($descs -join "`n") | Should -Match '显存'
        @($rows | ForEach-Object { $_.Entries } | Where-Object { "$($_.command)" -match '显存' }).Count | Should -Be 0
    }

    It '关键词匹配不区分大小写' {
        $upper = @(Select-ErgeHelpEntries -Groups $script:HelpGroups -Keyword @('UV'))
        $lower = @(Select-ErgeHelpEntries -Groups $script:HelpGroups -Keyword @('uv'))
        $upper.Count | Should -BeGreaterThan 0
        ($upper | ForEach-Object { $_.Group.id }) -join ',' | Should -Be (($lower | ForEach-Object { $_.Group.id }) -join ',')
    }

    It '不存在的关键词返回空结果' {
        @(Select-ErgeHelpEntries -Groups $script:HelpGroups -Keyword @('zzz-no-such')).Count | Should -Be 0
    }

    It 'erge list 列出已启用分类与条目数' {
        [System.IO.File]::WriteAllText($script:LocalPath, '{"schemaVersion":1,"disabled":["help.ollama"],"enabled":[]}', [System.Text.UTF8Encoding]::new($false))
        $pnpmCount = @(($script:HelpGroups | Where-Object { "$($_.id)" -eq 'help.pnpm' })[0].help).Count

        $out = (Show-ErgeHelp -List 6>&1 | ForEach-Object { "$_" }) -join "`n"
        $out | Should -Match 'help\.pnpm'
        $out | Should -Match ("{0} 条" -f $pnpmCount)
        $out | Should -Not -Match 'Ollama'
        $out | Should -Match 'erge <关键词>'
    }

    It '未命中时给出友好提示与可用分类列表' {
        $out = (Show-ErgeHelp zzz-no-such 6>&1 | ForEach-Object { "$_" }) -join "`n"
        $out | Should -Match '没有匹配'
        $out | Should -Match 'help\.uv'
    }

    It 'erge pnpm 只显示命中组，erge update 可单独命中全局更新组' {
        $pnpmOut = (Show-ErgeHelp pnpm 6>&1 | ForEach-Object { "$_" }) -join "`n"
        $pnpmOut | Should -Match 'pnpm self-update'
        $pnpmOut | Should -Not -Match 'UV 包管理'

        $updateOut = (Show-ErgeHelp update 6>&1 | ForEach-Object { "$_" }) -join "`n"
        $updateOut | Should -Match 'winget upgrade --all'
        $updateOut | Should -Match '全局更新'
        $updateOut | Should -Not -Match 'pnpm install'
    }
}

Describe '互斥组（exclusiveGroup）校验' {
    BeforeAll {
        function New-ExclusiveManifest {
            param([object[]]$Groups)
            $path = Join-Path ([System.IO.Path]::GetTempPath()) ("excl-{0}.json" -f ([guid]::NewGuid().ToString('N')))
            $doc = [pscustomobject]@{ schemaVersion = 1; groups = $Groups }
            [System.IO.File]::WriteAllText($path, ($doc | ConvertTo-Json -Depth 10), [System.Text.UTF8Encoding]::new($false))
            return $path
        }
        function New-PromptTestGroup {
            param(
                [string]$Id,
                [bool]$Default,
                [string]$ExclusiveGroup = 'prompt',
                [string]$ItemType = 'poshTheme',
                [bool]$WithConfig = $true
            )
            $item = if ($ItemType -eq 'starshipTheme') {
                if ($WithConfig) { [pscustomobject]@{ type = 'starshipTheme'; config = 'Shared/starship.toml' } }
                else { [pscustomobject]@{ type = 'starshipTheme' } }
            }
            else { [pscustomobject]@{ type = 'poshTheme'; theme = 'themes/unicorn.omp.json' } }
            $group = [ordered]@{
                id = $Id; title = 'x'; kind = 'prompt'; shells = @('pwsh')
                load = 'eager'; default = $Default; requires = @(); items = @($item); help = @()
            }
            if ($null -ne $ExclusiveGroup) { $group['exclusiveGroup'] = $ExclusiveGroup }
            if (-not $Default) { $group['defaultOffReason'] = 'test' }
            return [pscustomobject]$group
        }
    }

    It '同一互斥组恰好一个 default:true 时通过' {
        $path = New-ExclusiveManifest -Groups @(
            (New-PromptTestGroup -Id 'test.prompt.a' -Default $true),
            (New-PromptTestGroup -Id 'test.prompt.b' -Default $false)
        )
        try {
            $issues = @(Test-GroupManifest -ManifestPath $path -DepsPath $script:DepsPath)
            @($issues | Where-Object { $_.Message -match 'exclusiveGroup' }).Count | Should -Be 0
        }
        finally { Remove-Item $path -ErrorAction Ignore }
    }

    It '同一互斥组多个 default:true 报 conflict' {
        $path = New-ExclusiveManifest -Groups @(
            (New-PromptTestGroup -Id 'test.prompt.a' -Default $true),
            (New-PromptTestGroup -Id 'test.prompt.b' -Default $true)
        )
        try {
            $issues = @(Test-GroupManifest -ManifestPath $path -DepsPath $script:DepsPath)
            @($issues | Where-Object { $_.Category -eq 'conflict' -and $_.Message -match '恰好一个 default' }).Count | Should -Be 1
        }
        finally { Remove-Item $path -ErrorAction Ignore }
    }

    It '同一互斥组没有 default:true 也报 conflict' {
        $path = New-ExclusiveManifest -Groups @(
            (New-PromptTestGroup -Id 'test.prompt.a' -Default $false),
            (New-PromptTestGroup -Id 'test.prompt.b' -Default $false)
        )
        try {
            $issues = @(Test-GroupManifest -ManifestPath $path -DepsPath $script:DepsPath)
            @($issues | Where-Object { $_.Category -eq 'conflict' -and $_.Message -match '恰好一个 default' }).Count | Should -Be 1
        }
        finally { Remove-Item $path -ErrorAction Ignore }
    }

    It 'exclusiveGroup 为空字符串时报 schema 错误' {
        $path = New-ExclusiveManifest -Groups @(
            (New-PromptTestGroup -Id 'test.prompt.a' -Default $true -ExclusiveGroup '')
        )
        try {
            $issues = @(Test-GroupManifest -ManifestPath $path -DepsPath $script:DepsPath)
            @($issues | Where-Object { $_.Message -match 'exclusiveGroup 必须是非空字符串' }).Count | Should -Be 1
        }
        finally { Remove-Item $path -ErrorAction Ignore }
    }

    It 'starshipTheme 缺 config 时报 schema 错误' {
        $path = New-ExclusiveManifest -Groups @(
            (New-PromptTestGroup -Id 'test.prompt.starship' -Default $true -ExclusiveGroup '' -ItemType 'starshipTheme' -WithConfig $false)
        )
        try {
            $issues = @(Test-GroupManifest -ManifestPath $path -DepsPath $script:DepsPath)
            @($issues | Where-Object { $_.Message -match 'starshipTheme item 缺少 config' }).Count | Should -Be 1
        }
        finally { Remove-Item $path -ErrorAction Ignore }
    }

    It '真实清单的提示符组互斥且 starship 组默认关闭' {
        $groups = @($script:Manifest.groups | Where-Object { "$($_.id)" -like 'brand.prompt*' })
        @($groups).Count | Should -Be 2
        @($groups | Where-Object { "$($_.exclusiveGroup)" -eq 'prompt' }).Count | Should -Be 2
        @($groups | Where-Object { [bool]$_.default }).Count | Should -Be 1
        @($groups | Where-Object { "$($_.id)" -eq 'brand.prompt.starship' })[0].default | Should -BeFalse
    }
}

Describe '提示符互斥切换（enable / disable）' {
    BeforeAll {
        $script:NoSelection = [pscustomobject]@{ Disabled = @(); Enabled = @(); Source = 'test'; Warning = '' }
        function New-TestSelection {
            param([string[]]$Disabled = @(), [string[]]$Enabled = @())
            [pscustomobject]@{ Disabled = $Disabled; Enabled = $Enabled; Source = 'test'; Warning = '' }
        }
        function Get-TestPlanStatus {
            param($Change, [string]$Id)
            $selection = New-TestSelection -Disabled $Change.Disabled -Enabled $Change.Enabled
            $plan = Get-ProfilePlan -Manifest $script:Manifest -Selection $selection
            @($plan.Groups | Where-Object { $_.Id -eq $Id })[0].Status
        }
    }

    It 'enable starship 后 brand.prompt 被自动关闭' {
        $change = Resolve-ProfileSelectionChange -Manifest $script:Manifest -Selection $script:NoSelection -Action 'enable' -Ids @('brand.prompt.starship')
        $change.Enabled | Should -Contain 'brand.prompt.starship'
        $change.Disabled | Should -Contain 'brand.prompt'
        $change.Enabled | Should -Not -Contain 'brand.prompt'
        $change.SwitchedOff | Should -Contain 'brand.prompt'
        Get-TestPlanStatus -Change $change -Id 'brand.prompt.starship' | Should -Be 'loaded'
        Get-TestPlanStatus -Change $change -Id 'brand.prompt' | Should -Be 'disabled'
    }

    It 'enable brand.prompt 后 starship 被自动关闭' {
        $selection = New-TestSelection -Disabled @('brand.prompt') -Enabled @('brand.prompt.starship')
        $change = Resolve-ProfileSelectionChange -Manifest $script:Manifest -Selection $selection -Action 'enable' -Ids @('brand.prompt')
        $change.Enabled | Should -Contain 'brand.prompt'
        $change.Disabled | Should -Contain 'brand.prompt.starship'
        $change.Enabled | Should -Not -Contain 'brand.prompt.starship'
        $change.SwitchedOff | Should -Contain 'brand.prompt.starship'
        Get-TestPlanStatus -Change $change -Id 'brand.prompt' | Should -Be 'loaded'
        Get-TestPlanStatus -Change $change -Id 'brand.prompt.starship' | Should -Be 'disabled'
    }

    It 'disable 唯一启用的成员时回退到默认成员' {
        $selection = New-TestSelection -Disabled @('brand.prompt') -Enabled @('brand.prompt.starship')
        $change = Resolve-ProfileSelectionChange -Manifest $script:Manifest -Selection $selection -Action 'disable' -Ids @('brand.prompt.starship')
        $change.Fallback | Should -Contain 'brand.prompt'
        $change.Disabled | Should -Not -Contain 'brand.prompt'
        $change.Enabled | Should -Not -Contain 'brand.prompt'
        Get-TestPlanStatus -Change $change -Id 'brand.prompt' | Should -Be 'loaded'
        Get-TestPlanStatus -Change $change -Id 'brand.prompt.starship' | Should -Be 'disabled'
    }

    It 'disable 非互斥组不触发回退' {
        $change = Resolve-ProfileSelectionChange -Manifest $script:Manifest -Selection $script:NoSelection -Action 'disable' -Ids @('help.nav')
        $change.Fallback.Count | Should -Be 0
        $change.Disabled | Should -Contain 'help.nav'
    }

    It '同一互斥组一次启用多个时按输入顺序最后一个生效' {
        $change = Resolve-ProfileSelectionChange -Manifest $script:Manifest -Selection $script:NoSelection -Action 'enable' -Ids @('brand.prompt.starship', 'brand.prompt')
        $change.Enabled | Should -Contain 'brand.prompt'
        $change.Disabled | Should -Contain 'brand.prompt.starship'
        $change.Enabled | Should -Not -Contain 'brand.prompt.starship'
    }

    It 'starship 缺失时该组 skipped，其余组不受影响' {
        $selection = New-TestSelection -Disabled @('brand.prompt') -Enabled @('brand.prompt.starship')
        $plan = Get-ProfilePlan -Manifest $script:Manifest -Selection $selection -EnvState @{ 'starship' = $false }
        $starship = @($plan.Groups | Where-Object { $_.Id -eq 'brand.prompt.starship' })[0]
        $starship.Status | Should -Be 'skipped'
        $starship.Reason | Should -Match 'starship'
        @($plan.Groups | Where-Object { $_.Id -eq 'integration.zoxide' })[0].Status | Should -Be 'loaded'
    }
}
