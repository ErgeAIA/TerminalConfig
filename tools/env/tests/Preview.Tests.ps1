#Requires -Version 7.0
<#
.SYNOPSIS
  配置情境仪表盘的单测：页面数据必须与 deps.json / groups.json / help.json / EnvCheck 一致。
  覆盖复审阻断项：无 WingetId 的 action、git 不可用、稳定投影覆盖 items/主题/模板、
  主题期望不依赖本机工具、JSON 注入、HTML 转义、WezTerm 解析与边界分支。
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

    function New-FakeSnapshot {
        param([object[]]$PlanGroups, [string]$SelectionSource = 'local')
        $counts = [pscustomobject]@{ loaded = 0; disabled = 0; skipped = 0; failed = 0 }
        foreach ($group in @($PlanGroups)) {
            if ($counts.PSObject.Properties["$($group.Status)"]) { $counts."$($group.Status)"++ }
        }
        $plan = [pscustomobject]@{
            Counts          = $counts
            SelectionSource = $SelectionSource
            Warning         = ''
            Groups          = @($PlanGroups)
        }
        $snapshot = $script:Snapshot | Select-Object *
        $snapshot.Plan = $plan
        $snapshot.Actions = @()
        return $snapshot
    }
}

Describe '页面数据与真源一致' {
    It '依赖项 id、数量与 deps.json 一致' {
        if (-not $script:Snapshot.Env.Available) { Set-ItResult -Skipped -Because 'EnvCheck 不可用'; return }
        $expected = @($script:Deps.dependencies | ForEach-Object { "$($_.id)" } | Sort-Object)
        $actual = @($script:Snapshot.EnvItems | ForEach-Object { "$($_.Id)" } | Sort-Object)
        $actual.Count | Should -Be $expected.Count
        ($actual -join ',') | Should -Be ($expected -join ',')
    }

    It '必装/可选标记与 deps.json 一致' {
        if (-not $script:Snapshot.Env.Available) { Set-ItResult -Skipped -Because 'EnvCheck 不可用'; return }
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

    It '当前主题期望由 Plan 状态与清单推导，不依赖本机 oh-my-posh' {
        $brand = @($script:Snapshot.Plan.Groups | Where-Object { "$($_.Id)" -eq 'brand.prompt' })[0]
        $starship = @($script:Snapshot.Plan.Groups | Where-Object { "$($_.Id)" -eq 'brand.prompt.starship' })[0]
        $brandDoc = @($script:Groups.groups | Where-Object { "$($_.id)" -eq 'brand.prompt' })[0]
        $themeItem = @($brandDoc.items | Where-Object { "$($_.type)" -eq 'poshTheme' })[0]
        $expected = [System.IO.Path]::GetFileNameWithoutExtension([System.IO.Path]::GetFileNameWithoutExtension("$($themeItem.theme)"))
        # 主题与文件由清单决定；引擎是否装好只影响 Engine / EngineMissing。
        if ($starship -and "$($starship.Status)" -eq 'loaded') {
            "$($script:Snapshot.Prompt.Engine)" | Should -Be 'starship'
        }
        elseif ($brand -and "$($brand.Status)" -in @('loaded', 'skipped')) {
            "$($script:Snapshot.Prompt.CurrentTheme)" | Should -Be $expected
            "$($script:Snapshot.Prompt.CurrentFile)" | Should -Be "PowerShell/themes/$expected.omp.json"
            "$($script:Snapshot.Prompt.CurrentCommand)" | Should -Be "erge profile theme $expected"
            if ("$($brand.Status)" -eq 'loaded') {
                "$($script:Snapshot.Prompt.Engine)" | Should -Be 'oh-my-posh'
                [bool]$script:Snapshot.Prompt.EngineMissing | Should -BeFalse
            }
            else {
                "$($script:Snapshot.Prompt.Engine)" | Should -Be 'none'
                [bool]$script:Snapshot.Prompt.EngineMissing | Should -BeTrue
            }
        }
        else {
            # brand.prompt 被用户关闭或清单缺失时才没有当前主题。
            "$($script:Snapshot.Prompt.Engine)" | Should -Be 'none'
            "$($script:Snapshot.Prompt.CurrentTheme)" | Should -Be 'unknown'
        }
    }

    It '主题引擎选择是纯逻辑：loaded / skipped / disabled 三种分支' {
        $themeItem = [pscustomobject]@{ type = 'poshTheme'; theme = 'themes/unicorn.omp.json' }
        $loadedPlan = [pscustomobject]@{ Groups = @(
                [pscustomobject]@{ Id = 'brand.prompt'; Status = 'loaded'; Reason = ''; Group = [pscustomobject]@{ items = @($themeItem) } }
                [pscustomobject]@{ Id = 'brand.prompt.starship'; Status = 'disabled'; Reason = ''; Group = [pscustomobject]@{ items = @() } }
            ) }
        $loaded = Get-PreviewThemeSet -RepoRoot $script:RepoRoot -Plan $loadedPlan -RenderPrompt $false
        $loaded.Engine | Should -Be 'oh-my-posh'
        $loaded.CurrentTheme | Should -Be 'unicorn'
        $loaded.EngineMissing | Should -BeFalse
        $loaded.ThemeConfigured | Should -BeTrue

        $skippedPlan = [pscustomobject]@{ Groups = @(
                [pscustomobject]@{ Id = 'brand.prompt'; Status = 'skipped'; Reason = '缺少依赖：oh-my-posh'; Group = [pscustomobject]@{ items = @($themeItem) } }
                [pscustomobject]@{ Id = 'brand.prompt.starship'; Status = 'disabled'; Reason = ''; Group = [pscustomobject]@{ items = @() } }
            ) }
        $skipped = Get-PreviewThemeSet -RepoRoot $script:RepoRoot -Plan $skippedPlan -RenderPrompt $false
        $skipped.Engine | Should -Be 'none'
        $skipped.EngineMissing | Should -BeTrue
        $skipped.ThemeConfigured | Should -BeTrue
        $skipped.CurrentTheme | Should -Be 'unicorn'
        $skipped.CurrentFile | Should -Be 'PowerShell/themes/unicorn.omp.json'
        $skipped.CurrentCommand | Should -Be 'erge profile theme unicorn'
        @($skipped.Themes | Where-Object { $_.Current }).Count | Should -Be 1

        $disabledPlan = [pscustomobject]@{ Groups = @(
                [pscustomobject]@{ Id = 'brand.prompt'; Status = 'disabled'; Reason = '用户在 profile.local.json 中关闭'; Group = [pscustomobject]@{ items = @($themeItem) } }
                [pscustomobject]@{ Id = 'brand.prompt.starship'; Status = 'disabled'; Reason = ''; Group = [pscustomobject]@{ items = @() } }
            ) }
        $off = Get-PreviewThemeSet -RepoRoot $script:RepoRoot -Plan $disabledPlan -RenderPrompt $false
        $off.Engine | Should -Be 'none'
        $off.EngineMissing | Should -BeFalse
        $off.ThemeConfigured | Should -BeFalse
        $off.CurrentTheme | Should -Be 'unknown'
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
        @($stable.Data.Keys) | Should -Contain 'templateHash'
        @($stable.Data.Keys) | Should -Contain 'pageTheme'
        $stable.Data.schemaVersion | Should -Be 5
        $stable.Data.shareMode | Should -BeFalse
        $stable.Data.pageTheme.file | Should -Be 'tools/preview/erge-theme.json'
        $stable.Data.pageTheme.hash | Should -Match '^[0-9a-f]{64}$'
        @($stable.Data.themeFiles).Count | Should -Be (@(Get-ChildItem (Join-Path $script:RepoRoot 'PowerShell\themes') -Filter '*.omp.json').Count + $(if (Test-Path (Join-Path $script:RepoRoot 'PowerShell\erge-cyberpunk.omp.json')) { 1 } else { 0 }))
    }

    It '稳定投影区分本机版与分享版（-Share），避免两版互相判一致' {
        $local = Get-PreviewStableProjection -RepoRoot $script:RepoRoot
        $share = Get-PreviewStableProjection -RepoRoot $script:RepoRoot -Share
        $local.Data.shareMode | Should -BeFalse
        $share.Data.shareMode | Should -BeTrue
        $share.Hash | Should -Not -Be $local.Hash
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

Describe '复审阻断项：C1 无 WingetId 的 action' {
    It 'Install 缺少 WingetId 属性时不抛，并从 Detail 还原命令' {
        $actions = @([pscustomobject]@{ Id = 'fzf'; Name = 'fzf'; Required = $true; Action = 'Install'; Detail = 'winget install --id junegunn.fzf --exact' })
        { ConvertTo-PreviewActionList -EnvActions $actions -EnvItems @() } | Should -Not -Throw
        $result = @(ConvertTo-PreviewActionList -EnvActions $actions -EnvItems @())
        $result[0].Command | Should -Match 'winget install --id junegunn.fzf'
    }

    It 'Install 从 EnvItems 按 id 回查 WingetId' {
        $actions = @([pscustomobject]@{ Id = 'fzf'; Name = 'fzf'; Required = $true; Action = 'Install'; Detail = '安装 fzf' })
        $items = @([pscustomobject]@{ Id = 'fzf'; WingetId = 'junegunn.fzf'; State = 'Missing' })
        $result = @(ConvertTo-PreviewActionList -EnvActions $actions -EnvItems $items)
        $result[0].Command | Should -Be 'winget install --id junegunn.fzf --exact --source winget'
    }

    It '既无 WingetId 也无命令 Detail 时返回空命令而不抛' {
        $actions = @([pscustomobject]@{ Id = 'x'; Name = 'x'; Action = 'Install'; Detail = '' })
        $result = @(ConvertTo-PreviewActionList -EnvActions $actions -EnvItems @())
        $result[0].Command | Should -Be ''
    }

    It '快照在只有 Install 动作（无 WingetId 属性）时也不抛，模拟 CI 分支' {
        $data = [pscustomobject]@{
            environment = [pscustomobject]@{ GeneratedAt = (Get-Date).ToString('o') }
            items       = @([pscustomobject]@{ Id = 'fzf'; Name = 'fzf'; Purpose = '模糊搜索'; Required = $true; State = 'Missing'; Detected = ''; Expected = 'fzf'; Detail = ''; WingetId = 'junegunn.fzf' })
            plan        = [pscustomobject]@{ Actions = @([pscustomobject]@{ Id = 'fzf'; Name = 'fzf'; Required = $true; Action = 'Install'; Detail = '安装 fzf' }) }
        }
        $override = [pscustomobject]@{ Available = $true; ExitCode = 1; Data = $data; Error = '' }
        $snap = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt -EnvCheckOverride $override
        # 干净 runner 上 WezTerm live 链接缺失，快照会额外追加 wezterm-links 修复动作；
        # 本用例只验证 EnvCheck 的 Install 动作，按 id 取，避免绑定本机链接状态。
        $install = @($snap.Actions | Where-Object { $_.Id -eq 'fzf' })
        $install.Count | Should -Be 1
        "$($install[0].Command)" | Should -Be 'winget install --id junegunn.fzf --exact --source winget'
        { Format-PreviewHtml -Snapshot $snap } | Should -Not -Throw
    }
}

Describe '复审阻断项：I1 git 不可用' {
    It '非仓库目录返回 Available=False 且不谎报干净' {
        $temp = Join-Path $TestDrive 'not-a-repo'
        New-Item -ItemType Directory -Path $temp -Force | Out-Null
        $git = Get-PreviewGit -RepoRoot $temp
        $git.Available | Should -BeFalse
        $git.Short | Should -Be '未检测'
        $git.Head | Should -Be ''
    }

    It '真实仓库返回 Available=True 且 HEAD 非空' {
        $git = Get-PreviewGit -RepoRoot $script:RepoRoot
        $git.Available | Should -BeTrue
        $git.Head | Should -Not -BeNullOrEmpty
    }
}

Describe '复审阻断项：I2 稳定投影覆盖真实漂移' {
    It '改变 groups.items 会改变稳定投影哈希' {
        $base = Get-PreviewStableProjection -RepoRoot $script:RepoRoot
        $altGroups = Join-Path $TestDrive 'groups-alt.json'
        $raw = Get-Content -LiteralPath $script:GroupsPath -Raw -Encoding UTF8
        $raw = $raw -replace '"chord"\s*:\s*"Tab"', '"chord": "TabChanged"'
        Set-Content -LiteralPath $altGroups -Value $raw -Encoding utf8NoBOM
        $alt = Get-PreviewStableProjection -RepoRoot $script:RepoRoot -GroupsPath $altGroups
        $alt.Hash | Should -Not -Be $base.Hash
    }

    It '改变主题文件内容会改变稳定投影哈希' {
        $base = Get-PreviewStableProjection -RepoRoot $script:RepoRoot
        $themeDir = Join-Path $TestDrive 'themes-alt'
        New-Item -ItemType Directory -Path $themeDir -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $script:RepoRoot 'PowerShell\themes\unicorn.omp.json') -Destination (Join-Path $themeDir 'unicorn.omp.json')
        Add-Content -LiteralPath (Join-Path $themeDir 'unicorn.omp.json') -Value ' '
        $alt = Get-PreviewStableProjection -RepoRoot $script:RepoRoot -ThemesDir $themeDir
        $alt.Hash | Should -Not -Be $base.Hash
    }

    It '改变模板内容会改变稳定投影哈希' {
        $base = Get-PreviewStableProjection -RepoRoot $script:RepoRoot
        $template = Join-Path $TestDrive 'preview-alt.html'
        Copy-Item -LiteralPath (Join-Path $script:RepoRoot 'tools\preview\preview.template.html') -Destination $template
        Add-Content -LiteralPath $template -Value '<!-- changed -->'
        $alt = Get-PreviewStableProjection -RepoRoot $script:RepoRoot -TemplatePath $template
        $alt.Hash | Should -Not -Be $base.Hash
    }

    It '改变页面主题数据会改变稳定投影哈希' {
        $base = Get-PreviewStableProjection -RepoRoot $script:RepoRoot
        $themePath = Join-Path $TestDrive 'erge-theme-alt.json'
        $raw = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'tools\preview\erge-theme.json') -Raw -Encoding UTF8
        $raw = $raw -replace '"accent": "#F2570F"', '"accent": "#F2570E"'
        Set-Content -LiteralPath $themePath -Value $raw -Encoding utf8NoBOM
        $alt = Get-PreviewStableProjection -RepoRoot $script:RepoRoot -PageThemePath $themePath
        $alt.Hash | Should -Not -Be $base.Hash
    }

    It '改变工具文案会改变稳定投影哈希' {
        $base = Get-PreviewStableProjection -RepoRoot $script:RepoRoot
        $depsPath = Join-Path $TestDrive 'deps-alt.json'
        $raw = Get-Content -LiteralPath $script:DepsPath -Raw -Encoding UTF8
        $raw = $raw -replace '"summary": "PowerShell 7 是仓库所有 \.ps1 脚本与配置的运行宿主。"', '"summary": "PowerShell 7 是仓库所有 .ps1 脚本与配置的运行宿主（changed）。"'
        Set-Content -LiteralPath $depsPath -Value $raw -Encoding utf8NoBOM
        $alt = Get-PreviewStableProjection -RepoRoot $script:RepoRoot -DepsPath $depsPath
        $alt.Hash | Should -Not -Be $base.Hash
    }

    It '文件哈希对检出换行不敏感：LF / CRLF 同值，内容变化仍变' {
        $lfPath = Join-Path $TestDrive 'eol-lf.json'
        $crlfPath = Join-Path $TestDrive 'eol-crlf.json'
        [System.IO.File]::WriteAllText($lfPath, "{`n  `"a`": 1`n}`n", [System.Text.UTF8Encoding]::new($false))
        [System.IO.File]::WriteAllText($crlfPath, "{`r`n  `"a`": 1`r`n}`r`n", [System.Text.UTF8Encoding]::new($false))
        Get-PreviewFileHash -Path $lfPath | Should -Be (Get-PreviewFileHash -Path $crlfPath)

        [System.IO.File]::AppendAllText($crlfPath, ' ')
        Get-PreviewFileHash -Path $lfPath | Should -Not -Be (Get-PreviewFileHash -Path $crlfPath)
    }
}

Describe '复审阻断项：I3 本机快照标注' {
    It '页面与分组区明确标注本机生成时快照，不承诺其他机器一致' {
        $script:Html | Should -Match '本机生成时快照'
        $script:Html | Should -Match 'profile\.local\.json 不入库'
        $script:Html | Should -Match '本机生成时 · EnvCheck'
    }
}

Describe '页面主题：夜灯 / 晨光' {
    It '默认夜灯，两套主题都有完整的语义令牌' {
        $theme = Get-PreviewThemeTokenSet -RepoRoot $script:RepoRoot
        $theme.Default | Should -Be 'dark'
        @($theme.Themes.Keys) | Should -Be @('dark', 'light')
        $theme.Themes['dark'].Label | Should -Be '夜灯'
        $theme.Themes['light'].Label | Should -Be '晨光'
        $required = @('bg', 'bg-surface', 'bg-surface-2', 'card', 'text', 'text-muted', 'text-dim', 'border', 'hairline', 'accent', 'accent-hover', 'accent-foreground', 'focus', 'ok', 'warn', 'danger', 'info')
        foreach ($id in @('dark', 'light')) {
            foreach ($name in $required) { $theme.Themes[$id].Tokens.Contains($name) | Should -BeTrue -Because "$id 缺少 $name" }
        }
    }

    It '深底状态色使用主题 on-dark 派生，浅底使用基础色' {
        $theme = Get-PreviewThemeTokenSet -RepoRoot $script:RepoRoot
        $theme.Themes['dark'].StatusMode | Should -Be 'on-dark'
        $theme.Themes['light'].StatusMode | Should -Be 'base'
        # 夜灯：ok #257552 80% + 白 20% = #519175；warn #8A6410 82% + 白 18% = #9F803B
        $theme.Themes['dark'].Tokens['ok'] | Should -Be 'rgb(81,145,117)'
        $theme.Themes['dark'].Tokens['warn'] | Should -Be 'rgb(159,128,59)'
        $theme.Themes['dark'].Tokens['danger'] | Should -Be 'rgb(207,100,92)'
        $theme.Themes['dark'].Tokens['info'] | Should -Be 'rgb(116,128,202)'
        # 晨光：直接使用主题基础状态色
        $theme.Themes['light'].Tokens['ok'] | Should -Be 'rgb(37,117,82)'
        $theme.Themes['light'].Tokens['warn'] | Should -Be 'rgb(138,100,16)'
        $theme.Themes['light'].Tokens['danger'] | Should -Be 'rgb(194,56,46)'
        $theme.Themes['light'].Tokens['info'] | Should -Be 'rgb(67,83,184)'
    }

    It '两套主题都渲染出变量块、切换按钮与持久化键' {
        $script:Html | Should -Match 'html\[data-theme="light"\]\{'
        $script:Html | Should -Match ':root\{color-scheme:dark;'
        $script:Html | Should -Match 'data-page-theme="dark"[^>]*aria-pressed="true"'
        $script:Html | Should -Match 'data-page-theme="light"[^>]*aria-pressed="false"'
        $script:Html | Should -Match "tc-preview-theme"
        $script:Html | Should -Match '页面主题'
    }

    It 'tc-snapshot 记录两套主题的对比度结果' {
        $snapshot = [regex]::Match($script:Html, '(?s)<script type="application/json" id="tc-snapshot">(.*?)</script>')
        $snapshot.Success | Should -BeTrue
        $data = $snapshot.Groups[1].Value | ConvertFrom-Json
        $data.contrast.allPass | Should -BeTrue
        $data.contrast.default | Should -Be 'dark'
        $data.contrast.themes.dark.allPass | Should -BeTrue
        $data.contrast.themes.light.allPass | Should -BeTrue
        $data.contrast.themes.dark.min | Should -BeGreaterOrEqual 3.0
        $data.contrast.themes.light.min | Should -BeGreaterOrEqual 3.0
    }
}

Describe '主题预览与主题文件联动' {
    It '主题 pill 来自 PowerShell/themes/*.omp.json 真源，带真实路径与切换命令' {
        $expected = @(
            Get-ChildItem -LiteralPath (Join-Path $script:RepoRoot 'PowerShell\themes') -Filter '*.omp.json' -File |
                Sort-Object Name | ForEach-Object { $_.BaseName -replace '\.omp$', '' }
        )
        $actual = @($script:Snapshot.Prompt.Themes | ForEach-Object { "$($_.Name)" })
        ($actual -join ',') | Should -Be ($expected -join ',')
        foreach ($theme in @($script:Snapshot.Prompt.Themes)) {
            "$($theme.File)" | Should -Be "PowerShell/themes/$($theme.Name).omp.json"
            "$($theme.Command)" | Should -Be "erge profile theme $($theme.Name)"
            "$($theme.Path)" | Should -Exist
        }
    }

    It '当前主题、主题文件与切换命令都从 groups.json 当前选择推导' {
        $brandDoc = @($script:Groups.groups | Where-Object { "$($_.id)" -eq 'brand.prompt' })[0]
        $themeItem = @($brandDoc.items | Where-Object { "$($_.type)" -eq 'poshTheme' })[0]
        $expectedId = [System.IO.Path]::GetFileNameWithoutExtension([System.IO.Path]::GetFileNameWithoutExtension("$($themeItem.theme)"))
        "$($script:Snapshot.Prompt.CurrentTheme)" | Should -Be $expectedId
        "$($script:Snapshot.Prompt.CurrentFile)" | Should -Be "PowerShell/themes/$expectedId.omp.json"
        "$($script:Snapshot.Prompt.CurrentCommand)" | Should -Be "erge profile theme $expectedId"
    }

    It '页面主题区带主题文件标签、预览态、返回当前与可复制切换命令' {
        $script:Html | Should -Match '<code id="themeFileLbl">PowerShell/themes/[^<]+\.omp\.json</code>'
        $script:Html | Should -Match 'id="themePreviewState"[^>]*hidden'
        $script:Html | Should -Match 'id="previewThemeLbl"'
        $script:Html | Should -Match 'id="themeResetBtn"[^>]*>返回当前</button>'
        $script:Html | Should -Match 'id="themeCmdText">erge profile theme '
        $script:Html | Should -Match 'id="themeCmdCopy"[^>]*data-copy="erge profile theme '
        $script:Html | Should -Match 'erge profile theme &lt;id&gt;'
    }

    It '主题 pill 带真实文件路径、切换命令与当前标记' {
        # -SkipPrompt 时没有可渲染的主题 HTML，用带 Html 的假快照单独验证 pill 结构。
        $fake = $script:Snapshot | Select-Object *
        $prompt = $script:Snapshot.Prompt | Select-Object *
        $prompt.Themes = @($script:Snapshot.Prompt.Themes | ForEach-Object {
                $copy = $_ | Select-Object *
                $copy.Html = 'x'
                $copy
            })
        $fake.Prompt = $prompt
        $panel = Format-PreviewThemePanelHtml -Snapshot $fake
        $panel | Should -Match 'data-file="PowerShell/themes/[^"]+\.omp\.json"'
        $panel | Should -Match 'data-command="erge profile theme [^"]+"'
        $panel | Should -Match 'data-current="true"'
        $panel | Should -Match 'class="theme-pill is-current"'
    }

    It '引擎缺失（-SkipPrompt 等价）时页面仍显示清单主题、文件与完整交互结构（回归）' {
        $themeItem = [pscustomobject]@{ type = 'poshTheme'; theme = 'themes/unicorn.omp.json' }
        $skippedPlan = [pscustomobject]@{ Groups = @(
                [pscustomobject]@{ Id = 'brand.prompt'; Status = 'skipped'; Reason = '缺少依赖：oh-my-posh'; Group = [pscustomobject]@{ items = @($themeItem) } }
                [pscustomobject]@{ Id = 'brand.prompt.starship'; Status = 'disabled'; Reason = ''; Group = [pscustomobject]@{ items = @() } }
            ) }
        $prompt = Get-PreviewThemeSet -RepoRoot $script:RepoRoot -Plan $skippedPlan -RenderPrompt $false
        $prompt.Engine | Should -Be 'none'
        $prompt.EngineMissing | Should -BeTrue
        $prompt.CurrentTheme | Should -Be 'unicorn'
        $prompt.CurrentFile | Should -Be 'PowerShell/themes/unicorn.omp.json'
        $prompt.CurrentCommand | Should -Be 'erge profile theme unicorn'

        $fake = $script:Snapshot | Select-Object *
        # 不注入主题 HTML：引擎缺失时 pill 仍应从主题清单渲染出来。
        $fake.Prompt = $prompt
        $panel = Format-PreviewThemePanelHtml -Snapshot $fake

        $panel | Should -Match '当前引擎</span><strong>引擎缺失（未生效）</strong>'
        $panel | Should -Match 'id="curThemeLbl">已配置：unicorn &#183; 引擎缺失未生效</strong>'
        $panel | Should -Match '<code id="themeFileLbl">PowerShell/themes/unicorn\.omp\.json</code>'
        $panel | Should -Match 'id="themeCmdText">erge profile theme unicorn</code>'
        $panel | Should -Match 'id="themeCmdCopy"[^>]*data-copy="erge profile theme unicorn"'
        $panel | Should -Match 'id="themePreviewState"[^>]*hidden'
        $panel | Should -Match 'id="previewThemeLbl"'
        $panel | Should -Match 'id="themeResetBtn"[^>]*>返回当前</button>'
        $panel | Should -Match 'class="theme-pills"'
        $panel | Should -Match 'data-file="PowerShell/themes/unicorn\.omp\.json"'
        $panel | Should -Match 'data-command="erge profile theme unicorn"'
        $panel | Should -Match 'data-current="true"'
        $panel | Should -Match 'class="theme-pill is-current"'
        $panel | Should -Match 'data-current="false"'
        $panel | Should -Match '主题截图预览不可用'
        $panel | Should -Not -Match 'class="theme-preview"'
    }

    It '预览只改预览态，不再改写「当前主题」标签（回归）' {
        $template = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'tools\preview\preview.template.html') -Raw
        $template | Should -Match 'previewThemeLbl'
        $template | Should -Match 'themeResetBtn'
        $template | Should -Not -Match "getElementById\('curThemeLbl'\)[\s\S]{0,80}textContent\s*="
    }
}

Describe '工具章节与 deps.json 契约' {
    It '每个依赖都有 summary / why / usage / install 字段' {
        foreach ($dep in @($script:Deps.dependencies)) {
            "$($dep.id)" | Should -Not -BeNullOrEmpty
            "$($dep.summary)" | Should -Not -BeNullOrEmpty -Because "$($dep.id) 缺少 summary"
            @($dep.why).Count | Should -BeIn @(2, 3) -Because "$($dep.id) 的 why 应为 2–3 条"
            @($dep.usage).Count | Should -BeIn @(3, 4, 5) -Because "$($dep.id) 的 usage 应为 3–5 条"
            foreach ($line in @($dep.why)) { "$line" | Should -Not -BeNullOrEmpty }
            foreach ($usage in @($dep.usage)) {
                "$($usage.command)" | Should -Not -BeNullOrEmpty -Because "$($dep.id) 有 usage 缺少 command"
                "$($usage.desc)" | Should -Not -BeNullOrEmpty -Because "$($dep.id) 有 usage 缺少 desc"
            }
            "$($dep.install)" | Should -Not -BeNullOrEmpty -Because "$($dep.id) 缺少 install"
        }
    }

    It '工具列表覆盖 deps.json 全部依赖，状态取自 EnvCheck' {
        @($script:Snapshot.Tools).Count | Should -Be @($script:Deps.dependencies).Count
        $ids = @($script:Snapshot.Tools | ForEach-Object { $_.Id } | Sort-Object)
        $expected = @($script:Deps.dependencies | ForEach-Object { "$($_.id)" } | Sort-Object)
        ($ids -join ',') | Should -Be ($expected -join ',')
        foreach ($tool in @($script:Snapshot.Tools)) {
            $envItem = @($script:Snapshot.EnvItems | Where-Object { "$($_.Id)" -eq "$($tool.Id)" })[0]
            if ($envItem) { "$($tool.State)" | Should -Be "$($envItem.State)" }
            else { "$($tool.State)" | Should -Be 'Unknown' }
        }
    }

    It '工具章节默认折叠，标题为工具名，命令可复制' {
        $script:Html | Should -Match 'id="tools"'
        $script:Html | Should -Match 'id="tool-pwsh"'
        $script:Html | Should -Match '<details class="tool-block"'
        $script:Html | Should -Not -Match '<details class="tool-block"[^>]*\sopen'
        $script:Html | Should -Match '<summary><h3>PowerShell 7</h3>'
        $script:Html | Should -Match 'data-copy="pwsh -NoProfile -File tools\\Invoke-EnvCheck\.ps1"'
        $script:Html | Should -Match 'data-copy="winget install --id Microsoft\.PowerShell --exact"'
        $script:Html | Should -Match 'class="copy"'
    }

    It '工具名与用途进入快速搜索，新增 tool 分类' {
        $toolRows = @($script:Snapshot.Quick | Where-Object { $_.Type -eq 'tool' })
        $toolRows.Count | Should -Be @($script:Deps.dependencies).Count
        foreach ($dep in @($script:Deps.dependencies)) {
            $row = @($toolRows | Where-Object { $_.Meta -eq "$($dep.id)" })[0]
            $row | Should -Not -BeNullOrEmpty
            "$($row.Search)" | Should -Match ([regex]::Escape("$($dep.name)"))
            "$($row.Search)" | Should -Match ([regex]::Escape("$($dep.summary)"))
            "$($row.Copy)" | Should -Be "$($dep.install)"
        }
        $script:Html | Should -Match 'data-filter="tool"'
        $script:Html | Should -Match 'data-type="tool"'
    }

    It 'tc-snapshot 记录全部工具与状态' {
        $snapshot = [regex]::Match($script:Html, '(?s)<script type="application/json" id="tc-snapshot">(.*?)</script>')
        $snapshot.Success | Should -BeTrue
        $data = $snapshot.Groups[1].Value | ConvertFrom-Json
        @($data.tools).Count | Should -Be @($script:Deps.dependencies).Count
        foreach ($tool in @($data.tools)) { "$($tool.state)" | Should -Not -BeNullOrEmpty }
    }

    It '动作卡与工具说明互相引用' {
        $fake = New-FakeSnapshot -PlanGroups @()
        $fake.Actions = @([pscustomobject]@{ Id = 'pwsh'; Name = 'PowerShell 7'; Action = 'Install'; Detail = '安装 PowerShell 7'; Command = 'winget install --id Microsoft.PowerShell --exact'; Source = 'test' })
        $html = Format-PreviewHtml -Snapshot $fake
        $html | Should -Match 'href="#tool-pwsh"'
        $html | Should -Match '查看工具说明'
    }
}

Describe '页面结构与离线性' {
    It '包含状态、配置、速查、变更、出处五个锚点' {
        foreach ($anchor in @('status', 'config', 'quick', 'changes', 'appendix')) {
            $script:Html | Should -Match ('id="' + [regex]::Escape($anchor) + '"')
        }
    }

    It 'WezTerm 全量键位附录存在' {
        $script:Html | Should -Match 'id="appendix-wezterm"'
        $script:Html | Should -Match 'bindings\.lua:'
    }

    It '没有外部运行时引用，单文件离线可用（允许 <a href> 出站导航）' {
        $resourceScan = [regex]::Replace($script:Html, '(?is)<a\b[^>]*>', '<a>')
        $resourceScan | Should -Not -Match '(?i)(?:src|href)\s*=\s*["'']https?://'
        $script:Html | Should -Not -Match '(?i)@import\s+url\(\s*["'']?https?://'
        $script:Html | Should -Not -Match '<script[^>]+src='
    }

    It '眉标署名带 B 站外链：新标签打开、rel 安全、中文名不跟 2px 字距' {
        $script:Html | Should -Match '<a href="https://space\.bilibili\.com/67221461" target="_blank" rel="noopener noreferrer">B站·宝藏二哥AIA</a>'
        $script:Html | Should -Match 'B站·宝藏二哥AIA</a> · TERMINALCONFIG'
        $templatePath = Join-Path $script:RepoRoot 'tools\preview\preview.template.html'
        $template = Get-Content -LiteralPath $templatePath -Raw
        $template | Should -Match '\.eyebrow a\{color:inherit;text-decoration:none;letter-spacing:normal\}'
    }

    It '眉标 GitHub 链接：14px 内联 SVG、版本与 Star 同组、安全外链、无外链图片或脚本' {
        $script:Html | Should -Match '<span class="eyebrow-gh">· <a class="gh-link" href="https://github\.com/ErgeAIA/TerminalConfig" target="_blank" rel="noopener noreferrer" aria-label="[^"]*Star[^"]*">'
        $script:Html | Should -Match '<svg viewBox="0 0 16 16" width="14" height="14" aria-hidden="true" focusable="false" fill="currentColor">'
        $script:Html | Should -Match 'GitHub v\d+\.\d+\.\d+ · Star 一下</a>'
        $script:Html | Should -Match 'TERMINALCONFIG <span class="eyebrow-gh">'
        $script:Html | Should -Not -Match '(?i)<img\b'
        $script:Html | Should -Not -Match '(?i)<script[^>]+src='
        $script:Html | Should -Not -Match '(?i)shields\.io'
        $templatePath = Join-Path $script:RepoRoot 'tools\preview\preview.template.html'
        $template = Get-Content -LiteralPath $templatePath -Raw
        # 14px 图标与文字垂直居中；默认无下划线、hover/focus 整段下划线沿用眉标链接规则
        $template | Should -Match '\.eyebrow \.gh-link svg\{width:14px;height:14px;vertical-align:middle'
        $template | Should -Match '\.eyebrow a:hover,\.eyebrow a:focus-visible\{text-decoration:underline'
        $template | Should -Match '\.eyebrow a\{color:inherit;text-decoration:none;letter-spacing:normal\}'
        # 「· GitHub vX.Y.Z · Star 一下」作为一组不拆散
        $template | Should -Match '\.eyebrow-gh\{white-space:nowrap\}'
        $template | Should -Match '\.eyebrow \.gh-link\{white-space:nowrap\}'
    }

    It 'hero-controls 只保留主题切换，repo 链接位于眉标行末' {
        $script:Html | Should -Match '(?s)<div class="hero-controls">\s*<div class="theme-switch"[^>]*>.*?</div>\s*</div>\s*<span id="theme-live"'
        $heroControls = [regex]::Match($script:Html, '(?s)<div class="hero-controls">(.*?)</div>\s*</div>\s*<span id="theme-live"').Groups[1].Value
        $heroControls | Should -Not -Match 'github\.com|gh-link|GitHub'
        $script:Html | Should -Not -Match 'class="gh-badge"'
        $script:Html | Should -Not -Match 'class="gh-version"'
        $script:Html | Should -Not -Match '(?s)<div class="hero-side">\s*<a class="gh-'
        $templatePath = Join-Path $script:RepoRoot 'tools\preview\preview.template.html'
        $template = Get-Content -LiteralPath $templatePath -Raw
        $template | Should -Match '\.hero-controls\{display:flex;align-items:center;justify-content:flex-start;gap:22px'
        $template | Should -Not -Match '\.gh-badge'
        $template | Should -Not -Match '\.gh-version'
        $template | Should -Not -Match '\.hero-meta'
    }

    It '导航前通栏标注生成时快照，并给出首次使用终端命令' {
        $script:Html | Should -Match '生成时快照 · 数据来自生成者机器'
        $script:Html | Should -Match '若你不是生成者，请以本机为准并重新生成'
        # 不再断言「非你的机器」；历史 CHANGELOG 条目仍可能保留旧措辞，这里只校验快照条本身。
        $snapshotBar = [regex]::Match($script:Html, '(?s)<aside class="snapshot-bar".*?</aside>').Value
        $snapshotBar | Should -Not -Match '非你的机器'
        # 位于 hero 与导航之间，单条通栏；hero 右栏不再重复
        $script:Html | Should -Match '(?s)</header>\s*<aside class="snapshot-bar" aria-label="生成者机器快照">.*?</aside>\s*<nav class="jump"'
        $heroSide = [regex]::Match($script:Html, '(?s)<div class="hero-side">(.*?)</div>\s*</header>').Groups[1].Value
        $heroSide | Should -Not -Match 'snapshot'
        ([regex]::Matches($script:Html, 'class="snapshot-flag"')).Count | Should -Be 1
        ([regex]::Matches($script:Html, 'class="snapshot-sub"')).Count | Should -Be 1
        # 说明行在内容列内（flag + sub 同一行，窄屏可换行），下面是通栏终端面板
        $snapshotBar | Should -Match '(?s)<div class="snapshot-copy">\s*<p class="snapshot-flag">生成时快照 · 数据来自生成者机器</p>\s*<p class="snapshot-sub">[^<]*不检测打开者的终端[^<]*</p>\s*</div>'
        $snapshotBar | Should -Match 'class="term-panel"'
        $snapshotBar | Should -Match '<span class="term-title">首次使用 · 三步走</span>'
        # 三步固定顺序：只读检测 → 安装/修复 → 生成本页；每步一行命令 + 一行预期结果
        ([regex]::Matches($snapshotBar, 'class="term-line"')).Count | Should -Be 3
        ([regex]::Matches($snapshotBar, 'class="term-prompt" aria-hidden="true">\$</span>')).Count | Should -Be 3
        ([regex]::Matches($snapshotBar, 'class="term-result"')).Count | Should -Be 3
        $snapshotBar | Should -Match '<code>pwsh -NoProfile -File tools\\Invoke-EnvCheck\.ps1</code>'
        $snapshotBar | Should -Match '<code>powershell -NoProfile -File tools\\Bootstrap\.ps1</code>'
        $snapshotBar | Should -Match '<code>pwsh -NoProfile -File tools\\New-ConfigPreview\.ps1</code>'
        $snapshotBar | Should -Match '<span class="term-comment"># 1 · 只读检测；5\.1 用 powershell</span>'
        $snapshotBar | Should -Match '<span class="term-comment"># 2 · 安装/修复；无 pwsh 也可用</span>'
        $snapshotBar | Should -Match '<span class="term-comment"># 3 · 生成本页/验收</span>'
        $snapshotBar | Should -Match '预期：列出 21 项检测'
        $snapshotBar | Should -Match '预期：按体检结果装依赖'
        $snapshotBar | Should -Match '预期：生成属于你的总览页'
        # 生成者真实克隆路径不得出现；改为可替换的尖括号占位，且该行没有复制按钮
        $snapshotBar | Should -Not -Match 'Set-Location'
        $snapshotBar | Should -Not -Match [regex]::Escape($script:RepoRoot)
        $snapshotBar | Should -Match '<code>cd &lt;你的克隆目录&gt;</code>'
        $snapshotBar | Should -Match '把 &lt;你的克隆目录&gt; 换成你 clone 的位置'
        $cdBlock = [regex]::Match($snapshotBar, '(?s)<div class="term-cd">(.*?)</div>').Groups[1].Value
        $cdBlock | Should -Not -Match 'class="copy"'
        $envCheckIndex = $snapshotBar.IndexOf('pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1')
        $bootstrapIndex = $snapshotBar.IndexOf('powershell -NoProfile -File tools\Bootstrap.ps1')
        $regenIndex = $snapshotBar.IndexOf('pwsh -NoProfile -File tools\New-ConfigPreview.ps1')
        $envCheckIndex | Should -BeGreaterOrEqual 0
        $bootstrapIndex | Should -BeGreaterThan $envCheckIndex -Because '先只读检测，再安装'
        $regenIndex | Should -BeGreaterThan $bootstrapIndex -Because 'Bootstrap 在生成本页之前'
        # 每行都有原生复制按钮与唯一 aria-label，复用全局 [data-copy]
        foreach ($command in @('pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1', 'powershell -NoProfile -File tools\Bootstrap.ps1', 'pwsh -NoProfile -File tools\New-ConfigPreview.ps1')) {
            $encoded = [regex]::Escape($command)
            $snapshotBar | Should -Match "<button type=`"button`" class=`"copy`" data-copy=`"$encoded`" aria-label=`"复制命令：$encoded`">复制</button>"
        }
        $snapshotBar | Should -Match '先 cd 到克隆目录再执行'
        $snapshotBar | Should -Match 'aria-label="复制命令：三步全部命令，按顺序，不含注释"'
        # 标识是可见文本，不是仅靠颜色或图标
        $script:Html | Should -Match '<p class="snapshot-flag">[^<]+</p>'
        $script:Html | Should -Not -Match '<p class="snapshot-flag"[^>]*aria-hidden="true"'
        $templatePath = Join-Path $script:RepoRoot 'tools\preview\preview.template.html'
        $template = Get-Content -LiteralPath $templatePath -Raw
        # 分隔线与浅底收进内容列（1180），不再整行通宽；与导航共用一条下边线（去掉导航通宽上边框）
        $template | Should -Not -Match '\.snapshot-bar\{[^}]*border-top'
        $template | Should -Not -Match '\.snapshot-bar\{[^}]*background:var\(--bg-surface\)'
        $template | Should -Match '\.snapshot-inner\{[^}]*max-width:1180px[^}]*border-top:1px solid var\(--line\)[^}]*border-bottom:1px solid var\(--line\)[^}]*background:var\(--bg-surface\)'
        $template | Should -Not -Match '\.jump\{[^}]*border-top'
        # 单列：说明一行在上，终端面板满内容列宽；不再有 32/68 分栏
        $template | Should -Match '\.snapshot-inner\{[^}]*display:grid;grid-template-columns:1fr'
        $template | Should -Not -Match '\.snapshot-inner\{[^}]*display:flex'
        $template | Should -Not -Match '@media \(min-width:1024px\)'
        $template | Should -Not -Match '32fr|68fr'
        $template | Should -Match '\.snapshot-copy\{[^}]*display:flex;flex-wrap:wrap'
        $template | Should -Match '\.snapshot-flag\{[^}]*color:var\(--brand-text\)[^}]*font-size:13px'
        $template | Should -Match '\.snapshot-sub\{[^}]*color:var\(--text-muted\)[^}]*font-size:12\.5px'
        # 终端面板：--code 底、--line 边框、--brand-text 提示符、--dim 注释；命令可换行
        $template | Should -Match '\.term-panel\{[^}]*border:1px solid var\(--line\)[^}]*background:var\(--code\)'
        $template | Should -Match '\.term-prompt\{[^}]*color:var\(--brand-text\)'
        $template | Should -Match '\.term-comment\{[^}]*color:var\(--dim\)'
        $template | Should -Match '\.term-line code\{[^}]*white-space:pre-wrap[^}]*overflow-wrap:anywhere'
        # 三步走：cd 占位行、步骤块与预期结果小字；占位行没有复制按钮
        $template | Should -Match '\.term-cd\{[^}]*font-size:11\.5px'
        $template | Should -Match '\.term-step\{[^}]*border-bottom'
        $template | Should -Match '\.term-result\{[^}]*color:var\(--text-muted\)[^}]*font-size:12px'
        $template | Should -Match '\.term-head-actions\{[^}]*margin-left:auto'
        $template | Should -Match '\.term-hint\{[^}]*color:var\(--dim\)'
        $template | Should -Not -Match '\.repo-prereq \.copy'
        # 旧首次使用列表已移除，不留死代码
        foreach ($dead in @('\.first-use-head', '\.first-use-title', '\.first-use-repo', '\.first-use-steps', '\.first-use-step\{', '\.step-label', '\.step-desc', '\.snapshot-cmd')) {
            $template | Should -Not -Match $dead
        }
        # ≤720px：单列、命令换行、注释落到命令下一行
        $template | Should -Match '\.snapshot-inner\{display:grid;grid-template-columns:1fr;gap:8px;padding:8px 16px\}'
        $template | Should -Match '(?s)@media \(max-width:720px\)\{.*?\.term-line\{display:grid'
        $template | Should -Match '\.term-comment\{grid-area:comment;white-space:normal\}'
        $template | Should -Not -Match '\.snapshot-more'
        # 两套主题下通栏小字与终端三种前景都达到 4.5:1（浅底 bg-surface + 命令盒 card）
        $report = Get-PreviewContrastReport -RepoRoot $script:RepoRoot
        foreach ($id in @('dark', 'light')) {
            foreach ($name in @('brand-text / bg-surface · 小字品牌档', 'text-muted / bg-surface · 小字', 'text / card · 正文', 'text-muted / card · 小字', 'brand-text / card · 小字品牌档')) {
                $row = @($report | Where-Object { $_.ThemeId -eq $id -and $_.Name -eq $name })[0]
                $row | Should -Not -BeNullOrEmpty -Because "$id 缺少对比度组合 $name"
                $row.Ratio | Should -BeGreaterOrEqual 4.5
            }
        }
    }

    It '版本号以仓库根 VERSION 为单源，缺失或格式非法时拒绝生成' {
        $versionPath = Join-Path $script:RepoRoot 'VERSION'
        Test-Path -LiteralPath $versionPath | Should -BeTrue
        $version = (Get-Content -LiteralPath $versionPath -Raw -Encoding UTF8).Trim()
        $version | Should -Match '^\d+\.\d+\.\d+$'
        "$($script:Snapshot.Version)" | Should -Be $version
        $script:Html | Should -Match ('GitHub v' + [regex]::Escape($version) + ' · Star 一下')
        $stableJson = [regex]::Match($script:Html, '(?s)<script type="application/json" id="tc-stable">(.*?)</script>').Groups[1].Value | ConvertFrom-Json
        "$($stableJson.version)" | Should -Be $version

        $badVersion = Join-Path $TestDrive 'VERSION-bad'
        Set-Content -LiteralPath $badVersion -Value '1.0' -Encoding utf8NoBOM
        { Get-PreviewVersion -RepoRoot $script:RepoRoot -VersionPath $badVersion } | Should -Throw
        { Get-PreviewVersion -RepoRoot $script:RepoRoot -VersionPath (Join-Path $TestDrive 'VERSION-missing') } | Should -Throw
    }

    It 'VERSION 变化会改变稳定投影，-Check 对未重新生成的页面报错' {
        $altVersion = Join-Path $TestDrive 'VERSION-alt'
        Set-Content -LiteralPath $altVersion -Value '9.9.9' -Encoding utf8NoBOM
        $base = Get-PreviewStableProjection -RepoRoot $script:RepoRoot
        $alt = Get-PreviewStableProjection -RepoRoot $script:RepoRoot -VersionPath $altVersion
        $alt.Hash | Should -Not -Be $base.Hash
        "$($alt.Data.version)" | Should -Be '9.9.9'

        $result = Test-PreviewPage -Path $script:PagePath -RepoRoot $script:RepoRoot -VersionPath $altVersion
        $result.Ok | Should -BeFalse
        ($result.Issues -join ' ') | Should -Match '不一致'
    }

    It '页面大小不超过 320 KB' {
        (Get-Item -LiteralPath $script:PagePath).Length | Should -BeLessOrEqual (320KB)
    }

    It '内嵌 stable / snapshot 都是合法 JSON，且不包含 </ 字符串' {
        $stable = [regex]::Match($script:Html, '(?s)<script type="application/json" id="tc-stable">(.*?)</script>')
        $snapshot = [regex]::Match($script:Html, '(?s)<script type="application/json" id="tc-snapshot">(.*?)</script>')
        $stable.Success | Should -BeTrue
        $snapshot.Success | Should -BeTrue
        $stable.Groups[1].Value | Should -Not -Match '</'
        $snapshot.Groups[1].Value | Should -Not -Match '</'
        { $stable.Groups[1].Value | ConvertFrom-Json } | Should -Not -Throw
        $data = $snapshot.Groups[1].Value | ConvertFrom-Json
        @($data.env.items).Count | Should -Be @($script:Snapshot.EnvItems).Count
        @($data.plan.groups).Count | Should -Be @($script:Snapshot.Plan.Groups).Count
        $data.contrast.allPass | Should -BeTrue
        $data.contrast.themes.dark.allPass | Should -BeTrue
        $data.contrast.themes.light.allPass | Should -BeTrue
        $data.quickCount | Should -Be @($script:Snapshot.Quick).Count
    }

    It 'JSON 注入防护把 </ 转义为 <\/ 且仍可解析' {
        $json = ConvertTo-PreviewJsonForHtml -Value ([pscustomobject]@{ x = '</script><script>alert(1)</script>' })
        $json | Should -Match '<\\/script>'
        $json | Should -Not -Match '</script>'
        { $json | ConvertFrom-Json } | Should -Not -Throw
    }

    It '组标题与 id 中的 HTML 特殊字符被转义' {
        $fake = New-FakeSnapshot -PlanGroups @([pscustomobject]@{
                Id     = 'x<y'
                Title  = '<script>alert(1)</script>'
                Status = 'loaded'
                Reason = '<b>bad</b>'
                Kind   = 'function'
                Group  = [pscustomobject]@{ items = @() }
            })
        $html = Format-PreviewHtml -Snapshot $fake
        $html | Should -Match '&lt;script&gt;alert\(1\)&lt;/script&gt;'
        $html | Should -Not -Match '<script>alert\(1\)</script>'
        $html | Should -Match '&lt;b&gt;bad&lt;/b&gt;'
    }

    It '空分组计划也能渲染，不抛异常' {
        $fake = New-FakeSnapshot -PlanGroups @()
        { Format-PreviewHtml -Snapshot $fake } | Should -Not -Throw
        $html = Format-PreviewHtml -Snapshot $fake
        $html | Should -Match '0</b><span>启用'
    }

    It 'EnvCheck 不可用时页面写未检测，不写成事实' {
        $override = [pscustomobject]@{ Available = $false; ExitCode = $null; Data = $null; Error = 'simulated' }
        $snap = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt -EnvCheckOverride $override
        $snap.Verdict.Class | Should -Be 'unknown'
        # wezterm-links 来自本机 live 链接状态，与 EnvCheck 无关；干净 runner 上必然出现。
        # 这里只断言 EnvCheck 不可用时不产生任何环境动作。
        @($snap.Actions | Where-Object { $_.Id -notlike 'wezterm-*' }).Count | Should -Be 0
        $html = Format-PreviewHtml -Snapshot $snap
        $html | Should -Match 'EnvCheck 未检测'
        $html | Should -Match '健康状态未检测'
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

    It 'Test-PreviewPage 能发现缺失锚点与非法 tc-snapshot' {
        $text = Get-Content -LiteralPath $script:PagePath -Raw -Encoding UTF8
        $noConfig = Join-Path $TestDrive 'no-config.html'
        Set-Content -LiteralPath $noConfig -Value ($text -replace 'id="config"', 'id="config-x"') -Encoding utf8NoBOM
        $r1 = Test-PreviewPage -Path $noConfig -RepoRoot $script:RepoRoot
        $r1.Ok | Should -BeFalse
        @($r1.Issues | Where-Object { $_ -match '#config' }).Count | Should -BeGreaterThan 0

        $badJson = Join-Path $TestDrive 'bad-json.html'
        Set-Content -LiteralPath $badJson -Value ($text -replace '(?s)(<script type="application/json" id="tc-snapshot">).*?(</script>)', '$1not-json$2') -Encoding utf8NoBOM
        $r2 = Test-PreviewPage -Path $badJson -RepoRoot $script:RepoRoot
        $r2.Ok | Should -BeFalse
        @($r2.Issues | Where-Object { $_ -match 'tc-snapshot' }).Count | Should -BeGreaterThan 0
    }
}

Describe '首屏终端会话块（DEC-052，合成快照）' {
    BeforeAll {
        Import-Module (Join-Path $script:RepoRoot 'tools\env\TerminalEnv.psm1') -Force
        $items = foreach ($dep in @($script:Deps.dependencies)) {
            [pscustomobject]@{
                Id         = "$($dep.id)"
                Name       = "$($dep.name)"
                Purpose    = "$($dep.purpose)"
                Required   = [bool]$dep.required
                Scope      = "$($dep.scope)"
                Admin      = [bool]$dep.admin
                WingetId   = if ($dep.PSObject.Properties['wingetId']) { "$($dep.wingetId)" } else { '' }
                RepairType = if ($dep.PSObject.Properties['repair']) { "$($dep.repair.type)" } else { '' }
                State      = 'Ok'
                Detected   = ''
                Expected   = "$($dep.detect.target)"
                Detail     = ''
            }
        }
        $plan = ConvertTo-TerminalEnvPlan -State @($items)
        $override = [pscustomobject]@{
            Available = $true
            ExitCode  = 0
            Data      = [pscustomobject]@{
                environment = [pscustomobject]@{ GeneratedAt = (Get-Date).ToString('o') }
                items       = @($items)
                plan        = [pscustomobject]@{ Actions = @($plan.Actions); Summary = $plan.Summary }
            }
            Error     = ''
        }
        $synthetic = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt `
            -EnvCheckOverride $override -WingetAvailableOverride $true
        $synthetic.Platform = 'windows'
        # 只保留合成 EnvCheck 的动作，去掉按本机 live 链接注入的 wezterm-* 项。
        $synthetic.Actions = @($synthetic.Actions | Where-Object { "$($_.Id)" -notlike 'wezterm-*' })
        $script:TerminalHtml = Format-PreviewHtml -Snapshot $synthetic
        $script:TerminalBar = [regex]::Match($script:TerminalHtml, '(?s)<aside class="snapshot-bar".*?</aside>').Value
    }

    It '渲染为三步终端会话，每步都有提示符、命令、预期结果、复制按钮与 aria-label' {
        $lines = [regex]::Matches($script:TerminalBar, '(?s)<div class="term-line">(.*?)</div>')
        $lines.Count | Should -Be 3
        $commands = @(
            'pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1',
            'powershell -NoProfile -File tools\Bootstrap.ps1',
            'pwsh -NoProfile -File tools\New-ConfigPreview.ps1'
        )
        for ($i = 0; $i -lt 3; $i++) {
            $line = $lines[$i].Groups[1].Value
            $line | Should -Match '<span class="term-prompt" aria-hidden="true">\$</span>'
            $line | Should -Match ('<code>' + [regex]::Escape($commands[$i]))
            $line | Should -Match ('aria-label="复制命令：' + [regex]::Escape($commands[$i]))
            $line | Should -Match '>复制</button>'
        }
        ([regex]::Matches($script:TerminalBar, 'class="term-result"')).Count | Should -Be 3
        $script:TerminalBar | Should -Match '<span class="term-comment"># 1 · 只读检测；5\.1 用 powershell</span>'
        $script:TerminalBar | Should -Match '<span class="term-comment"># 2 · 安装/修复；无 pwsh 也可用</span>'
        $script:TerminalBar | Should -Match '<span class="term-comment"># 3 · 生成本页/验收</span>'
        $script:TerminalBar | Should -Not -Match 'Set-Location'
        $script:TerminalBar | Should -Match '<code>cd &lt;你的克隆目录&gt;</code>'
    }

    It '「复制全部」按顺序复制三条实际命令，换行分隔且不含占位符与注释' {
        $bulk = [regex]::Match($script:TerminalBar, '<button type="button" class="copy" data-copy="([^"]*)" aria-label="复制命令：三步全部命令，按顺序，不含注释">复制全部</button>')
        $bulk.Success | Should -BeTrue
        # 换行用 &#10; 写入，避免属性序列化时丢失
        ([regex]::Matches($bulk.Groups[1].Value, '&#10;')).Count | Should -Be 2
        $decoded = [System.Net.WebUtility]::HtmlDecode($bulk.Groups[1].Value)
        $bulkLines = @($decoded -split "`n")
        $bulkLines.Count | Should -Be 3
        $bulkLines[0] | Should -BeExactly 'pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1'
        $bulkLines[1] | Should -BeExactly 'powershell -NoProfile -File tools\Bootstrap.ps1'
        $bulkLines[2] | Should -BeExactly 'pwsh -NoProfile -File tools\New-ConfigPreview.ps1'
        $decoded | Should -Not -Match '#'
        $decoded | Should -Not -Match '&#10;|&#39;|<你的克隆目录>'
    }
}

Describe '启动产物边界（M8 / M10）' {
    It '缺失产物返回 missing' {
        $result = Get-PreviewArtifact -RepoRoot $script:RepoRoot -ArtifactPath (Join-Path $TestDrive 'missing.generated.ps1')
        $result.State | Should -Be 'missing'
        $result.Fresh | Should -BeFalse
    }

    It '指纹不匹配返回 stale' {
        $inputFile = Join-Path $TestDrive 'artifact-input.txt'
        Set-Content -LiteralPath $inputFile -Value 'x' -Encoding utf8NoBOM
        $artifact = Join-Path $TestDrive 'stale.generated.ps1'
        $content = "# TerminalConfig profile artifact v1`n# repo`t$($script:RepoRoot)`n# file`t$inputFile`t0`t0`n# code`n"
        Set-Content -LiteralPath $artifact -Value $content -Encoding utf8NoBOM
        $result = Get-PreviewArtifact -RepoRoot $script:RepoRoot -ArtifactPath $artifact
        $result.State | Should -Be 'stale'
    }

    It '指纹匹配返回 fresh' {
        $inputFile = Join-Path $TestDrive 'artifact-input-fresh.txt'
        Set-Content -LiteralPath $inputFile -Value 'x' -Encoding utf8NoBOM
        $item = Get-Item -LiteralPath $inputFile
        $artifact = Join-Path $TestDrive 'fresh.generated.ps1'
        $content = "# TerminalConfig profile artifact v1`n# repo`t$($script:RepoRoot)`n# file`t$inputFile`t$($item.LastWriteTimeUtc.Ticks)`t$($item.Length)`n# code`n"
        Set-Content -LiteralPath $artifact -Value $content -Encoding utf8NoBOM
        $result = Get-PreviewArtifact -RepoRoot $script:RepoRoot -ArtifactPath $artifact
        $result.State | Should -Be 'fresh'
    }

    It '指纹块超过 400 行也不截断' {
        $artifact = Join-Path $TestDrive 'many.generated.ps1'
        $lines = @("# TerminalConfig profile artifact v1", "# repo`t$($script:RepoRoot)")
        for ($i = 0; $i -lt 405; $i++) {
            $lines += "# file`t$(Join-Path $TestDrive "missing-$i.txt")`tmissing"
        }
        $lines += '# code'
        Set-Content -LiteralPath $artifact -Value ($lines -join "`n") -Encoding utf8NoBOM
        $result = Get-PreviewArtifact -RepoRoot $script:RepoRoot -ArtifactPath $artifact
        $result.Inputs | Should -Be 405
    }
}

Describe '颜色与对比度' {
    It '两套主题的前景/背景组合都达到 WCAG AA 门槛，并包含实际使用的组合' {
        $report = Get-PreviewContrastReport -RepoRoot $script:RepoRoot
        @($report).Count | Should -BeGreaterThan 30
        foreach ($row in @($report)) {
            $row.Pass | Should -BeTrue -Because "$($row.Theme) $($row.Name) 比值 $($row.Ratio):1 应不低于 $($row.Min):1"
            $row.Ratio | Should -BeGreaterOrEqual $row.Min
            $row.FgCss | Should -Match '^rgb\('
            $row.BgCss | Should -Match '^rgb\('
        }
        foreach ($id in @('dark', 'light')) {
            $rows = @($report | Where-Object { $_.ThemeId -eq $id })
            $rows.Count | Should -BeGreaterThan 15
            $min = ($rows | Measure-Object -Property Ratio -Minimum).Minimum
            $min | Should -BeGreaterOrEqual 3.0
            $names = ($rows | ForEach-Object { $_.Name }) -join ' '
            $names | Should -Match 'text / card'
            $names | Should -Match 'accent-text / bg'
            $names | Should -Match 'danger / bg-surface'
            $names | Should -Match 'accent-foreground / accent'
            $names | Should -Match 'pill-text / ok'
        }
        $names = (@($report) | ForEach-Object { $_.Name }) -join ' '
        $names | Should -Not -Match 'highlight'
    }

    It '品牌分两档：--brand 用于大字/装饰，--brand-text 用于小字，两档各自达标' {
        $report = Get-PreviewContrastReport -RepoRoot $script:RepoRoot
        $brandRows = @($report | Where-Object { $_.Name -like 'brand /*' })
        $textRows = @($report | Where-Object { $_.Name -like 'brand-text /*' })
        foreach ($id in @('dark', 'light')) {
            $brand = @($brandRows | Where-Object { $_.ThemeId -eq $id })
            $brand.Count | Should -Be 4 -Because "$id 的大字品牌档要覆盖四种表面"
            foreach ($row in $brand) {
                $row.Min | Should -Be 3.0 -Because '大字/装饰档门槛是 3:1'
                $row.Ratio | Should -BeGreaterOrEqual 3.0
                $row.Pass | Should -BeTrue
            }
            $text = @($textRows | Where-Object { $_.ThemeId -eq $id })
            $text.Count | Should -Be 4 -Because "$id 的小字品牌档要覆盖四种表面"
            foreach ($row in $text) {
                $row.Min | Should -Be 4.5 -Because '小字档门槛是 4.5:1'
                $row.Ratio | Should -BeGreaterOrEqual 4.5
                $row.Pass | Should -BeTrue
            }
        }

        $templatePath = Join-Path $script:RepoRoot 'tools\preview\preview.template.html'
        $template = Get-Content -LiteralPath $templatePath -Raw
        $rules = [regex]::Matches($template, '(?s)(?<sel>[^{}]+)\{(?<body>[^{}]*)\}')
        $large = @(); $small = @(); $mixed = @()
        foreach ($rule in $rules) {
            $body = $rule.Groups['body'].Value
            $hasText = $body -match 'var\(--(?:brand-text|nav-active-text)\)'
            $hasBrand = $body -match 'var\(--brand\)'
            if (-not $hasText -and -not $hasBrand) { continue }
            $selector = (@($rule.Groups['sel'].Value -split "`n") | Select-Object -Last 1).Trim()
            if ($hasText -and $hasBrand) { $mixed += $selector; continue }
            if ($hasBrand) { $large += $selector } else { $small += $selector }
        }
        # 大字/装饰档：顶栏渐变、eyebrow 圆点、标题强调词
        $large.Count | Should -Be 3
        foreach ($selector in @('body::before', '.eyebrow .dot', '.hero h1 span')) {
            $large | Should -Contain $selector
        }
        # 小字档：eyebrow 文本、快照标识、subhead、主题名、箭头、分组标题、标签、日期、列表符号、移动端序号、主题预览/返回当前、窄屏折叠箭头、导航滚动箭头、终端提示符
        $small.Count | Should -Be 17
        foreach ($selector in @('.eyebrow', '.snapshot-flag', '.subhead', '.theme-head .theme-name', '.tool-block>summary::after', '.qgroup h3', '.qtag', '.cl-date', '.cl-list li::marker', '.appendix-block>summary::after', '.idx', '.theme-preview-state strong', '.theme-reset:hover', '.stamp-summary::after', '.actions-more>summary::after', '.jump-more', '.term-prompt')) {
            $small | Should -Contain $selector
        }
        # 激活导航：文字走小字档，2px 下划线走大字/装饰档
        $mixed | Should -Contain '.jump a.active'
        $script:Html | Should -Match '--brand:'
        $script:Html | Should -Match '--brand-text:'
    }

    It '激活导航文字用 --nav-active-text：随主题取值、比 --brand-text 更浅/更醒目，四种表面均达 4.5:1' {
        $theme = Get-PreviewThemeTokenSet -RepoRoot $script:RepoRoot
        foreach ($id in @('dark', 'light')) {
            $theme.Themes[$id].Tokens.Contains('nav-active-text') | Should -BeTrue -Because "$id 缺少 nav-active-text 令牌"
        }
        # 与 --brand-text 不同：夜灯更浅（G+B 更高）、晨光更醒目（R 更高）
        $darkNav = $theme.Themes['dark'].Rgb['nav-active-text']
        $darkBrand = $theme.Themes['dark'].Rgb['brand-text']
        ($darkNav[1] + $darkNav[2]) | Should -BeGreaterThan ($darkBrand[1] + $darkBrand[2]) -Because '夜灯激活文字应比品牌小字更浅'
        $lightNav = $theme.Themes['light'].Rgb['nav-active-text']
        $lightBrand = $theme.Themes['light'].Rgb['brand-text']
        $lightNav[0] | Should -BeGreaterThan $lightBrand[0] -Because '晨光激活文字应比品牌小字更醒目'

        $rows = @($theme.Report | Where-Object { $_.Name -like 'nav-active-text /*' })
        foreach ($id in @('dark', 'light')) {
            $t = @($rows | Where-Object { $_.ThemeId -eq $id })
            $t.Count | Should -Be 4 -Because "$id 的激活导航文字要覆盖四种表面"
            foreach ($row in $t) {
                $row.Min | Should -Be 4.5 -Because '激活导航文字是 13px 小字，门槛 4.5:1'
                $row.Ratio | Should -BeGreaterOrEqual 4.5
                $row.Pass | Should -BeTrue
            }
        }

        $templatePath = Join-Path $script:RepoRoot 'tools\preview\preview.template.html'
        $template = Get-Content -LiteralPath $templatePath -Raw
        $template | Should -Match '\.jump a\.active\{color:var\(--nav-active-text\)'
        $script:Html | Should -Match '--nav-active-text:'
    }
}

Describe '速查内容与运行态' {
    It '覆盖 groups.json 中的全部键位、别名、函数与分组' {
        $types = @($script:Snapshot.Quick | Group-Object Type | ForEach-Object { $_.Name })
        foreach ($expected in @('key', 'alias', 'cmd', 'tool', 'help', 'group', 'wez')) { $types | Should -Contain $expected }
        $keyCount = @($script:Snapshot.Plan.Groups | ForEach-Object { @($_.Group.items | Where-Object { "$($_.type)" -eq 'psreadline' }) }).Count
        @($script:Snapshot.Quick | Where-Object { $_.Type -eq 'key' }).Count | Should -Be $keyCount
    }

    It '每条速查项都有可复制文本，状态值合法' {
        foreach ($item in @($script:Snapshot.Quick)) {
            "$($item.Copy)" | Should -Not -BeNullOrEmpty
            "$($item.State)" | Should -BeIn @('loaded', 'disabled', 'skipped')
        }
    }

    It 'Bash 别名状态跟随 eza 与 tools.modern-cli，不硬编码' {
        $eza = @($script:Snapshot.EnvItems | Where-Object { "$($_.Id)" -eq 'eza' })[0]
        $modern = @($script:Snapshot.Plan.Groups | Where-Object { "$($_.Id)" -eq 'tools.modern-cli' })[0]
        $ezaOk = $eza -and "$($eza.State)" -eq 'Ok'
        $modernOn = $modern -and "$($modern.Status)" -eq 'loaded'
        $modernAliases = @($script:Snapshot.Quick | Where-Object { $_.Type -eq 'alias' -and "$($_.Meta)" -like '*45-tools*' })
        if ($ezaOk -and $modernOn) { $modernAliases.Count | Should -BeGreaterThan 0 }
        else { $modernAliases.Count | Should -Be 0 }
    }

    It 'WezTerm 键位状态跟随 live 链接' {
        $wezLinks = @($script:Snapshot.Links | Where-Object { "$($_.Id)" -like 'wezterm-*' })
        $allOk = @($wezLinks | Where-Object { "$($_.State)" -ne 'ok' }).Count -eq 0
        $states = @($script:Snapshot.Quick | Where-Object { $_.Type -eq 'wez' } | ForEach-Object { $_.State } | Sort-Object -Unique)
        if ($allOk) { $states | Should -Be @('loaded') } else { $states | Should -Be @('disabled') }
    }
}

Describe 'WezTerm 解析（M6）' {
    It '跳过注释行，支持字段跨行与缺失 action' {
        $path = Join-Path $TestDrive 'bindings.lua'
        $content = @'
local keys = {
   -- { key = 'x', mods = 'NONE', action = act.Bad },
   { key = 'a', mods = 'NONE', action = act.ActivateCopyMode },
   {
      key = 'b',
      mods = 'CTRL',
      action = act.CopyTo('Clipboard'),
   },
   { key = 'c', mods = 'NONE' },
}
local key_tables = {
}
'@
        Set-Content -LiteralPath $path -Value $content -Encoding utf8NoBOM
        $rows = @(Get-PreviewWeztermKeyList -Path $path)
        $rows.Count | Should -Be 3
        @($rows | Where-Object { $_.Chord -match 'x' }).Count | Should -Be 0
        @($rows | Where-Object { $_.Chord -eq 'a' })[0].Action | Should -Be '复制模式'
        @($rows | Where-Object { $_.Chord -eq 'Ctrl+b' })[0].Action | Should -Be '复制到剪贴板'
        @($rows | Where-Object { $_.Chord -eq 'c' })[0].Action | Should -Be '未识别'
    }
}

Describe '页面排版（行长与孤行）' {
    It '导语按内容放宽行长，并给说明类文本启用 text-wrap: pretty' {
        $template = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'tools\preview\preview.template.html') -Raw
        # 导语：上限 66em（≈66 个中文字符），不再用会把句子切成两行的 58ch
        $template | Should -Match '\.lede\{[^}]*max-width:min\(100%,66em\)'
        $template | Should -Match '\.lede\{[^}]*text-wrap:pretty'
        # 同类说明文字：区块导语、说明文字、页脚段落
        foreach ($selector in @('\.section-head p\{', '\.note\{', 'footer p\{')) {
            $template | Should -Match ($selector + '[^}]*text-wrap:pretty')
        }
        $template | Should -Not -Match '\.lede\{[^}]*max-width:58ch'
    }
}

Describe '无上下文评审 P1：速查行复制不破坏结构' {
    It 'flash 只定位行内 .qcopy，且不存在整行 textContent 覆写路径' {
        $template = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'tools\preview\preview.template.html') -Raw
        $flash = [regex]::Match($template, '(?s)function flash\(btn, text\)\{(?<body>.*?)\n  \}')
        $flash.Success | Should -BeTrue
        $body = $flash.Groups['body'].Value
        # 速查行必须把 flash 目标收敛到 .qcopy；这是行结构不被抹掉的根因修复
        $body | Should -Match "btn\.classList\.contains\('qrow'\)"
        $body | Should -Match "querySelector\('\.qcopy'\)"
        # 旧 bug 路径：直接改写整个行按钮的 textContent 并把旧文本挂在 btn 上
        $template | Should -Not -Match "btn\.textContent\s*=\s*'已复制'"
        $template | Should -Not -Match "btn\.setAttribute\('data-old'"
        # 生成页保留完整的 qcopy 子节点与 201 个速查行
        $script:Html | Should -Match '<span class="qcopy" aria-hidden="true">复制</span>'
        ([regex]::Matches($script:Html, 'class="qrow')).Count | Should -BeGreaterThan 100
    }
}

Describe '无上下文评审 P2：可用性与元数据' {
    BeforeAll {
        $script:ReviewTemplate = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'tools\preview\preview.template.html') -Raw
    }

    It 'head 元信息由模板生成：description / OG / Twitter / favicon / 双主题 theme-color' {
        $t = $script:ReviewTemplate
        $t | Should -Match '<meta name="description" content="[^"]+">'
        foreach ($prop in @('og:title', 'og:description', 'og:type', 'og:image')) {
            $t | Should -Match ('<meta property="' + [regex]::Escape($prop) + '" content="[^"]+">')
        }
        $t | Should -Match '<meta name="twitter:card" content="summary_large_image">'
        $t | Should -Match '<link rel="icon" href="data:image/svg\+xml,'
        $t | Should -Match '<meta name="theme-color" media="\(prefers-color-scheme: dark\)" content="\{\{THEME_COLOR_DARK\}\}">'
        $t | Should -Match '<meta name="theme-color" media="\(prefers-color-scheme: light\)" content="\{\{THEME_COLOR_LIGHT\}\}">'
        $script:Html | Should -Not -Match '\{\{THEME_COLOR_(DARK|LIGHT)\}\}'
        $script:Html | Should -Match '<meta name="theme-color" media="\(prefers-color-scheme: dark\)" content="#[0-9a-f]{6}">'
    }

    It '所有复制按钮都有可区分名称，工具速查行也有 aria-label' {
        $buttons = [regex]::Matches($script:Html, '<button type="button" class="copy"[^>]*>')
        $buttons.Count | Should -BeGreaterThan 0
        @($buttons | Where-Object { $_.Value -notmatch 'aria-label="复制命令：' }).Count | Should -Be 0
        $toolRows = [regex]::Matches($script:Html, '<button[^>]*data-type="tool"[^>]*>')
        $toolRows.Count | Should -BeGreaterThan 0
        @($toolRows | Where-Object { $_.Value -notmatch 'aria-label="工具：' }).Count | Should -Be 0
    }

    It '筛选选中态用 accent，--info 只留给语义信息状态' {
        $script:ReviewTemplate | Should -Match '\.filter\.active\{background:var\(--accent\);border-color:var\(--accent\);color:var\(--accent-foreground\)'
        $script:ReviewTemplate | Should -Match '\.qrow:hover\{background:color-mix\(in srgb,var\(--accent\) 8%,var\(--panel2\)\)\}'
        $script:ReviewTemplate | Should -Not -Match '\.filter\.active\{[^}]*var\(--info\)'
        $script:ReviewTemplate | Should -Not -Match '\.qrow:hover\{[^}]*var\(--info\)'
    }

    It '折叠行 / 导航 / 速查行焦点环内收，窄屏点按目标 44px' {
        $script:ReviewTemplate | Should -Match '\.tool-block>summary:focus-visible[^{]*\.qrow:focus-visible[^{]*\{outline-offset:-4px'
        $script:ReviewTemplate | Should -Match '\.theme-btn,\.copy,\.filter,\.theme-pill,\.theme-reset,\.qrow\{min-height:44px\}'
        $script:ReviewTemplate | Should -Match '\.eyebrow a\{display:inline-block;padding-block:12px;margin-block:-12px\}'
    }

    It '卡片按内容收尾，必装标记为中性 pill' {
        foreach ($sel in @('\.status-grid', '\.config-grid', '\.changes-grid')) {
            $script:ReviewTemplate | Should -Match ($sel + '\{[^}]*align-items:start')
        }
        $script:ReviewTemplate | Should -Match '\.pill-neutral\{background:var\(--panel2\);color:var\(--dim\);border:1px solid var\(--line\)\}'
        $script:Html | Should -Match '<span class="pill pill-neutral">必装</span>'
        $script:Html | Should -Not -Match '<span class="pill pill-warn">必装</span>'
    }

    It '窄屏只折叠生成信息，首次使用命令保持可见' {
        $script:Html | Should -Match '<details class="stamp-details" open>\s*<summary class="stamp-summary">'
        $script:Html | Should -Match '<summary class="stamp-summary"><span>生成 \d{2}:\d{2} · HEAD '
        # 首次使用三步命令不再进 details：390 首屏必须能看到只读检测与 Bootstrap。
        $script:Html | Should -Not -Match 'class="snapshot-more"'
        $script:Html | Should -Match 'class="first-use"'
        $script:ReviewTemplate | Should -Match 'syncCompactDetails'
        $script:ReviewTemplate | Should -Match "matchMedia\('\(max-width:720px\)'\)"
        $script:ReviewTemplate | Should -Match '\.stamp-details\{min-width:0;border-top:1px solid var\(--line\)\}'
    }
}

Describe '无上下文评审 P3：十二项收尾' {
    BeforeAll {
        $script:P3Template = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'tools\preview\preview.template.html') -Raw

        function Get-P3Luminance {
            param([int[]]$Rgb)
            $channels = foreach ($value in $Rgb) {
                $s = $value / 255.0
                if ($s -le 0.04045) { $s / 12.92 } else { [math]::Pow((($s + 0.055) / 1.055), 2.4) }
            }
            return 0.2126 * $channels[0] + 0.7152 * $channels[1] + 0.0722 * $channels[2]
        }
        function Get-P3Ratio {
            param([int[]]$Fg, [int[]]$Bg)
            $l1 = Get-P3Luminance -Rgb $Fg
            $l2 = Get-P3Luminance -Rgb $Bg
            $hi = [math]::Max($l1, $l2)
            $lo = [math]::Min($l1, $l2)
            return [math]::Round(($hi + 0.05) / ($lo + 0.05), 2)
        }
        function Get-ActionsPanel {
            param([string]$Html)
            $match = [regex]::Match($Html, '(?s)<h3 id="actions-title">需要你处理</h3>(.*?)<div class="panel health-panel">')
            if (-not $match.Success) { throw '未找到「需要你处理」面板' }
            return $match.Groups[1].Value
        }
    }

    It '导航内边距与内容列一致：桌面 24px、≤720px 16px' {
        $script:P3Template | Should -Match '\.jump-inner\{max-width:1180px;margin:0 auto;padding:0 24px'
        $script:P3Template | Should -Match '(?s)@media \(max-width:720px\)\{.*?\.jump-inner\{padding:0 16px\}'
    }

    It '健康折叠文案随 details[open] 切换，不再写死已折叠' {
        $script:Html | Should -Match '<summary>健康必装项 \d+ 项<span class="when-closed">（已折叠）</span><span class="when-open">（已展开）</span></summary>'
        $script:Html | Should -Not -Match '项（已折叠）</summary>'
        $script:P3Template | Should -Match '\.health-ok \.when-open\{display:none\}'
        $script:P3Template | Should -Match '\.health-ok\[open\] \.when-open\{display:inline\}'
        $script:P3Template | Should -Match '\.health-ok\[open\] \.when-closed\{display:none\}'
    }

    It '处理卡片不嵌套非法 p，all-clear 的正文与 note 并列' {
        # 非法 p 嵌套：<p …> 闭合前又出现 <p（不依赖本机健康状态）。
        $nestedP = '(?s)<p\b[^>]*>(?:(?!</p>).)*?<p\b'

        # 真实页面：两个健康状态下该面板都不得嵌套；全清文案只在无动作时出现。
        $realPanel = Get-ActionsPanel $script:Html
        $realPanel | Should -Not -Match $nestedP
        if ($realPanel -match '没有需要你执行的修复动作。') {
            $realPanel | Should -Match '<p>没有需要你执行的修复动作。</p><p class="note">另有 \d+ 项可选工具未安装'
        }
        else {
            $realPanel | Should -Match '<article class="action action-(?:warn|danger)"'
            $realPanel | Should -Not -Match '没有需要你执行的修复动作。'
            $realPanel | Should -Match 'data-guide="bootstrap"'
        }

        # 分支一：无动作 + 有可选未装 → 正文与 note 为并列兄弟节点。
        $optionalItem = [pscustomobject]@{ Id = 'jq'; Name = 'jq'; State = 'OptionalMissing'; Purpose = 'JSON 处理' }
        $healthy = New-FakeSnapshot -PlanGroups @()
        $healthy.Actions = @()
        $healthy.OptionalMissing = @($optionalItem)
        $healthyPanel = Get-ActionsPanel (Format-PreviewHtml -Snapshot $healthy)
        $healthyPanel | Should -Match '<p>没有需要你执行的修复动作。</p><p class="note">另有 1 项可选工具未安装，不影响核心功能；见下方健康明细。</p>'
        $healthyPanel | Should -Not -Match $nestedP

        # 分支二：无动作 + 无可选未装 → 只输出正文，不补 note。
        $quiet = New-FakeSnapshot -PlanGroups @()
        $quiet.Actions = @()
        $quiet.OptionalMissing = @()
        $quietPanel = Get-ActionsPanel (Format-PreviewHtml -Snapshot $quiet)
        $quietPanel | Should -Match '<p>没有需要你执行的修复动作。</p></div></div>'
        $quietClear = [regex]::Match($quietPanel, '(?s)<div class="all-clear">.*?</div></div>').Value
        $quietClear | Should -Not -Match 'class="note"'
        $quietPanel | Should -Not -Match $nestedP

        # 分支三：有修复动作（干净 runner）→ 不出现全清文案，动作卡正文不嵌套。
        $fixing = New-FakeSnapshot -PlanGroups @()
        $fixing.Actions = @([pscustomobject]@{
                Id       = 'fzf'
                Name     = 'fzf'
                Action   = 'Install'
                Detail   = '安装 fzf'
                Command  = 'winget install --id junegunn.fzf --exact'
                Source   = 'test'
            })
        $fixing.OptionalMissing = @($optionalItem)
        $fixingPanel = Get-ActionsPanel (Format-PreviewHtml -Snapshot $fixing)
        $fixingPanel | Should -Not -Match '没有需要你执行的修复动作。'
        $fixingPanel | Should -Match '<article class="action action-warn" data-action="Install">.*?<p class="action-why">.*?<span class="action-cause">安装 fzf</span></p>'
        $fixingPanel | Should -Not -Match $nestedP
    }

    It '折叠行有 hover 背景，复制与筛选控件有按压态' {
        $script:P3Template | Should -Match '\.tool-block>summary:hover\{background:color-mix\(in srgb,var\(--text\) 4%,var\(--panel\)\)\}'
        $script:P3Template | Should -Match '\.appendix-block>summary:hover\{background:color-mix\(in srgb,var\(--text\) 4%,var\(--panel\)\)\}'
        $script:P3Template | Should -Match 'transition:background-color \.15s ease'
        $script:P3Template | Should -Match '\.copy:active,\.theme-btn:active,\.theme-pill:active,\.filter:active,\.qrow:active\{transform:translateY\(1px\)\}'
    }

    It '移动端解除嵌套滚动，桌面保留窗口并加吸顶计数' {
        $script:P3Template | Should -Match '#quickList\{max-height:min\(68vh,760px\);overflow:auto'
        $script:P3Template | Should -Match '(?s)@media \(max-width:720px\)\{.*?#quickList\{max-height:none;overflow:visible;overscroll-behavior:auto'
        $script:P3Template | Should -Match '(?s)@media \(max-width:720px\)\{.*?\.group-list\{max-height:none;overflow:visible\}'
        $script:P3Template | Should -Match '\.quick-more\{position:sticky;top:0'
        $script:Html | Should -Match '<div id="quickList"><p class="quick-more">\d+ 条 · 滚动查看</p>'
    }

    It '导航高亮同时设置并清理 aria-current' {
        $script:P3Template | Should -Match "link\.setAttribute\('aria-current', 'location'\)"
        $script:P3Template | Should -Match "link\.removeAttribute\('aria-current'\)"
    }

    It '眉标窄屏改为顶对齐，圆点贴住第一行品牌文字' {
        $script:P3Template | Should -Match '(?s)@media \(max-width:720px\)\{.*?\.eyebrow\{vertical-align:top\}'
        $script:P3Template | Should -Match '(?s)@media \(max-width:720px\)\{.*?\.eyebrow\{align-items:flex-start\}'
        $script:P3Template | Should -Match '\.eyebrow \.dot\{margin-top:2px\}'
    }

    It '快照说明在内容列内一行排列，窄屏可换行' {
        $script:P3Template | Should -Match '\.snapshot-copy\{[^}]*display:flex;flex-wrap:wrap'
        $script:P3Template | Should -Match '\.snapshot-copy\{[^}]*min-width:0'
    }

    It '窄屏导航有溢出时右缘箭头可达，滚到末端隐藏' {
        $script:Html | Should -Match '<button type="button" class="jump-more" id="jumpMore" aria-controls="jumpNav" aria-label="查看更多章节" hidden>'
        $script:P3Template | Should -Match '\.jump-more:not\(\[hidden\]\)\{display:flex\}'
        $script:P3Template | Should -Match 'jumpMore\.hidden = !\(max > 4'
    }

    It '表单控件边界用 --control-line，两主题对底与面板均 ≥3:1' {
        $script:P3Template | Should -Match '\.search-wrap\{[^}]*border:1px solid var\(--control-line\)'
        $set = Get-PreviewThemeTokenSet -RepoRoot $script:RepoRoot
        foreach ($id in @('dark', 'light')) {
            $tokens = $set.Themes[$id].Rgb
            $fg = [int[]]$tokens['control-line']
            foreach ($surface in @('bg', 'bg-surface')) {
                (Get-P3Ratio -Fg $fg -Bg ([int[]]$tokens[$surface])) | Should -BeGreaterOrEqual 3.0
            }
        }
    }

    It '.flash 有 200ms 动画，降低动态时省略' {
        $script:P3Template | Should -Match '@keyframes prompt-flash\{'
        $script:P3Template | Should -Match '\.prompt-preview\.flash\{animation:prompt-flash \.2s ease-out\}'
        $script:P3Template | Should -Match '(?s)@media \(prefers-reduced-motion:reduce\)\{.*?\.prompt-preview\.flash\{animation:none\}'
        $script:P3Template | Should -Match "box\.classList\.add\('flash'\)"
    }

    It '首屏导语改用「结论」，不再出现「先看判决」' {
        $script:Html | Should -Match '先看结论与需要执行的动作'
        $script:Html | Should -Not -Match '先看判决'
    }
}

Describe '首次使用路径与动作闭环（DEC-046）' {
    BeforeAll {
        Import-Module (Join-Path $script:RepoRoot 'tools\env\TerminalEnv.psm1') -Force

        function New-FakeEnvItems {
            param([switch]$AllMissing)
            $items = foreach ($dep in @($script:Deps.dependencies)) {
                $required = [bool]$dep.required
                $state = if (-not $AllMissing) { 'Ok' } elseif ($required) { 'Missing' } else { 'OptionalMissing' }
                [pscustomobject]@{
                    Id         = "$($dep.id)"
                    Name       = "$($dep.name)"
                    Purpose    = "$($dep.purpose)"
                    Required   = $required
                    Scope      = "$($dep.scope)"
                    Admin      = [bool]$dep.admin
                    WingetId   = if ($dep.PSObject.Properties['wingetId']) { "$($dep.wingetId)" } else { '' }
                    RepairType = if ($dep.PSObject.Properties['repair']) { "$($dep.repair.type)" } else { '' }
                    State      = $state
                    Detected   = ''
                    Expected   = "$($dep.detect.target)"
                    Detail     = if ($state -eq 'Ok') { '' } elseif ($state -eq 'OptionalMissing') { '可选未装' } else { '命令不在 PATH' }
                }
            }
            return @($items)
        }

        function New-EnvOverride {
            param([object[]]$Items, [int]$ExitCode = 1, [bool]$Available = $true, [string]$ErrorText = '')
            $plan = ConvertTo-TerminalEnvPlan -State @($Items)
            $data = [pscustomobject]@{
                environment = [pscustomobject]@{ GeneratedAt = (Get-Date).ToString('o') }
                items       = @($Items)
                plan        = [pscustomobject]@{ Actions = @($plan.Actions); Summary = $plan.Summary }
            }
            return [pscustomobject]@{
                Available = $Available
                ExitCode  = if ($Available) { $ExitCode } else { $null }
                Data      = if ($Available) { $data } else { $null }
                Error     = $ErrorText
            }
        }

        function Get-StatusPanel {
            param([string]$Html)
            $match = [regex]::Match($Html, '(?s)<h3 id="actions-title">需要你处理</h3>(.*?)<div class="panel health-panel">')
            if (-not $match.Success) { throw '未找到「需要你处理」面板' }
            return $match.Groups[1].Value
        }
    }

    It '首屏按只读检测 → 安装/修复 → 生成本页三步排列，且不渲染生成者路径' {
        $snapshot = [regex]::Match($script:Html, '(?s)<aside class="snapshot-bar".*?</aside>').Value
        $snapshot | Should -Match '首次使用 · 三步走'
        $snapshot | Should -Match 'pwsh -NoProfile -File tools\\Invoke-EnvCheck\.ps1'
        $snapshot | Should -Match 'powershell -NoProfile -File tools\\Bootstrap\.ps1'
        $snapshot | Should -Match 'pwsh -NoProfile -File tools\\New-ConfigPreview\.ps1'
        $snapshot.IndexOf('pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1') | Should -BeLessThan $snapshot.IndexOf('powershell -NoProfile -File tools\Bootstrap.ps1')
        $snapshot.IndexOf('powershell -NoProfile -File tools\Bootstrap.ps1') | Should -BeLessThan $snapshot.IndexOf('pwsh -NoProfile -File tools\New-ConfigPreview.ps1')
        $snapshot | Should -Match '换成你 clone 的位置'
        $snapshot | Should -Match 'cd &lt;你的克隆目录&gt;'
        $snapshot | Should -Not -Match 'Set-Location'
        $snapshot | Should -Not -Match [regex]::Escape($script:RepoRoot)
    }

    It '健康态结论限定为生成时快照，不再输出无条件的「健康」' {
        $items = New-FakeEnvItems
        $override = New-EnvOverride -Items $items -ExitCode 0
        $snap = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt -EnvCheckOverride $override
        $html = Format-PreviewHtml -Snapshot $snap
        $snap.Verdict.Label | Should -Be '生成时健康'
        $snap.Verdict.Title | Should -Match '生成者机器'
        $verdict = [regex]::Match($html, '(?s)<article class="verdict[^"]*">(.*?)</article>').Groups[1].Value
        $verdict | Should -Match '生成时快照'
        $verdict | Should -Match '生成时健康'
        $html | Should -Not -Match '<b>\d+</b><span>健康</span>'
        $html | Should -Match '<span>生成时正常</span>'
    }

    It 'EnvCheck 失败时渲染独立失败面板，不出现 all-clear' {
        $override = New-EnvOverride -Items @() -Available $false -ErrorText '模拟：EnvCheck 未返回数据'
        $snap = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt -EnvCheckOverride $override
        $html = Format-PreviewHtml -Snapshot $snap
        $panel = Get-StatusPanel $html
        $panel | Should -Match 'data-env-state="unknown"'
        $panel | Should -Not -Match '无需处理'
        $panel | Should -Not -Match '没有需要你执行的修复动作'
        $panel | Should -Not -Match '✓'
        $panel | Should -Match 'powershell -NoProfile -File tools\\Invoke-EnvCheck\.ps1'
        $panel | Should -Match 'pwsh -NoProfile -File tools\\Invoke-EnvCheck\.ps1'
        $panel | Should -Match 'pwsh -NoProfile -File tools\\New-ConfigPreview\.ps1'
        $panel | Should -Match 'cd &lt;你的克隆目录&gt;'
        $panel | Should -Not -Match 'Set-Location'
        $html | Should -Match '未返回任何检测项'
        $html | Should -Match '模拟：EnvCheck 未返回数据'
    }

    It 'exit 3 / 非 Windows 声明平台限制，不输出 winget 安装动作' {
        $items = New-FakeEnvItems -AllMissing
        $override = New-EnvOverride -Items $items -ExitCode 3
        $snap = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt -EnvCheckOverride $override
        $html = Format-PreviewHtml -Snapshot $snap
        $panel = Get-StatusPanel $html
        $panel | Should -Match 'data-env-state="unsupported"'
        $panel | Should -Match '仅支持 Windows 10/11'
        $panel | Should -Not -Match 'winget install'
        # 状态区与工具区不输出可执行的 winget 安装命令；变更/速查里的历史与帮助文本不算动作。
        $statusSection = [regex]::Match($html, '(?s)<section class="section" id="status".*?</section>').Value
        $toolsSection = [regex]::Match($html, '(?s)<section class="section" id="tools".*?</section>').Value
        $statusSection | Should -Not -Match 'winget install'
        $toolsSection | Should -Not -Match 'winget install'
        $panel | Should -Not -Match '没有需要你执行的修复动作'
        $statusSection | Should -Not -Match '没有需要你执行的修复动作'
    }

    It '一键引导是动作面板第一张卡，逐项命令默认折叠' {
        $items = New-FakeEnvItems -AllMissing
        $override = New-EnvOverride -Items $items -ExitCode 1
        $snap = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt -EnvCheckOverride $override
        $html = Format-PreviewHtml -Snapshot $snap
        $panel = Get-StatusPanel $html
        $guide = $panel.IndexOf('data-guide="bootstrap"')
        $firstAction = $panel.IndexOf('<article class="action')
        $guide | Should -BeGreaterOrEqual 0
        $firstAction | Should -BeGreaterThan $guide -Because '一键引导必须在逐项动作之前'
        $panel | Should -Match '复制全部命令'
        $panel | Should -Match '<details class="actions-more"><summary>逐项处理（\d+ 项）'
        $panel | Should -Not -Match '<details class="actions-more" open>'
        $panel | Should -Not -Match 'data-action="Configure"'
        $panel | Should -Match 'Windows Terminal 设置'
    }

    It '逐项动作卡都有原因与可执行入口，Manual 不再空命令' {
        $items = @(New-FakeEnvItems -AllMissing) + [pscustomobject]@{
            Id = 'mystery'; Name = '未知工具'; Purpose = '测试'; Required = $true; Scope = 'user'; Admin = $false
            WingetId = ''; RepairType = ''; State = 'Missing'; Detected = ''; Expected = ''; Detail = '需要人工安装'
        }
        $override = New-EnvOverride -Items $items -ExitCode 1
        $snap = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt -EnvCheckOverride $override
        $html = Format-PreviewHtml -Snapshot $snap
        $panel = Get-StatusPanel $html
        $cards = [regex]::Matches($panel, '(?s)<article class="action[^"]*"[^>]*>.*?</article>')
        $cards.Count | Should -BeGreaterThan 0
        foreach ($card in $cards) {
            $value = $card.Value
            ($value -match 'class="cmd"' -or $value -match 'data-action-entry=') | Should -BeTrue -Because "动作卡必须有命令或明确入口：$value"
        }
        $installCards = @($cards | Where-Object { $_.Value -match 'data-action="Install"' })
        $installCards.Count | Should -BeGreaterThan 0
        foreach ($card in $installCards) { $card.Value | Should -Match 'class="action-why"' }
        # PSFzf 缺失时给出 Deploy 修复入口，而不是空命令 Manual
        $psfzf = @($cards | Where-Object { $_.Value -match 'PSFzf' })[0]
        $psfzf | Should -Not -BeNullOrEmpty
        $psfzf.Value | Should -Match 'data-action="Repair"'
        $psfzf.Value | Should -Match 'tools\\Deploy\.ps1'
        # Manual 卡有可执行入口
        $manual = @($cards | Where-Object { $_.Value -match 'data-action="Manual"' })[0]
        $manual | Should -Not -BeNullOrEmpty
        $manual.Value | Should -Match 'data-action-entry="rerun-envcheck"'
        $manual.Value | Should -Match 'class="cmd"'
    }

    It 'verdict 区分可自动修复与需人工，不把 Manual 说成全部可自动' {
        $items = @(New-FakeEnvItems -AllMissing) + [pscustomobject]@{
            Id = 'mystery'; Name = '未知工具'; Purpose = '测试'; Required = $true; Scope = 'user'; Admin = $false
            WingetId = ''; RepairType = ''; State = 'Missing'; Detected = ''; Expected = ''; Detail = '需要人工安装'
        }
        $override = New-EnvOverride -Items $items -ExitCode 1
        $snap = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt -EnvCheckOverride $override
        $snap.Verdict.Title | Should -Match '可自动修复'
        $snap.Verdict.Title | Should -Match '需人工'
        $snap.Verdict.Title | Should -Not -Match '^.*（可自动修复）$'
    }

    It '复制全部命令按执行顺序带注释，且所有脚本命令共享仓库根目录前提' {
        $items = New-FakeEnvItems -AllMissing
        $override = New-EnvOverride -Items $items -ExitCode 1
        $snap = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt -EnvCheckOverride $override
        $html = Format-PreviewHtml -Snapshot $snap
        $panel = Get-StatusPanel $html
        $bulk = [regex]::Match($panel, 'data-copy="([^"]*)" aria-label="复制命令：全部命令').Groups[1].Value
        $bulk | Should -Match '# 先 cd 到你的克隆目录'
        $bulk | Should -Match '# 第一步：一键引导'
        $bulk | Should -Match '# 重新体检'
        $bulk | Should -Not -Match '<你的克隆目录>'
        $bulk.IndexOf('powershell -NoProfile -File tools\Bootstrap.ps1') | Should -BeLessThan $bulk.IndexOf('winget install')
        $panel | Should -Match 'cd &lt;你的克隆目录&gt;'
        $panel | Should -Not -Match 'Set-Location'
        $html | Should -Match '(?s)id="appendix".*?仓库根目录'
    }

    It '快照文案同时覆盖生成者与打开者，不再断言「非你的机器」' {
        $snapshot = [regex]::Match($script:Html, '(?s)<aside class="snapshot-bar".*?</aside>').Value
        $snapshot | Should -Match '生成时快照 · 数据来自生成者机器'
        $snapshot | Should -Match '不检测打开者的终端'
        $snapshot | Should -Match '若你不是生成者，请以本机为准并重新生成'
        $snapshot | Should -Not -Match '非你的机器'
        $templatePath = Join-Path $script:RepoRoot 'tools\preview\preview.template.html'
        $template = Get-Content -LiteralPath $templatePath -Raw
        $template | Should -Not -Match '非你的机器'
    }

    It 'verdict 内有移动端「下一步」主行动，桌面隐藏' {
        $items = New-FakeEnvItems -AllMissing
        $override = New-EnvOverride -Items $items -ExitCode 1
        $snap = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt -EnvCheckOverride $override
        $html = Format-PreviewHtml -Snapshot $snap
        $verdict = [regex]::Match($html, '(?s)<article class="verdict[^"]*">(.*?)</article>').Groups[1].Value
        $verdict | Should -Match 'class="verdict-next" data-verdict-next="actions"'
        $verdict | Should -Match 'class="next-action" href="#actions-title"'
        $verdict | Should -Match '查看需要你处理（\d+ 项）'
        # 健康态没有动作时，主行动回到首次使用三步。
        # 合成「无动作」快照：Get-PreviewSnapshot 会按本机 live 链接追加 wezterm-links 修复动作，
        # 干净 runner 缺 WezTerm 链接时该动作必然出现，会让 verdict-next 走 actions 分支。
        # 本用例只验证「无动作的健康态」，故显式清空 Actions 锁定该分支，不依赖本机部署状态。
        $healthyOverride = New-EnvOverride -Items (New-FakeEnvItems) -ExitCode 0
        $healthy = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt -EnvCheckOverride $healthyOverride
        $healthy.Actions = @()
        $healthyVerdict = [regex]::Match((Format-PreviewHtml -Snapshot $healthy), '(?s)<article class="verdict[^"]*">(.*?)</article>').Groups[1].Value
        $healthyVerdict | Should -Match 'class="verdict-next" data-verdict-next="first-use"'
        $healthyVerdict | Should -Match '按页首三步在本机检测并生成'
        # 桌面 1440 不显示该块；≤720px 才显示
        $templatePath = Join-Path $script:RepoRoot 'tools\preview\preview.template.html'
        $template = Get-Content -LiteralPath $templatePath -Raw
        $template | Should -Match '\.verdict-next\{display:none\}'
        $template | Should -Match '(?s)@media \(max-width:720px\)\{.*?\.verdict-next\{display:flex'
    }

    It '动作卡来源只在面板底部出现一次，单卡信息不超过四块' {
        $items = New-FakeEnvItems -AllMissing
        $override = New-EnvOverride -Items $items -ExitCode 1
        $snap = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt -EnvCheckOverride $override
        $panel = Get-StatusPanel (Format-PreviewHtml -Snapshot $snap)
        ([regex]::Matches($panel, '来源：')).Count | Should -Be 1
        $panel | Should -Match '<p class="src panel-src">来源：Invoke-EnvCheck\.ps1 -Json → plan\.Actions</p>'
        $cards = [regex]::Matches($panel, '(?s)<article class="action[^"]*"[^>]*>.*?</article>')
        $cards.Count | Should -BeGreaterThan 0
        foreach ($card in $cards) {
            $value = $card.Value
            $value | Should -Not -Match 'class="src">来源：'
            ([regex]::Matches($value, '<div class="action-head">')).Count | Should -Be 1
            ([regex]::Matches($value, '<p class="action-why">')).Count | Should -Be 1
            ([regex]::Matches($value, '<span class="action-cause">')).Count | Should -BeLessOrEqual 1
            ([regex]::Matches($value, '<div class="cmd">')).Count | Should -Be 1
            ([regex]::Matches($value, 'class="src" href="#tool-')).Count | Should -BeLessOrEqual 1
        }
    }

    It '动作面板底部给出重新体检与重新生成命令（含仓库根前提与 pwsh 回退）' {
        $items = New-FakeEnvItems -AllMissing
        $override = New-EnvOverride -Items $items -ExitCode 1
        $snap = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt -EnvCheckOverride $override
        $panel = Get-StatusPanel (Format-PreviewHtml -Snapshot $snap)
        $footerStart = $panel.IndexOf('<div class="actions-footer">')
        $footerStart | Should -BeGreaterOrEqual 0
        $footer = $panel.Substring($footerStart)
        $footer | Should -Match 'powershell -NoProfile -File tools\\Invoke-EnvCheck\.ps1'
        $footer | Should -Match 'pwsh -NoProfile -File tools\\New-ConfigPreview\.ps1'
        $footer | Should -Match '仓库根目录'
        $footer | Should -Match 'cd &lt;你的克隆目录&gt;'
        $footer | Should -Not -Match 'Set-Location'
        $footer | Should -Match '没有 pwsh 时'
        $panel.IndexOf('actions-footer') | Should -BeGreaterThan $panel.IndexOf('actions-more')
    }

    It '缺 winget 时显示前置说明与 Microsoft Store 入口，有 winget 时不出现' {
        $items = New-FakeEnvItems -AllMissing
        $override = New-EnvOverride -Items $items -ExitCode 1
        $missing = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt -EnvCheckOverride $override -WingetAvailableOverride $false
        $missingPanel = Get-StatusPanel (Format-PreviewHtml -Snapshot $missing)
        $missingPanel | Should -Match 'data-winget="missing"'
        $missingPanel | Should -Match '应用安装程序'
        $missingPanel | Should -Match 'apps\.microsoft\.com'
        $missingPanel | Should -Not -Match 'ms-windows-store:'

        $present = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt -EnvCheckOverride $override -WingetAvailableOverride $true
        (Get-StatusPanel (Format-PreviewHtml -Snapshot $present)) | Should -Not -Match 'data-winget="missing"'

        # 纯函数分支：非 Windows 也不输出 winget 前置提示
        Format-PreviewWingetPrereqHtml -Available $false -Platform 'windows' | Should -Match 'data-winget="missing"'
        Format-PreviewWingetPrereqHtml -Available $true -Platform 'windows' | Should -Be ''
        Format-PreviewWingetPrereqHtml -Available $false -Platform 'other' | Should -Be ''
    }

    It '页面提示生成于哪个 HEAD，并提醒仓库可能已更新' {
        $script:Html | Should -Match '本页生成于 <code>[^<]+</code>；仓库可能已更新，重新生成以同步。'
        # 稳定投影不包含 git HEAD：HEAD 变化不应让 -Check 失败
        $projection = Get-PreviewStableProjection -RepoRoot $script:RepoRoot
        (ConvertTo-Json -InputObject $projection.Data -Depth 8 -Compress) | Should -Not -Match '"head"'
    }
}

# 测试纪律守卫：三种合成状态必须各自锁定关键不变量。
# 本组只使用合成 EnvCheck（New-GuardOverride），不读取本机真实 EnvCheck；
# 同时移除 live 链接注入的 wezterm-* 动作并固定 winget 检测，确保在干净 runner 可复现。
# 状态分支（全新 / 失败 / exit 3）改动时，本组应第一时间变红。
Describe '状态分支守卫（测试纪律：只用合成状态）' {
    BeforeAll {
        Import-Module (Join-Path $script:RepoRoot 'tools\env\TerminalEnv.psm1') -Force

        function New-GuardEnvItems {
            param([switch]$AllMissing)
            $items = foreach ($dep in @($script:Deps.dependencies)) {
                $required = [bool]$dep.required
                $state = if (-not $AllMissing) { 'Ok' } elseif ($required) { 'Missing' } else { 'OptionalMissing' }
                [pscustomobject]@{
                    Id         = "$($dep.id)"
                    Name       = "$($dep.name)"
                    Purpose    = "$($dep.purpose)"
                    Required   = $required
                    Scope      = "$($dep.scope)"
                    Admin      = [bool]$dep.admin
                    WingetId   = if ($dep.PSObject.Properties['wingetId']) { "$($dep.wingetId)" } else { '' }
                    RepairType = if ($dep.PSObject.Properties['repair']) { "$($dep.repair.type)" } else { '' }
                    State      = $state
                    Detected   = ''
                    Expected   = "$($dep.detect.target)"
                    Detail     = if ($state -eq 'Ok') { '' } elseif ($state -eq 'OptionalMissing') { '可选未装' } else { '命令不在 PATH' }
                }
            }
            return @($items)
        }

        function New-GuardOverride {
            param([object[]]$Items, [int]$ExitCode = 1, [bool]$Available = $true, [string]$ErrorText = '')
            $plan = ConvertTo-TerminalEnvPlan -State @($Items)
            $data = [pscustomobject]@{
                environment = [pscustomobject]@{ GeneratedAt = '2000-01-01T00:00:00.0000000+00:00' }
                items       = @($Items)
                plan        = [pscustomobject]@{ Actions = @($plan.Actions); Summary = $plan.Summary }
            }
            return [pscustomobject]@{
                Available = $Available
                ExitCode  = if ($Available) { $ExitCode } else { $null }
                Data      = if ($Available) { $data } else { $null }
                Error     = $ErrorText
            }
        }

        function New-GuardSnapshot {
            param([object]$Override)
            $snap = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt `
                -EnvCheckOverride $Override -WingetAvailableOverride $true
            # 守卫只测 Windows 产品分支：固定平台，避免在非 Windows runner 上把分支翻成 unsupported。
            $snap.Platform = 'windows'
            # 去掉与本机 live 链接相关的注入动作，守卫只看合成 EnvCheck 产生的动作。
            $snap.Actions = @($snap.Actions | Where-Object { "$($_.Id)" -notlike 'wezterm-*' })
            return $snap
        }

        function Get-GuardPanel {
            param([string]$Html)
            $match = [regex]::Match($Html, '(?s)<h3 id="actions-title">需要你处理</h3>(.*?)<div class="panel health-panel">')
            if (-not $match.Success) { throw '未找到「需要你处理」面板' }
            return $match.Groups[1].Value
        }
    }

    It '守卫 · 全新机器：首屏含 Bootstrap、动作卡命令非空、无 all-clear' {
        $override = New-GuardOverride -Items (New-GuardEnvItems -AllMissing) -ExitCode 1
        $snap = New-GuardSnapshot $override
        # 合成态自检：没有任何 Ok 项，且动作全部来自注入的必装缺失。
        @($snap.EnvItems | Where-Object { "$($_.State)" -eq 'Ok' }).Count | Should -Be 0
        @($snap.EnvItems).Count | Should -Be @($script:Deps.dependencies).Count
        @($snap.Actions).Count | Should -BeGreaterThan 0 -Because '必装全缺失必须产生动作'

        $html = Format-PreviewHtml -Snapshot $snap
        # 首屏快照条按只读检测 → 安装/修复 → 生成本页三步排列。
        $snapshotBar = [regex]::Match($html, '(?s)<aside class="snapshot-bar".*?</aside>').Value
        $snapshotBar | Should -Match 'pwsh -NoProfile -File tools\\Invoke-EnvCheck\.ps1'
        $snapshotBar | Should -Match 'powershell -NoProfile -File tools\\Bootstrap\.ps1'
        $snapshotBar | Should -Match 'pwsh -NoProfile -File tools\\New-ConfigPreview\.ps1'

        $panel = Get-GuardPanel $html
        $panel | Should -Not -Match '没有需要你执行的修复动作'
        $panel | Should -Not -Match '生成时无需处理'
        $panel | Should -Match 'data-guide="bootstrap"'
        # 每张动作卡都必须有非空命令或明确入口。
        $cards = [regex]::Matches($panel, '(?s)<article class="action[^"]*"[^>]*>.*?</article>')
        $cards.Count | Should -BeGreaterThan 0
        foreach ($card in $cards) {
            $hasEntry = $card.Value -match 'data-action-entry='
            $cmd = [regex]::Match($card.Value, '(?s)<div class="cmd"><code>(.*?)</code>').Groups[1].Value.Trim()
            ($hasEntry -or $cmd) | Should -BeTrue -Because "动作卡必须有非空命令或明确入口：$($card.Value)"
        }
        # verdict 主行动指向动作面板。
        $verdict = [regex]::Match($html, '(?s)<article class="verdict[^"]*">(.*?)</article>').Groups[1].Value
        $verdict | Should -Match 'data-verdict-next="actions"'
    }

    It '守卫 · EnvCheck 失败：失败面板无「无需处理」且给出重跑入口' {
        $override = New-GuardOverride -Items @() -Available $false -ErrorText '模拟：守卫用例 EnvCheck 失败'
        $snap = New-GuardSnapshot $override
        [bool]$snap.Env.Available | Should -BeFalse
        @($snap.Actions).Count | Should -Be 0

        $html = Format-PreviewHtml -Snapshot $snap
        $panel = Get-GuardPanel $html
        $panel | Should -Match 'data-env-state="unknown"'
        $panel | Should -Not -Match '无需处理'
        $panel | Should -Not -Match '生成时无需处理'
        $panel | Should -Not -Match '没有需要你执行的修复动作'
        # 不知道 ≠ 没问题：必须给出可执行的重跑入口（powershell 回退 + pwsh）。
        $panel | Should -Match 'powershell -NoProfile -File tools\\Invoke-EnvCheck\.ps1'
        $panel | Should -Match 'pwsh -NoProfile -File tools\\Invoke-EnvCheck\.ps1'
        $snap.Verdict.Label | Should -Be '未检测'
    }

    It '守卫 · exit 3：声明环境不支持，不输出 winget 安装与 all-clear' {
        $override = New-GuardOverride -Items @() -ExitCode 3
        $snap = New-GuardSnapshot $override
        $html = Format-PreviewHtml -Snapshot $snap
        $panel = Get-GuardPanel $html
        $panel | Should -Match 'data-env-state="unsupported"'
        $panel | Should -Match '仅支持 Windows 10/11'
        $panel | Should -Not -Match 'winget install'
        $panel | Should -Not -Match 'data-winget="missing"'
        $panel | Should -Not -Match '无需处理'
        $panel | Should -Not -Match '生成时无需处理'
        $panel | Should -Not -Match '没有需要你执行的修复动作'
        $panel | Should -Match 'pwsh -NoProfile -File tools\\Invoke-EnvCheck\.ps1'
        $snap.Verdict.Label | Should -Be '环境不支持'
    }
}

Describe '布局整改：01/05 单列与快照通栏栏宽（DEC-050）' {
    BeforeAll {
        $script:LayoutTemplate = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'tools\preview\preview.template.html') -Raw
    }

    It '01 状态区单列：verdict 在上、动作面板在下，四格数字等分满宽' {
        $script:LayoutTemplate | Should -Match '\.status-grid\{display:grid;grid-template-columns:1fr;gap:18px;align-items:start\}'
        $script:LayoutTemplate | Should -Not -Match '\.status-grid\{[^}]*fr[^}]*fr[^}]*\}'
        $grid = [regex]::Match($script:LayoutTemplate, '(?s)<div class="status-grid">(.*?)<div class="panel health-panel">').Groups[1].Value
        $verdictIndex = $grid.IndexOf('<article class="verdict')
        $actionsIndex = $grid.IndexOf('<article class="panel" aria-labelledby="actions-title">')
        $verdictIndex | Should -BeGreaterOrEqual 0
        $actionsIndex | Should -BeGreaterThan $verdictIndex -Because 'verdict 卡必须在上，动作面板在下'
        $script:LayoutTemplate | Should -Match '\.numbers\{display:grid;grid-template-columns:repeat\(4,1fr\);gap:1px'
    }

    It '05 变更区单列：最近提交卡在上、变更日志在下，不再右栏 300px' {
        $script:LayoutTemplate | Should -Match '\.changes-grid\{display:grid;grid-template-columns:1fr;gap:18px;align-items:start\}'
        $script:LayoutTemplate | Should -Not -Match '\.changes-grid\{[^}]*300px'
        $grid = [regex]::Match($script:LayoutTemplate, '(?s)<div class="changes-grid">(.*?)</div>\s*</section>').Groups[1].Value
        $commitIndex = $grid.IndexOf('class="panel commit-card"')
        $changesIndex = $grid.IndexOf('{{CHANGES}}')
        $commitIndex | Should -BeGreaterOrEqual 0
        $changesIndex | Should -BeGreaterThan $commitIndex -Because '最近提交卡必须在变更日志之上'
    }

    It '生成的页面保留新顺序与章节锚点，导航行为不变' {
        $html = $script:Html
        $status = [regex]::Match($html, '(?s)<div class="status-grid">(.*?)<div class="panel health-panel">').Groups[1].Value
        $status.IndexOf('<article class="verdict') | Should -BeGreaterOrEqual 0
        $status.IndexOf('<article class="verdict') | Should -BeLessThan $status.IndexOf('aria-labelledby="actions-title"')
        $changesSection = [regex]::Match($html, '(?s)<section class="section" id="changes".*?</section>').Value
        $changesSection.IndexOf('commit-card') | Should -BeGreaterOrEqual 0
        $changesSection.IndexOf('commit-card') | Should -BeLessThan $changesSection.IndexOf('<article class="panel">')
        foreach ($anchor in @('id="status"', 'id="changes"', 'href="#status"', 'href="#changes"')) {
            $html | Should -Match ([regex]::Escape($anchor))
        }
    }
}

Describe '分享版脱敏（-Share，DEC-055）' {
    BeforeAll {
        $script:ShareSnapshot = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt -Share
        $script:ShareHtml = Format-PreviewHtml -Snapshot $script:ShareSnapshot

        # 本机版路径渲染不依赖 live 链接：干净 runner 上链接缺失时 Target 为空，
        # 仓库路径不会出现在 HTML 里。这里显式构造五条「已就位」的合成链接，
        # 让本机模式的渲染分支在任何 runner 上都确定出现真实路径。
        $userProfile = if ($env:USERPROFILE) { "$env:USERPROFILE" } else { "$env:HOME" }
        $script:UserProfileFixture = $userProfile
        $script:LocalLinkFixture = @(
            [pscustomobject]@{ Id = 'profile-link'; Label = 'PowerShell 配置目录'; Path = (Join-Path $userProfile 'Documents\PowerShell'); Expected = (Join-Path $script:RepoRoot 'PowerShell'); Target = (Join-Path $script:RepoRoot 'PowerShell'); LinkType = 'Junction'; State = 'ok' }
            [pscustomobject]@{ Id = 'bashrc-link'; Label = 'Git Bash 入口'; Path = (Join-Path $userProfile '.bashrc'); Expected = (Join-Path $script:RepoRoot 'Bash\.bashrc'); Target = (Join-Path $script:RepoRoot 'Bash\.bashrc'); LinkType = 'SymbolicLink'; State = 'ok' }
            [pscustomobject]@{ Id = 'bash-profile-link'; Label = 'Git Bash 登录入口'; Path = (Join-Path $userProfile '.bash_profile'); Expected = (Join-Path $script:RepoRoot 'Bash\.bash_profile'); Target = (Join-Path $script:RepoRoot 'Bash\.bash_profile'); LinkType = 'SymbolicLink'; State = 'ok' }
            [pscustomobject]@{ Id = 'wezterm-config-link'; Label = 'WezTerm 配置层'; Path = (Join-Path $userProfile '.config\wezterm\config'); Expected = (Join-Path $script:RepoRoot 'Wezterm\config'); Target = (Join-Path $script:RepoRoot 'Wezterm\config'); LinkType = 'Junction'; State = 'ok' }
            [pscustomobject]@{ Id = 'wezterm-events-link'; Label = 'WezTerm 事件层'; Path = (Join-Path $userProfile '.config\wezterm\events'); Expected = (Join-Path $script:RepoRoot 'Wezterm\events'); Target = (Join-Path $script:RepoRoot 'Wezterm\events'); LinkType = 'Junction'; State = 'ok' }
        )
        $script:LocalSnapshot = $script:Snapshot | Select-Object *
        $script:LocalSnapshot.Links = $script:LocalLinkFixture
        $script:LocalHtml = Format-PreviewHtml -Snapshot $script:LocalSnapshot
        $script:IdentityValues = @(
            @{ Name = '仓库路径'; Value = "$($script:RepoRoot)" }
            @{ Name = '用户目录'; Value = $userProfile }
            @{ Name = '用户名'; Value = [Environment]::UserName }
            @{ Name = '主机名'; Value = [Environment]::MachineName }
        ) | Where-Object { $_.Value -and $_.Value.Length -ge 2 }
    }

    It '分享版在数据层标记 ShareMode，本机版保持真实值' {
        $script:ShareSnapshot.ShareMode | Should -BeTrue
        $script:Snapshot.ShareMode | Should -BeFalse
        "$($script:ShareSnapshot.RepoRoot)" | Should -BeExactly '<repo>'
        "$($script:Snapshot.RepoRoot)" | Should -BeExactly $script:RepoRoot
    }

    It '分享版页面与内嵌 JSON 不含真实仓库路径、用户目录、用户名与主机名' {
        $blocks = @(
            $script:ShareHtml
            [regex]::Match($script:ShareHtml, '(?s)<script type="application/json" id="tc-stable">(.*?)</script>').Groups[1].Value
            [regex]::Match($script:ShareHtml, '(?s)<script type="application/json" id="tc-snapshot">(.*?)</script>').Groups[1].Value
        )
        foreach ($identity in $script:IdentityValues) {
            foreach ($block in $blocks) {
                $block | Should -Not -Match ([regex]::Escape($identity.Value)) -Because "分享版不得含$($identity.Name)"
            }
        }
        $script:ShareHtml | Should -Match '(&lt;|<)repo(&gt;|>)'
        $script:ShareHtml | Should -Match '(&lt;|<)user(&gt;|>)'
    }

    It '本机版仍渲染真实路径，供生成者自己排错（合成链接 fixture，不读 live 状态）' {
        $script:LocalSnapshot.ShareMode | Should -BeFalse
        # fixture 自检：五条合成链接的 Target 都指向仓库根，且 Path 都含用户目录。
        @($script:LocalLinkFixture | Where-Object { $_.Target -like "$($script:RepoRoot)*" }).Count | Should -Be 5
        @($script:LocalLinkFixture | Where-Object { $_.Path -like "$($script:UserProfileFixture)*" }).Count | Should -Be 5
        $script:LocalHtml | Should -Match ([regex]::Escape($script:RepoRoot))
        $script:LocalHtml | Should -Match ([regex]::Escape($script:UserProfileFixture))
    }

    It '-Check -Share 校验分享版；不带 -Share 时不接受分享版' {
        $sharePath = Join-Path $TestDrive 'config-preview.share.html'
        Set-Content -LiteralPath $sharePath -Value $script:ShareHtml -Encoding utf8NoBOM
        $shareResult = Test-PreviewPage -Path $sharePath -RepoRoot $script:RepoRoot -Share
        $shareResult.Ok | Should -BeTrue -Because ($shareResult.Issues -join '；')
        $localResult = Test-PreviewPage -Path $sharePath -RepoRoot $script:RepoRoot
        $localResult.Ok | Should -BeFalse
        @($localResult.Issues) | Should -Contain '页面内嵌清单与当前仓库真源不一致（本机版；仓库提交页请用 -Check -Share）：请重跑 tools/New-ConfigPreview.ps1'
    }

    It '分享版隐藏工作区脏标记，本机版仍显示未提交数量' {
        $share = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt -Share
        # 固定 git 可用与脏计数，避免依赖 runner 是否安装了 git 或工作区状态。
        $share.Git.Available = $true
        $share.Git.Short = 'testsha'
        $share.Git.Dirty = 3
        $shareHtml = Format-PreviewHtml -Snapshot $share
        $shareHtml | Should -Not -Match '处未提交'
        $shareHtml | Should -Not -Match '生成时工作区'
        $shareHtml | Should -Match '· 分享版'
        $shareSnapshotJson = [regex]::Match($shareHtml, '(?s)<script type="application/json" id="tc-snapshot">(.*?)</script>').Groups[1].Value | ConvertFrom-Json
        $shareSnapshotJson.git.dirty | Should -BeNullOrEmpty

        $local = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -SkipPrompt
        $local.Git.Available = $true
        $local.Git.Short = 'testsha'
        $local.Git.Dirty = 3
        $localHtml = Format-PreviewHtml -Snapshot $local
        $localHtml | Should -Match '生成时 3 处未提交'
        $localHtml | Should -Match '生成时工作区 3 处未提交'
        $localSnapshotJson = [regex]::Match($localHtml, '(?s)<script type="application/json" id="tc-snapshot">(.*?)</script>').Groups[1].Value | ConvertFrom-Json
        $localSnapshotJson.git.dirty | Should -Be 3
    }

    It '分享版提示符预览不含用户名@主机名（引擎可用时）' {
        $snap = Get-PreviewSnapshot -RepoRoot $script:RepoRoot -SkipStartup -Share
        if ("$($snap.Prompt.CurrentHtml)" -match 'prompt-empty') {
            Set-ItResult -Skipped -Because '本机没有可用的提示符引擎，提示符预览未渲染'
            return
        }
        $snap.Prompt.CurrentHtml | Should -Not -Match ([regex]::Escape([Environment]::UserName))
        $snap.Prompt.CurrentHtml | Should -Not -Match ([regex]::Escape([Environment]::MachineName))
    }
}
