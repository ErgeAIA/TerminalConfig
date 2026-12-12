#Requires -Version 7.0
<#
.SYNOPSIS
  配置情境仪表盘的单测：页面数据必须与 deps.json / groups.json / help.json / EnvCheck 一致。
  设计见 docs/design/config-preview-dashboard.md。
#>
BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
    $script:PreviewModule = Join-Path $script:RepoRoot 'tools\preview\TerminalPreview.psm1'
    $script:DepsPath = Join-Path $script:RepoRoot 'tools\env\deps.json'
    $script:GroupsPath = Join-Path $script:RepoRoot 'tools\profile\groups.json'
    $script:HelpPath = Join-Path $script:RepoRoot 'tools\profile\help.json'

    Import-Module $script:PreviewModule -Force
    $script:Snapshot = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt
    $script:Html = Format-PreviewHtml -Snapshot $script:Snapshot
    $script:PagePath = Join-Path $TestDrive 'config-preview.test.html'
    Set-Content -LiteralPath $script:PagePath -Value $script:Html -Encoding utf8NoBOM

    $script:Deps = Get-Content -LiteralPath $script:DepsPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:Groups = Get-Content -LiteralPath $script:GroupsPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:Help = Get-Content -LiteralPath $script:HelpPath -Raw -Encoding UTF8 | ConvertFrom-Json
}

Describe '页面数据与真源一致' {
    It '依赖项 id、数量与 deps.json 一致' {
        $expected = @($script:Deps.dependencies | ForEach-Object { "$($_.id)" } | Sort-Object)
        $actual = @($script:Snapshot.EnvItems | ForEach-Object { "$($_.Id)" } | Sort-Object)
        $actual.Count | Should -Be $expected.Count
        ($actual -join ',') | Should -Be ($expected -join ',')
    }

    It '必装/可选标记与 deps.json 一致' {
        foreach ($item in @($script:Snapshot.EnvItems)) {
            $dep = @($script:Deps.dependencies | Where-Object { "$($_.id)" -eq "$($item.Id)" })[0]
            [bool]$item.Required | Should -Be ([bool]$dep.required)
        }
    }

    It '分组 id 与 groups.json + help.json 合并结果一致' {
        $expected = @(
            @($script:Groups.groups) + @($script:Help.groups) |
                ForEach-Object { "$($_.id)" } | Sort-Object
        )
        $actual = @($script:Snapshot.Plan.Groups | ForEach-Object { "$($_.Id)" } | Sort-Object)
        ($actual -join ',') | Should -Be ($expected -join ',')
    }

    It '分组状态只允许 loaded / disabled / skipped / failed，且计数与列表相符' {
        $allowed = @('loaded', 'disabled', 'skipped', 'failed')
        foreach ($group in @($script:Snapshot.Plan.Groups)) { "$($group.Status)" | Should -BeIn $allowed }
        $sum = $script:Snapshot.Plan.Counts.loaded + $script:Snapshot.Plan.Counts.disabled + $script:Snapshot.Plan.Counts.skipped + $script:Snapshot.Plan.Counts.failed
        $sum | Should -Be @($script:Snapshot.Plan.Groups).Count
    }

    It '当前主题来自 groups.json 的 brand.prompt 声明' {
        $brand = @($script:Groups.groups | Where-Object { "$($_.id)" -eq 'brand.prompt' })[0]
        $themeItem = @($brand.items | Where-Object { "$($_.type)" -eq 'poshTheme' })[0]
        $expected = [System.IO.Path]::GetFileNameWithoutExtension([System.IO.Path]::GetFileNameWithoutExtension("$($themeItem.theme)"))
        "$($script:Snapshot.Prompt.CurrentTheme)" | Should -Be $expected
        "$($script:Snapshot.Prompt.Engine)" | Should -Be 'oh-my-posh'
    }

    It '稳定投影的 deps / groups / help / palette 数量与真源一致' {
        $stable = Get-PreviewStableProjection -RepoRoot $script:RepoRoot
        @($stable.Data.deps).Count | Should -Be @($script:Deps.dependencies).Count
        @($stable.Data.groups).Count | Should -Be (@($script:Groups.groups).Count + @($script:Help.groups).Count)
        $expectedHelp = 0
        foreach ($doc in @($script:Groups, $script:Help)) {
            foreach ($group in @($doc.groups)) { $expectedHelp += @($group.help | Where-Object { "$($_.type)" -eq 'help' }).Count }
        }
        @($stable.Data.help).Count | Should -Be $expectedHelp
        @($stable.Data.palette).Count | Should -Be 10
        $stable.Hash | Should -Match '^[0-9a-f]{64}$'
    }

    It '五处生效链接都有状态，且状态值合法' {
        @($script:Snapshot.Links).Count | Should -Be 5
        foreach ($link in @($script:Snapshot.Links)) { "$($link.State)" | Should -BeIn @('ok', 'wrong', 'notlink', 'missing') }
    }

    It '启动缓存状态合法，缺失时不谎报新鲜' {
        "$($script:Snapshot.Artifact.State)" | Should -BeIn @('fresh', 'stale', 'missing')
        if ($script:Snapshot.Artifact.State -eq 'missing') { $script:Snapshot.Artifact.Fresh | Should -BeFalse }
    }
}

Describe '页面结构与离线性' {
    It '包含状态、配置、速查、变更、出处五个锚点' {
        $script:Html | Should -Match 'id="status"'
        $script:Html | Should -Match 'id="config"'
        $script:Html | Should -Match 'id="quick"'
        $script:Html | Should -Match 'id="changes"'
        $script:Html | Should -Match 'id="appendix"'
    }

    It '没有外部运行时引用，单文件离线可用' {
        $script:Html | Should -Not -Match '(?i)(?:src|href)\s*=\s*["'']https?://'
        $script:Html | Should -Not -Match '(?i)@import\s+url\(\s*["'']?https?://'
        $script:Html | Should -Not -Match '<script[^>]+src='
    }

    It '页面大小不超过 250 KB' {
        (Get-Item -LiteralPath $script:PagePath).Length | Should -BeLessOrEqual (250KB)
    }

    It '内嵌 snapshot 覆盖全部依赖与分组，且对比度全部通过' {
        $match = [regex]::Match($script:Html, '(?s)<script type="application/json" id="tc-snapshot">(.*?)</script>')
        $match.Success | Should -BeTrue
        $data = $match.Groups[1].Value | ConvertFrom-Json
        @($data.env.items).Count | Should -Be @($script:Snapshot.EnvItems).Count
        @($data.plan.groups).Count | Should -Be @($script:Snapshot.Plan.Groups).Count
        $data.contrast.allPass | Should -BeTrue
        $data.quickCount | Should -Be @($script:Snapshot.Quick).Count
    }

    It '每条待处理动作都有可复制命令或明确的需人工说明' {
        foreach ($action in @($script:Snapshot.Actions)) {
            if ("$($action.Action)" -eq 'Manual') { "$($action.Detail)" | Should -Not -BeNullOrEmpty }
            else { "$($action.Command)" | Should -Not -BeNullOrEmpty }
        }
    }

    It 'Test-PreviewPage 对刚生成的页面通过' {
        $result = Test-PreviewPage -Path $script:PagePath -RepoRoot $script:RepoRoot
        $result.Ok | Should -BeTrue
        @($result.Issues) | Should -BeNullOrEmpty
        $result.Size | Should -BeGreaterThan 50KB
    }

    It 'Test-PreviewPage 能发现页面数据被篡改' {
        $tampered = Join-Path $TestDrive 'tampered.html'
        $text = Get-Content -LiteralPath $script:PagePath -Raw -Encoding UTF8
        $text = $text -replace '"name":"PowerShell 7"', '"name":"PowerShell 7 (tampered)"'
        Set-Content -LiteralPath $tampered -Value $text -Encoding utf8NoBOM
        $result = Test-PreviewPage -Path $tampered -RepoRoot $script:RepoRoot
        $result.Ok | Should -BeFalse
        @($result.Issues | Where-Object { $_ -match '不一致' }).Count | Should -BeGreaterThan 0
    }
}

Describe '颜色与对比度' {
    It '所有前景/背景组合达到 WCAG AA 门槛' {
        $report = Get-PreviewContrastReport -RepoRoot $script:RepoRoot
        @($report).Count | Should -BeGreaterThan 10
        foreach ($row in @($report)) {
            $row.Pass | Should -BeTrue -Because "$($row.Name) 比值 $($row.Ratio):1 应不低于 $($row.Min):1"
            $row.Ratio | Should -BeGreaterOrEqual $row.Min
        }
    }

    It '正文与面板、链接、状态色都有覆盖' {
        $names = (@(Get-PreviewContrastReport -RepoRoot $script:RepoRoot) | ForEach-Object { $_.Name }) -join ' '
        $names | Should -Match 'text / panel'
        $names | Should -Match 'link / panel'
        $names | Should -Match 'ok / panel'
        $names | Should -Match 'danger / panel'
    }
}

Describe '速查内容' {
    It '覆盖 groups.json 中的全部键位、别名、函数与分组' {
        $types = @($script:Snapshot.Quick | Group-Object Type | ForEach-Object { $_.Name })
        foreach ($expected in @('key', 'alias', 'cmd', 'help', 'group', 'wez')) { $types | Should -Contain $expected }
        $keyCount = @($script:Snapshot.Plan.Groups | ForEach-Object { @($_.Group.items | Where-Object { "$($_.type)" -eq 'psreadline' }) }).Count
        @($script:Snapshot.Quick | Where-Object { $_.Type -eq 'key' }).Count | Should -Be $keyCount
    }

    It '每条速查项都有可复制文本' {
        foreach ($item in @($script:Snapshot.Quick)) { "$($item.Copy)" | Should -Not -BeNullOrEmpty }
    }
}

