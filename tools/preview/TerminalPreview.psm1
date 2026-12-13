#Requires -Version 7.0
<#
.SYNOPSIS
  配置总览页（情境仪表盘）的数据层与渲染层。

.DESCRIPTION
  设计依据：docs/design/config-preview-dashboard.md。
  所有数据在生成期从真源计算，页面只负责渲染；拿不到的数据写「未检测」，
  不写成事实。

  真源：
    tools/Invoke-EnvCheck.ps1 -Json        健康 / 缺失 / 漂移 / 可选 / 退出码
    tools/env/deps.json                    依赖清单
    tools/profile/groups.json + help.json  分组、键位、别名、函数、帮助
    profile.local.json                     用户选择层（gitignore）
    live 链接（Documents\PowerShell、~/.bashrc、~/.bash_profile、~/.config/wezterm）
    PowerShell/themes/*.omp.json           主题与提示符预览
    %LOCALAPPDATA%\TerminalConfig\cache    启动产物新鲜度
    CHANGELOG.md                           最近变更
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:DefaultRepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$script:PaletteCache = $null

function Get-PreviewRepoRoot {
    param([string]$RepoRoot)
    if ($RepoRoot) { return (Resolve-Path -LiteralPath $RepoRoot).Path }
    return $script:DefaultRepoRoot
}

function ConvertTo-HtmlText {
    param([AllowNull()][string]$Text)
    if ($null -eq $Text) { return '' }
    return [System.Net.WebUtility]::HtmlEncode($Text)
}

function ConvertTo-SafeJson {
    param($Value, [int]$Depth = 12)
    return ($Value | ConvertTo-Json -Depth $Depth -Compress)
}

function ConvertTo-PreviewJsonForHtml {
    param($Value, [int]$Depth = 12)
    return (ConvertTo-SafeJson -Value $Value -Depth $Depth).Replace('</', '<\/')
}

# ---------------------------------------------------------------- 颜色与对比度

function Get-PreviewPalette {
    param([string]$RepoRoot)
    if ($script:PaletteCache) { return $script:PaletteCache }
    $root = Get-PreviewRepoRoot -RepoRoot $RepoRoot
    $module = Join-Path $root 'PowerShell\Modules\TerminalConfig.Palette\TerminalConfig.Palette.psd1'
    if (-not (Test-Path -LiteralPath $module)) { throw "调色板模块不存在：$module" }
    Import-Module $module -Force
    $map = [ordered]@{}
    foreach ($entry in (Get-ErgePaletteName)) {
        $rgb = @($entry.Rgb -split ';' | ForEach-Object { [int]$_ })
        $map["$($entry.Semantic)"] = [pscustomobject]@{
            Name   = "$($entry.Semantic)"
            Legacy = "$($entry.Legacy)"
            Rgb    = $rgb
            Css    = "rgb($($rgb[0]),$($rgb[1]),$($rgb[2]))"
            Hex    = ('#{0:x2}{1:x2}{2:x2}' -f $rgb[0], $rgb[1], $rgb[2])
        }
    }
    $script:PaletteCache = $map
    return $map
}

function Get-MixedRgb {
    param(
        [Parameter(Mandatory)][int[]]$A,
        [Parameter(Mandatory)][int[]]$B,
        [Parameter(Mandatory)][double]$WeightA
    )
    $w = [math]::Max(0.0, [math]::Min(1.0, $WeightA))
    return @(
        [int][math]::Round($A[0] * $w + $B[0] * (1 - $w))
        [int][math]::Round($A[1] * $w + $B[1] * (1 - $w))
        [int][math]::Round($A[2] * $w + $B[2] * (1 - $w))
    )
}

function ConvertTo-RgbCss {
    param([int[]]$Rgb)
    return "rgb($($Rgb[0]),$($Rgb[1]),$($Rgb[2]))"
}

function Get-RelativeLuminance {
    param([int[]]$Rgb)
    $channels = foreach ($value in $Rgb) {
        $s = $value / 255.0
        if ($s -le 0.04045) { $s / 12.92 } else { [math]::Pow((($s + 0.055) / 1.055), 2.4) }
    }
    return 0.2126 * $channels[0] + 0.7152 * $channels[1] + 0.0722 * $channels[2]
}

function Get-ContrastRatio {
    param([int[]]$Foreground, [int[]]$Background)
    $l1 = Get-RelativeLuminance -Rgb $Foreground
    $l2 = Get-RelativeLuminance -Rgb $Background
    $light = [math]::Max($l1, $l2)
    $dark = [math]::Min($l1, $l2)
    return [math]::Round(($light + 0.05) / ($dark + 0.05), 2)
}

function ConvertFrom-HexColor {
    param([Parameter(Mandatory)][string]$Hex)
    $clean = $Hex.Trim().TrimStart('#')
    if ($clean.Length -ne 6) { throw "颜色格式不支持（需要 6 位 hex）：$Hex" }
    return @(
        [Convert]::ToInt32($clean.Substring(0, 2), 16)
        [Convert]::ToInt32($clean.Substring(2, 2), 16)
        [Convert]::ToInt32($clean.Substring(4, 2), 16)
    )
}

function Get-PreviewPageThemePath {
    param([string]$RepoRoot)
    return (Join-Path (Get-PreviewRepoRoot -RepoRoot $RepoRoot) 'tools\preview\erge-theme.json')
}

function Get-PreviewStatusRgb {
    param($Theme, [string]$Role)
    $base = ConvertFrom-HexColor -Hex "$($Theme.$Role)"
    if ("$($Theme.statusSource)" -eq 'on-dark') {
        $mix = [double]$Theme.onDarkMix.$Role
        return Get-MixedRgb -A $base -B @(255, 255, 255) -WeightA $mix
    }
    return $base
}

function Get-PreviewThemeTokenSet {
    param([string]$RepoRoot, [string]$ThemePath)
    $path = if ($ThemePath) { $ThemePath } else { Get-PreviewPageThemePath -RepoRoot $RepoRoot }
    if (-not (Test-Path -LiteralPath $path)) { throw "页面主题数据不存在：$path" }
    $doc = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
    $default = "$($doc.default)"
    if ($default -notin @('dark', 'light')) { throw "页面主题默认值非法：$default" }

    $canonical = @(
        'bg', 'bg-surface', 'bg-surface-2', 'card', 'text', 'text-muted', 'text-dim',
        'border', 'control-line', 'hairline', 'accent', 'accent-hover', 'accent-foreground', 'accent-text',
        'focus', 'ok', 'warn', 'danger', 'info', 'pill-text', 'nav-active-text'
    )
    $themes = [ordered]@{}
    $allRows = [System.Collections.Generic.List[object]]::new()

    foreach ($id in @('dark', 'light')) {
        $theme = $doc.themes.$id
        if (-not $theme) { throw "页面主题缺少 $id 定义" }
        $label = "$($theme.label)"
        $bg = ConvertFrom-HexColor -Hex "$($theme.bg)"
        $surface = ConvertFrom-HexColor -Hex "$($theme.bgSurface)"
        $surface2 = ConvertFrom-HexColor -Hex "$($theme.bgSurface2)"
        $card = ConvertFrom-HexColor -Hex "$($theme.card)"
        $text = ConvertFrom-HexColor -Hex "$($theme.text)"
        $textMuted = ConvertFrom-HexColor -Hex "$($theme.textMuted)"
        $textDim = ConvertFrom-HexColor -Hex "$($theme.textDim)"
        $border = ConvertFrom-HexColor -Hex "$($theme.border)"
        $hairline = ConvertFrom-HexColor -Hex "$($theme.hairline)"
        $accent = ConvertFrom-HexColor -Hex "$($theme.accent)"
        $accentHover = ConvertFrom-HexColor -Hex "$($theme.accentHover)"
        $accentFg = ConvertFrom-HexColor -Hex "$($theme.accentForeground)"
        $accentText = ConvertFrom-HexColor -Hex "$($theme.accentSecondary)"
        # 品牌两档：大字/装饰档（--brand，门槛 3:1）与小字档（--brand-text，门槛 4.5:1）。
        # 取值来自 erge-theme.json 的 brandLarge / brandText：主题自带的品牌色位，不在代码里写死。
        $brandLarge = ConvertFrom-HexColor -Hex "$($theme.brandLarge)"
        $brandText = ConvertFrom-HexColor -Hex "$($theme.brandText)"
        # 激活导航文字档：夜灯取更浅的暖橙、晨光取更醒目的品牌橙；仅用于导航激活 tab 的 13px 文字。
        $navActiveText = ConvertFrom-HexColor -Hex "$($theme.navActiveText)"
        $focus = ConvertFrom-HexColor -Hex "$($theme.focus)"
        $ok = Get-PreviewStatusRgb -Theme $theme -Role 'ok'
        $warn = Get-PreviewStatusRgb -Theme $theme -Role 'warn'
        $danger = Get-PreviewStatusRgb -Theme $theme -Role 'danger'
        $info = Get-PreviewStatusRgb -Theme $theme -Role 'info'
        # 填充状态色的文字：深色主题用主题的 accent-foreground（近黑），浅色主题用 bg（暖纸白）。
        $pillText = if ($id -eq 'dark') { $accentFg } else { $bg }
        # 表单控件边界：--line 对控件底不足 3:1，用正文色与边框色混合到刚好 ≥3:1（夜灯 #706960，晨光 #89857F）。
        $controlBorder = Get-MixedRgb -A $text -B $border -WeightA $(if ($id -eq 'dark') { 0.30 } else { 0.44 })

        $rgb = [ordered]@{
            'bg'               = $bg
            'bg-surface'       = $surface
            'bg-surface-2'     = $surface2
            'card'             = $card
            'text'             = $text
            'text-muted'       = $textMuted
            'text-dim'         = $textDim
            'border'           = $border
            'control-line'     = $controlBorder
            'hairline'         = $hairline
            'accent'           = $accent
            'accent-hover'     = $accentHover
            'accent-foreground' = $accentFg
            'accent-text'      = $accentText
            'brand'            = $brandLarge
            'brand-text'       = $brandText
            'nav-active-text'  = $navActiveText
            'focus'            = $focus
            'ok'               = $ok
            'warn'             = $warn
            'danger'           = $danger
            'info'             = $info
            'pill-text'        = $pillText
        }

        $tokens = [ordered]@{}
        foreach ($name in $canonical) { $tokens[$name] = ConvertTo-RgbCss $rgb[$name] }
        # 兼容模板既有变量名；新增规则优先使用上面的语义名。
        $tokens['panel'] = $tokens['bg-surface']
        $tokens['panel2'] = $tokens['bg-surface-2']
        $tokens['line'] = $tokens['border']
        $tokens['code'] = $tokens['card']
        $tokens['dim'] = $tokens['text-muted']
        $tokens['muted'] = $tokens['text-dim']
        $tokens['brand'] = ConvertTo-RgbCss $brandLarge
        $tokens['brand-text'] = ConvertTo-RgbCss $brandText
        $tokens['link'] = $tokens['accent-text']
        $tokens['high'] = ConvertTo-RgbCss (ConvertFrom-HexColor -Hex "$($theme.accentSecondary)")

        # 只列模板实际使用的组合（选择器 → 前景/背景）。改模板配色时同步改这里。
        $pairs = @(
            @{ Name = 'text / bg · 正文'; Fg = $text; Bg = $bg; Min = 4.5; Scope = '正文' }
            @{ Name = 'text / bg-surface · 正文'; Fg = $text; Bg = $surface; Min = 4.5; Scope = '正文' }
            @{ Name = 'text / bg-surface-2 · 正文'; Fg = $text; Bg = $surface2; Min = 4.5; Scope = '正文' }
            @{ Name = 'text / card · 正文'; Fg = $text; Bg = $card; Min = 4.5; Scope = '正文' }
            @{ Name = 'text-muted / bg · 小字'; Fg = $textMuted; Bg = $bg; Min = 4.5; Scope = '小字' }
            @{ Name = 'text-muted / bg-surface · 小字'; Fg = $textMuted; Bg = $surface; Min = 4.5; Scope = '小字' }
            @{ Name = 'text-muted / bg-surface-2 · 小字'; Fg = $textMuted; Bg = $surface2; Min = 4.5; Scope = '小字' }
            @{ Name = 'text-muted / card · 小字'; Fg = $textMuted; Bg = $card; Min = 4.5; Scope = '小字' }
            @{ Name = 'accent-text / bg · 链接与强调'; Fg = $accentText; Bg = $bg; Min = 4.5; Scope = '链接' }
            @{ Name = 'accent-text / bg-surface · 链接与强调'; Fg = $accentText; Bg = $surface; Min = 4.5; Scope = '链接' }
            @{ Name = 'accent-text / bg-surface-2 · 链接与强调'; Fg = $accentText; Bg = $surface2; Min = 4.5; Scope = '链接' }
            @{ Name = 'accent-text / card · 链接与强调'; Fg = $accentText; Bg = $card; Min = 4.5; Scope = '链接' }
            @{ Name = 'danger / bg-surface · 漂移提示'; Fg = $danger; Bg = $surface; Min = 4.5; Scope = '状态文字' }
            @{ Name = 'pill-text / ok · 状态胶囊'; Fg = $pillText; Bg = $ok; Min = 4.5; Scope = '胶囊' }
            @{ Name = 'pill-text / warn · 状态胶囊'; Fg = $pillText; Bg = $warn; Min = 4.5; Scope = '胶囊' }
            @{ Name = 'pill-text / danger · 状态胶囊'; Fg = $pillText; Bg = $danger; Min = 4.5; Scope = '胶囊' }
            @{ Name = 'pill-text / info · 状态胶囊'; Fg = $pillText; Bg = $info; Min = 4.5; Scope = '胶囊' }
            @{ Name = 'accent-foreground / accent · 主题按钮'; Fg = $accentFg; Bg = $accent; Min = 4.5; Scope = '胶囊' }
            @{ Name = 'text-dim / bg · 仅大字/装饰'; Fg = $textDim; Bg = $bg; Min = 3.0; Scope = '大字/装饰' }
            @{ Name = 'text-dim / bg-surface · 未知状态边框'; Fg = $textDim; Bg = $surface; Min = 3.0; Scope = '大字/装饰' }
            @{ Name = 'ok / bg-surface-2 · 大数字'; Fg = $ok; Bg = $surface2; Min = 3.0; Scope = '大字/装饰' }
            @{ Name = 'ok / bg · 判决边框'; Fg = $ok; Bg = $bg; Min = 3.0; Scope = '非文字' }
            @{ Name = 'warn / bg · 判决边框'; Fg = $warn; Bg = $bg; Min = 3.0; Scope = '非文字' }
            @{ Name = 'danger / bg · 判决边框'; Fg = $danger; Bg = $bg; Min = 3.0; Scope = '非文字' }
            @{ Name = 'warn / bg-surface-2 · 行动卡边框'; Fg = $warn; Bg = $surface2; Min = 3.0; Scope = '非文字' }
            @{ Name = 'danger / bg-surface-2 · 行动卡边框'; Fg = $danger; Bg = $surface2; Min = 3.0; Scope = '非文字' }
            @{ Name = 'focus / bg · 焦点环'; Fg = $focus; Bg = $bg; Min = 3.0; Scope = '非文字' }
            @{ Name = 'focus / bg-surface-2 · 焦点环'; Fg = $focus; Bg = $surface2; Min = 3.0; Scope = '非文字' }
            # 品牌两档：大字/装饰用 --brand（3:1），小字用 --brand-text（4.5:1）。
            @{ Name = 'brand / bg · 标题强调（大字）'; Fg = $brandLarge; Bg = $bg; Min = 3.0; Scope = '大字/装饰' }
            @{ Name = 'brand / bg-surface · 大字品牌档'; Fg = $brandLarge; Bg = $surface; Min = 3.0; Scope = '大字/装饰' }
            @{ Name = 'brand / bg-surface-2 · 大字品牌档'; Fg = $brandLarge; Bg = $surface2; Min = 3.0; Scope = '大字/装饰' }
            @{ Name = 'brand / card · 大字品牌档'; Fg = $brandLarge; Bg = $card; Min = 3.0; Scope = '大字/装饰' }
            @{ Name = 'brand-text / bg · 小字品牌档'; Fg = $brandText; Bg = $bg; Min = 4.5; Scope = '小字' }
            @{ Name = 'brand-text / bg-surface · 小字品牌档'; Fg = $brandText; Bg = $surface; Min = 4.5; Scope = '小字' }
            @{ Name = 'brand-text / bg-surface-2 · 小字品牌档'; Fg = $brandText; Bg = $surface2; Min = 4.5; Scope = '小字' }
            @{ Name = 'brand-text / card · 小字品牌档'; Fg = $brandText; Bg = $card; Min = 4.5; Scope = '小字' }
            # 激活导航文字：13px 小字，可能浮在任意表面之上（sticky 导航滚动叠加），四种表面均需 ≥4.5:1。
            @{ Name = 'nav-active-text / bg · 激活导航文字'; Fg = $navActiveText; Bg = $bg; Min = 4.5; Scope = '小字' }
            @{ Name = 'nav-active-text / bg-surface · 激活导航文字'; Fg = $navActiveText; Bg = $surface; Min = 4.5; Scope = '小字' }
            @{ Name = 'nav-active-text / bg-surface-2 · 激活导航文字'; Fg = $navActiveText; Bg = $surface2; Min = 4.5; Scope = '小字' }
            @{ Name = 'nav-active-text / card · 激活导航文字'; Fg = $navActiveText; Bg = $card; Min = 4.5; Scope = '小字' }
        )

        $report = foreach ($pair in $pairs) {
            $ratio = Get-ContrastRatio -Foreground $pair.Fg -Background $pair.Bg
            $row = [pscustomobject]@{
                Theme   = $label
                ThemeId = $id
                Name    = $pair.Name
                FgCss   = ConvertTo-RgbCss $pair.Fg
                BgCss   = ConvertTo-RgbCss $pair.Bg
                Ratio   = $ratio
                Min     = $pair.Min
                Scope   = $pair.Scope
                Pass    = $ratio -ge $pair.Min
            }
            $allRows.Add($row)
            $row
        }

        $themes[$id] = [pscustomobject]@{
            Id         = $id
            Label      = $label
            Source     = "$($doc.source.$id.ref)"
            ThemeName  = "$($doc.source.$id.theme)"
            StatusMode = "$($theme.statusSource)"
            Tokens     = $tokens
            Rgb        = $rgb
            TokenNames = $canonical
            Report     = @($report)
        }
    }

    return [pscustomobject]@{
        Default = $default
        Themes  = $themes
        Report  = @($allRows)
    }
}

function Get-PreviewContrastReport {
    param([string]$RepoRoot, [string]$ThemePath)
    $theme = Get-PreviewThemeTokenSet -RepoRoot $RepoRoot -ThemePath $ThemePath
    return $theme.Report
}

# ---------------------------------------------------------------- 提示符渲染

function Get-PreviewAnsiHtml {
    param([string]$Text)
    $Text = $Text -replace '\x1b\][^\x07\x1b]*(\x07|\x1b\\)', ''
    $Text = $Text -replace '[\x07\x08\x0b\x0c\x0e-\x1a\x1c-\x1f]', ''
    $esc = [char]27
    $sb = [System.Text.StringBuilder]::new()
    $fg = $null; $bg = $null; $bold = $false; $reverse = $false; $open = $false; $currentStyle = $null
    $parts = $Text.Split($esc)
    for ($i = 0; $i -lt $parts.Count; $i++) {
        $chunk = $parts[$i]
        if ($i -ge 1) {
            $match = [regex]::Match($chunk, '^\[?([0-9;]*)m')
            if ($match.Success) {
                $codes = @(if ($match.Groups[1].Value -eq '') { '0' } else { $match.Groups[1].Value -split ';' })
                for ($j = 0; $j -lt $codes.Count; $j++) {
                    switch ($codes[$j]) {
                        '0' { $fg = $null; $bg = $null; $bold = $false; $reverse = $false }
                        '1' { $bold = $true }
                        '3' { } # italic: 页面不引入额外字体样式
                        '7' { $reverse = $true }
                        '27' { $reverse = $false }
                        '39' { $fg = $null }
                        '49' { $bg = $null }
                        '38' {
                            if (($j + 2) -lt $codes.Count -and $codes[$j + 1] -eq '5') {
                                $fg = ConvertFrom-Preview256 ([int]$codes[$j + 2]); $j += 2
                            }
                            elseif (($j + 4) -lt $codes.Count -and $codes[$j + 1] -eq '2') {
                                $fg = "rgb($($codes[$j + 2]),$($codes[$j + 3]),$($codes[$j + 4]))"; $j += 4
                            }
                        }
                        '48' {
                            if (($j + 2) -lt $codes.Count -and $codes[$j + 1] -eq '5') {
                                $bg = ConvertFrom-Preview256 ([int]$codes[$j + 2]); $j += 2
                            }
                            elseif (($j + 4) -lt $codes.Count -and $codes[$j + 1] -eq '2') {
                                $bg = "rgb($($codes[$j + 2]),$($codes[$j + 3]),$($codes[$j + 4]))"; $j += 4
                            }
                        }
                    }
                }
                $chunk = $chunk.Substring($match.Length)
            }
            else {
                $control = [regex]::Match($chunk, '^\[[0-9;?]*[A-Za-z]')
                if ($control.Success) { $chunk = $chunk.Substring($control.Length) }
                elseif ($chunk.Length -gt 0) { $chunk = $chunk.Substring(1) }
            }
        }
        if ($chunk -ne '') {
            $chunk = $chunk -replace ' {3,}', '  '
            $effectiveFg = if ($reverse) { $bg } else { $fg }
            $effectiveBg = if ($reverse) { $fg } else { $bg }
            $style = ''
            if ($effectiveFg) { $style += "color:$effectiveFg;" }
            if ($effectiveBg) { $style += "background-color:$effectiveBg;" }
            if ($bold) { $style += 'font-weight:bold;' }
            if ($style -ne $currentStyle) {
                if ($open) { $null = $sb.Append('</span>'); $open = $false }
                if ($style) { $null = $sb.Append("<span style='$style'>"); $open = $true }
                $currentStyle = $style
            }
            $null = $sb.Append([System.Net.WebUtility]::HtmlEncode($chunk))
        }
    }
    if ($open) { $null = $sb.Append('</span>') }
    return $sb.ToString()
}

function ConvertFrom-Preview256 {
    param([int]$Number)
    $cube = @(0, 95, 135, 175, 215, 255)
    if ($Number -lt 0) { return $null }
    if ($Number -lt 16) {
        $basic = @('#000000', '#800000', '#008000', '#808000', '#000080', '#800080', '#008080', '#c0c0c0', '#808080', '#ff0000', '#00ff00', '#ffff00', '#0000ff', '#ff00ff', '#00ffff', '#ffffff')
        return $basic[$Number]
    }
    if ($Number -lt 232) {
        $Number -= 16
        $r = [int]($Number / 36); $g = [int](($Number % 36) / 6); $b = $Number % 6
        return "rgb($($cube[$r]),$($cube[$g]),$($cube[$b]))"
    }
    $value = 8 + 10 * ($Number - 232)
    return "rgb($value,$value,$value)"
}

function Invoke-PreviewProcess {
    param(
        [Parameter(Mandatory)][string]$FileName,
        [Parameter(Mandatory)][string]$Arguments,
        [string]$WorkingDirectory
    )
    try {
        $info = [System.Diagnostics.ProcessStartInfo]::new()
        $info.FileName = $FileName
        $info.Arguments = $Arguments
        $info.UseShellExecute = $false
        $info.RedirectStandardOutput = $true
        $info.RedirectStandardError = $true
        $info.CreateNoWindow = $true
        $info.StandardOutputEncoding = [System.Text.UTF8Encoding]::new($false)
        $info.StandardErrorEncoding = [System.Text.UTF8Encoding]::new($false)
        if ($WorkingDirectory) { $info.WorkingDirectory = $WorkingDirectory }
        $process = [System.Diagnostics.Process]::Start($info)
        $stdout = $process.StandardOutput.ReadToEnd()
        $null = $process.StandardError.ReadToEnd()
        $process.WaitForExit(15000) | Out-Null
        return $stdout
    }
    catch { return '' }
}

function Get-PreviewOmpPrompt {
    param([string]$ConfigPath, [string]$RepoRoot)
    if (-not (Get-Command oh-my-posh -ErrorAction SilentlyContinue)) { return '' }
    return Invoke-PreviewProcess -FileName 'oh-my-posh' -Arguments "print primary --config `"$ConfigPath`" --shell pwsh" -WorkingDirectory $RepoRoot
}

function Get-PreviewStarshipPrompt {
    param([string]$ConfigPath, [string]$RepoRoot)
    if (-not (Get-Command starship -ErrorAction SilentlyContinue)) { return '' }
    return Invoke-PreviewProcess -FileName 'starship' -Arguments "prompt --config `"$ConfigPath`"" -WorkingDirectory $RepoRoot
}

# ---------------------------------------------------------------- 环境与分组

function Get-PreviewEnvCheck {
    param([string]$RepoRoot)
    try {
        $raw = & pwsh -NoProfile -File (Join-Path $RepoRoot 'tools\Invoke-EnvCheck.ps1') -Json 2>$null
        $exitCode = $LASTEXITCODE
        $json = ($raw -join "`n") | ConvertFrom-Json
        return [pscustomobject]@{
            Available = $true
            ExitCode  = $exitCode
            Data      = $json
            Error     = ''
        }
    }
    catch {
        return [pscustomobject]@{
            Available = $false
            ExitCode  = $null
            Data      = $null
            Error     = $_.Exception.Message
        }
    }
}

function Get-PreviewPlan {
    param([string]$RepoRoot, $EnvState)
    $groupsModule = Join-Path $RepoRoot 'PowerShell\Modules\TerminalConfig.Groups\TerminalConfig.Groups.psm1'
    Import-Module $groupsModule -Force
    $manifest = Get-ProfileManifest -ManifestPath (Join-Path $RepoRoot 'tools\profile\groups.json') -HelpPath (Join-Path $RepoRoot 'tools\profile\help.json')
    $selection = Get-ProfileLocalSelection -Path (Join-Path $RepoRoot 'profile.local.json')
    $stateMap = @{}
    if ($EnvState) { foreach ($key in $EnvState.Keys) { $stateMap[$key] = $EnvState[$key] } }
    $plan = Get-ProfilePlan -Manifest $manifest -Selection $selection -EnvState $stateMap -Shell @('pwsh')
    $counts = [ordered]@{ loaded = 0; disabled = 0; skipped = 0; failed = 0 }
    foreach ($group in @($plan.Groups)) {
        if ($counts.Contains($group.Status)) { $counts[$group.Status]++ }
    }
    return [pscustomobject]@{
        Manifest        = $manifest
        Selection       = $selection
        Groups          = @($plan.Groups)
        Counts          = $counts
        StageCount      = $plan.StageCount
        SelectionSource = $selection.Source
        Warning         = $selection.Warning
    }
}

function Get-PreviewEnvStateMap {
    param($EnvData)
    $map = @{}
    if ($EnvData -and $EnvData.PSObject.Properties['items']) {
        foreach ($item in @($EnvData.items)) {
            $map["$($item.Id)"] = ("$($item.State)" -eq 'Ok')
        }
    }
    return $map
}

# ---------------------------------------------------------------- 链接

function Get-PreviewLinkState {
    param([string]$RepoRoot)
    $documents = [Environment]::GetFolderPath('MyDocuments')
    $specs = @(
        @{ Id = 'profile-link'; Label = 'PowerShell 配置目录'; Path = (Join-Path $documents 'PowerShell'); Expected = (Join-Path $RepoRoot 'PowerShell'); Kind = 'junction' }
        @{ Id = 'bashrc-link'; Label = 'Git Bash 入口'; Path = (Join-Path $env:USERPROFILE '.bashrc'); Expected = (Join-Path $RepoRoot 'Bash\.bashrc'); Kind = 'symlink' }
        @{ Id = 'bash-profile-link'; Label = 'Git Bash 登录入口'; Path = (Join-Path $env:USERPROFILE '.bash_profile'); Expected = (Join-Path $RepoRoot 'Bash\.bash_profile'); Kind = 'symlink' }
        @{ Id = 'wezterm-config-link'; Label = 'WezTerm 配置层'; Path = (Join-Path $env:USERPROFILE '.config\wezterm\config'); Expected = (Join-Path $RepoRoot 'Wezterm\config'); Kind = 'junction' }
        @{ Id = 'wezterm-events-link'; Label = 'WezTerm 事件层'; Path = (Join-Path $env:USERPROFILE '.config\wezterm\events'); Expected = (Join-Path $RepoRoot 'Wezterm\events'); Kind = 'junction' }
    )

    $rows = foreach ($spec in $specs) {
        $item = Get-Item -LiteralPath $spec.Path -Force -ErrorAction SilentlyContinue
        $state = 'missing'
        $target = ''
        $linkType = ''
        if ($item) {
            $linkType = "$($item.LinkType)"
            if ($item.PSObject.Properties['Target'] -and $item.Target) {
                $target = @($item.Target)[0]
            }
            if ($linkType) {
                $expectedFull = [System.IO.Path]::GetFullPath($spec.Expected)
                $targetFull = try { [System.IO.Path]::GetFullPath($target) } catch { $target }
                $state = if ($targetFull -eq $expectedFull) { 'ok' } else { 'wrong' }
            }
            else {
                $state = 'notlink'
            }
        }
        [pscustomobject]@{
            Id       = $spec.Id
            Label    = $spec.Label
            Path     = $spec.Path
            Expected = $spec.Expected
            Target   = $target
            LinkType = $linkType
            State    = $state
        }
    }
    return @($rows)
}

# ---------------------------------------------------------------- 启动产物

function Get-PreviewArtifact {
    param([string]$RepoRoot, [string]$ArtifactPath)
    $cacheRoot = if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'TerminalConfig\cache' } else { Join-Path $HOME '.cache/terminalconfig' }
    $path = if ($ArtifactPath) { $ArtifactPath } else { Join-Path $cacheRoot 'profile.generated.ps1' }
    if (-not (Test-Path -LiteralPath $path)) {
        return [pscustomobject]@{
            State       = 'missing'
            Path        = $path
            Fresh       = $false
            GeneratedAt = $null
            Inputs      = 0
            StaleInputs = @()
            Reason      = '尚未生成；下一次打开终端会自动重建'
        }
    }

    $freshScript = Join-Path $RepoRoot 'tools\profile\Test-ProfileArtifactFresh.ps1'
    $fresh = $false
    if (Test-Path -LiteralPath $freshScript) {
        . $freshScript
        $fresh = Test-ProfileArtifactFresh -Path $path -RepoRoot $RepoRoot
    }

    $lines = @(Get-Content -LiteralPath $path -Encoding UTF8)
    $inputs = @()
    foreach ($line in $lines) {
        if ($line -like "# file`t*") {
            $parts = $line.Split("`t")
            if ($parts.Count -ge 3) {
                $inputs += [pscustomobject]@{
                    Path    = $parts[1]
                    Missing = ($parts[2] -eq 'missing')
                    Ticks   = if ($parts.Count -ge 4) { $parts[2] } else { '' }
                    Size    = if ($parts.Count -ge 4) { $parts[3] } else { '' }
                }
            }
        }
        if ($line -eq '# code') { break }
    }

    $stale = @()
    foreach ($entry in $inputs) {
        if ($entry.Missing) {
            if (Test-Path -LiteralPath $entry.Path) { $stale += (Split-Path $entry.Path -Leaf) }
            continue
        }
        $item = Get-Item -LiteralPath $entry.Path -Force -ErrorAction SilentlyContinue
        if (-not $item) { $stale += (Split-Path $entry.Path -Leaf); continue }
        if ("$($item.LastWriteTimeUtc.Ticks)" -ne $entry.Ticks -or "$($item.Length)" -ne $entry.Size) {
            $stale += (Split-Path $entry.Path -Leaf)
        }
    }

    $state = if ($fresh) { 'fresh' } else { 'stale' }
    $reason = if ($fresh) { '输入文件未变化，开窗直接加载' } else { "输入已变化：$($stale -join '、')；下一次打开终端会自动重建" }
    return [pscustomobject]@{
        State       = $state
        Path        = $path
        Fresh       = $fresh
        GeneratedAt = (Get-Item -LiteralPath $path).LastWriteTime
        Inputs      = $inputs.Count
        StaleInputs = @($stale)
        Reason      = $reason
    }
}

# ---------------------------------------------------------------- 启动耗时

function Get-PreviewStartup {
    param([string]$RepoRoot, [int]$Rounds = 5)
    # 优先用依赖清单里 git-bash 的检测目标；其次 PATH 里的 bash。不再写死 Program Files。
    $bash = ''
    $depsPath = Join-Path $RepoRoot 'tools\env\deps.json'
    if (Test-Path -LiteralPath $depsPath) {
        try {
            $deps = Get-Content -LiteralPath $depsPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $dep = @($deps.dependencies | Where-Object { "$($_.id)" -eq 'git-bash' })[0]
            if ($dep -and $dep.PSObject.Properties['detect'] -and $dep.detect.PSObject.Properties['target']) {
                $candidate = "$($dep.detect.target)"
                if (Test-Path -LiteralPath $candidate) { $bash = $candidate }
            }
        }
        catch { Write-Verbose "读取 git-bash 依赖失败，回退 PATH：$($_.Exception.Message)" }
    }
    if (-not $bash) {
        $command = Get-Command bash -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($command) { $bash = $command.Source }
    }
    if (-not $bash -or -not (Test-Path -LiteralPath $bash)) {
        return [pscustomobject]@{ Available = $false; Rounds = $Rounds; P50 = $null; P95 = $null; Min = $null; Max = $null; Error = '未找到 Git Bash' }
    }
    try {
        # 先跑一次登录 shell 预热共享缓存；否则冷启动样本会把 p50 拉高到 1.5–4s。
        & $bash --login -i -c exit 2>$null | Out-Null
        $output = & pwsh -NoProfile -File (Join-Path $RepoRoot 'tools\Measure-Startup.ps1') -Rounds $Rounds 2>$null
        $text = ($output -join "`n")
        $match = [regex]::Match($text, 'p50=([\d.]+) ms\s+p95=([\d.]+) ms\s+min=([\d.]+) ms\s+max=([\d.]+) ms')
        if (-not $match.Success) {
            return [pscustomobject]@{ Available = $false; Rounds = $Rounds; P50 = $null; P95 = $null; Min = $null; Max = $null; Error = '输出无法解析' }
        }
        return [pscustomobject]@{
            Available = $true
            Rounds    = $Rounds
            P50       = [double]$match.Groups[1].Value
            P95       = [double]$match.Groups[2].Value
            Min       = [double]$match.Groups[3].Value
            Max       = [double]$match.Groups[4].Value
            Error     = ''
        }
    }
    catch {
        return [pscustomobject]@{ Available = $false; Rounds = $Rounds; P50 = $null; P95 = $null; Min = $null; Max = $null; Error = $_.Exception.Message }
    }
}

# ---------------------------------------------------------------- 主题与提示符

function Get-PreviewThemeSet {
    param([string]$RepoRoot, $Plan, [bool]$RenderPrompt = $true)
    $currentTheme = 'unknown'
    $engine = 'none'
    $engineReason = ''
    $configPath = ''
    $themeConfigured = $false
    $engineMissing = $false
    $promptGroup = @($Plan.Groups | Where-Object { $_.Id -eq 'brand.prompt' })
    $starshipGroup = @($Plan.Groups | Where-Object { $_.Id -eq 'brand.prompt.starship' })

    if ($starshipGroup.Count -gt 0 -and $starshipGroup[0].Status -eq 'loaded') {
        $engine = 'starship'
        $configPath = Join-Path $RepoRoot 'Shared\starship.toml'
        $currentTheme = 'starship'
        $themeConfigured = $true
    }
    elseif ($promptGroup.Count -gt 0) {
        # 当前主题以清单（groups.json 的 brand.prompt → poshTheme）为准，不依赖引擎是否
        # 安装、提示符是否渲染成功。引擎缺失只改变 Engine / EngineMissing；disabled
        # 表示用户关闭了该组，此时没有「当前主题」，保持 unknown。
        $promptStatus = "$($promptGroup[0].Status)"
        if ($promptStatus -in @('loaded', 'skipped')) {
            foreach ($item in @($promptGroup[0].Group.items)) {
                if ("$($item.type)" -eq 'poshTheme') {
                    $configPath = Join-Path $RepoRoot ("PowerShell\" + ($item.theme -replace '/', '\'))
                    $currentTheme = [System.IO.Path]::GetFileNameWithoutExtension([System.IO.Path]::GetFileNameWithoutExtension($configPath))
                    $themeConfigured = $true
                }
            }
            if ($promptStatus -eq 'loaded') { $engine = 'oh-my-posh' }
        }
        if ($promptStatus -ne 'loaded') {
            $engine = 'none'
            $engineMissing = $promptStatus -eq 'skipped'
            $engineReason = if ($engineMissing) {
                "已配置 $currentTheme，但引擎未安装：$($promptGroup[0].Reason)"
            }
            else {
                "brand.prompt 状态：$promptStatus（$($promptGroup[0].Reason)）"
            }
        }
    }

    # 主题列表的唯一真源是 PowerShell/themes/*.omp.json；不硬编码，也不把
    # 仓库根的历史主题（erge-cyberpunk.omp.json）混进可切换列表——它不在
    # groups.json 的 themes/<id>.omp.json 约定内，erge profile theme 无法选中。
    $themes = @()
    $themesDir = Join-Path $RepoRoot 'PowerShell\themes'
    if (Test-Path -LiteralPath $themesDir) {
        foreach ($file in @(Get-ChildItem -LiteralPath $themesDir -Filter '*.omp.json' -File | Sort-Object Name)) {
            $name = $file.BaseName -replace '\.omp$', ''
            $html = ''
            if ($RenderPrompt) {
                $raw = Get-PreviewOmpPrompt -ConfigPath $file.FullName -RepoRoot $RepoRoot
                if ($raw) { $html = Get-PreviewAnsiHtml $raw }
            }
            $themes += [pscustomobject]@{
                Name    = $name
                Path    = $file.FullName
                File    = "PowerShell/themes/$($file.Name)"
                Command = "erge profile theme $name"
                Html    = $html
                Current = ($name -eq $currentTheme)
            }
        }
    }

    $currentFile = ''
    if ($configPath) {
        $currentFile = $configPath -replace [regex]::Escape($RepoRoot + '\'), '' -replace '\\', '/'
    }
    $currentEntry = @($themes | Where-Object { $_.Current } | Select-Object -First 1)
    $currentCommand = ''
    if ($currentEntry.Count -gt 0) {
        $currentCommand = "$($currentEntry[0].Command)"
    }
    elseif ($engine -eq 'starship') {
        $currentCommand = 'erge profile enable brand.prompt.starship'
    }

    $currentHtml = ''
    if ($RenderPrompt) {
        if ($engine -eq 'oh-my-posh' -and $configPath) {
            $raw = Get-PreviewOmpPrompt -ConfigPath $configPath -RepoRoot $RepoRoot
            if ($raw) { $currentHtml = Get-PreviewAnsiHtml $raw }
        }
        elseif ($engine -eq 'starship' -and $configPath) {
            $raw = Get-PreviewStarshipPrompt -ConfigPath $configPath -RepoRoot $RepoRoot
            if ($raw) { $currentHtml = Get-PreviewAnsiHtml $raw }
        }
    }
    if (-not $currentHtml) {
        $reason = if (-not $RenderPrompt) { '本次生成跳过了提示符渲染（-SkipPrompt）' } else { "未检测（缺少 $(if ($engine -eq 'starship') { 'starship' } elseif ($engine -eq 'oh-my-posh') { 'oh-my-posh' } else { '提示符引擎' })，或渲染失败）" }
        $currentHtml = "<span class='prompt-empty'>$reason</span>"
    }

    return [pscustomobject]@{
        Engine          = $engine
        EngineReason    = $engineReason
        EngineMissing   = $engineMissing
        ThemeConfigured = $themeConfigured
        CurrentTheme    = $currentTheme
        ConfigPath      = $configPath
        CurrentFile     = $currentFile
        CurrentCommand  = $currentCommand
        CurrentHtml     = $currentHtml
        Themes          = @($themes)
        RenderEnabled   = $RenderPrompt
    }
}

# ---------------------------------------------------------------- 变更日志

function Get-PreviewChangelog {
    param([string]$RepoRoot, [int]$MaxDates = 3)
    $path = Join-Path $RepoRoot 'CHANGELOG.md'
    if (-not (Test-Path -LiteralPath $path)) { return [pscustomobject]@{ Available = $false; Dates = @() } }
    $lines = Get-Content -LiteralPath $path -Encoding UTF8
    $dates = [System.Collections.Generic.List[object]]::new()
    $currentDate = $null
    $currentSection = $null
    foreach ($raw in $lines) {
        $line = $raw.TrimEnd()
        if ($line -match '^##\s+(\S.+)$') {
            if ($dates.Count -ge $MaxDates) { break }
            $currentDate = [pscustomobject]@{
                Date     = "$($Matches[1])"
                Sections = [System.Collections.Generic.List[object]]::new()
            }
            $dates.Add($currentDate)
            $currentSection = $null
            continue
        }
        if ($null -eq $currentDate) { continue }
        if ($line -match '^###\s+(\S.+)$') {
            $currentSection = [pscustomobject]@{
                Title = "$($Matches[1])"
                Items = [System.Collections.Generic.List[string]]::new()
            }
            $currentDate.Sections.Add($currentSection)
            continue
        }
        if ($line -match '^[-*]\s+(.+)$' -and $currentSection) {
            $currentSection.Items.Add("$($Matches[1])")
        }
    }
    $result = foreach ($date in $dates) {
        [pscustomobject]@{
            Date     = $date.Date
            Sections = @($date.Sections | ForEach-Object {
                [pscustomobject]@{ Title = $_.Title; Items = @($_.Items) }
            })
        }
    }
    return [pscustomobject]@{ Available = $true; Dates = @($result) }
}

# ---------------------------------------------------------------- WezTerm 键位

function Get-PreviewWeztermKeyList {
    param([string]$RepoRoot, [string]$Path)
    $path = if ($Path) { $Path } else { Join-Path $RepoRoot 'Wezterm\config\bindings.lua' }
    if (-not (Test-Path -LiteralPath $path)) { return @() }
    $lines = Get-Content -LiteralPath $path -Encoding UTF8
    $end = $lines.Count
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^local key_tables') { $end = $i; break }
    }
    $rows = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $end; $i++) {
        $trimmed = $lines[$i].TrimStart()
        if ($trimmed.StartsWith('--')) { continue }
        $keyMatch = [regex]::Match($lines[$i], "key\s*=\s*(?:'([^']*)'|\[\[([^\]]*)\]\])")
        if (-not $keyMatch.Success) { continue }
        $key = if ($keyMatch.Groups[1].Success) { $keyMatch.Groups[1].Value } else { $keyMatch.Groups[2].Value }
        $windowEnd = [math]::Min($i + 9, $end - 1)
        $chunk = ($lines[$i..$windowEnd] -join "`n")
        $mods = ''
        $modMatch = [regex]::Match($chunk, 'mods\s*=\s*([^,\r\n]+)')
        if ($modMatch.Success) { $mods = $modMatch.Groups[1].Value.Trim() }
        $action = ''
        $actionMatch = [regex]::Match($chunk, 'action\s*=\s*([^\r\n]+)')
        if ($actionMatch.Success) { $action = $actionMatch.Groups[1].Value.Trim() }

        $modLabel = switch -Regex ($mods) {
            'SUPER_REV' { 'Alt+Ctrl'; break }
            'SUPER' { 'Alt'; break }
            'CTRL\|SHIFT' { 'Ctrl+Shift'; break }
            'CTRL' { 'Ctrl'; break }
            'LEADER' { 'Leader'; break }
            'NONE' { ''; break }
            default { $mods -replace 'mod\.', '' }
        }
        $keyLabel = switch ($key) {
            'LeftArrow' { '←' }
            'RightArrow' { '→' }
            'UpArrow' { '↑' }
            'DownArrow' { '↓' }
            'PageUp' { 'PageUp' }
            'PageDown' { 'PageDown' }
            'Escape' { 'Esc' }
            default { $key }
        }
        $actionLabel = switch -Regex ($action) {
            'ActivateCopyMode' { '复制模式'; break }
            'ActivateCommandPalette' { '命令面板'; break }
            'ShowLauncherArgs.*FUZZY\|TABS' { '标签页启动器'; break }
            'ShowLauncherArgs.*FUZZY\|WORKSPACES' { '工作区启动器'; break }
            'ShowLauncherArgs' { '启动器参数'; break }
            'ShowLauncher' { '启动器'; break }
            'ToggleFullScreen' { '全屏切换'; break }
            'ShowDebugOverlay' { '调试浮层'; break }
            'Search' { '搜索'; break }
            'QuickSelectArgs' { '快速选择并打开链接'; break }
            'CopyTo' { '复制到剪贴板'; break }
            'PasteFrom' { '从剪贴板粘贴'; break }
            'SpawnTab.*wsl' { '新标签（WSL）'; break }
            'SpawnTab' { '新标签'; break }
            'CloseCurrentTab' { '关闭当前标签'; break }
            'ActivateTabRelative\(-1\)' { '上一标签'; break }
            'ActivateTabRelative\(1\)' { '下一标签'; break }
            'MoveTabRelative\(-1\)' { '标签左移'; break }
            'MoveTabRelative\(1\)' { '标签右移'; break }
            'manual-update-tab-title' { '改当前标签名'; break }
            'reset-tab-title' { '重置标签名'; break }
            'toggle-tab-bar' { '显示/隐藏标签栏'; break }
            'SpawnWindow' { '新窗口'; break }
            'DecreaseFontSize' { '缩小字号'; break }
            'IncreaseFontSize' { '放大字号'; break }
            'maximize' { '最大化窗口'; break }
            'backdrops:random' { '随机壁纸'; break }
            'cycle_back' { '上一张壁纸'; break }
            'cycle_forward' { '下一张壁纸'; break }
            'Select Background' { '选择壁纸'; break }
            'toggle_focus' { '切换壁纸焦点'; break }
            'SplitVertical' { '垂直分屏'; break }
            'SplitHorizontal' { '水平分屏'; break }
            'TogglePaneZoomState' { '缩放当前窗格'; break }
            'CloseCurrentPane' { '关闭当前窗格'; break }
            "ActivatePaneDirection\('Up'\)" { '窗格上移'; break }
            "ActivatePaneDirection\('Down'\)" { '窗格下移'; break }
            "ActivatePaneDirection\('Left'\)" { '窗格左移'; break }
            "ActivatePaneDirection\('Right'\)" { '窗格右移'; break }
            'PaneSelect' { '选择并交换窗格'; break }
            'ScrollByLine\(-5\)' { '上滚 5 行'; break }
            'ScrollByLine\(5\)' { '下滚 5 行'; break }
            'ScrollByPage' { '翻页滚动'; break }
            'ActivateKeyTable.*resize_font' { '字号调整表（k/j/r/Esc）'; break }
            'ActivateKeyTable.*resize_pane' { '窗格大小表（h/j/k/l/Esc）'; break }
            'PopKeyTable' { '退出组合键表'; break }
            'AdjustPaneSize' { '调整窗格大小'; break }
            'OpenLinkAtMouseCursor' { '打开光标下链接'; break }
            'wezterm\.action_callback' { '自定义动作（见源码行）'; break }
            default { if ($action) { $action } else { '未识别' } }
        }
        # action 在源码里常跨多行（回调/选择器/组合键表），用当前块补足可读描述。
        if ($chunk -match 'window:maximize\(\)') { $actionLabel = '最大化窗口' }
        elseif ($chunk -match 'backdrops:random') { $actionLabel = '随机壁纸' }
        elseif ($chunk -match 'backdrops:cycle_back') { $actionLabel = '上一张壁纸' }
        elseif ($chunk -match 'backdrops:cycle_forward') { $actionLabel = '下一张壁纸' }
        elseif ($chunk -match 'Select Background') { $actionLabel = '选择壁纸' }
        elseif ($chunk -match 'backdrops:toggle_focus') { $actionLabel = '切换壁纸焦点' }
        elseif ($chunk -match "name = 'resize_font'") { $actionLabel = '字号调整表（k/j/r/Esc）' }
        elseif ($chunk -match "name = 'resize_pane'") { $actionLabel = '窗格大小表（h/j/k/l/Esc）' }
        elseif ($action -match 'SendString') {
            $actionLabel = switch -Regex ($action) {
                'u\{1b\}OH' { '光标到行首（Home）'; break }
                'u\{1b\}OF' { '光标到行尾（End）'; break }
                'u\{15\}' { '删除到行首（Ctrl+U）'; break }
                'u\{2660\}' { '输入 ♠'; break }
                'u\{203D\}' { '输入 ‽'; break }
                default { '发送字符序列' }
            }
        }
        $chord = if ($modLabel -eq 'Leader') { "Leader → $keyLabel" } elseif ($modLabel) { "$modLabel+$keyLabel" } else { $keyLabel }
        $rows.Add([pscustomobject]@{
            Key      = $keyLabel
            Mods     = $modLabel
            Chord    = $chord
            Action   = $actionLabel
            Line     = $i + 1
        })
    }
    return @($rows)
}

# ---------------------------------------------------------------- 稳定投影与快照

function Get-PreviewStringHash {
    param([AllowNull()][string]$Text)
    if ($null -eq $Text) { $Text = '' }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    return [System.BitConverter]::ToString($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Text))).Replace('-', '').ToLowerInvariant()
}

function Get-PreviewFileHash {
    param([string]$Path)
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return '' }
    # 行尾是检出产物（Windows 默认 core.autocrlf=true 会写成 CRLF），不属于内容漂移；
    # 统一按 LF 计算，避免本地 CRLF 工作区让 -Check 误报过期。
    $text = (Get-Content -LiteralPath $Path -Raw -Encoding UTF8) -replace "`r`n", "`n"
    return Get-PreviewStringHash -Text $text
}

function Get-PreviewVersion {
    param(
        [string]$RepoRoot,
        [string]$VersionPath
    )
    $root = Get-PreviewRepoRoot -RepoRoot $RepoRoot
    $path = if ($VersionPath) { $VersionPath } else { Join-Path $root 'VERSION' }
    if (-not (Test-Path -LiteralPath $path)) { throw "版本文件不存在：$path" }
    $version = ("$(Get-Content -LiteralPath $path -Raw -Encoding UTF8)").Trim()
    if ($version -notmatch '^\d+\.\d+\.\d+$') { throw "版本号不合法（要求 SemVer X.Y.Z）：$version" }
    return $version
}

function Get-PreviewStableProjection {
    param(
        [string]$RepoRoot,
        [string]$GroupsPath,
        [string]$HelpPath,
        [string]$ThemesDir,
        [string]$TemplatePath,
        [string]$PageThemePath,
        [string]$DepsPath,
        [string]$VersionPath,
        [switch]$Share
    )
    $root = Get-PreviewRepoRoot -RepoRoot $RepoRoot
    $version = Get-PreviewVersion -RepoRoot $root -VersionPath $VersionPath
    $groupsPath = if ($GroupsPath) { $GroupsPath } else { Join-Path $root 'tools\profile\groups.json' }
    $helpPath = if ($HelpPath) { $HelpPath } else { Join-Path $root 'tools\profile\help.json' }
    $themesDir = if ($ThemesDir) { $ThemesDir } else { Join-Path $root 'PowerShell\themes' }
    $templatePath = if ($TemplatePath) { $TemplatePath } else { Join-Path $root 'tools\preview\preview.template.html' }
    $pageThemePath = if ($PageThemePath) { $PageThemePath } else { Get-PreviewPageThemePath -RepoRoot $root }
    $depsPath = if ($DepsPath) { $DepsPath } else { Join-Path $root 'tools\env\deps.json' }
    $palette = Get-PreviewPalette -RepoRoot $root
    $deps = Get-Content -LiteralPath $depsPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $groupsDoc = Get-Content -LiteralPath $groupsPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $helpDoc = Get-Content -LiteralPath $helpPath -Raw -Encoding UTF8 | ConvertFrom-Json

    $depRows = foreach ($dep in @($deps.dependencies)) {
        # 工具文案逐字进页面会撑大 tc-stable；用规范化 JSON 的哈希覆盖新字段，
        # 改 summary / why / usage / install 任一文案都会改变稳定投影。
        $guide = [ordered]@{
            summary = if ($dep.PSObject.Properties['summary']) { "$($dep.summary)" } else { '' }
            why     = @(if ($dep.PSObject.Properties['why']) { $dep.why | ForEach-Object { "$_" } })
            usage   = @(if ($dep.PSObject.Properties['usage']) {
                    $dep.usage | ForEach-Object { [ordered]@{ command = "$($_.command)"; desc = "$($_.desc)" } }
                })
            install = if ($dep.PSObject.Properties['install']) { "$($dep.install)" } else { '' }
        }
        [ordered]@{
            id        = "$($dep.id)"
            name      = "$($dep.name)"
            required  = [bool]$dep.required
            scope     = "$($dep.scope)"
            wingetId  = if ($dep.PSObject.Properties['wingetId']) { "$($dep.wingetId)" } else { '' }
            guideHash = Get-PreviewStringHash -Text (ConvertTo-SafeJson $guide)
        }
    }
    $groupRows = [System.Collections.Generic.List[object]]::new()
    foreach ($doc in @($groupsDoc, $helpDoc)) {
        foreach ($group in @($doc.groups)) {
            $groupRows.Add([ordered]@{
                id       = "$($group.id)"
                title    = "$($group.title)"
                kind     = "$($group.kind)"
                shells   = @($group.shells | ForEach-Object { "$_" })
                default  = [bool]$group.default
                requires = @($group.requires | ForEach-Object { "$_" })
                load     = if ($group.PSObject.Properties['load']) { "$($group.load)" } else { 'eager' }
                # 键位/别名/函数/主题/欢迎屏等实际渲染内容；JSON 字符串保证任何字段变化都会改变哈希
                items    = ConvertTo-SafeJson @($group.items)
            })
        }
    }
    $helpRows = [System.Collections.Generic.List[object]]::new()
    foreach ($doc in @($groupsDoc, $helpDoc)) {
        foreach ($group in @($doc.groups)) {
            foreach ($item in @($group.help)) {
                if ("$($item.type)" -ne 'help') { continue }
                $helpRows.Add([ordered]@{
                    group   = "$($group.id)"
                    command = "$($item.command)"
                    desc    = "$($item.desc)"
                })
            }
        }
    }
    $themeFiles = [System.Collections.Generic.List[object]]::new()
    if (Test-Path -LiteralPath $themesDir) {
        foreach ($file in @(Get-ChildItem -LiteralPath $themesDir -Filter '*.omp.json' | Sort-Object Name)) {
            $themeFiles.Add([ordered]@{
                    name = ($file.BaseName -replace '\.omp$', '')
                    hash = Get-PreviewFileHash -Path $file.FullName
                })
        }
    }
    $rootTheme = Join-Path $root 'PowerShell\erge-cyberpunk.omp.json'
    if (Test-Path -LiteralPath $rootTheme) {
        $themeFiles.Add([ordered]@{ name = 'erge-cyberpunk'; hash = Get-PreviewFileHash -Path $rootTheme })
    }

    $paletteRows = foreach ($name in $palette.Keys) {
        [ordered]@{ name = $name; rgb = ($palette[$name].Rgb -join ';'); legacy = $palette[$name].Legacy }
    }

    $projection = [ordered]@{
        schemaVersion = 5
        version       = $version
        shareMode     = [bool]$Share
        palette       = @($paletteRows)
        deps          = @($depRows)
        groups        = @($groupRows)
        help          = @($helpRows)
        themeFiles    = @($themeFiles)
        pageTheme     = [ordered]@{
            file = 'tools/preview/erge-theme.json'
            hash = Get-PreviewFileHash -Path $pageThemePath
        }
        templateHash  = Get-PreviewFileHash -Path $templatePath
    }
    $canonical = ConvertTo-SafeJson $projection
    return [pscustomobject]@{
        Data = $projection
        Hash = Get-PreviewStringHash -Text $canonical
    }
}

function Get-PreviewGit {
    param([string]$RepoRoot)
    $unavailable = [pscustomobject]@{ Available = $false; Head = ''; Short = '未检测'; Subject = ''; Date = ''; Dirty = 0 }
    try {
        if (-not (Get-Command git -CommandType Application -ErrorAction SilentlyContinue)) { return $unavailable }
        $head = @(& git -C $RepoRoot rev-parse HEAD 2>$null)
        if ($LASTEXITCODE -ne 0 -or -not $head) { return $unavailable }
        $short = @(& git -C $RepoRoot rev-parse --short HEAD 2>$null)
        if ($LASTEXITCODE -ne 0 -or -not $short) { return $unavailable }
        $subject = @(& git -C $RepoRoot log -1 --format=%s 2>$null)
        if ($LASTEXITCODE -ne 0) { return $unavailable }
        $date = @(& git -C $RepoRoot log -1 --format=%cI 2>$null)
        if ($LASTEXITCODE -ne 0) { return $unavailable }
        $dirtyLines = @(& git -C $RepoRoot status --porcelain 2>$null)
        if ($LASTEXITCODE -ne 0) { return $unavailable }
        return [pscustomobject]@{
            Available = $true
            Head      = ("$($head[0])").Trim()
            Short     = ("$($short[0])").Trim()
            Subject   = ("$($subject[0])").Trim()
            Date      = ("$($date[0])").Trim()
            Dirty     = @($dirtyLines).Count
        }
    }
    catch {
        return $unavailable
    }
}

function Get-PreviewToolList {
    param([string]$RepoRoot, $EnvItems)
    $root = Get-PreviewRepoRoot -RepoRoot $RepoRoot
    $depsPath = Join-Path $root 'tools\env\deps.json'
    if (-not (Test-Path -LiteralPath $depsPath)) { return @() }
    $deps = Get-Content -LiteralPath $depsPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $byId = @{}
    foreach ($item in @($EnvItems)) { if ($null -ne $item) { $byId["$($item.Id)"] = $item } }
    $rows = foreach ($dep in @($deps.dependencies)) {
        $envItem = if ($byId.ContainsKey("$($dep.id)")) { $byId["$($dep.id)"] } else { $null }
        [pscustomobject]@{
            Id       = "$($dep.id)"
            Name     = "$($dep.name)"
            Purpose  = "$($dep.purpose)"
            Summary  = if ($dep.PSObject.Properties['summary']) { "$($dep.summary)" } else { "$($dep.purpose)" }
            Why      = @(if ($dep.PSObject.Properties['why']) { $dep.why | ForEach-Object { "$_" } })
            Usage    = @(if ($dep.PSObject.Properties['usage']) {
                    $dep.usage | ForEach-Object { [pscustomobject]@{ Command = "$($_.command)"; Desc = "$($_.desc)" } }
                })
            Install  = if ($dep.PSObject.Properties['install']) { "$($dep.install)" } else { '' }
            Required = [bool]$dep.required
            Scope    = "$($dep.scope)"
            WingetId = if ($dep.PSObject.Properties['wingetId']) { "$($dep.wingetId)" } else { '' }
            State    = if ($envItem) { "$($envItem.State)" } else { 'Unknown' }
            Detected = if ($envItem -and $envItem.PSObject.Properties['Detected']) { "$($envItem.Detected)" } else { '' }
        }
    }
    return @($rows)
}

function Get-PreviewQuickItemList {
    param([string]$RepoRoot, $Plan, $EnvItems, $Links, $Tools, [switch]$Unsupported)
    $items = [System.Collections.Generic.List[object]]::new()
    $groupStatus = @{}
    foreach ($entry in @($Plan.Groups)) { $groupStatus["$($entry.Id)"] = "$($entry.Status)" }

    foreach ($entry in @($Plan.Groups)) {
        $group = $entry.Group
        foreach ($item in @($group.items)) {
            $type = "$($item.type)"
            if ($type -eq 'psreadline') {
                $title = if ("$($entry.Title)" -match [regex]::Escape("$($item.chord)")) { "$($entry.Title)" } else { "$($item.chord) · $($entry.Title)" }
                $items.Add([pscustomobject]@{
                    Type   = 'key'
                    Label  = '键位'
                    Title  = $title
                    Meta   = "$($entry.Id)"
                    Copy   = "$($item.chord)"
                    Search = "$($item.chord) $($item.function) $($entry.Title) $($entry.Id) psreadline"
                    State  = "$($entry.Status)"
                })
            }
            elseif ($type -eq 'alias') {
                $items.Add([pscustomobject]@{
                    Type   = 'alias'
                    Label  = '别名'
                    Title  = "$($item.name) → $($item.definition)"
                    Meta   = "$($entry.Id)"
                    Copy   = "$($item.definition)"
                    Search = "$($item.name) $($item.definition) $($entry.Title) $($entry.Id) alias"
                    State  = "$($entry.Status)"
                })
            }
            elseif ($type -eq 'function') {
                $title = if ("$($entry.Title)" -match ('^' + [regex]::Escape("$($item.name)"))) { "$($entry.Title)" } else { "$($item.name) · $($entry.Title)" }
                $items.Add([pscustomobject]@{
                    Type   = 'cmd'
                    Label  = '命令'
                    Title  = $title
                    Meta   = "$($entry.Id)"
                    Copy   = "$($item.name)"
                    Search = "$($item.name) $($entry.Title) $($entry.Id) function"
                    State  = "$($entry.Status)"
                })
            }
        }
        foreach ($item in @($group.help)) {
            if ("$($item.type)" -ne 'help') { continue }
            $items.Add([pscustomobject]@{
                Type   = 'help'
                Label  = '帮助'
                Title  = "$($item.command) · $($item.desc)"
                Meta   = "$($entry.Id)"
                Copy   = "$($item.command)"
                Search = "$($item.command) $($item.desc) $($entry.Title) $($entry.Id) help"
                State  = "$($entry.Status)"
            })
        }
        $items.Add([pscustomobject]@{
            Type   = 'group'
            Label  = '分组'
            Title  = "$($entry.Title)"
            Meta   = "$($entry.Id)"
            Copy   = "$($entry.Id)"
            Search = "$($entry.Id) $($entry.Title) $($entry.Kind) $($entry.Status) $($entry.Reason) group"
            State  = "$($entry.Status)"
        })
    }

    # Bash 别名：40-aliases.sh 是基础，45-tools.sh 在 eza 可用时覆盖 ll / la 并新增 lt。
    # 同名只保留最终生效的一条，避免速查里出现两个互相矛盾的 ll。
    $ezaAvailable = $true
    $envItemList = @($EnvItems | Where-Object { $null -ne $_ })
    if ($envItemList.Count -gt 0) {
        $eza = @($envItemList | Where-Object { "$($_.Id)" -eq 'eza' })
        if ($eza.Count -gt 0) { $ezaAvailable = ("$($eza[0].State)" -eq 'Ok') }
    }
    $modernStatus = if ($groupStatus.ContainsKey('tools.modern-cli')) { $groupStatus['tools.modern-cli'] } else { 'loaded' }
    $bashAliases = [ordered]@{}
    foreach ($file in @('Bash\lib\40-aliases.sh', 'Bash\lib\45-tools.sh')) {
        $isModern = $file -like '*45-tools*'
        if ($isModern -and (-not $ezaAvailable -or $modernStatus -ne 'loaded')) { continue }
        $path = Join-Path $RepoRoot $file
        if (-not (Test-Path -LiteralPath $path)) { continue }
        foreach ($line in (Get-Content -LiteralPath $path -Encoding UTF8)) {
            $match = [regex]::Match($line, "^\s*alias\s+([\w.-]+)=['""](.+?)['""]\s*$")
            if ($match.Success) {
                $bashAliases[$match.Groups[1].Value] = [pscustomobject]@{
                    Name       = $match.Groups[1].Value
                    Definition = $match.Groups[2].Value
                    File       = $file
                    State      = if ($isModern) { 'loaded' } else { 'loaded' }
                }
            }
        }
    }
    foreach ($alias in $bashAliases.Values) {
        $items.Add([pscustomobject]@{
            Type   = 'alias'
            Label  = 'Bash 别名'
            Title  = "$($alias.Name) → $($alias.Definition)"
            Meta   = $alias.File
            Copy   = "$($alias.Definition)"
            Search = "$($alias.Name) $($alias.Definition) bash alias $($alias.File)"
            State  = $alias.State
        })
    }

    $wezLinks = @($Links | Where-Object { "$($_.Id)" -like 'wezterm-*' })
    $wezState = if ($wezLinks.Count -eq 0) { 'loaded' } elseif (@($wezLinks | Where-Object { "$($_.State)" -ne 'ok' }).Count -gt 0) { 'disabled' } else { 'loaded' }
    $wez = Get-PreviewWeztermKeyList -RepoRoot $RepoRoot
    foreach ($row in $wez) {
        $items.Add([pscustomobject]@{
            Type   = 'wez'
            Label  = 'WezTerm'
            Title  = "$($row.Chord) · $($row.Action)"
            Meta   = "bindings.lua:$($row.Line)"
            Copy   = "$($row.Chord)"
            Search = "$($row.Chord) $($row.Mods) $($row.Key) $($row.Action) wezterm bindings $($row.Line)"
            State  = $wezState
        })
    }

    foreach ($tool in @($Tools)) {
        $searchText = "$($tool.Name) $($tool.Purpose) $($tool.Summary) $($tool.Id) tool 工具"
        if ($Unsupported) { $searchText = $searchText -replace '；?安装：winget install[^；]*', '' }
        $items.Add([pscustomobject]@{
            Type   = 'tool'
            Label  = '工具'
            Title  = "$($tool.Name)"
            Meta   = "$($tool.Id)"
            # 非 Windows / 环境不支持时不把 winget 安装命令带进页面（含 data-copy）。
            Copy   = if ($Unsupported) { '' } else { "$($tool.Install)" }
            Search = $searchText
            State  = if ("$($tool.State)" -eq 'Ok') { 'loaded' } else { 'skipped' }
        })
    }

    return @($items)
}

function ConvertTo-PreviewActionList {
    <#
    .SYNOPSIS
        纯函数：把 EnvCheck 的 plan.Actions 转成页面动作；不依赖 action 上不存在的属性。
    .DESCRIPTION
        plan.Actions 只有 Id/Name/Required/Action/Detail（TerminalEnv.psm1），
        WingetId 在 items 里。StrictMode 下直接访问 $action.WingetId 会抛
        PropertyNotFoundException；这里先按 id 回查 items，再从 Detail 兜底。
        动作卡同时补「为什么」（deps.json 的 why[0] / summary）与「原因」
        （EnvCheck item.Detail），命令只保留在 Command 字段，避免 detail 重复命令。
    #>
    param([object[]]$EnvActions, [object[]]$EnvItems, [object[]]$Tools = @())
    $itemById = @{}
    foreach ($item in @($EnvItems)) {
        if ($item -and $item.PSObject.Properties['Id']) { $itemById["$($item.Id)"] = $item }
    }
    $toolById = @{}
    foreach ($tool in @($Tools)) {
        if ($tool -and $tool.PSObject.Properties['Id']) { $toolById["$($tool.Id)"] = $tool }
    }
    $list = [System.Collections.Generic.List[object]]::new()
    foreach ($action in @($EnvActions)) {
        if (-not $action) { continue }
        $act = if ($action.PSObject.Properties['Action']) { "$($action.Action)" } else { 'None' }
        if ($act -in @('None', 'Skip')) { continue }
        $id = if ($action.PSObject.Properties['Id']) { "$($action.Id)" } else { '' }
        $name = if ($action.PSObject.Properties['Name']) { "$($action.Name)" } else { $id }
        $detail = if ($action.PSObject.Properties['Detail']) { "$($action.Detail)" } else { '' }

        $item = if ($id -and $itemById.ContainsKey($id)) { $itemById[$id] } else { $null }
        $wingetId = ''
        if ($item -and $item.PSObject.Properties['WingetId'] -and $item.WingetId) { $wingetId = "$($item.WingetId)" }
        if (-not $wingetId -and $detail -match 'winget\s+(?:install|upgrade)\s+--id\s+([^\s]+)') {
            $wingetId = $Matches[1]
        }

        $command = ''
        switch ($act) {
            'Install' {
                if ($wingetId) { $command = "winget install --id $wingetId --exact --source winget" }
                elseif ($detail -match '^\s*(winget|pwsh|uv)\b') { $command = $detail.Trim() }
            }
            'Upgrade' {
                if ($wingetId) { $command = "winget upgrade --id $wingetId --exact --source winget" }
                elseif ($detail -match '^\s*(winget|pwsh|uv)\b') { $command = $detail.Trim() }
            }
            'Repair' { $command = 'pwsh -NoProfile -File tools\Deploy.ps1' }
            'Configure' { $command = 'pwsh -NoProfile -File tools\Bootstrap.ps1' }
        }

        # 为什么需要它：优先取 deps.json 的第一条 why，其次 summary。
        $why = ''
        if ($id -and $toolById.ContainsKey($id)) {
            $tool = $toolById[$id]
            $toolWhy = @(if ($tool.PSObject.Properties['Why']) { $tool.Why })
            if ($toolWhy.Count -gt 0) { $why = "$($toolWhy[0])" }
            elseif ($tool.PSObject.Properties['Summary']) { $why = "$($tool.Summary)" }
        }
        if (-not $why) {
            $why = switch ($act) {
                'Install' { '缺少该工具时，依赖它的命令和工作流不可用。' }
                'Upgrade' { '版本过低时，命令行为可能与配置和其他工具不一致。' }
                'Repair' { '链接缺失或指向错误时，仓库里的配置不会生效。' }
                'Configure' { 'Windows Terminal 设置不完整时，新窗口可能不加载本仓库配置。' }
                default { '该项需要人工判断或管理员权限；不处理则对应功能保持不可用。' }
            }
        }

        # 原因 / 影响：EnvCheck 的 item.Detail 是检测结论；没有时退回动作说明，
        # 但不把命令文本当原因（命令已单独渲染）。
        $cause = if ($item -and $item.PSObject.Properties['Detail']) { "$($item.Detail)" } else { '' }
        if ($cause) { $cause = $cause -replace '；?若配置链接缺失，先运行 tools\\Deploy\.ps1', '' }
        if (-not $cause) {
            $detailText = $detail
            if ($detailText -match '^\s*(winget|pwsh|uv|powershell)\b') { $detailText = '' }
            $cause = if ($detailText) { $detailText } else {
                switch ($act) {
                    'Install' { '当前未安装或不在 PATH。' }
                    'Upgrade' { '当前版本低于清单要求。' }
                    'Repair' { '链接缺失或指向错误。' }
                    'Configure' { 'Windows Terminal 设置未写入或已漂移。' }
                    default { '需要人工确认。' }
                }
            }
        }

        $list.Add([pscustomobject]@{
            Id      = $id
            Name    = $name
            Action  = $act
            Detail  = $cause
            Why     = $why
            Command = $command
            Source  = 'Invoke-EnvCheck.ps1 -Json → plan.Actions'
        })
    }
    return @($list)
}

function Get-PreviewWingetState {
    # winget 是安装动作的前置条件：只查本机命令是否存在，不调用 winget、不联网。
    param()
    $available = $false
    if ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT) {
        $available = $null -ne (Get-Command winget -CommandType Application -ErrorAction Ignore)
    }
    return [pscustomobject]@{
        Available = $available
    }
}

function Format-PreviewWingetPrereqHtml {
    param([bool]$Available = $true, [string]$Platform = 'windows')
    if ($Available -or $Platform -ne 'windows') { return '' }
    return '<div class="winget-prereq" data-winget="missing">' +
    '<span class="kicker">前置条件</span>' +
    '<p><strong>这台机器没有 winget。</strong>一键引导与逐项 winget 安装命令会失败；Windows 10 需先安装「应用安装程序」（App Installer）。</p>' +
    '<p>获取入口：在 Microsoft Store 搜索「应用安装程序」，或打开 <a href="https://apps.microsoft.com/detail/9nblggh4nns1" target="_blank" rel="noopener noreferrer">Microsoft Store 页面</a>。</p>' +
    '</div>'
}

function Get-PreviewShareReplacementMap {
    # 分享版（-Share）在数据层抹掉生成者身份：仓库路径、用户目录、用户名、主机名。
    # 顺序固定为仓库 → 用户目录 → 用户名 → 主机名，避免用户名替换破坏目录占位。
    param([string]$RepoRoot)
    $map = [System.Collections.Generic.List[object]]::new()
    $add = {
        param([string]$From, [string]$To)
        if ($From -and $From.Length -ge 2) { $map.Add([pscustomobject]@{ From = $From; To = $To }) }
    }
    if ($RepoRoot) {
        & $add "$RepoRoot" '<repo>'
        & $add ($RepoRoot -replace '\\', '/') '<repo>'
    }
    $userProfile = "$env:USERPROFILE"
    if ($userProfile) {
        & $add $userProfile 'C:\Users\<user>'
        & $add ($userProfile -replace '\\', '/') 'C:/Users/<user>'
    }
    $userName = [Environment]::UserName
    if (-not $userName) { $userName = "$env:USERNAME" }
    if ($userName) { & $add $userName '<user>' }
    $machineName = [Environment]::MachineName
    if (-not $machineName) { $machineName = "$env:COMPUTERNAME" }
    if ($machineName) { & $add $machineName '<host>' }
    return @($map)
}

function Hide-PreviewIdentityText {
    param([string]$Text, [object[]]$Map)
    if (-not $Text) { return $Text }
    $result = $Text
    foreach ($entry in @($Map)) {
        $result = [regex]::Replace($result, [regex]::Escape($entry.From), $entry.To, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
    }
    return $result
}

function Hide-PreviewIdentityValue {
    param($Value, [object[]]$Map)
    if ($null -eq $Value) { return $null }
    if ($Value -is [string]) { return (Hide-PreviewIdentityText -Text $Value -Map $Map) }
    if ($Value -is [System.Collections.IDictionary]) {
        $copy = if ($Value -is [System.Collections.Specialized.OrderedDictionary]) { [ordered]@{} } else { @{} }
        foreach ($key in @($Value.Keys)) { $copy[$key] = Hide-PreviewIdentityValue -Value $Value[$key] -Map $Map }
        return $copy
    }
    if ($Value -is [System.Management.Automation.PSCustomObject]) {
        $props = [ordered]@{}
        foreach ($property in $Value.PSObject.Properties) {
            $props[$property.Name] = Hide-PreviewIdentityValue -Value $property.Value -Map $Map
        }
        return [pscustomobject]$props
    }
    if ($Value -is [System.Collections.IEnumerable]) {
        # 逗号防止单元素数组被函数输出展开成标量（否则 stable JSON 的 shells/requires 会变形状）
        $items = @(foreach ($item in $Value) { Hide-PreviewIdentityValue -Value $item -Map $Map })
        return ,$items
    }
    return $Value
}

function Hide-PreviewIdentity {
    param($Snapshot, [string]$RepoRoot)
    $root = if ($RepoRoot) { $RepoRoot } elseif ($Snapshot.PSObject.Properties['RepoRoot']) { "$($Snapshot.RepoRoot)" } else { '' }
    $map = Get-PreviewShareReplacementMap -RepoRoot $root
    return Hide-PreviewIdentityValue -Value $Snapshot -Map $map
}

function Get-PreviewSnapshot {
    param(
        [string]$RepoRoot,
        [int]$Rounds = 5,
        [switch]$SkipStartup,
        [switch]$SkipPrompt,
        [switch]$Share,
        $EnvCheckOverride,
        $WingetAvailableOverride
    )
    $root = Get-PreviewRepoRoot -RepoRoot $RepoRoot
    $envCheck = if ($EnvCheckOverride) { $EnvCheckOverride } else { Get-PreviewEnvCheck -RepoRoot $root }
    $envState = Get-PreviewEnvStateMap -EnvData $envCheck.Data
    $plan = Get-PreviewPlan -RepoRoot $root -EnvState $envState
    $links = Get-PreviewLinkState -RepoRoot $root
    $artifact = Get-PreviewArtifact -RepoRoot $root
    $startup = if ($SkipStartup) {
        [pscustomobject]@{ Available = $false; Rounds = $Rounds; P50 = $null; P95 = $null; Min = $null; Max = $null; Error = '本次生成跳过了启动测量' }
    } else { Get-PreviewStartup -RepoRoot $root -Rounds $Rounds }
    $prompt = Get-PreviewThemeSet -RepoRoot $root -Plan $plan -RenderPrompt (-not $SkipPrompt)
    $changelog = Get-PreviewChangelog -RepoRoot $root
    $git = Get-PreviewGit -RepoRoot $root
    $theme = Get-PreviewThemeTokenSet -RepoRoot $root
    $stable = Get-PreviewStableProjection -RepoRoot $root -Share:$Share
    $version = Get-PreviewVersion -RepoRoot $root
    $weztermVersion = if (Get-Command wezterm -CommandType Application -ErrorAction SilentlyContinue) { ("$( & wezterm --version 2>$null )").Trim() } else { '未检测' }

    # 外层 @() 保证空清单是真正的空数组：if 分支直接返回 @() 会得到 AutomationNull，
    # 经分享版深拷贝变成 $null，@($null) 计数为 1，会让空清单误走健康明细分支。
    $envItems = @(if ($envCheck.Available -and $envCheck.Data -and $envCheck.Data.PSObject.Properties['items']) { @($envCheck.Data.items) })
    $platform = if ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT) { 'windows' } else { 'other' }
    $unsupported = ($platform -ne 'windows') -or ($envCheck.Available -and $null -ne $envCheck.ExitCode -and [int]$envCheck.ExitCode -eq 3)
    $winget = if ($null -ne $WingetAvailableOverride) {
        [pscustomobject]@{ Available = [bool]$WingetAvailableOverride }
    } else { Get-PreviewWingetState }
    $tools = Get-PreviewToolList -RepoRoot $root -EnvItems $envItems
    $quick = Get-PreviewQuickItemList -RepoRoot $root -Plan $plan -EnvItems $envItems -Links $links -Tools $tools -Unsupported:$unsupported
    $healthy = @($envItems | Where-Object { "$($_.State)" -eq 'Ok' }).Count
    $requiredIssues = @($envItems | Where-Object { [bool]$_.Required -and "$($_.State)" -ne 'Ok' })
    $optionalMissing = @($envItems | Where-Object { -not [bool]$_.Required -and "$($_.State)" -in @('OptionalMissing', 'Missing', 'Unknown') })
    $drift = @($envItems | Where-Object { "$($_.State)" -eq 'Misconfigured' })
    $optionalInstalled = @($envItems | Where-Object { -not [bool]$_.Required -and "$($_.State)" -eq 'Ok' })

    $linkIssues = @($links | Where-Object { "$($_.State)" -ne 'ok' })
    $envActions = if ($envCheck.Available -and $envCheck.Data -and $envCheck.Data.PSObject.Properties['plan'] -and $envCheck.Data.plan.PSObject.Properties['Actions']) { @($envCheck.Data.plan.Actions) } else { @() }
    $actions = [System.Collections.Generic.List[object]]::new()
    foreach ($action in @(ConvertTo-PreviewActionList -EnvActions $envActions -EnvItems $envItems -Tools $tools)) {
        $actions.Add($action)
    }
    $wezLinkIssues = @($linkIssues | Where-Object { $_.Id -like 'wezterm-*' })
    if ($wezLinkIssues.Count -gt 0) {
        $actions.Add([pscustomobject]@{
            Id      = 'wezterm-links'
            Name    = 'WezTerm 定制目录'
            Action  = 'Repair'
            Detail  = ($wezLinkIssues | ForEach-Object { "$($_.Label)：$($_.State)" }) -join '；'
            Why     = 'WezTerm 定制目录链接缺失或指向错误时，仓库里的键位与事件配置不会生效。'
            Command = 'pwsh -NoProfile -File tools\Deploy.ps1'
            Source  = 'Get-Item ~/.config/wezterm/{config,events}'
        })
    }

    $autoFixable = @($requiredIssues | Where-Object {
            ($_.PSObject.Properties['WingetId'] -and $_.WingetId) -or ($_.PSObject.Properties['RepairType'] -and $_.RepairType)
        })
    $manualRequired = @($requiredIssues | Where-Object {
            -not (($_.PSObject.Properties['WingetId'] -and $_.WingetId) -or ($_.PSObject.Properties['RepairType'] -and $_.RepairType))
        })
    $exitCode = if ($envCheck.Available) { [int]$envCheck.ExitCode } else { $null }
    $verdict = switch ($exitCode) {
        0 {
            [pscustomobject]@{
                Class = 'ok'; Label = '生成时健康'; Title = '生成者机器：全部就绪'
                Text  = '生成时必装项全部正常；可选缺失不影响核心功能。若你不是生成者，请按页首三步在本机检测并生成。'
            }
        }
        1 {
            $title = if ($manualRequired.Count -gt 0) {
                "$($requiredIssues.Count) 项必装待处理（$($autoFixable.Count) 项可自动修复 · $($manualRequired.Count) 项需人工）"
            } else {
                "$($requiredIssues.Count) 项必装待处理（可自动修复）"
            }
            [pscustomobject]@{ Class = 'warn'; Label = '需要处理'; Title = $title; Text = '先运行「一键引导」；需要定位单项时展开「逐项处理」。完成后重跑体检。' }
        }
        2 {
            [pscustomobject]@{
                Class = 'danger'; Label = '需要处理'; Title = "$($requiredIssues.Count) 项必装待处理（需人工）"
                Text  = '存在需要人工判断或管理员权限的项；「一键引导」会完成能自动处理的部分，其余见逐项说明。'
            }
        }
        3 {
            [pscustomobject]@{
                Class = 'danger'; Label = '环境不支持'; Title = '当前环境不支持'
                Text  = '本仓库仅支持 Windows 10/11；请换到 Windows 后重跑体检。本页不会给出 winget 安装动作。'
            }
        }
        default { [pscustomobject]@{ Class = 'unknown'; Label = '未检测'; Title = '健康状态未检测'; Text = 'EnvCheck 没有返回数据；请按「需要你处理」里的重跑命令排查。' } }
    }
    if (-not $envCheck.Available) {
        $verdict = [pscustomobject]@{ Class = 'unknown'; Label = '未检测'; Title = '健康状态未检测'; Text = "EnvCheck 失败：$($envCheck.Error)" }
    }

    $snapshot = [pscustomobject]@{
        SchemaVersion    = 2
        GeneratedAt      = (Get-Date)
        RepoRoot         = $root
        Platform         = $platform
        WingetAvailable  = [bool]$winget.Available
        Version          = $version
        Git              = $git
        Env              = $envCheck
        EnvItems         = $envItems
        Healthy          = $healthy
        RequiredIssues   = $requiredIssues
        OptionalMissing  = $optionalMissing
        OptionalInstalled = $optionalInstalled
        Drift            = $drift
        Plan             = $plan
        Links            = $links
        Artifact         = $artifact
        Startup          = $startup
        Prompt           = $prompt
        Changelog        = $changelog
        Theme            = $theme
        StableHash       = $stable.Hash
        StableData       = $stable.Data
        ShareMode        = [bool]$Share
        Tools            = $tools
        Quick            = $quick
        Actions          = @($actions)
        Verdict          = $verdict
        WeztermVersion   = $weztermVersion
    }
    if ($Share) { return Hide-PreviewIdentity -Snapshot $snapshot -RepoRoot $root }
    return $snapshot
}

# ---------------------------------------------------------------- HTML 片段

function Get-PreviewStatusPill {
    param([string]$Status)
    $map = @{
        loaded   = @{ Class = 'ok'; Text = '启用' }
        disabled = @{ Class = 'off'; Text = '关闭' }
        skipped  = @{ Class = 'warn'; Text = '跳过' }
        failed   = @{ Class = 'danger'; Text = 'ERR' }
        ok       = @{ Class = 'ok'; Text = '就位' }
        fresh    = @{ Class = 'ok'; Text = '新鲜' }
        stale    = @{ Class = 'warn'; Text = '过期' }
        missing  = @{ Class = 'danger'; Text = '缺失' }
        wrong    = @{ Class = 'danger'; Text = '指向别处' }
        notlink  = @{ Class = 'danger'; Text = '非链接' }
        unknown  = @{ Class = 'unknown'; Text = '未检测' }
    }
    $entry = if ($map.ContainsKey($Status)) { $map[$Status] } else { @{ Class = 'unknown'; Text = $Status } }
    return "<span class=""pill pill-$($entry.Class)"">$($entry.Text)</span>"
}

function Get-PreviewEnvStateLabel {
    param([string]$State, [bool]$Required)
    $map = @{
        Ok              = @{ Class = 'ok'; Text = '正常' }
        Missing         = @{ Class = 'danger'; Text = if ($Required) { '缺失' } else { '可选未装' } }
        Outdated        = @{ Class = 'warn'; Text = '版本低' }
        Misconfigured   = @{ Class = 'danger'; Text = '配置漂移' }
        OptionalMissing = @{ Class = 'warn'; Text = '可选未装' }
        Unknown         = @{ Class = 'unknown'; Text = '未知' }
    }
    $entry = if ($map.ContainsKey($State)) { $map[$State] } else { @{ Class = 'unknown'; Text = $State } }
    return "<span class=""pill pill-$($entry.Class)"">$($entry.Text)</span>"
}

function Get-PreviewCommandBlock {
    param([string]$Command, [string]$Label = '复制')
    if (-not $Command) { return '' }
    $encoded = ConvertTo-HtmlText $Command
    $aria = ConvertTo-HtmlText "复制命令：$Command"
    return "<div class=""cmd""><code>$encoded</code><button type=""button"" class=""copy"" data-copy=""$encoded"" aria-label=""$aria"">$Label</button></div>"
}

function Format-PreviewInline {
    param([string]$Text)
    $encoded = ConvertTo-HtmlText $Text
    $encoded = [regex]::Replace($encoded, '`([^`]+)`', { param($m) "<code>$($m.Groups[1].Value)</code>" })
    $encoded = [regex]::Replace($encoded, '\*\*([^*]+)\*\*', { param($m) "<strong>$($m.Groups[1].Value)</strong>" })
    return $encoded
}

function Get-PreviewRepoRootCommand {
    # 页面给所有用户看，不能渲染生成者的真实克隆路径；统一用尖括号占位。
    return 'cd <你的克隆目录>'
}

function Format-PreviewRepoPrereqHtml {
    $command = Get-PreviewRepoRootCommand
    $encoded = ConvertTo-HtmlText $command
    return "<div class=""repo-prereq""><span>前提：先 <code>$encoded</code> 到<strong>仓库根目录</strong></span><span class=""repo-hint"">把 &lt;你的克隆目录&gt; 换成你 clone 的位置</span></div>"
}

function Format-PreviewGuideHtml {
    param($Snapshot)
    $bootstrap = 'powershell -NoProfile -File tools\Bootstrap.ps1'
    $regen = 'pwsh -NoProfile -File tools\New-ConfigPreview.ps1'
    $html = [System.Text.StringBuilder]::new()
    $null = $html.Append('<div class="guide-card" data-guide="bootstrap">')
    $null = $html.Append('<div class="action-head"><span class="pill pill-ok">推荐</span><strong>一键引导</strong></div>')
    $null = $html.Append((Format-PreviewRepoPrereqHtml -Snapshot $Snapshot))
    $null = $html.Append('<span class="kicker">第一步 · 一键引导（没有 pwsh 也可用）</span>')
    $null = $html.Append((Get-PreviewCommandBlock -Command $bootstrap -Label '复制命令'))
    $null = $html.Append('<p class="note">它会先安装 PowerShell 7（如缺），再安装依赖、建立配置链接、写入 Windows Terminal 设置并复检。没有 pwsh 时，先用 powershell 跑 Bootstrap.ps1。</p>')
    $null = $html.Append('<span class="kicker">第二步 · 生成本机页面</span>')
    $null = $html.Append((Get-PreviewCommandBlock -Command $regen -Label '复制命令'))
    $null = $html.Append('<p class="note">第一步完成后执行；若第一步刚安装 PowerShell 7，请先新开一个终端。</p>')
    $null = $html.Append('</div>')
    return $html.ToString()
}

function Format-PreviewBulkCopyHtml {
    param([object[]]$Actions)
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('# 先 cd 到你的克隆目录（仓库根目录），再按顺序执行')
    $lines.Add('# 第一步：一键引导（安装依赖、配置链接、Windows Terminal 设置与复检）')
    $lines.Add('powershell -NoProfile -File tools\Bootstrap.ps1')
    $lines.Add('# 第二步：生成本页（需要 pwsh；若第一步刚装好 PowerShell 7，请先新开终端）')
    $lines.Add('pwsh -NoProfile -File tools\New-ConfigPreview.ps1')
    if (@($Actions).Count -gt 0) {
        $lines.Add('# 逐项处理（可选；一键引导已覆盖，需要定位单项时逐条执行）')
        $index = 0
        foreach ($action in @($Actions)) {
            $index++
            $lines.Add("# $($index). $($action.Name)（$($action.Action)）")
            if ("$($action.Command)") { $lines.Add("$($action.Command)") }
            else { $lines.Add('pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1') }
        }
    }
    $lines.Add('# 重新体检')
    $lines.Add('pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1')
    $payload = $lines -join "`n"
    $encoded = ConvertTo-HtmlText $payload
    return "<div class=""actions-bulk""><button type=""button"" class=""copy"" data-copy=""$encoded"" aria-label=""复制命令：全部命令（按执行顺序，含注释）"">复制全部命令</button><span>按执行顺序，每条前带注释，便于定位失败</span></div>"
}

function Format-PreviewFailureHtml {
    param($Snapshot, [bool]$Unsupported)
    $html = [System.Text.StringBuilder]::new()
    $state = if ($Unsupported) { 'unsupported' } else { 'unknown' }
    $pill = if ($Unsupported) { '<span class="pill pill-danger">环境不支持</span>' } else { '<span class="pill pill-unknown">未检测</span>' }
    $title = if ($Unsupported) { '本仓库仅支持 Windows 10/11' } else { '无法体检：EnvCheck 没有返回数据' }
    $reason = if ($Unsupported) {
        if ("$($Snapshot.Platform)" -eq 'windows') { '体检退出码 3：当前环境不满足运行条件。' } else { '当前系统不是 Windows。' }
    } else {
        "错误：$($Snapshot.Env.Error)"
    }
    $cause = if ($Unsupported) {
        '本页不会给出 winget 安装动作；请换到 Windows 10/11 后重跑体检。'
    } else {
        '常见原因：缺少 pwsh、PowerShell 执行策略拦截、模块异常，或仓库文件不完整。'
    }
    $null = $html.Append("<div class=""env-failure"" data-env-state=""$state"">")
    $null = $html.Append("<div class=""failure-head"">$pill<strong>$title</strong></div>")
    $null = $html.Append("<p class=""failure-reason"">$(ConvertTo-HtmlText $reason)</p>")
    $null = $html.Append("<p class=""note"">$(ConvertTo-HtmlText $cause)</p>")
    $null = $html.Append((Format-PreviewRepoPrereqHtml -Snapshot $Snapshot))
    $null = $html.Append('<span class="kicker">重跑体检（powershell 回退）</span>')
    $null = $html.Append((Get-PreviewCommandBlock -Command 'powershell -NoProfile -File tools\Invoke-EnvCheck.ps1' -Label '复制命令'))
    $null = $html.Append('<span class="kicker">重跑体检（pwsh）</span>')
    $null = $html.Append((Get-PreviewCommandBlock -Command 'pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1' -Label '复制命令'))
    $null = $html.Append('<span class="kicker">重新生成本页（需要 pwsh）</span>')
    $null = $html.Append((Get-PreviewCommandBlock -Command 'pwsh -NoProfile -File tools\New-ConfigPreview.ps1' -Label '复制命令'))
    $null = $html.Append('<p class="note">没有 pwsh 时，先用 <code>powershell -NoProfile -File tools\Bootstrap.ps1</code> 安装 PowerShell 7，再执行上面的 pwsh 命令。</p>')
    $null = $html.Append('</div>')
    return $html.ToString()
}

function Format-PreviewVerdictNextHtml {
    param($Snapshot)
    $available = [bool]$Snapshot.Env.Available
    $exitCode = if ($available -and $null -ne $Snapshot.Env.ExitCode) { [int]$Snapshot.Env.ExitCode } else { $null }
    $platform = if ($Snapshot.PSObject.Properties['Platform']) { "$($Snapshot.Platform)" } else { 'windows' }
    $unsupported = ($exitCode -eq 3) -or ($platform -ne 'windows')
    $count = @($Snapshot.Actions | Where-Object { "$($_.Action)" -ne 'Configure' }).Count

    $html = [System.Text.StringBuilder]::new()
    $primaryHref = '#first-use'
    $primaryLabel = '按页首三步在本机检测并生成'
    $secondary = ''
    if ((-not $available) -or $unsupported) {
        $primaryHref = '#actions-title'
        $primaryLabel = '查看重跑体检命令'
    }
    elseif ($count -gt 0) {
        $primaryHref = '#actions-title'
        $primaryLabel = "查看需要你处理（$count 项）"
        $secondary = '<a class="next-link" href="#first-use">或按页首三步在本机检测并生成</a>'
    }
    $null = $html.Append('<div class="verdict-next" data-verdict-next="' + $(if ($primaryHref -eq '#actions-title') { 'actions' } else { 'first-use' }) + '">')
    $null = $html.Append('<span class="kicker">下一步</span>')
    $null = $html.Append("<a class=""next-action"" href=""$primaryHref"">$(ConvertTo-HtmlText $primaryLabel)</a>")
    $null = $html.Append($secondary)
    $null = $html.Append('</div>')
    return $html.ToString()
}

function Format-PreviewActionsFooterHtml {
    $repoCommand = Get-PreviewRepoRootCommand
    $encodedRepo = ConvertTo-HtmlText $repoCommand
    $html = [System.Text.StringBuilder]::new()
    $null = $html.Append('<div class="actions-footer">')
    $null = $html.Append('<span class="kicker">完成后 · 重新体检（powershell 回退）</span>')
    $null = $html.Append((Get-PreviewCommandBlock -Command 'powershell -NoProfile -File tools\Invoke-EnvCheck.ps1' -Label '复制命令'))
    $null = $html.Append('<span class="kicker">重新生成本页（需要 pwsh）</span>')
    $null = $html.Append((Get-PreviewCommandBlock -Command 'pwsh -NoProfile -File tools\New-ConfigPreview.ps1' -Label '复制命令'))
    $null = $html.Append("<p class=""note"">两条命令都在仓库根目录执行（<code>$encodedRepo</code>，路径不同时替换）；没有 pwsh 时，先用「一键引导」安装 PowerShell 7。</p>")
    $null = $html.Append('<p class="src panel-src">来源：Invoke-EnvCheck.ps1 -Json → plan.Actions</p>')
    $null = $html.Append('</div>')
    return $html.ToString()
}

function Format-PreviewActionsHtml {
    param($Snapshot)
    $available = [bool]$Snapshot.Env.Available
    $exitCode = if ($available -and $null -ne $Snapshot.Env.ExitCode) { [int]$Snapshot.Env.ExitCode } else { $null }
    $platform = if ($Snapshot.PSObject.Properties['Platform']) { "$($Snapshot.Platform)" } else { 'windows' }
    $unsupported = ($exitCode -eq 3) -or ($platform -ne 'windows')
    # 体检失败是「不知道」，环境不支持是「做不了」；两者都不能渲染 all-clear。
    if ((-not $available) -or $unsupported) {
        return Format-PreviewFailureHtml -Snapshot $Snapshot -Unsupported $unsupported
    }

    # Windows Terminal 设置由「一键引导」覆盖，逐项列表不再重复一张 Configure 卡。
    $itemized = @($Snapshot.Actions | Where-Object { "$($_.Action)" -ne 'Configure' })
    $wingetAvailable = if ($Snapshot.PSObject.Properties['WingetAvailable']) { [bool]$Snapshot.WingetAvailable } else { $true }
    $html = [System.Text.StringBuilder]::new()
    $null = $html.Append((Format-PreviewWingetPrereqHtml -Available $wingetAvailable -Platform $platform))
    $null = $html.Append((Format-PreviewGuideHtml -Snapshot $Snapshot))
    $null = $html.Append((Format-PreviewBulkCopyHtml -Actions $itemized))

    if ($itemized.Count -eq 0) {
        $optional = @($Snapshot.OptionalMissing)
        $extra = if ($optional.Count -gt 0) { "<p class=""note"">另有 $($optional.Count) 项可选工具未安装，不影响核心功能；见下方健康明细。</p>" } else { '' }
        $null = $html.Append("<div class=""all-clear""><span class=""check"">✓</span><div><strong>生成时无需处理</strong><p>没有需要你执行的修复动作。</p>$extra</div></div>")
        $null = $html.Append((Format-PreviewActionsFooterHtml))
        return $html.ToString()
    }

    $null = $html.Append("<details class=""actions-more""><summary>逐项处理（$($itemized.Count) 项）<span class=""note"">默认折叠；一键引导已覆盖</span></summary><div class=""action-list"">")
    $actionLabels = @{ Install = '安装'; Upgrade = '升级'; Repair = '修复'; Configure = '配置'; Manual = '需人工' }
    foreach ($action in $itemized) {
        $isManual = "$($action.Action)" -eq 'Manual'
        $class = if ($isManual) { 'danger' } else { 'warn' }
        $label = if ($actionLabels.ContainsKey("$($action.Action)")) { $actionLabels["$($action.Action)"] } else { "$($action.Action)" }

        $command = "$($action.Command)"
        $entryAttr = ''
        $commandLabel = '复制命令'
        if (-not $command -and $isManual) {
            # Manual 不允许空命令卡：给出可执行的重新体检入口，人工处理后用它确认。
            $command = 'pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1'
            $commandLabel = '重新体检'
            $entryAttr = ' data-action-entry="rerun-envcheck"'
        }
        elseif ($isManual) {
            $entryAttr = ' data-action-entry="command"'
        }

        $why = ''
        if ($action.PSObject.Properties['Why']) { $why = "$($action.Why)" }
        if (-not $why) {
            $tool = @($Snapshot.Tools | Where-Object { "$($_.Id)" -eq "$($action.Id)" })[0]
            if ($tool) {
                $toolWhy = @(if ($tool.PSObject.Properties['Why']) { $tool.Why })
                if ($toolWhy.Count -gt 0) { $why = "$($toolWhy[0])" }
                elseif ($tool.PSObject.Properties['Summary']) { $why = "$($tool.Summary)" }
            }
        }
        if (-not $why) { $why = '不处理则对应功能保持不可用。' }

        $null = $html.Append("<article class=""action action-$class"" data-action=""$($action.Action)""$entryAttr>")
        $null = $html.Append("<div class=""action-head""><span class=""pill pill-$class"">$label</span><strong>$(ConvertTo-HtmlText $action.Name)</strong></div>")
        $cause = "$($action.Detail)"
        if ($isManual -and -not "$($action.Command)" -and $cause -notmatch '该项没有可自动执行的修复命令') {
            $cause = if ($cause) { "$cause；该项没有可自动执行的修复命令，处理后重新体检。" } else { '该项没有可自动执行的修复命令，处理后重新体检。' }
        }
        $null = $html.Append("<p class=""action-why""><span class=""kicker"">为什么</span>$(Format-PreviewInline $why)")
        if ($cause) {
            $null = $html.Append("<span class=""action-cause"">$(Format-PreviewInline $cause)</span>")
        }
        $null = $html.Append('</p>')
        $null = $html.Append((Get-PreviewCommandBlock -Command $command -Label $commandLabel))
        if (@($Snapshot.Tools | Where-Object { "$($_.Id)" -eq "$($action.Id)" }).Count -gt 0) {
            $null = $html.Append('<a class="src" href="#tool-' + (ConvertTo-HtmlText $action.Id) + '">查看工具说明</a>')
        }
        $null = $html.Append('</article>')
    }
    $null = $html.Append('</div></details>')
    $null = $html.Append((Format-PreviewActionsFooterHtml))
    return $html.ToString()
}

function Format-PreviewHealthHtml {
    param($Snapshot)
    $html = [System.Text.StringBuilder]::new()
    $platform = if ($Snapshot.PSObject.Properties['Platform']) { "$($Snapshot.Platform)" } else { 'windows' }
    $exitCode = if ($Snapshot.Env.Available -and $null -ne $Snapshot.Env.ExitCode) { [int]$Snapshot.Env.ExitCode } else { $null }
    $unsupported = ($exitCode -eq 3) -or ($platform -ne 'windows')
    if (@($Snapshot.EnvItems).Count -eq 0) {
        $reason = if (-not $Snapshot.Env.Available) {
            "体检失败：$($Snapshot.Env.Error)"
        } elseif ($exitCode -eq 3) {
            '体检退出码 3：当前环境不支持'
        } else {
            '体检返回了空清单'
        }
        return "<p class=""note health-empty"">EnvCheck 未返回任何检测项（$reason）。请先按「需要你处理」里的命令重跑体检；若仍为空，检查 <code>tools\Invoke-EnvCheck.ps1</code> 是否可执行。</p>"
    }
    $required = @($Snapshot.EnvItems | Where-Object { [bool]$_.Required })
    $requiredIssues = @($required | Where-Object { "$($_.State)" -ne 'Ok' } | Sort-Object Name)
    $requiredHealthy = @($required | Where-Object { "$($_.State)" -eq 'Ok' } | Sort-Object Name)
    if ($requiredIssues.Count -gt 0) {
        $null = $html.Append('<div class="health-grid">')
        foreach ($item in $requiredIssues) {
            $null = $html.Append('<div class="health-item">')
            $null = $html.Append('<div class="health-row">')
            $null = $html.Append("<div class=""health-name""><strong>$(ConvertTo-HtmlText $item.Name)</strong><code>$($(ConvertTo-HtmlText $item.Id))</code></div>")
            $null = $html.Append("<div class=""health-state"">$(Get-PreviewEnvStateLabel -State "$($item.State)" -Required $true)</div>")
            $null = $html.Append("<div class=""health-detected"">$(ConvertTo-HtmlText $(if ($item.Detected) { "$($item.Detected)" } else { '—' }))</div>")
            $null = $html.Append('</div>')
            if ("$($item.Detail)") {
                $null = $html.Append("<p class=""health-detail"">$(Format-PreviewInline "$($item.Detail)")</p>")
            }
            $null = $html.Append('</div>')
        }
        $null = $html.Append('</div>')
    }
    if ($requiredHealthy.Count -gt 0) {
        $null = $html.Append("<details class=""health-ok""><summary>健康必装项 $($requiredHealthy.Count) 项<span class=""when-closed"">（已折叠）</span><span class=""when-open"">（已展开）</span></summary><div class=""health-grid"">")
        foreach ($item in $requiredHealthy) {
            $null = $html.Append('<div class="health-item"><div class="health-row">')
            $null = $html.Append("<div class=""health-name""><strong>$(ConvertTo-HtmlText $item.Name)</strong><code>$($(ConvertTo-HtmlText $item.Id))</code></div>")
            $null = $html.Append("<div class=""health-state"">$(Get-PreviewEnvStateLabel -State "$($item.State)" -Required $true)</div>")
            $null = $html.Append("<div class=""health-detected"">$(ConvertTo-HtmlText $(if ($item.Detected) { "$($item.Detected)" } else { '—' }))</div>")
            $null = $html.Append('</div></div>')
        }
        $null = $html.Append('</div></details>')
    }

    $optional = @($Snapshot.OptionalMissing)
    if ($optional.Count -gt 0 -and $unsupported) {
        $null = $html.Append("<p class=""note"">当前环境不支持（本仓库仅支持 Windows 10/11），不列出 $($optional.Count) 项可选工具的 winget 安装命令。</p>")
    }
    elseif ($optional.Count -gt 0) {
        $null = $html.Append('<h3 class="subhead">可选未装（不影响核心）</h3><div class="health-grid">')
        foreach ($item in $optional) {
            $wingetId = if ($item.PSObject.Properties['WingetId']) { "$($item.WingetId)" } else { '' }
            $command = if ($wingetId) { "winget install --id $wingetId --exact --source winget" } elseif ("$($item.Purpose)" -match '安装：(.+)$') { $Matches[1].Trim() } else { '' }
            $null = $html.Append('<div class="health-item">')
            $null = $html.Append('<div class="health-row optional-row">')
            $null = $html.Append("<div class=""health-name""><strong>$(ConvertTo-HtmlText $item.Name)</strong><code>$($(ConvertTo-HtmlText $item.Id))</code></div>")
            $null = $html.Append("<div class=""health-state"">$(Get-PreviewEnvStateLabel -State "$($item.State)" -Required $false)</div>")
            $null = $html.Append("<div class=""health-detected"">$(Format-PreviewInline "$($item.Purpose)")</div>")
            $null = $html.Append('</div>')
            if ($command) { $null = $html.Append((Get-PreviewCommandBlock -Command $command -Label '复制')) }
            $null = $html.Append('</div>')
        }
        $null = $html.Append('</div>')
    }

    if (@($Snapshot.OptionalInstalled).Count -gt 0) {
        $names = (@($Snapshot.OptionalInstalled) | ForEach-Object { ConvertTo-HtmlText $_.Name }) -join '、'
        $null = $html.Append("<p class=""note"">已安装的可选工具：$names。</p>")
    }
    return $html.ToString()
}

function Format-PreviewThemePanelHtml {
    param($Snapshot)
    $prompt = $Snapshot.Prompt
    $engineMissing = ($prompt.PSObject.Properties['EngineMissing'] -and [bool]$prompt.EngineMissing)
    $engineText = if ($engineMissing) { '引擎缺失（未生效）' } else { switch ($prompt.Engine) {
        'oh-my-posh' { 'oh-my-posh' }
        'starship' { 'starship' }
        'none' { '未启用' }
        default { '未检测' }
    } }
    $themeLabel = "$($prompt.CurrentTheme)"
    if ($engineMissing -and $themeLabel -and $themeLabel -ne 'unknown') {
        $themeLabel = "已配置：$themeLabel · 引擎缺失未生效"
    }
    $currentFile = if ($prompt.PSObject.Properties['CurrentFile']) { "$($prompt.CurrentFile)" } else { '' }
    if (-not $currentFile -and $prompt.PSObject.Properties['ConfigPath'] -and $prompt.ConfigPath) {
        $currentFile = $prompt.ConfigPath -replace [regex]::Escape($Snapshot.RepoRoot + '\'), '' -replace '\\', '/'
    }
    $currentCommand = if ($prompt.PSObject.Properties['CurrentCommand']) { "$($prompt.CurrentCommand)" } else { '' }

    $html = [System.Text.StringBuilder]::new()
    $null = $html.Append('<div class="theme-head"><div><span class="kicker">当前引擎</span><strong>' + (ConvertTo-HtmlText $engineText) + '</strong></div>')
    $null = $html.Append('<div><span class="kicker">当前主题</span><strong class="theme-name" id="curThemeLbl">' + (ConvertTo-HtmlText $themeLabel) + '</strong></div>')
    $null = $html.Append('<div><span class="kicker">主题文件</span><code id="themeFileLbl">' + (ConvertTo-HtmlText $(if ($currentFile) { $currentFile } else { '—' })) + '</code></div>')
    $null = $html.Append('</div>')
    $null = $html.Append('<p class="theme-preview-state" id="themePreviewState" hidden><span class="kicker">预览</span><strong id="previewThemeLbl"></strong><button type="button" class="theme-reset" id="themeResetBtn">返回当前</button></p>')
    $null = $html.Append('<p class="note">主题由 <code>tools/profile/groups.json</code> 的 <code>brand.prompt</code> 选择；文件本体在 <code>PowerShell/themes/</code>。点击下方主题只在本页预览，不改配置；<code>erge profile theme &lt;id&gt;</code> 才是真正切换。</p>')
    if ($prompt.EngineReason) { $null = $html.Append('<p class="note">' + (ConvertTo-HtmlText $prompt.EngineReason) + '</p>') }
    $null = $html.Append('<div class="prompt-preview" id="promptBox">' + $prompt.CurrentHtml + '</div>')

    $catalog = @($prompt.Themes)
    $renderable = @($catalog | Where-Object { $_.Html })
    if ($catalog.Count -gt 0) {
        $null = $html.Append('<p class="kicker">主题预览（点击切换，只影响本页）</p><div class="theme-pills" role="group" aria-label="主题预览">')
        foreach ($theme in $catalog) {
            $current = if ($theme.Current) { ' is-current' } else { '' }
            $file = if ($theme.PSObject.Properties['File']) { "$($theme.File)" } else { '' }
            $command = if ($theme.PSObject.Properties['Command']) { "$($theme.Command)" } else { "erge profile theme $($theme.Name)" }
            $null = $html.Append("<button type=""button"" class=""theme-pill$current"" data-theme=""$(ConvertTo-HtmlText $theme.Name)"" data-file=""$(ConvertTo-HtmlText $file)"" data-command=""$(ConvertTo-HtmlText $command)"" data-current=""$(if ($theme.Current) { 'true' } else { 'false' })"" aria-pressed=""$(if ($theme.Current) { 'true' } else { 'false' })"">$(ConvertTo-HtmlText $theme.Name)</button>")
        }
        $null = $html.Append('</div><div class="theme-previews">')
        foreach ($theme in $renderable) {
            if ($theme.Current) { continue }
            $null = $html.Append("<div class=""theme-preview"" data-theme=""$(ConvertTo-HtmlText $theme.Name)"" hidden>$($theme.Html)</div>")
        }
        $null = $html.Append('</div>')
        if ($renderable.Count -eq 0) {
            $reason = if ($engineMissing) { '缺少提示符引擎，主题截图预览不可用；点 pill 仍可查看文件与切换命令。' } elseif (-not $prompt.RenderEnabled) { '本次生成跳过了主题渲染（-SkipPrompt），点 pill 仍可查看文件与切换命令。' } else { '主题截图预览不可用；点 pill 仍可查看文件与切换命令。' }
            $null = $html.Append('<p class="note">' + $reason + '</p>')
        }
    }
    else {
        $reason = if (-not $prompt.RenderEnabled) { '本次生成跳过了主题渲染（-SkipPrompt）。' } else { '主题预览未检测：缺少 oh-my-posh，或渲染失败。' }
        $null = $html.Append('<p class="note">' + $reason + '</p>')
    }

    $themeCmd = if ($currentCommand) { $currentCommand } else { 'erge profile theme <id>' }
    $themeCmdDesc = if ($currentCommand) { '当前主题的切换命令；重启 shell 生效' } else { '把 <id> 换成上方任一同名主题' }
    $null = $html.Append('<div class="cmd-list theme-cmd-list"><span class="kicker">切换命令</span>')
    $null = $html.Append('<div class="cmd-row"><code id="themeCmdText">' + (ConvertTo-HtmlText $themeCmd) + '</code><span id="themeCmdDesc">' + (ConvertTo-HtmlText $themeCmdDesc) + '</span><button type="button" class="copy" id="themeCmdCopy" data-copy="' + (ConvertTo-HtmlText $themeCmd) + '" aria-label="' + (ConvertTo-HtmlText "复制命令：$themeCmd") + '">复制</button></div>')
    $null = $html.Append('</div>')

    $null = $html.Append('<div class="cmd-list"><span class="kicker">怎么换</span>')
    foreach ($cmd in @(
            @{ Text = 'erge profile theme'; Desc = '列出 PowerShell/themes 里的主题并标出当前值' }
            @{ Text = 'erge profile theme <id>'; Desc = '切换 oh-my-posh 主题（id 见上方 pill），重启 shell 生效' }
            @{ Text = 'erge profile list'; Desc = '查看提示符组当前状态' }
            @{ Text = 'erge profile enable brand.prompt.starship'; Desc = '切到 starship（需已安装）' }
            @{ Text = 'erge profile enable brand.prompt'; Desc = '切回 oh-my-posh + 当前主题' }
            @{ Text = 'pwsh -NoProfile -File tools\profile\New-ProfileArtifact.ps1'; Desc = '改完 groups.json 后重建启动产物' }
        )) {
        $null = $html.Append('<div class="cmd-row"><code>' + (ConvertTo-HtmlText $cmd.Text) + '</code><span>' + (ConvertTo-HtmlText $cmd.Desc) + '</span><button type="button" class="copy" data-copy="' + (ConvertTo-HtmlText $cmd.Text) + '" aria-label="' + (ConvertTo-HtmlText "复制命令：$($cmd.Text)") + '">复制</button></div>')
    }
    $null = $html.Append('</div>')
    return $html.ToString()
}

function Format-PreviewGroupsPanelHtml {
    param($Snapshot)
    $counts = $Snapshot.Plan.Counts
    $html = [System.Text.StringBuilder]::new()
    $null = $html.Append('<div class="stat-row">')
    $null = $html.Append("<div class=""stat""><b>$($counts.loaded)</b><span>启用</span></div>")
    $null = $html.Append("<div class=""stat""><b>$($counts.disabled)</b><span>关闭</span></div>")
    $null = $html.Append("<div class=""stat""><b>$($counts.skipped)</b><span>跳过</span></div>")
    $null = $html.Append("<div class=""stat""><b>$($counts.failed)</b><span>ERR</span></div>")
    $null = $html.Append('</div>')
    $source = if ($Snapshot.Plan.SelectionSource -eq 'local') { 'profile.local.json（个人选择层）' } else { '默认（无 profile.local.json）' }
    $null = $html.Append("<p class=""note"">选择层：$(ConvertTo-HtmlText $source)。依赖缺失的组显示「跳过」，不会报错。本机生成时快照；profile.local.json 不入库，其他机器可能不同。</p>")
    if ($Snapshot.Plan.Warning) { $null = $html.Append('<p class="note danger-text">' + (ConvertTo-HtmlText $Snapshot.Plan.Warning) + '</p>') }
    $null = $html.Append('<div class="group-list">')
    foreach ($entry in @($Snapshot.Plan.Groups)) {
        $reason = if ($entry.Reason) { " · $(ConvertTo-HtmlText $entry.Reason)" } else { '' }
        $null = $html.Append("<div class=""group-row""><div><strong>$(ConvertTo-HtmlText $entry.Title)</strong><code>$($(ConvertTo-HtmlText $entry.Id))</code></div><div>$(Get-PreviewStatusPill -Status "$($entry.Status)")<span class=""reason"">$reason</span></div></div>")
    }
    $null = $html.Append('</div>')
    return $html.ToString()
}

function Format-PreviewLinksPanelHtml {
    param($Snapshot)
    $html = [System.Text.StringBuilder]::new()
    $null = $html.Append('<div class="link-list">')
    foreach ($link in @($Snapshot.Links)) {
        $target = if ($link.Target) { $link.Target } else { '—' }
        $type = if ($link.LinkType) { $link.LinkType } else { '无' }
        $null = $html.Append('<div class="link-row">')
        $null = $html.Append("<div class=""link-main""><strong>$(ConvertTo-HtmlText $link.Label)</strong><code>$(ConvertTo-HtmlText $link.Path)</code></div>")
        $null = $html.Append("<div class=""link-state"">$(Get-PreviewStatusPill -Status "$($link.State)")<span class=""reason"">$type</span></div>")
        $null = $html.Append("<div class=""link-target"">→ <code>$(ConvertTo-HtmlText $target)</code></div>")
        $null = $html.Append('</div>')
    }
    $null = $html.Append('</div>')
    $null = $html.Append((Get-PreviewCommandBlock -Command 'pwsh -NoProfile -File tools\Deploy.ps1' -Label '修复链接'))
    $null = $html.Append('<p class="note">运行态是链接，项目仓库是唯一真源；不要直接改 live 路径下的文件。</p>')
    return $html.ToString()
}

function Format-PreviewRuntimePanelHtml {
    param($Snapshot)
    $artifact = $Snapshot.Artifact
    $startup = $Snapshot.Startup
    $html = [System.Text.StringBuilder]::new()
    $null = $html.Append('<div class="runtime-grid">')
    $null = $html.Append('<div class="runtime-card"><span class="kicker">启动缓存</span>')
    $null = $html.Append("<div class=""runtime-line"">$(Get-PreviewStatusPill -Status "$($artifact.State)")<strong>$(if ($artifact.State -eq 'fresh') { '开窗直接加载' } elseif ($artifact.State -eq 'stale') { '下次开窗自动重建' } else { '首次开窗自动生成' })</strong></div>")
    if ($artifact.GeneratedAt) { $null = $html.Append('<p class="note">生成于 ' + $artifact.GeneratedAt.ToString('yyyy-MM-dd HH:mm:ss') + ' · 输入文件 ' + $artifact.Inputs + ' 个</p>') }
    $null = $html.Append('<p class="note">' + (ConvertTo-HtmlText $artifact.Reason) + '</p>')
    $null = $html.Append('<code class="path">' + (ConvertTo-HtmlText $artifact.Path) + '</code></div>')

    $null = $html.Append('<div class="runtime-card"><span class="kicker">启动耗时 · Git Bash 登录 shell</span>')
    if ($startup.Available) {
        $null = $html.Append("<div class=""runtime-line""><strong class=""big-number"">$($startup.P50)</strong><span>ms p50</span><span class=""reason"">p95 $($startup.P95) ms · 预热后 $($startup.Rounds) 轮</span></div>")
        $null = $html.Append("<p class=""note"">min $($startup.Min) ms · max $($startup.Max) ms。先预热一次共享缓存，再跑 $($startup.Rounds) 轮；与 CHANGELOG 的历史数字时间点不同，不直接可比。</p>")
    }
    else {
        $null = $html.Append('<div class="runtime-line">' + (Get-PreviewStatusPill -Status 'unknown') + '<strong>未检测</strong></div>')
        $null = $html.Append('<p class="note">' + (ConvertTo-HtmlText $startup.Error) + '</p>')
    }
    $null = $html.Append('</div>')
    $null = $html.Append('<div class="runtime-card"><span class="kicker">WezTerm</span><div class="runtime-line"><strong>' + (ConvertTo-HtmlText $Snapshot.WeztermVersion) + '</strong></div><p class="note">定制层版本以 `wezterm --version` 实测。</p></div>')
    $null = $html.Append('</div>')
    return $html.ToString()
}

function Get-PreviewToolStateLabel {
    param([string]$State)
    switch ($State) {
        'Ok' { return @{ Class = 'pill-ok'; Label = '已装' } }
        'OptionalMissing' { return @{ Class = 'pill-off'; Label = '可选未装' } }
        'Missing' { return @{ Class = 'pill-warn'; Label = '未装' } }
        'Outdated' { return @{ Class = 'pill-warn'; Label = '需升级' } }
        'Misconfigured' { return @{ Class = 'pill-warn'; Label = '配置漂移' } }
        default { return @{ Class = 'pill-unknown'; Label = '未检测' } }
    }
}

function Format-PreviewToolsHtml {
    param($Snapshot)
    $tools = @($Snapshot.Tools)
    if ($tools.Count -eq 0) { return '<p class="note">未读取到 tools/env/deps.json，工具清单未检测。</p>' }
    $platform = if ($Snapshot.PSObject.Properties['Platform']) { "$($Snapshot.Platform)" } else { 'windows' }
    $exitCode = if ($Snapshot.Env.Available -and $null -ne $Snapshot.Env.ExitCode) { [int]$Snapshot.Env.ExitCode } else { $null }
    $unsupported = ($exitCode -eq 3) -or ($platform -ne 'windows')
    $html = [System.Text.StringBuilder]::new()
    $null = $html.Append('<p class="note">覆盖 <code>tools/env/deps.json</code> 的全部依赖。必装/可选、当前状态都取自既有清单与 EnvCheck；这里只展示，不另做判定。需要处理时到 <a href="#status">01 健康与待处理</a>。本节涉及仓库脚本的命令同样要在<strong>仓库根目录</strong>执行。</p>')
    if ($unsupported) {
        $null = $html.Append('<p class="note">当前环境不支持（本仓库仅支持 Windows 10/11），因此不显示 winget 安装命令。</p>')
    }
    $null = $html.Append('<div class="tool-list">')
    foreach ($tool in $tools) {
        $availability = if ($tool.Required) { '必装' } else { '可选' }
        $availabilityClass = if ($tool.Required) { 'pill-neutral' } else { 'pill-off' }
        $stateInfo = Get-PreviewToolStateLabel -State "$($tool.State)"
        $null = $html.Append('<details class="tool-block" id="tool-' + (ConvertTo-HtmlText $tool.Id) + '">')
        $null = $html.Append('<summary><h3>' + (ConvertTo-HtmlText $tool.Name) + '</h3><span class="pill ' + $availabilityClass + '">' + $availability + '</span><span class="pill ' + $stateInfo.Class + '">' + $stateInfo.Label + '</span></summary>')
        $null = $html.Append('<div class="tool-body">')
        $null = $html.Append('<p class="tool-summary">' + (ConvertTo-HtmlText $tool.Summary) + '</p>')
        if (@($tool.Why).Count -gt 0) {
            $null = $html.Append('<span class="kicker">用途</span><ul class="tool-why">')
            foreach ($line in @($tool.Why)) { $null = $html.Append('<li>' + (ConvertTo-HtmlText $line) + '</li>') }
            $null = $html.Append('</ul>')
        }
        if (@($tool.Usage).Count -gt 0) {
            $null = $html.Append('<span class="kicker">命令</span><div class="cmd-list">')
            foreach ($usage in @($tool.Usage)) {
                if ($unsupported -and "$($usage.Command)" -match '^\s*winget\s') { continue }
                $null = $html.Append('<div class="cmd-row"><code>' + (ConvertTo-HtmlText $usage.Command) + '</code><span>' + (ConvertTo-HtmlText $usage.Desc) + '</span><button type="button" class="copy" data-copy="' + (ConvertTo-HtmlText $usage.Command) + '" aria-label="' + (ConvertTo-HtmlText "复制命令：$($usage.Command)") + '">复制</button></div>')
            }
            $null = $html.Append('</div>')
        }
        if ($tool.Install -and -not $unsupported) {
            $null = $html.Append('<span class="kicker">安装</span>' + (Get-PreviewCommandBlock -Command $tool.Install -Label '复制'))
        }
        $null = $html.Append('</div></details>')
    }
    $null = $html.Append('</div>')
    return $html.ToString()
}

function Format-PreviewQuickHtml {
    param($Snapshot)
    $groups = [ordered]@{
        key   = @{ Title = '键位'; Items = @() }
        alias = @{ Title = '别名'; Items = @() }
        cmd   = @{ Title = '命令'; Items = @() }
        tool  = @{ Title = '工具'; Items = @() }
        help  = @{ Title = '帮助'; Items = @() }
        group = @{ Title = '分组'; Items = @() }
        wez   = @{ Title = 'WezTerm'; Items = @() }
    }
    foreach ($item in @($Snapshot.Quick)) {
        if ($groups.Contains($item.Type)) { $groups[$item.Type].Items += $item }
    }
    $html = [System.Text.StringBuilder]::new()
    foreach ($key in $groups.Keys) {
        $group = $groups[$key]
        if (@($group.Items).Count -eq 0) { continue }
        $null = $html.Append("<div class=""qgroup"" data-group=""$key""><h3>$($group.Title) <span class=""count"">$(@($group.Items).Count)</span></h3><div class=""qlist"">")
        foreach ($item in @($group.Items)) {
            $search = ConvertTo-HtmlText ($item.Search.ToLowerInvariant())
            $copy = ConvertTo-HtmlText $item.Copy
            $stateClass = if ($item.State -in @('loaded', 'ok', 'fresh')) { '' } else { ' is-off' }
            $aria = if ($item.Type -eq 'tool') { " aria-label=""工具：$(ConvertTo-HtmlText $item.Title)，点击复制安装命令""" } else { " aria-label=""$($item.Label)：$(ConvertTo-HtmlText $item.Title)，点击复制""" }
            $null = $html.Append("<button type=""button"" class=""qrow$stateClass"" data-type=""$($item.Type)"" data-search=""$search"" data-copy=""$copy""$aria>")
            if ($item.Type -ne 'tool') { $null = $html.Append("<span class=""qtag"">$($item.Label)</span>") }
            $null = $html.Append("<span class=""qtitle"">$(ConvertTo-HtmlText $item.Title)</span>")
            if ($item.Type -ne 'tool') { $null = $html.Append("<code class=""qmeta"">$(ConvertTo-HtmlText $item.Meta)</code>") }
            $null = $html.Append('<span class="qcopy" aria-hidden="true">复制</span>')
            $null = $html.Append('</button>')
        }
        $null = $html.Append('</div></div>')
    }
    return $html.ToString()
}

function Format-PreviewChangelogHtml {
    param($Snapshot)
    $cl = $Snapshot.Changelog
    $dates = @($cl.Dates)
    if (-not $cl.Available -or $dates.Count -eq 0) { return '<p class="note">未检测到 CHANGELOG.md。</p>' }
    $html = [System.Text.StringBuilder]::new()
    $latest = $dates[0]
    $null = $html.Append("<div class=""cl-date"">$([System.Net.WebUtility]::HtmlEncode($latest.Date))</div>")
    foreach ($section in @($latest.Sections)) {
        $null = $html.Append("<div class=""cl-sub"">$([System.Net.WebUtility]::HtmlEncode($section.Title))</div><ul class=""cl-list"">")
        foreach ($item in @($section.Items)) {
            $null = $html.Append('<li>' + (Format-PreviewInline $item) + '</li>')
        }
        $null = $html.Append('</ul>')
    }
    if ($dates.Count -gt 1) {
        $null = $html.Append('<details class="cl-more"><summary>更早的变更（' + ($dates.Count - 1) + ' 个日期）</summary>')
        foreach ($date in @($dates[1..($dates.Count - 1)])) {
            $null = $html.Append('<div class="cl-date">' + [System.Net.WebUtility]::HtmlEncode($date.Date) + '</div>')
            foreach ($section in @($date.Sections)) {
                $null = $html.Append('<div class="cl-sub">' + [System.Net.WebUtility]::HtmlEncode($section.Title) + '</div><ul class="cl-list">')
                foreach ($item in @($section.Items)) { $null = $html.Append('<li>' + (Format-PreviewInline $item) + '</li>') }
                $null = $html.Append('</ul>')
            }
        }
        $null = $html.Append('</details>')
    }
    return $html.ToString()
}

function Format-PreviewFileMapHtml {
    $fileMap = @(
        @{ What = '开关分组 / 选择提示符引擎'; Where = 'profile.local.json（经 erge profile 写入）'; Command = 'erge profile list' }
        @{ What = '分组内容、键位、别名、函数、帮助'; Where = 'tools/profile/groups.json + tools/profile/help.json'; Command = 'pwsh -NoProfile -File tools/profile/Test-GroupManifest.ps1' }
        @{ What = '当前主题选择（brand.prompt）'; Where = 'tools/profile/groups.json → brand.prompt.items[0].theme'; Command = 'pwsh -NoProfile -File tools/profile/New-ProfileArtifact.ps1' }
        @{ What = '主题外观文件'; Where = 'PowerShell/themes/*.omp.json'; Command = '' }
        @{ What = '提示符引擎配置（starship）'; Where = 'Shared/starship.toml'; Command = '' }
        @{ What = '配色（唯一色源）'; Where = 'PowerShell/Modules/TerminalConfig.Palette/TerminalConfig.Palette.psm1'; Command = 'pwsh -NoProfile -File tools/profile/New-ProfileArtifact.ps1' }
        @{ What = 'PowerShell 各分组实现'; Where = 'PowerShell/Modules/TerminalConfig.Profile/TerminalConfig.Profile.psm1'; Command = '' }
        @{ What = 'Bash 启动与模块'; Where = 'Bash/.bashrc + Bash/lib/*.sh'; Command = '' }
        @{ What = 'WezTerm 键位 / 外观 / 事件'; Where = 'Wezterm/config/*.lua + Wezterm/events/*.lua'; Command = 'wezterm reload' }
        @{ What = '依赖清单与体检规则'; Where = 'tools/env/deps.json'; Command = 'pwsh -NoProfile -File tools/Invoke-EnvCheck.ps1' }
        @{ What = '本页面生成器'; Where = 'tools/New-ConfigPreview.ps1 + tools/preview/'; Command = 'pwsh -NoProfile -File tools/New-ConfigPreview.ps1' }
    )
    $html = [System.Text.StringBuilder]::new()
    $null = $html.Append('<p class="note">改之前先确认真源位置；生效路径是指向仓库的链接，不要直接改 live 副本。</p><div class="filemap">')
    foreach ($row in $fileMap) {
        $null = $html.Append('<div class="filerow"><div><strong>' + (ConvertTo-HtmlText $row.What) + '</strong><code>' + (ConvertTo-HtmlText $row.Where) + '</code></div>')
        if ($row.Command) { $null = $html.Append('<button type="button" class="copy" data-copy="' + (ConvertTo-HtmlText $row.Command) + '" aria-label="' + (ConvertTo-HtmlText "复制命令：$($row.Command)") + '">复制命令</button>') }
        $null = $html.Append('</div>')
    }
    $null = $html.Append('</div>')
    return $html.ToString()
}

function Format-PreviewProvenanceHtml {
    param($Snapshot)
    $provenance = @(
        @{ Data = '健康状态 / 退出码'; Source = 'pwsh -NoProfile -File tools/Invoke-EnvCheck.ps1 -Json'; Value = "exit=$($Snapshot.Env.ExitCode)" }
        @{ Data = '依赖总数 / 必装 / 可选'; Source = 'tools/env/deps.json'; Value = "$(@($Snapshot.EnvItems).Count) 项" }
        @{ Data = '分组状态'; Source = 'groups.json + help.json + profile.local.json → Get-ProfilePlan'; Value = "$(@($Snapshot.Plan.Groups).Count) 组" }
        @{ Data = '提示符引擎 / 主题'; Source = 'groups.json 的 brand.prompt / brand.prompt.starship'; Value = "$($Snapshot.Prompt.Engine) / $($Snapshot.Prompt.CurrentTheme)" }
        @{ Data = '提示符预览'; Source = 'oh-my-posh print primary / starship prompt'; Value = if ($Snapshot.Prompt.CurrentHtml -match 'prompt-empty') { '未检测' } else { '已渲染' } }
        @{ Data = '生效链接'; Source = 'Get-Item -Force（5 个 live 路径）'; Value = "$(@($Snapshot.Links | Where-Object { $_.State -eq 'ok' }).Count)/$(@($Snapshot.Links).Count) 就位" }
        @{ Data = '启动缓存'; Source = 'profile.generated.ps1 头部 + Test-ProfileArtifactFresh.ps1'; Value = "$($Snapshot.Artifact.State) / $($Snapshot.Artifact.Inputs) 输入" }
        @{ Data = '启动耗时'; Source = 'tools/Measure-Startup.ps1 -Rounds 5'; Value = if ($Snapshot.Startup.Available) { "p50 $($Snapshot.Startup.P50) ms" } else { '未检测' } }
        @{ Data = '最近变更'; Source = 'CHANGELOG.md'; Value = if ($Snapshot.Changelog.Available) { $Snapshot.Changelog.Dates[0].Date } else { '未检测' } }
        @{ Data = '最近提交'; Source = 'git log -1'; Value = $Snapshot.Git.Short }
        @{ Data = 'WezTerm 键位'; Source = 'Wezterm/config/bindings.lua'; Value = "$(@($Snapshot.Quick | Where-Object { $_.Type -eq 'wez' }).Count) 条" }
        @{ Data = '页面配色'; Source = 'tools/preview/erge-theme.json（ThemeVault erge 夜灯/晨光）'; Value = "两套主题 · $(@($Snapshot.Theme.Report).Count) 组对比度" }
    )
    $html = [System.Text.StringBuilder]::new()
    $null = $html.Append('<p class="note">生成时快照；环境变化后需重新生成。拿不到的数据写「未检测」。</p><div class="provenance">')
    foreach ($row in $provenance) {
        $null = $html.Append('<div class="provrow"><span>' + (ConvertTo-HtmlText $row.Data) + '</span><code>' + (ConvertTo-HtmlText $row.Source) + '</code><b>' + (ConvertTo-HtmlText $row.Value) + '</b></div>')
    }
    $null = $html.Append('</div>')
    return $html.ToString()
}

function Format-PreviewPaletteHtml {
    param($Snapshot)
    $html = [System.Text.StringBuilder]::new()
    $null = $html.Append('<p class="note">页面 chrome 取 ThemeVault <code>erge</code> 夜灯/晨光（本地快照 <code>tools/preview/erge-theme.json</code>）。终端主题的 ANSI 原色未改，终端侧仍使用 <code>TerminalConfig.Palette</code>；本页正文不再从终端调色板取色。</p>')
    $showTokens = @('bg', 'bg-surface', 'bg-surface-2', 'text', 'text-muted', 'accent', 'accent-text', 'brand', 'brand-text', 'nav-active-text', 'ok', 'warn', 'danger')
    foreach ($id in @('dark', 'light')) {
        $theme = $Snapshot.Theme.Themes[$id]
        $null = $html.Append('<h3 class="subhead">' + (ConvertTo-HtmlText $theme.Label) + '（' + $id + '）· ' + (ConvertTo-HtmlText $theme.ThemeName) + '</h3><div class="swatches">')
        foreach ($name in $showTokens) {
            $css = $theme.Tokens[$name]
            $hex = '#{0:X2}{1:X2}{2:X2}' -f $theme.Rgb[$name][0], $theme.Rgb[$name][1], $theme.Rgb[$name][2]
            $null = $html.Append('<div class="swatch"><span class="chip" style="background:' + $css + '"></span><div><code>' + (ConvertTo-HtmlText $name) + '</code><span class="rgb">' + $css + ' · ' + $hex + '</span></div></div>')
        }
        $null = $html.Append('</div>')
    }

    $null = $html.Append('<h3 class="subhead">对比度报告（WCAG AA）</h3><div class="contrast-table" role="table" aria-label="对比度报告">')
    $null = $html.Append('<div class="contrast-head" role="row"><span role="columnheader">主题</span><span role="columnheader">组合</span><span role="columnheader">最低</span><span role="columnheader">门槛</span><span role="columnheader">结果</span></div>')
    foreach ($id in @('dark', 'light')) {
        $entry = $Snapshot.Theme.Themes[$id]
        $min = ($entry.Report | Measure-Object -Property Ratio -Minimum).Minimum
        $allPass = (@($entry.Report | Where-Object { -not $_.Pass }).Count -eq 0)
        $null = $html.Append('<div class="contrast-row" role="row"><span role="cell">' + (ConvertTo-HtmlText $entry.Label) + '</span><span role="cell">' + @($entry.Report).Count + ' 组</span><span role="cell"><b>' + $min + ':1</b></span><span role="cell">正文 ≥4.5 / 大字 ≥3</span><span role="cell">' + $(if ($allPass) { '<span class="pill pill-ok">通过</span>' } else { '<span class="pill pill-danger">未过</span>' }) + '</span></div>')
    }
    $null = $html.Append('</div><p class="note">逐组明细运行 <code>pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast</code>。</p>')
    return $html.ToString()
}

function Format-PreviewWeztermHtml {
    param($Snapshot)
    $rows = @($Snapshot.Quick | Where-Object { $_.Type -eq 'wez' })
    if ($rows.Count -eq 0) { return '<p class="note">未解析到 WezTerm 键位。</p>' }
    $html = [System.Text.StringBuilder]::new()
    $null = $html.Append('<p class="note">Windows：SUPER = Alt，SUPER_REV = Alt+Ctrl；LEADER = Ctrl+Alt+Space。真源 <code>Wezterm/config/bindings.lua</code>，行号为源码位置。</p><div class="wez-table">')
    foreach ($row in $rows) {
        $parts = $row.Title.Split(' · ', 2)
        $action = if ($parts.Count -gt 1) { $parts[1] } else { '' }
        $null = $html.Append('<div class="wezrow"><kbd>' + (ConvertTo-HtmlText $parts[0]) + '</kbd><span>' + (ConvertTo-HtmlText $action) + '</span><code>' + (ConvertTo-HtmlText $row.Meta) + '</code></div>')
    }
    $null = $html.Append('</div>')
    return $html.ToString()
}

function Format-PreviewRegenHtml {
    param($Snapshot)
    $html = [System.Text.StringBuilder]::new()
    $null = $html.Append((Format-PreviewRepoPrereqHtml -Snapshot $Snapshot))
    $null = $html.Append('<div class="cmd-list">')
    foreach ($cmd in @(
            @{ Text = 'pwsh -NoProfile -File tools/New-ConfigPreview.ps1'; Desc = '重新生成本页（含体检、主题渲染与启动测量）' }
            @{ Text = 'pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast'; Desc = '只输出对比度报告' }
            @{ Text = 'pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check'; Desc = '校验已提交页面与清单真源一致' }
            @{ Text = 'pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -SkipStartup -SkipPrompt'; Desc = '快速重生成（跳过启动测量与主题渲染）' }
        )) {
        $null = $html.Append('<div class="cmd-row"><code>' + (ConvertTo-HtmlText $cmd.Text) + '</code><span>' + (ConvertTo-HtmlText $cmd.Desc) + '</span><button type="button" class="copy" data-copy="' + (ConvertTo-HtmlText $cmd.Text) + '" aria-label="' + (ConvertTo-HtmlText "复制命令：$($cmd.Text)") + '">复制</button></div>')
    }
    $null = $html.Append('</div>')
    return $html.ToString()
}

function Format-PreviewFooterHtml {
    param($Snapshot)
    $head = if ($Snapshot.Git.Available) { $Snapshot.Git.Short } else { '未检测' }
    $shareMode = ($Snapshot.PSObject.Properties['ShareMode'] -and [bool]$Snapshot.ShareMode)
    # 分享版是给外部用户看的，不暴露生成者工作区是否干净；只保留中性标识。
    $dirty = if ($shareMode) { ' · 分享版' } elseif (-not $Snapshot.Git.Available) { ' · git 状态未检测' } elseif ($Snapshot.Git.Dirty -gt 0) { " · 生成时工作区 $($Snapshot.Git.Dirty) 处未提交" } else { ' · 生成时工作区干净' }
    return "<p>生成时间 $($Snapshot.GeneratedAt.ToString('yyyy-MM-dd HH:mm:ss')) · git HEAD <code>$head</code>$dirty · 页面为本机生成时快照，不承诺其他机器一致。</p><p>本页生成于 <code>$head</code>；仓库可能已更新，重新生成以同步。</p><p>数据来源：Invoke-EnvCheck.ps1 -Json · tools/env/deps.json · tools/profile/groups.json + help.json · profile.local.json · live 链接 · oh-my-posh / starship · profile.generated.ps1 · Measure-Startup.ps1 · CHANGELOG.md · git。页面配色：ThemeVault erge 夜灯/晨光（tools/preview/erge-theme.json）；终端侧仍用 TerminalConfig.Palette。</p>"
}

function ConvertTo-PreviewSnapshotJson {
    param($Snapshot)
    $data = [ordered]@{
        schemaVersion = 2
        generatedAt   = $Snapshot.GeneratedAt.ToString('o')
        git           = [ordered]@{
            head = $Snapshot.Git.Head; short = $Snapshot.Git.Short
            # 分享版不把生成者工作区的脏标记写进内嵌数据。
            dirty = if ($Snapshot.PSObject.Properties['ShareMode'] -and [bool]$Snapshot.ShareMode) { $null } else { $Snapshot.Git.Dirty }
        }
        env           = [ordered]@{
            available = $Snapshot.Env.Available
            exitCode  = $Snapshot.Env.ExitCode
            healthy   = $Snapshot.Healthy
            items     = @($Snapshot.EnvItems | ForEach-Object {
                    [ordered]@{ id = "$($_.Id)"; required = [bool]$_.Required; state = "$($_.State)" }
                })
        }
        plan          = [ordered]@{
            counts = [ordered]@{
                loaded = $Snapshot.Plan.Counts.loaded; disabled = $Snapshot.Plan.Counts.disabled
                skipped = $Snapshot.Plan.Counts.skipped; failed = $Snapshot.Plan.Counts.failed
            }
            groups = @($Snapshot.Plan.Groups | ForEach-Object { [ordered]@{ id = "$($_.Id)"; status = "$($_.Status)"; reason = "$($_.Reason)" } })
        }
        links         = @($Snapshot.Links | ForEach-Object { [ordered]@{ id = "$($_.Id)"; state = "$($_.State)"; target = "$($_.Target)" } })
        tools         = @($Snapshot.Tools | ForEach-Object { [ordered]@{ id = "$($_.Id)"; name = "$($_.Name)"; required = [bool]$_.Required; state = "$($_.State)" } })
        artifact      = [ordered]@{ state = "$($Snapshot.Artifact.State)"; inputs = $Snapshot.Artifact.Inputs; staleInputs = @($Snapshot.Artifact.StaleInputs) }
        startup       = [ordered]@{ available = $Snapshot.Startup.Available; p50 = $Snapshot.Startup.P50; p95 = $Snapshot.Startup.P95; rounds = $Snapshot.Startup.Rounds }
        prompt        = [ordered]@{ engine = "$($Snapshot.Prompt.Engine)"; theme = "$($Snapshot.Prompt.CurrentTheme)"; rendered = ($Snapshot.Prompt.CurrentHtml -notmatch 'prompt-empty') }
        contrast      = [ordered]@{
            allPass = (@($Snapshot.Theme.Report | Where-Object { -not $_.Pass }).Count -eq 0)
            default = "$($Snapshot.Theme.Default)"
            pairs   = @($Snapshot.Theme.Report).Count
            themes  = [ordered]@{
                dark  = [ordered]@{
                    label   = "$($Snapshot.Theme.Themes['dark'].Label)"
                    allPass = (@($Snapshot.Theme.Themes['dark'].Report | Where-Object { -not $_.Pass }).Count -eq 0)
                    pairs   = @($Snapshot.Theme.Themes['dark'].Report).Count
                    min     = ($Snapshot.Theme.Themes['dark'].Report | Measure-Object -Property Ratio -Minimum).Minimum
                }
                light = [ordered]@{
                    label   = "$($Snapshot.Theme.Themes['light'].Label)"
                    allPass = (@($Snapshot.Theme.Themes['light'].Report | Where-Object { -not $_.Pass }).Count -eq 0)
                    pairs   = @($Snapshot.Theme.Themes['light'].Report).Count
                    min     = ($Snapshot.Theme.Themes['light'].Report | Measure-Object -Property Ratio -Minimum).Minimum
                }
            }
        }
        stableHash    = $Snapshot.StableHash
        quickCount    = @($Snapshot.Quick).Count
    }
    return $data
}

function Format-PreviewHtml {
    param($Snapshot)
    $templatePath = Join-Path $PSScriptRoot 'preview.template.html'
    if (-not (Test-Path -LiteralPath $templatePath)) { throw "模板不存在：$templatePath" }
    $template = Get-Content -LiteralPath $templatePath -Raw -Encoding UTF8
    $themeSet = $Snapshot.Theme
    $dark = $themeSet.Themes['dark']
    $light = $themeSet.Themes['light']
    $darkVars = foreach ($key in $dark.Tokens.Keys) { "--${key}: $($dark.Tokens[$key]);" }
    $lightVars = foreach ($key in $light.Tokens.Keys) { "--${key}: $($light.Tokens[$key]);" }
    $cssVars = ":root{color-scheme:dark;" + ($darkVars -join ' ') + "}`n" +
        'html[data-theme="light"]{color-scheme:light;' + ($lightVars -join ' ') + '}'
    $fontStack = "'JetBrainsMono NF','CaskaydiaCove NF','FiraCode NF','Cascadia Code',Consolas,'Microsoft YaHei',monospace"

    $envTime = ''
    if ($Snapshot.Env.Available -and $Snapshot.Env.Data -and $Snapshot.Env.Data.PSObject.Properties['environment']) {
        $rawTime = "$($Snapshot.Env.Data.environment.GeneratedAt)"
        try { $envTime = ([datetime]$rawTime).ToString('yyyy-MM-dd HH:mm:ss') } catch { $envTime = $rawTime }
    }
    $dataStatus = if ($Snapshot.Env.Available) { "本机生成时 · EnvCheck 已检测" } else { "本机生成时 · EnvCheck 未检测" }
    $exitMeaning = switch ($Snapshot.Env.ExitCode) {
        0 { '全部健康' }
        1 { '有必装项待处理，可自动安装/修复' }
        2 { '有项目需要人工处理' }
        3 { '当前环境不支持' }
        default { '未检测' }
    }
    $shareMode = ($Snapshot.PSObject.Properties['ShareMode'] -and [bool]$Snapshot.ShareMode)
    # 分享版不展示「生成时 N 处未提交」这类工作区状态，只给中性表述。
    $dirty = if ($shareMode) { '分享版' } elseif (-not $Snapshot.Git.Available) { '生成时 git 未检测' } elseif ($Snapshot.Git.Dirty -gt 0) { "生成时 $($Snapshot.Git.Dirty) 处未提交" } else { '生成时干净' }
    $themeSummary = foreach ($id in @('dark', 'light')) {
        $entry = $themeSet.Themes[$id]
        $min = ($entry.Report | Measure-Object -Property Ratio -Minimum).Minimum
        "$($entry.Label) $(@($entry.Report | Where-Object { $_.Pass }).Count)/$(@($entry.Report).Count)（最低 $min`:1）"
    }
    $contrastSummary = $themeSummary -join ' · '
    $allMin = ($themeSet.Report | Measure-Object -Property Ratio -Minimum).Minimum
    $themeColorDark = '#{0:x2}{1:x2}{2:x2}' -f $dark.Rgb['bg'][0], $dark.Rgb['bg'][1], $dark.Rgb['bg'][2]
    $themeColorLight = '#{0:x2}{1:x2}{2:x2}' -f $light.Rgb['bg'][0], $light.Rgb['bg'][1], $light.Rgb['bg'][2]
    $replacements = [ordered]@{
        '{{CSS_VARS}}'          = $cssVars
        '{{FONT_STACK}}'        = $fontStack
        '{{GENERATED_AT}}'      = $Snapshot.GeneratedAt.ToString('yyyy-MM-dd HH:mm:ss')
        '{{GENERATED_CLOCK}}'   = $Snapshot.GeneratedAt.ToString('HH:mm')
        '{{THEME_COLOR_DARK}}'  = $themeColorDark
        '{{THEME_COLOR_LIGHT}}' = $themeColorLight
        '{{VERSION}}'           = ConvertTo-HtmlText ("v" + $Snapshot.Version)
        '{{HEAD}}'              = if ($Snapshot.Git.Available) { $Snapshot.Git.Short } else { '未检测' }
        '{{HEAD_SUBJECT}}'      = ConvertTo-HtmlText $Snapshot.Git.Subject
        '{{DIRTY}}'             = $dirty
        '{{DATA_STATUS}}'       = $dataStatus
        '{{ENV_TIME}}'          = ConvertTo-HtmlText $envTime
        '{{VERDICT_CLASS}}'     = $Snapshot.Verdict.Class
        '{{VERDICT_LABEL}}'     = $Snapshot.Verdict.Label
        '{{VERDICT_TITLE}}'     = ConvertTo-HtmlText $Snapshot.Verdict.Title
        '{{VERDICT_TEXT}}'      = ConvertTo-HtmlText $Snapshot.Verdict.Text
        '{{VERDICT_NEXT}}'      = Format-PreviewVerdictNextHtml -Snapshot $Snapshot
        '{{NUM_HEALTHY}}'       = $Snapshot.Healthy
        '{{NUM_REQUIRED}}'      = @($Snapshot.RequiredIssues).Count
        '{{NUM_OPTIONAL}}'      = @($Snapshot.OptionalMissing).Count
        '{{NUM_TOTAL}}'         = @($Snapshot.EnvItems).Count
        '{{DRIFT_NOTE}}'        = if (@($Snapshot.Drift).Count -gt 0) { "<span class=""drift-note"">配置漂移 $(@($Snapshot.Drift).Count) 项（含在必装待处理）</span>" } else { '' }
        '{{EXIT_CODE}}'         = if ($null -ne $Snapshot.Env.ExitCode) { $Snapshot.Env.ExitCode } else { '—' }
        '{{EXIT_MEANING}}'      = $exitMeaning
        '{{ACTIONS}}'           = Format-PreviewActionsHtml -Snapshot $Snapshot
        '{{HEALTH}}'            = Format-PreviewHealthHtml -Snapshot $Snapshot
        '{{PROMPT_PANEL}}'      = Format-PreviewThemePanelHtml -Snapshot $Snapshot
        '{{GROUPS_PANEL}}'      = Format-PreviewGroupsPanelHtml -Snapshot $Snapshot
        '{{TOOLS}}'             = Format-PreviewToolsHtml -Snapshot $Snapshot
        '{{LINKS_PANEL}}'       = Format-PreviewLinksPanelHtml -Snapshot $Snapshot
        '{{RUNTIME_PANEL}}'     = Format-PreviewRuntimePanelHtml -Snapshot $Snapshot
        '{{QUICK}}'             = Format-PreviewQuickHtml -Snapshot $Snapshot
        '{{QUICK_COUNT}}'       = @($Snapshot.Quick).Count
        '{{CHANGES}}'           = Format-PreviewChangelogHtml -Snapshot $Snapshot
        '{{APPENDIX_FILEMAP}}'  = Format-PreviewFileMapHtml
        '{{APPENDIX_PROVENANCE}}' = Format-PreviewProvenanceHtml -Snapshot $Snapshot
        '{{APPENDIX_PALETTE}}'  = Format-PreviewPaletteHtml -Snapshot $Snapshot
        '{{APPENDIX_WEZTERM}}'  = Format-PreviewWeztermHtml -Snapshot $Snapshot
        '{{APPENDIX_REGEN}}'    = Format-PreviewRegenHtml -Snapshot $Snapshot
        '{{FOOTER}}'            = Format-PreviewFooterHtml -Snapshot $Snapshot
        '{{STABLE_JSON}}'       = ConvertTo-PreviewJsonForHtml -Value $(if ($Snapshot.PSObject.Properties['StableData']) { $Snapshot.StableData } else { (Get-PreviewStableProjection -RepoRoot $Snapshot.RepoRoot -Share:$([bool]$Snapshot.ShareMode)).Data })
        '{{SNAPSHOT_JSON}}'     = ConvertTo-PreviewJsonForHtml -Value (ConvertTo-PreviewSnapshotJson -Snapshot $Snapshot)
        '{{MIN_CONTRAST}}'      = $allMin
        '{{CONTRAST_SUMMARY}}'  = $contrastSummary
    }
    $html = $template
    foreach ($key in $replacements.Keys) { $html = $html.Replace($key, [string]$replacements[$key]) }
    return $html
}

# ---------------------------------------------------------------- 校验

function Test-PreviewIdentityLeak {
    param([string]$Html, [string]$RepoRoot)
    $issues = [System.Collections.Generic.List[string]]::new()
    $map = Get-PreviewShareReplacementMap -RepoRoot $RepoRoot
    $found = @($map | Where-Object { $_.From -and $Html -match [regex]::Escape($_.From) } | ForEach-Object { $_.From })
    if ($found.Count -gt 0) {
        $issues.Add("页面仍含生成者身份信息：$($found -join '、')")
    }
    if ($Html -match 'C:\\Users\\(?!(?:&lt;|<)user(?:&gt;|>))') { $issues.Add('页面仍含真实用户目录路径（应为 C:\Users\<user>）') }
    if ($Html -match 'C:/Users/(?!(?:&lt;|<)user(?:&gt;|>))') { $issues.Add('页面仍含真实用户目录路径（应为 C:/Users/<user>）') }
    if ($Html -match '(?<!<)\b[A-Za-z0-9._-]+@[A-Za-z0-9._-]+\b') { $issues.Add('页面仍含用户名@主机名（应为 <user>@<host>）') }
    return @($issues)
}

function Test-PreviewPage {
    param(
        [Parameter(Mandatory)][string]$Path,
        [string]$RepoRoot,
        [string]$VersionPath,
        [switch]$Share
    )
    $root = Get-PreviewRepoRoot -RepoRoot $RepoRoot
    $issues = [System.Collections.Generic.List[string]]::new()
    if (-not (Test-Path -LiteralPath $Path)) {
        return [pscustomobject]@{ Ok = $false; Issues = @("页面不存在：$Path"); Size = 0; StableHash = '' }
    }
    $item = Get-Item -LiteralPath $Path
    $size = $item.Length
    if ($size -gt 320KB) { $issues.Add("页面 $([math]::Round($size/1KB,1)) KB，超过 320 KB 上限") }
    $html = Get-Content -LiteralPath $Path -Raw -Encoding UTF8

    # 离线性看的是「页面加载时拉取的外部资源」，不含 <a href> 出站导航（如眉标里指向 B 站的署名链接）。
    # 先把 <a ...> 开标签剥成 <a>，再扫描残留的 src/href 外链；这样仍能拦住 <link>/<script>/<img>/<iframe> 等资源引用。
    $resourceScan = [regex]::Replace($html, '(?is)<a\b[^>]*>', '<a>')
    $external = [regex]::Matches($resourceScan, '(?i)(?:src|href)\s*=\s*["'']https?://')
    if ($external.Count -gt 0) { $issues.Add("页面包含 $($external.Count) 处外部运行时引用（要求离线可用）") }
    $import = [regex]::Matches($html, '(?i)@import\s+url\(\s*["'']?https?://')
    if ($import.Count -gt 0) { $issues.Add("CSS 包含 $($import.Count) 处外部 @import") }

    $stableMatch = [regex]::Match($html, '(?s)<script type="application/json" id="tc-stable">(.*?)</script>')
    if (-not $stableMatch.Success) {
        $issues.Add('缺少 tc-stable 数据块')
        return [pscustomobject]@{ Ok = $false; Issues = @($issues); Size = $size; StableHash = '' }
    }
    $embedded = $null
    try { $embedded = $stableMatch.Groups[1].Value | ConvertFrom-Json } catch { $issues.Add('tc-stable 不是合法 JSON') }
    $current = Get-PreviewStableProjection -RepoRoot $root -VersionPath $VersionPath -Share:$Share
    if ($embedded) {
        $embeddedHash = Get-PreviewStringHash -Text (ConvertTo-SafeJson $embedded)
        if ($embeddedHash -ne $current.Hash) {
            $modeHint = if ($Share) { '（分享版）' } else { '（本机版；仓库提交页请用 -Check -Share）' }
            $issues.Add("页面内嵌清单与当前仓库真源不一致$modeHint：请重跑 tools/New-ConfigPreview.ps1")
        }
    }
    if ($Share) {
        foreach ($leak in @(Test-PreviewIdentityLeak -Html $html -RepoRoot $root)) { $issues.Add($leak) }
    }
    $snapshotMatch = [regex]::Match($html, '(?s)<script type="application/json" id="tc-snapshot">(.*?)</script>')
    if (-not $snapshotMatch.Success) {
        $issues.Add('缺少 tc-snapshot 数据块')
    }
    else {
        try {
            $snapshotData = $snapshotMatch.Groups[1].Value | ConvertFrom-Json
            if (-not $snapshotData.PSObject.Properties['env'] -or -not $snapshotData.PSObject.Properties['plan'] -or -not $snapshotData.PSObject.Properties['contrast']) {
                $issues.Add('tc-snapshot 缺少 env / plan / contrast 字段')
            }
            elseif (-not $snapshotData.contrast.allPass) {
                $issues.Add('tc-snapshot 标记对比度未全部通过')
            }
            elseif (-not $snapshotData.contrast.PSObject.Properties['themes'] -or
                -not $snapshotData.contrast.themes.PSObject.Properties['dark'] -or
                -not $snapshotData.contrast.themes.PSObject.Properties['light']) {
                $issues.Add('tc-snapshot.contrast 缺少 dark / light 两套主题')
            }
            elseif (-not $snapshotData.contrast.themes.dark.allPass -or -not $snapshotData.contrast.themes.light.allPass) {
                $issues.Add('tc-snapshot 标记某套页面主题对比度未通过')
            }
        }
        catch { $issues.Add('tc-snapshot 不是合法 JSON') }
    }
    foreach ($anchor in @('status', 'config', 'quick', 'changes', 'appendix')) {
        if ($html -notmatch ('id="' + [regex]::Escape($anchor) + '"')) {
            $issues.Add("页面缺少 #$anchor 锚点")
        }
    }
    if ($html -notmatch 'html\[data-theme="light"\]\{') {
        $issues.Add('页面缺少晨光（light）主题变量块')
    }
    if ($html -notmatch 'data-page-theme="dark"' -or $html -notmatch 'data-page-theme="light"') {
        $issues.Add('页面缺少夜灯/晨光主题切换按钮')
    }
    if ($html -notmatch 'tc-preview-theme') {
        $issues.Add('页面缺少主题持久化键 tc-preview-theme')
    }
    return [pscustomobject]@{
        Ok         = ($issues.Count -eq 0)
        Issues     = @($issues)
        Size       = $size
        StableHash = $current.Hash
    }
}

Export-ModuleMember -Function @(
    'Get-PreviewSnapshot', 'Format-PreviewHtml', 'Test-PreviewPage', 'Get-PreviewContrastReport',
    'Get-PreviewStableProjection', 'Get-PreviewVersion', 'Get-PreviewPalette', 'Get-PreviewThemeTokenSet',
    'Get-PreviewChangelog', 'Get-PreviewWeztermKeyList', 'Get-PreviewLinkState', 'Get-PreviewArtifact',
    'Get-PreviewPlan', 'Get-PreviewGit', 'Get-PreviewQuickItemList', 'ConvertTo-PreviewActionList',
    'Get-PreviewStringHash', 'Get-PreviewFileHash', 'ConvertTo-PreviewJsonForHtml',
    'Get-PreviewThemeSet', 'Format-PreviewThemePanelHtml', 'Get-PreviewToolList', 'Format-PreviewToolsHtml',
    'Get-PreviewWingetState', 'Format-PreviewWingetPrereqHtml', 'Format-PreviewVerdictNextHtml',
    'Format-PreviewActionsFooterHtml'
)




