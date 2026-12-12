#Requires -Version 7.0
<#
.SYNOPSIS
  oh-my-posh 主题选择与 erge profile theme 的单测。

.DESCRIPTION
  覆盖：主题列表/当前值解析、未知主题不写文件、groups.json 写回格式稳定、
  幂等（切到当前主题无 diff）、命令参数校验。
  写回用例一律在 TestDrive 的副本上运行，不碰仓库真源。
#>
BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
    $script:GroupsModule = Join-Path $script:RepoRoot 'PowerShell\Modules\TerminalConfig.Groups\TerminalConfig.Groups.psm1'
    $script:ProfileModule = Join-Path $script:RepoRoot 'PowerShell\Modules\TerminalConfig.Profile\TerminalConfig.Profile.psd1'
    $script:GroupsPath = Join-Path $script:RepoRoot 'tools\profile\groups.json'
    $script:ThemesDir = Join-Path $script:RepoRoot 'PowerShell\themes'

    Import-Module $script:GroupsModule -Force
    Import-Module $script:ProfileModule -Force

    function Get-BytesKey {
        param([Parameter(Mandatory)][string]$Path)
        return [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($Path))
    }

    function New-TempGroupsCopy {
        $path = Join-Path $TestDrive ("groups-{0}.json" -f ([guid]::NewGuid().ToString('N')))
        Copy-Item -LiteralPath $script:GroupsPath -Destination $path
        return $path
    }
}

Describe '主题列表与当前值' {
    It '主题列表来自 PowerShell/themes/*.omp.json 真源，不硬编码' {
        $expected = @(
            Get-ChildItem -LiteralPath $script:ThemesDir -Filter '*.omp.json' -File |
                Sort-Object Name |
                ForEach-Object { $_.BaseName -replace '\.omp$', '' }
        )
        $catalog = @(Get-ProfileThemeCatalog -ThemesDir $script:ThemesDir)
        ($catalog.Id -join ',') | Should -Be ($expected -join ',')
        foreach ($theme in $catalog) {
            "$($theme.Relative)" | Should -Be "PowerShell/themes/$($theme.Id).omp.json"
            "$($theme.File)" | Should -Exist
        }
    }

    It '当前主题从 groups.json 的 brand.prompt poshTheme 解析' {
        $current = Get-ProfilePoshTheme -ManifestPath $script:GroupsPath
        $doc = Get-Content -LiteralPath $script:GroupsPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $group = @($doc.groups | Where-Object { "$($_.id)" -eq 'brand.prompt' })[0]
        $item = @($group.items | Where-Object { "$($_.type)" -eq 'poshTheme' })[0]
        $expectedId = [System.IO.Path]::GetFileNameWithoutExtension([System.IO.Path]::GetFileNameWithoutExtension("$($item.theme)"))
        "$($current.Theme)" | Should -Be "$($item.theme)"
        "$($current.ThemeId)" | Should -Be $expectedId
    }
}

Describe 'erge profile theme 写回 groups.json' {
    It '未知主题：报错、列出可选值、不写文件' {
        $path = New-TempGroupsCopy
        $before = Get-BytesKey -Path $path
        $result = Set-ProfilePoshTheme -ManifestPath $path -ThemesDir $script:ThemesDir -ThemeId 'no-such-theme'
        $result.Ok | Should -BeFalse
        $result.Changed | Should -BeFalse
        "$($result.Error)" | Should -Match '未知主题'
        @($result.Available) | Should -Contain 'unicorn'
        Get-BytesKey -Path $path | Should -Be $before
    }

    It '切换主题只改 poshTheme 一行，缩进/换行/末尾换行保持稳定' {
        $path = New-TempGroupsCopy
        $beforeText = Get-Content -LiteralPath $path -Raw -Encoding UTF8
        $result = Set-ProfilePoshTheme -ManifestPath $path -ThemesDir $script:ThemesDir -ThemeId 'jandedobbeleer'
        $result.Ok | Should -BeTrue
        $result.Changed | Should -BeTrue
        "$($result.Previous)" | Should -Be 'unicorn'
        "$($result.Theme)" | Should -Be 'jandedobbeleer'
        "$($result.ThemeFile)" | Should -Be 'PowerShell/themes/jandedobbeleer.omp.json'

        $afterText = Get-Content -LiteralPath $path -Raw -Encoding UTF8
        $afterText | Should -Match '"theme": "themes/jandedobbeleer\.omp\.json"'
        $afterText | Should -Not -Match '"theme": "themes/unicorn\.omp\.json"'
        { $afterText | ConvertFrom-Json } | Should -Not -Throw

        $beforeLines = ($beforeText -replace "`r`n", "`n").TrimEnd("`n") -split "`n"
        $afterLines = ($afterText -replace "`r`n", "`n").TrimEnd("`n") -split "`n"
        $afterLines.Count | Should -Be $beforeLines.Count
        $diff = 0
        for ($i = 0; $i -lt $beforeLines.Count; $i++) {
            if ($beforeLines[$i] -ne $afterLines[$i]) { $diff++ }
        }
        $diff | Should -Be 1

        ([regex]::Matches($beforeText, "`r`n").Count -gt 0) | Should -Be ([regex]::Matches($afterText, "`r`n").Count -gt 0)
        $afterText.EndsWith("`n") | Should -Be $beforeText.EndsWith("`n")
    }

    It '幂等：切到当前主题不产生 diff' {
        $path = New-TempGroupsCopy
        $current = Get-ProfilePoshTheme -ManifestPath $path
        $before = Get-BytesKey -Path $path
        $result = Set-ProfilePoshTheme -ManifestPath $path -ThemesDir $script:ThemesDir -ThemeId $current.ThemeId
        $result.Ok | Should -BeTrue
        $result.Changed | Should -BeFalse
        Get-BytesKey -Path $path | Should -Be $before
    }
}

Describe 'erge profile theme 命令输出与参数校验' {
    It '无参数列出主题并标出当前值' {
        $out = (& { Show-ErgeProfile -Arguments @('theme') } 6>&1 | Out-String)
        $out | Should -Match 'oh-my-posh 主题'
        $out | Should -Match 'PowerShell/themes/\*\.omp\.json'
        foreach ($theme in @(Get-ProfileThemeCatalog -ThemesDir $script:ThemesDir)) {
            $out | Should -Match ([regex]::Escape($theme.Id))
        }
        $out | Should -Match '当前'
        $out | Should -Match 'erge profile theme <id>'
    }

    It '未知主题报错并列出可选值，不改仓库真源' {
        $before = Get-BytesKey -Path $script:GroupsPath
        $out = (& { Show-ErgeProfile -Arguments @('theme', 'no-such-theme') } 6>&1 | Out-String)
        $out | Should -Match '未知主题'
        $out | Should -Match '可选：'
        $out | Should -Match 'unicorn'
        Get-BytesKey -Path $script:GroupsPath | Should -Be $before
    }

    It '多余参数给出用法，不写文件' {
        $before = Get-BytesKey -Path $script:GroupsPath
        $out = (& { Show-ErgeProfile -Arguments @('theme', 'unicorn', 'extra') } 6>&1 | Out-String)
        $out | Should -Match '用法：erge profile theme \[<id>\]'
        Get-BytesKey -Path $script:GroupsPath | Should -Be $before
    }
}
