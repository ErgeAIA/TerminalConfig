# tools/New-ConfigPreview.ps1
# 从 PowerShell/ 实时提取配置，生成自包含的 config-preview.html（配置总览）。
# 运行：pwsh -NoProfile -File tools/New-ConfigPreview.ps1
# 单一真源：所有数据均来自项目 PowerShell/ 与 Bash/，HTML 永远反映当前源码，不会漂移。

$ErrorActionPreference = 'Stop'
# 统一按 UTF-8 处理控制台输出，避免抓取 oh-my-posh 输出时按 GBK(936) 解码导致乱码
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)
try { [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false) } catch { }
$repoRoot = Split-Path $PSScriptRoot -Parent
$root     = Join-Path $repoRoot 'PowerShell'
$outHtml  = Join-Path $repoRoot 'config-preview.html'

# 用独立进程 + 强制 UTF-8 解码抓取 oh-my-posh 提示符，彻底规避控制台代码页影响
function Get-OmpPrompt {
    param([string]$ConfigPath)
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName  = 'oh-my-posh'
        $psi.Arguments = "print primary --config `"$ConfigPath`" --shell pwsh"
        $psi.UseShellExecute = $false
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError  = $true
        $psi.CreateNoWindow = $true
        $psi.StandardOutputEncoding = [System.Text.UTF8Encoding]::new($false)
        $psi.StandardErrorEncoding  = [System.Text.UTF8Encoding]::new($false)
        $p = [System.Diagnostics.Process]::Start($psi)
        $out = $p.StandardOutput.ReadToEnd()
        $p.WaitForExit()
        return $out
    } catch { return '' }
}

function ConvertFrom-256Color {
    param([int]$n)
    $cube = @(0, 95, 135, 175, 215, 255)
    if ($n -lt 0) { return $null }
    if ($n -lt 16) {
        $basic = @('#000000', '#800000', '#008000', '#808000', '#000080', '#800080', '#008080', '#c0c0c0', '#808080', '#ff0000', '#00ff00', '#ffff00', '#0000ff', '#ff00ff', '#00ffff', '#ffffff')
        return $basic[$n]
    } elseif ($n -lt 232) {
        $n -= 16
        $r = [int]($n / 36); $g = [int](($n % 36) / 6); $b = $n % 6
        return "rgb($($cube[$r]),$($cube[$g]),$($cube[$b]))"
    } else {
        $v = 8 + 10 * ($n - 232)
        return "rgb($v,$v,$v)"
    }
}

# 支持前景色/背景色/反显/加粗，力求还原 powerline 色条
function ConvertTo-HtmlFromAnsi {
    param([string]$Text)
    # 先剥离 OSC 转义（如 ESC]0;...BEL 窗口标题），再清掉残留控制符
    $Text = $Text -replace '\x1b\][^\x07\x1b]*(\x07|\x1b\\)', ''
    $Text = $Text -replace '[\x07\x08\x0b\x0c\x0e-\x1a\x1c-\x1f]', ''
    $esc  = [char]27
    $sb   = [System.Text.StringBuilder]::new()
    $fg = $null; $bg = $null; $bold = $false; $rev = $false; $open = $false; $curStyle = $null
    $parts = $Text.Split($esc)
    for ($i = 0; $i -lt $parts.Count; $i++) {
        $text = $parts[$i]
        if ($i -ge 1) {
            $m = [regex]::Match($text, '^\[?([0-9;]*)m')
            if ($m.Success) {
                $codes = if ($m.Groups[1].Value -eq '') { @('0') } else { $m.Groups[1].Value -split ';' }
                for ($j = 0; $j -lt $codes.Count; $j++) {
                    switch ($codes[$j]) {
                        '0'  { $fg = $null; $bg = $null; $bold = $false; $rev = $false }
                        '1'  { $bold = $true }
                        '7'  { $rev = $true }
                        '27' { $rev = $false }
                        '39' { $fg = $null }
                        '49' { $bg = $null }
                        '38' {
                            if (($j + 1) -lt $codes.Count -and $codes[$j + 1] -eq '2' -and ($j + 4) -lt $codes.Count) {
                                $fg = "rgb($($codes[$j+2]),$($codes[$j+3]),$($codes[$j+4]))"; $j += 4
                            } elseif (($j + 1) -lt $codes.Count -and $codes[$j + 1] -eq '5' -and ($j + 2) -lt $codes.Count) {
                                $fg = ConvertFrom-256Color ([int]$codes[$j + 2]); $j += 2
                            }
                        }
                        '48' {
                            if (($j + 1) -lt $codes.Count -and $codes[$j + 1] -eq '2' -and ($j + 4) -lt $codes.Count) {
                                $bg = "rgb($($codes[$j+2]),$($codes[$j+3]),$($codes[$j+4]))"; $j += 4
                            } elseif (($j + 1) -lt $codes.Count -and $codes[$j + 1] -eq '5' -and ($j + 2) -lt $codes.Count) {
                                $bg = ConvertFrom-256Color ([int]$codes[$j + 2]); $j += 2
                            }
                        }
                    }
                }
                $text = $text.Substring($m.Length)
            } else {
                $m2 = [regex]::Match($text, '^\[[0-9;?]*[A-Za-z]')
                if ($m2.Success) { $text = $text.Substring($m2.Length) }
                elseif ($text.Length -gt 0) { $text = $text.Substring(1) }
            }
        }
        if ($text -ne '') {
            # 折叠 oh-my-posh 为右对齐而填充的长空格，避免网页里拉出大片空白
            $text = $text -replace ' {3,}', '  '
            $effFg = if ($rev) { $bg } else { $fg }
            $effBg = if ($rev) { $fg } else { $bg }
            $st = ''
            if ($effFg) { $st += "color:$effFg;" }
            if ($effBg) { $st += "background-color:$effBg;" }
            if ($bold)  { $st += 'font-weight:bold;' }
            if ($st -ne $curStyle) {
                if ($open) { $null = $sb.Append('</span>'); $open = $false }
                if ($st) { $null = $sb.Append("<span style='$st'>"); $open = $true }
                $curStyle = $st
            }
            $null = $sb.Append([System.Net.WebUtility]::HtmlEncode($text))
        }
    }
    if ($open) { $null = $sb.Append('</span>') }
    return $sb.ToString()
}

# 把 CHANGELOG.md 解析为结构化 HTML（日期/小节/列表），不再以源码堆在 <pre> 里
function Format-ChangelogInline {
    param([string]$s)
    $s = [System.Net.WebUtility]::HtmlEncode($s)
    $s = [regex]::Replace($s, '`([^`]+)`', { param($m) "<code>$($m.Groups[1].Value)</code>" })
    $s = [regex]::Replace($s, '\*\*([^*]+)\*\*', { param($m) "<strong>$($m.Groups[1].Value)</strong>" })
    return $s
}
function ConvertTo-ChangelogHtml {
    param([string]$Markdown)
    $lines = $Markdown -split "`n"
    $out = [System.Text.StringBuilder]::new()
    $inList = $false
    foreach ($raw in $lines) {
        $line = $raw.TrimEnd()
        if ($line -match '^##\s+(\S.+)$') {
            if ($inList) { $null = $out.Append('</ul>'); $inList = $false }
            $null = $out.Append("<div class='cl-date'>$($Matches[1])</div>")
        } elseif ($line -match '^###\s+(\S.+)$') {
            if ($inList) { $null = $out.Append('</ul>'); $inList = $false }
            $null = $out.Append("<div class='cl-sub'>$($Matches[1])</div>")
        } elseif ($line -match '^[-*]\s+(.+)$') {
            if (-not $inList) { $null = $out.Append('<ul class="cl-list">'); $inList = $true }
            $item = Format-ChangelogInline $Matches[1]
            $null = $out.Append("<li>$item</li>")
        } elseif ($line -match '^\s*$') {
            if ($inList) { $null = $out.Append('</ul>'); $inList = $false }
        }
    }
    if ($inList) { $null = $out.Append('</ul>') }
    return $out.ToString()
}

$profileContent = Get-Content (Join-Path $root 'Microsoft.PowerShell_profile.ps1') -Raw

# 分组化之后，键位 / 别名 / 颜色都不再写死在 profile 里：
# 键位与别名在 tools/profile/groups.json，颜色在调色板模块。这里改为读真源，
# 不再用正则扫 profile 文本（旧做法会静默产出空表）。
$groupsPath = Join-Path (Split-Path $root -Parent) 'tools\profile\groups.json'
if (-not (Test-Path -LiteralPath $groupsPath)) { $groupsPath = Join-Path $root '..\tools\profile\groups.json' }
$groupManifest = if (Test-Path -LiteralPath $groupsPath) {
    Get-Content -LiteralPath $groupsPath -Raw -Encoding UTF8 | ConvertFrom-Json
} else { $null }

$palettePath = Join-Path $root 'Modules\TerminalConfig.Palette\TerminalConfig.Palette.psd1'
$paletteMap = [ordered]@{}
if (Test-Path -LiteralPath $palettePath) {
    Import-Module $palettePath -Force
    foreach ($entry in (Get-ErgePaletteName)) { $paletteMap[$entry.Semantic] = $entry }
}

# ---------- 颜色 ----------
$colorRows = ''
foreach ($name in $paletteMap.Keys) {
    $entry = $paletteMap[$name]
    $parts = $entry.Rgb -split ';'
    $colorRows += "<div class='swatch'><span class='chip' style='background:rgb($($parts[0]),$($parts[1]),$($parts[2]))'></span><code>$name</code><span class='rgb'>rgb($($entry.Rgb)) · 旧名 $($entry.Legacy)</span></div>"
}

# ---------- PSReadLine 键位 ----------
$keyRows = ''
if ($groupManifest) {
    foreach ($group in @($groupManifest.groups)) {
        foreach ($item in @($group.items)) {
            if ("$($item.type)" -ne 'psreadline') { continue }
            $keyRows += "<tr><td><kbd>$($item.chord)</kbd></td><td>$($item.function)</td><td><code>$($group.id)</code></td></tr>"
        }
    }
}

# ---------- 别名 ----------
$aliasRows = ''
if ($groupManifest) {
    foreach ($group in @($groupManifest.groups)) {
        foreach ($item in @($group.items)) {
            if ("$($item.type)" -ne 'alias') { continue }
            $aliasRows += "<tr><td><code>$($item.name)</code></td><td class='arrow'>&rarr;</td><td><code>$($item.definition)</code></td></tr>"
        }
    }
}

# ---------- 函数 ----------
$profFns = [regex]::Matches($profileContent, '(?m)^function\s+(?:global:)?([\w-]+)') | ForEach-Object { $_.Groups[1].Value }
$profFnList = ($profFns | ForEach-Object { "<code>$_</code>" }) -join ' '
# 分组化后工具函数在 TerminalConfig.Profile 模块里，按 manifest 的 function 组列出
$toolFns = @()
if ($groupManifest) {
    $toolFns = @($groupManifest.groups | Where-Object { "$($_.kind)" -eq 'function' } | ForEach-Object { "$($_.id)" })
}
$toolFnList = ($toolFns | ForEach-Object { "<code>$_</code>" }) -join ' '

# ---------- 主题（渲染全部，支持点击切换）----------
$m = [regex]::Match($profileContent, "oh-my-posh init pwsh --config .*?(?:'|`")([\w.\\/-]+\.omp\.json)(?:'|`")")
# 主题由 brand.prompt 组声明（profile 里不再写死 oh-my-posh 命令行）
$themeRel = ''
if ($groupManifest) {
    $promptGroup = @($groupManifest.groups | Where-Object { "$($_.id)" -eq 'brand.prompt' })
    if ($promptGroup.Count -gt 0) {
        foreach ($item in @($promptGroup[0].items)) {
            if ("$($item.type)" -eq 'poshTheme') { $themeRel = "$($item.theme)" }
        }
    }
}
$currentTheme = if ($themeRel) {
    ([System.IO.Path]::GetFileName($themeRel)) -replace '\.omp\.json$', ''
}
elseif ($m.Success) {
    ([System.IO.Path]::GetFileName($m.Groups[1].Value)) -replace '\.omp\.json$', '' -replace '\.json$', ''
}
else { 'unknown' }

# 收集全部主题：themes/ 下的 + 根目录备选 erge-cyberpunk
$allThemeObjs = @()
Get-ChildItem (Join-Path $root 'themes') -Filter *.omp.json -ErrorAction SilentlyContinue | ForEach-Object {
    $allThemeObjs += [pscustomobject]@{ Name = ($_.BaseName -replace '\.omp$', ''); Path = $_.FullName }
}
$rc = Join-Path $root 'erge-cyberpunk.omp.json'
if (Test-Path $rc) { $allThemeObjs += [pscustomobject]@{ Name = 'erge-cyberpunk'; Path = $rc } }
$allThemeObjs = $allThemeObjs | Sort-Object Name

$previewBlocks = ''
$listItems = ''
$curRendered = ''
$themeCount = $allThemeObjs.Count
foreach ($t in $allThemeObjs) {
    $rendered = ''
    try {
        $env:POSH_THEME = $t.Path
        $raw = Get-OmpPrompt -ConfigPath $t.Path
        if ($raw) { $rendered = ConvertTo-HtmlFromAnsi $raw }
    } catch { }
    # 渲染失败的主题不进切换列表（避免空内容）；当前主题即使失败也保留占位
    if (-not $rendered) {
        if ($t.Name -eq $currentTheme) { $rendered = "<span class='mock'>（当前主题渲染失败）</span>" }
        else { continue }
    }
    if ($t.Name -eq $currentTheme) { $curRendered = $rendered }
    $disp = if ($t.Name -eq $currentTheme) { 'block' } else { 'none' }
    $previewBlocks += "<div class='pv' id='pv-$($t.Name)' style='display:$disp'>$rendered</div>"
    $cls  = if ($t.Name -eq $currentTheme) { " class='cur'" } else { '' }
    $star = if ($t.Name -eq $currentTheme) { " <span class='star'>&#9733; 当前</span>" } else { '' }
    $listItems += "<li data-theme='$($t.Name)'$cls>$($t.Name)$star</li>"
}

# ---------- Modules / Scripts ----------
$modRows = ''
Get-ChildItem (Join-Path $root 'Modules') -Directory | ForEach-Object {
    $c = (Get-ChildItem $_.FullName -Recurse -File).Count
    $modRows += "<tr><td><code>$($_.Name)</code></td><td>$c 文件</td></tr>"
}
$scriptRows = ''
if (Test-Path (Join-Path $root 'Scripts')) {
    $sf = Get-ChildItem (Join-Path $root 'Scripts') -Recurse -File
    if ($sf.Count -eq 0) { $scriptRows = "<tr><td colspan='2' class='muted'>（空）</td></tr>" }
    else { $sf | ForEach-Object { $scriptRows += "<tr><td><code>$($_.Name)</code></td><td>$($_.Directory.Name)</td></tr>" } }
}

# ---------- powershell.config.json ----------
$cfgPath = Join-Path $root 'powershell.config.json'
$configJson = if (Test-Path $cfgPath) { [System.Net.WebUtility]::HtmlEncode((Get-Content $cfgPath -Raw).Trim()) } else { '（无）' }

# ---------- 部署形态 ----------
$liveDir = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell'
$liveTarget = ''
if (Test-Path $liveDir) { $li = Get-Item $liveDir; if ($li.LinkType) { $liveTarget = $li.Target } }
$deployStatus = if ($liveTarget) { "已部署：junction &rarr; <code>$liveTarget</code>" } else { "未检测到 junction（请先执行软连接部署）" }
$profileLine = "oh-my-posh init pwsh --config (Join-Path `$PSScriptRoot 'themes\$currentTheme.omp.json') | Invoke-Expression"

# Git Bash 同款美化：把仓库绝对路径转成 Git Bash 风格路径（D:\... -> /d/...）
$gitBashRoot  = (($repoRoot -replace '\\','/') -replace '^([A-Za-z]):', '/$1')
$gitBashTheme = "$gitBashRoot/PowerShell/themes/$currentTheme.omp.json"

# ---------- Git Bash 部署形态与权威源 ----------
$bashSrcPath = Join-Path $repoRoot 'Bash\.bashrc'
$bashLive    = Join-Path $env:USERPROFILE '.bashrc'
$bashItem    = Get-Item $bashLive -Force -ErrorAction SilentlyContinue
$bashDeploy  = if ($bashItem -and $bashItem.LinkType) { "已部署：$($bashItem.LinkType) &rarr; <code>$($bashItem.Target)</code>" } else { "未检测到软链接（请先运行 <code>tools/Deploy.ps1</code>）" }
$bashRaw     = if (Test-Path $bashSrcPath) { Get-Content $bashSrcPath -Raw } else { '' }
$bashSrc     = if ($bashRaw) { [System.Net.WebUtility]::HtmlEncode($bashRaw.Trim()) } else { '（无 Bash/.bashrc）' }
$bashTheme   = if ($bashRaw -match 'themes/([\w.-]+)\.omp\.json') { $Matches[1] } else { $currentTheme }

# Bash 模块清单（lib/*.sh，取每文件首个说明性注释行作为职责）
$bashLibRows = ''
$bashLibDir  = Join-Path $repoRoot 'Bash\lib'
if (Test-Path $bashLibDir) {
    Get-ChildItem $bashLibDir -Filter *.sh -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object {
        $desc = ''
        foreach ($ln in (Get-Content $_.FullName -TotalCount 5)) {
            if ($ln -match '^#\s+(?!模块)(?!\s*=)(.+)$') { $desc = $Matches[1].Trim(); break }
        }
        $bashLibRows += "<tr><td><code>$($_.Name)</code></td><td>$desc</td></tr>"
    }
}

# ---------- WezTerm 定制层部署形态 ----------
# 只收定制层所在目录（config/、events/）；基座 wezterm.lua/utils/colors/backdrops 留在 upstream clone
$wtLiveRoot = Join-Path $env:USERPROFILE '.config\wezterm'
$wtRows     = ''
$wtMissing  = 0
$wtTotal    = 0
foreach ($sub in 'config', 'events') {
    $wtItem = Get-Item (Join-Path $wtLiveRoot $sub) -Force -ErrorAction SilentlyContinue
    $linked = [bool]($wtItem -and $wtItem.LinkType)
    if (-not $linked) { $wtMissing++ }
    $wtTarget = if ($linked) { $wtItem.Target } else { '未建链' }
    $wtState  = if ($linked) { "已建链（$($wtItem.LinkType)）" } else { '未部署' }
    $wtCount  = @(Get-ChildItem (Join-Path $repoRoot "Wezterm\$sub") -Filter *.lua -Recurse -ErrorAction SilentlyContinue).Count
    $wtTotal += $wtCount
    $wtRows  += "<tr><td><code>Wezterm/$sub/</code></td><td>$wtCount 个 lua</td><td><code>~/.config/wezterm/$sub</code> &rarr; <code>$wtTarget</code></td><td>$wtState</td></tr>"
}
$wtVersion  = if (Get-Command wezterm -CommandType Application -ErrorAction SilentlyContinue) {
    (& wezterm --version 2>$null)
} else { '未安装' }
$wtDeploy = if ($wtMissing -eq 0) {
    '已部署：两个定制目录均为指向本仓库的 junction'
} else {
    "未完整部署（$wtMissing 个目录未建链），请运行 <code>tools/Deploy.ps1</code>"
}

# 本地定制文件清单（相对 upstream 基线有改动的文件）；计数由清单长度算出，避免数字与列表漂移
$wtCustomFiles = @(
    'config/appearance.lua', 'config/bindings.lua', 'config/domains.lua',
    'config/fonts.lua', 'config/launch.lua', 'events/gui-startup.lua', 'events/right-status.lua'
)
$wtCustomText = "$wtTotal 个 lua 中 <b>$($wtCustomFiles.Count) 个为本地定制</b>（" +
    (($wtCustomFiles | ForEach-Object { "<code>$_</code>" }) -join '·') + "），其余为 upstream 原样收录。"

# ---------- 配置清单（尺寸 / 字体 / 关键项，按终端对比） ----------
# 取数原则：能从配置原文解析出的用解析值；解析不了的写「文件:行」指针；
# 「未设置」表示全树检索不到该键，而不是没查。
function Get-LuaScalar([string]$path, [string]$pattern) {
    if (-not (Test-Path $path)) { return '' }
    foreach ($ln in (Get-Content $path)) {
        if ($ln -match '^\s*--') { continue }
        if ($ln -match $pattern) { return $Matches[1].Trim() }
    }
    return ''
}

$wtFontsFile = Join-Path $repoRoot 'Wezterm\config\fonts.lua'
$wtFontFamily = Get-LuaScalar $wtFontsFile "^\s*local\s+font_family\s*=\s*'([^']+)'"
$wtFontSize   = Get-LuaScalar $wtFontsFile '^\s*local\s+font_size\s*=.*?(\d+(?:\.\d+)?)\s*$'
$wtFontText   = if ($wtFontSize) { "<code>$wtFontFamily</code> · 字号 $wtFontSize" } else { "<code>$wtFontFamily</code>" }
$wtPadText    = '未设置'
$wtAppFile    = Join-Path $repoRoot 'Wezterm\config\appearance.lua'
$appRaw       = if (Test-Path $wtAppFile) { Get-Content $wtAppFile -Raw } else { '' }
if ($appRaw) {
    if ($appRaw -match '(?s)window_padding\s*=\s*\{(.+?)\}') {
        $blk = $Matches[1]
        $pl = [regex]::Match($blk, 'left\s*=\s*([\d.]+)').Groups[1].Value
        $pr = [regex]::Match($blk, 'right\s*=\s*([\d.]+)').Groups[1].Value
        $pt = [regex]::Match($blk, 'top\s*=\s*([\d.]+)').Groups[1].Value
        $pb = [regex]::Match($blk, 'bottom\s*=\s*([\d.]+)').Groups[1].Value
        $wtPadText = "左 $pl / 右 $pr / 上 $pt / 下 $pb"
    }
}
# 窗口尺寸：仓库定制层 + 基座入口全树检索 initial_size / initial_cols / initial_rows
$wtSizeSources = @()
$wtSizeSources += @(Get-ChildItem (Join-Path $repoRoot 'Wezterm') -Recurse -Filter *.lua -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
$wtBaseEntry = Join-Path $env:USERPROFILE '.config\wezterm\wezterm.lua'
if (Test-Path $wtBaseEntry) { $wtSizeSources += $wtBaseEntry }
$wtSizeHits = @($wtSizeSources | Where-Object { Test-Path $_ } | ForEach-Object {
    Select-String -Path $_ -Pattern 'initial_(size|cols|rows)\s*=' -ErrorAction SilentlyContinue
})
$wtSizeText = if ($wtSizeHits.Count -gt 0) {
    ($wtSizeHits | ForEach-Object { "<code>$($_.Filename):$($_.LineNumber)</code>" }) -join ' '
} else {
    '未设置（仓库定制层与基座入口均无 initial_size / initial_cols / initial_rows）→ 由 WezTerm 内建默认与上次窗口尺寸决定'
}
$wtResizeText = if ($appRaw -match 'adjust_window_size_when_changing_font_size\s*=\s*(\w+)') {
    if ($Matches[1] -eq 'false') { '否（改字号不缩放窗口）' } else { "是（$($Matches[1])）" }
} else { '未设置（默认行为）' }

# 宿主侧（Windows Terminal）字体与尺寸：PowerShell / Git Bash 的真实字号由此决定
$wtHostText = '未检测到 Windows Terminal 设置文件'
$wtHostSize = $wtHostText
$wtHostFont = '宿主决定'
$wtHostDir  = Join-Path $env:LOCALAPPDATA 'Packages'
if (Test-Path $wtHostDir) {
    $wtHostFile = Get-ChildItem $wtHostDir -Directory -Filter 'Microsoft.WindowsTerminal_*' -ErrorAction SilentlyContinue |
        ForEach-Object { Join-Path $_.FullName 'LocalState\settings.json' } |
        Where-Object { Test-Path $_ } | Select-Object -First 1
    if ($wtHostFile) {
        $hRaw       = Get-Content $wtHostFile -Raw
        $hFontFace  = if ($hRaw -match '"fontFace"\s*:\s*"([^"]+)"')     { $Matches[1] } else { 'WT 默认字体（settings.json 未设 fontFace）' }
        $hFontSize  = if ($hRaw -match '"fontSize"\s*:\s*"?([\d.]+)"?')  { $Matches[1] } else { '未设' }
        $hCols      = if ($hRaw -match '"initialCols"\s*:\s*(\d+)')       { $Matches[1] } else { '未设' }
        $hRows      = if ($hRaw -match '"initialRows"\s*:\s*(\d+)')       { $Matches[1] } else { '未设' }
        $wtHostFont  = "$hFontFace · fontSize $hFontSize"
        $wtHostSize  = "未设置（initialCols $hCols / initialRows $hRows）→ 由 Windows Terminal 默认值与上次窗口尺寸决定"
        $wtHostText  = "宿主：Windows Terminal <code>LocalState\settings.json</code>"
    }
}

$configRows = (@(
    @{ k = '初始窗口尺寸'; w = $wtSizeText;              p = $wtHostSize; b = '同上（同一宿主）' },
    @{ k = '字体与字号';  w = $wtFontText;               p = "$wtHostFont，profile 不设"; b = '同上（同一宿主，.bashrc 不设）' },
    @{ k = '窗口内边距';  w = $wtPadText;               p = '宿主决定';                    b = '宿主决定' },
    @{ k = '改字号是否缩放窗口'; w = $wtResizeText;     p = '不适用';                      b = '不适用' },
    @{ k = '提示符 / 界面'; w = 'oh-my-posh 不接管；状态栏由 <code>events/right-status.lua</code> 自绘'; p = "oh-my-posh <code>themes/$currentTheme.omp.json</code>"; b = "oh-my-posh 同款 <code>themes/$bashTheme.omp.json</code>，缺失时降级手写 PS1" },
    @{ k = '启动横幅';    w = '无横幅（背景图由 <code>utils/backdrops</code> 随机取）'; p = 'ErgeAIA 方块 Logo + 随机黄历（仅 ConsoleHost）'; b = '同款 Logo 与黄历（宽度不足降级单行）' },
    @{ k = '配色来源';    w = '<code>colors/custom.lua</code>（基座，不在本仓库）'; p = 'profile 内 9 色 OKLCH&rarr;RGB'; b = '<code>lib/00-colors.sh</code> 同组 RGB' },
    @{ k = '真源位置';    w = '<code>Wezterm/config/</code> <code>Wezterm/events/</code>'; p = '<code>PowerShell/</code>'; b = '<code>Bash/</code>' }
) | ForEach-Object { "<tr><td>$($_.k)</td><td>$($_.w)</td><td>$($_.p)</td><td>$($_.b)</td></tr>" }) -join ''

# ---------- 工具链卡片 ----------
$toolCards = @'
<div class="tool"><span class="tname">oh-my-posh</span><span class="tdesc">提示符美化引擎，当前主题 <b>unicorn</b>，经 `$PSScriptRoot` 相对引用，仓库即真源</span></div>
<div class="tool"><span class="tname">zoxide</span><span class="tdesc">智能目录跳转（<code>z</code> 命令，按访问频率排序），`zoxide init powershell` 注入</span></div>
<div class="tool"><span class="tname">PSFzf</span><span class="tdesc">fzf 模糊搜索 PowerShell 集成；<b>空闲懒加载</b>；<kbd>Ctrl+t</kbd> 选文件 / <kbd>Ctrl+r</kbd> 搜历史</span></div>
<div class="tool"><span class="tname">bat</span><span class="tdesc"><code>cat</code> 替代品（语法高亮），已设为 <code>cat</code> 别名（若已安装）</span></div>
<div class="tool"><span class="tname">nvidia-smi</span><span class="tdesc">GPU 监控，<code>vram-watch</code> / <code>sysmon</code> 底层调用</span></div>
'@

# ---------- 变更日志（解析为结构化 HTML，不再以源码形式堆在 <pre> 里）----------
$cl = Get-Content (Join-Path $repoRoot 'CHANGELOG.md') -Raw
$clHtml = ConvertTo-ChangelogHtml $cl

$genTime = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'

# ---------- Nerd Font 字体栈（自动探测已安装的 Nerd Font 家族名）----------
$nerdFamilies = @()
try {
    Add-Type -AssemblyName System.Drawing -ErrorAction SilentlyContinue
    $pfc = New-Object System.Drawing.Text.PrivateFontCollection
    foreach ($d in @((Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts'), 'C:\Windows\Fonts')) {
        if (Test-Path $d) {
            Get-ChildItem $d -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Extension -in '.ttf', '.otf' -and $_.Name -match 'NerdFont' } |
                ForEach-Object { try { $pfc.AddFontFile($_.FullName) } catch { } }
        }
    }
    $nerdFamilies = @($pfc.Families | Select-Object -ExpandProperty Name -Unique)
} catch { }
if ($nerdFamilies.Count -eq 0) { $nerdFamilies = @('JetBrainsMono NF', 'CaskaydiaCove NF', 'FiraCode NF', 'Hack NF') }
$fontStack = (($nerdFamilies | ForEach-Object { "'$_'" }) -join ',') + ',"Cascadia Code",Consolas,monospace'

# ---------- 主题切换 JS ----------
$themeScript = @'
function showTheme(t){
  document.querySelectorAll('.pv').forEach(function(e){ e.style.display='none'; });
  var el = document.getElementById('pv-'+t);
  if (el) { el.style.display='block'; }
  document.querySelectorAll('.themes li').forEach(function(li){ li.classList.remove('cur'); });
  var cur = document.querySelector('.themes li[data-theme="'+t+'"]');
  if (cur) { cur.classList.add('cur'); }
  var lbl = document.getElementById('curThemeLbl');
  if (lbl) { lbl.textContent = t; }
  var box = document.getElementById('promptBox');
  if (box) { box.classList.remove('flash'); void box.offsetWidth; box.classList.add('flash'); }
}
document.querySelectorAll('.themes li').forEach(function(li){
  li.addEventListener('click', function(){ showTheme(this.getAttribute('data-theme')); });
});

// 手册手风琴：把每个 h3 + 后续内容折叠为一个可展开分组（首个默认展开）
(function(){
  var hb = document.querySelector('.handbook');
  if(!hb) return;
  var h3s = Array.prototype.slice.call(hb.querySelectorAll(':scope > h3'));
  h3s.forEach(function(h3, i){
    var acc = document.createElement('div'); acc.className = 'acc' + (i===0 ? ' open' : '');
    var btn = document.createElement('button'); btn.className='acc-h'; btn.type='button';
    btn.innerHTML = '<span class="acc-ico">&#9656;</span>' + h3.textContent;
    var body = document.createElement('div'); body.className='acc-b';
    var n = h3.nextSibling;
    while(n && !(n.nodeType===1 && n.tagName==='H3')){
      var nx = n.nextSibling; body.appendChild(n); n = nx;
    }
    h3.parentNode.insertBefore(acc, h3);
    acc.appendChild(btn); acc.appendChild(body);
    h3.parentNode.removeChild(h3);
    btn.addEventListener('click', function(){ acc.classList.toggle('open'); });
  });
})();

// 浮动跳转菜单：由卡片标题自动生成，点击平滑滚动 + 滚动高亮
(function(){
  var slug = function(s){ return s.replace(/\s+/g,'-').replace(/[^\w\-一-龥]/g,''); };
  var cards = Array.prototype.slice.call(document.querySelectorAll('main .card'));
  var list = document.getElementById('tocList');
  var linkMap = {};
  cards.forEach(function(c){
    var h = c.querySelector('h2'); if(!h) return;
    var id = slug(h.textContent); c.id = id;
    var li = document.createElement('li');
    var a = document.createElement('a');
    a.href = '#'+id; a.dataset.tgt = id;
    a.textContent = h.textContent.replace(/\s*·.*/,'').trim();
    a.addEventListener('click', function(e){ e.preventDefault(); c.scrollIntoView({behavior:'smooth',block:'start'}); });
    li.appendChild(a); list.appendChild(li); linkMap[id] = a;
  });
  var toc = document.getElementById('toc');
  document.getElementById('tocH').addEventListener('click', function(){
    toc.classList.toggle('collapsed');
    document.getElementById('tocTg').textContent = toc.classList.contains('collapsed') ? '▸' : '▾';
  });
  var links = list.querySelectorAll('a');
  if('IntersectionObserver' in window){
    var io = new IntersectionObserver(function(es){
      es.forEach(function(en){
        if(en.isIntersecting){
          for(var k in linkMap){ linkMap[k].classList.remove('active'); }
          if(linkMap[en.target.id]) linkMap[en.target.id].classList.add('active');
        }
      });
    }, {rootMargin:'-15% 0px -75% 0px'});
    cards.forEach(function(c){ if(c.id) io.observe(c); });
  }
})();
'@

# ---------- 模板 ----------
$template = @'
<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>TerminalConfig · 配置总览</title>
<style>
:root{
  --bg:#0b0e14; --panel:#11151f; --panel2:#171c29; --line:#242b3a;
  --accent:#00bcc5; --accent-2:#3ddc97;
  --txt:#e7eaf2; --muted:#98a1b4; --gray:#5b6478;
  --r:14px; --r-sm:10px; --mono:{{FONTSTACK}};
}
*{box-sizing:border-box}
html{scroll-behavior:smooth}
body{margin:0;background:
    radial-gradient(900px 480px at 88% -8%, rgba(0,188,197,.10), transparent 60%),
    radial-gradient(680px 480px at 0% 0%, rgba(61,220,151,.06), transparent 55%),
    var(--bg);
  color:var(--txt);font-family:system-ui,-apple-system,"Segoe UI","Microsoft YaHei",sans-serif;
  line-height:1.6;-webkit-font-smoothing:antialiased}
a{color:var(--accent);text-decoration:none}
a:hover{text-decoration:underline}

header{max-width:1140px;margin:0 auto;padding:30px 24px 18px;display:flex;
  align-items:flex-end;justify-content:space-between;gap:20px;flex-wrap:wrap;
  border-bottom:1px solid var(--line)}
header h1{margin:0;font-size:24px;font-weight:700;letter-spacing:.3px}
header h1 .ac{color:var(--accent)}
header .sub{color:var(--muted);font-size:13px;margin-top:6px}
header .meta{text-align:right;font-size:12.5px;color:var(--gray);line-height:1.7}
.badge{display:inline-flex;align-items:center;gap:7px;margin-top:12px;
  padding:5px 13px;border:1px solid var(--accent-2);color:var(--accent-2);
  border-radius:999px;font-size:12px;background:rgba(61,220,151,.08)}
.badge::before{content:"";width:7px;height:7px;border-radius:50%;
  background:var(--accent-2);box-shadow:0 0 8px var(--accent-2)}

main{max-width:1140px;margin:0 auto;padding:24px 24px 56px;display:grid;gap:20px}
.grid2{display:grid;grid-template-columns:1fr 1fr;gap:20px}
@media(max-width:860px){.grid2{grid-template-columns:1fr}}

.card{background:linear-gradient(180deg,var(--panel),var(--panel2));
  border:1px solid var(--line);border-radius:var(--r);padding:20px 22px;
  transition:transform .2s ease,border-color .2s ease}
.card:hover{border-color:#2f394d}
.card h2{display:flex;align-items:center;gap:9px;margin:0 0 16px;
  font-size:14px;font-weight:600;color:var(--txt);letter-spacing:.3px}
.card h2::before{content:"";width:7px;height:14px;border-radius:3px;
  background:var(--accent);transform:skewX(-12deg)}

code{background:#0c0f17;border:1px solid var(--line);padding:1px 6px;
  border-radius:6px;font-family:var(--mono);font-size:12.5px;color:#d7e7ea}
kbd{background:#0c0f17;border:1px solid var(--line);border-bottom-width:2px;
  border-radius:6px;padding:1px 7px;font-family:var(--mono);font-size:11.5px;color:var(--accent-2)}
.muted{color:var(--muted)}

table{width:100%;border-collapse:collapse;font-size:13px}
th,td{text-align:left;padding:8px 10px;border-bottom:1px solid var(--line)}
th{color:var(--muted);font-weight:600;font-size:12px}
tr:last-child td{border-bottom:none}
td.arrow{color:var(--muted);text-align:center}

.tool{display:flex;gap:12px;padding:11px 0;border-bottom:1px solid var(--line);align-items:baseline}
.tool:last-child{border-bottom:none}
.tname{color:var(--accent);font-weight:600;min-width:104px;font-family:var(--mono);font-size:12.5px}
.tdesc{color:var(--muted);font-size:13px}

pre{background:#0a0d13;border:1px solid var(--line);border-radius:var(--r-sm);
  padding:14px;overflow:auto;font-family:var(--mono);font-size:12.5px;
  color:#d7e7ea;margin:0}

.prompt{background:#0a0d13;border:1px solid var(--line);border-radius:var(--r-sm);
  padding:18px;font-family:var(--mono);font-size:15px;line-height:1.7;
  white-space:pre;overflow-x:auto;min-height:64px}
.pv{white-space:pre}
.mock{padding:2px 0;color:var(--muted)}

.themes{list-style:none;display:flex;flex-wrap:wrap;gap:8px;margin:14px 0 0;padding:0}
.themes li{padding:5px 13px;border:1px solid var(--line);border-radius:999px;
  font-size:12.5px;color:var(--muted);background:var(--panel2);cursor:pointer;
  transition:transform .15s ease,color .15s ease,border-color .15s ease,background .15s ease}
.themes li:hover{color:var(--txt);border-color:var(--accent);transform:translateY(-1px)}
.themes li.cur{color:#04121a;background:var(--accent);border-color:var(--accent);font-weight:600}
.themes .star{display:none}
.theme-meta{margin-top:12px;color:var(--muted);font-size:12.5px}
.theme-meta b{color:var(--txt)}

.swatches{display:grid;grid-template-columns:repeat(auto-fill,minmax(190px,1fr));gap:8px}
.swatch{display:flex;align-items:center;gap:10px;background:var(--panel2);
  border:1px solid var(--line);border-radius:var(--r-sm);padding:8px 10px;font-size:12.5px}
.chip{width:22px;height:22px;border-radius:6px;flex:0 0 auto;box-shadow:0 0 6px rgba(0,0,0,.5)}
.swatch .rgb{color:var(--muted);margin-left:auto;font-family:var(--mono)}

.changelog{display:flex;flex-direction:column;gap:2px}
.cl-date{margin:14px 0 4px;font-size:13px;font-weight:700;color:var(--accent);letter-spacing:.3px}
.cl-date:first-child{margin-top:0}
.cl-sub{margin:8px 0 2px;font-size:12.5px;font-weight:600;color:var(--txt)}
.cl-list{margin:2px 0 0;padding-left:18px}
.cl-list li{color:var(--muted);font-size:13px;line-height:1.7}
.cl-list li::marker{color:var(--accent)}
.cl-list code{font-size:11.5px}

.handbook h3{font-size:13.5px;margin:22px 0 8px;color:var(--accent);letter-spacing:.3px}
.handbook h3:first-of-type{margin-top:4px}
.handbook table{margin:0}
.handbook .src{font-size:12px;color:var(--muted);margin:6px 0 0;line-height:1.65}
.handbook .grp{margin-bottom:6px}

footer{max-width:1140px;margin:0 auto;padding:0 24px 48px;color:var(--gray);font-size:12px}

  /* 当前主题独立成行 */
  .theme-now{display:flex;align-items:baseline;gap:12px;margin:0 0 16px;
    font-size:13px;color:var(--muted)}
  .theme-now b{font-size:20px;color:var(--accent);font-family:var(--mono);
    letter-spacing:.5px;font-weight:700}

  /* 手册手风琴 */
  .acc{border:1px solid var(--line);border-radius:var(--r-sm);
    margin-bottom:10px;overflow:hidden;background:var(--panel2)}
  .acc-h{width:100%;display:flex;align-items:center;gap:10px;
    padding:12px 14px;background:transparent;border:0;cursor:pointer;
    color:var(--txt);font-size:13.5px;font-weight:600;text-align:left;font-family:inherit}
  .acc-h:hover{color:var(--accent)}
  .acc-ico{color:var(--accent);font-size:11px;transition:transform .2s ease}
  .acc.open .acc-ico{transform:rotate(90deg)}
  .acc-b{padding:4px 14px 14px;display:none}
  .acc.open .acc-b{display:block}
  .acc .src{margin-top:4px}

  /* 浮动跳转菜单 */
  .toc{position:fixed;left:18px;top:80px;z-index:60;
    background:rgba(17,21,31,.93);backdrop-filter:blur(8px);
    border:1px solid var(--line);border-radius:var(--r-sm);
    box-shadow:0 12px 34px rgba(0,0,0,.5);width:230px;max-width:64vw;
    max-height:calc(100vh - 110px)}
  .toc-h{display:flex;align-items:center;justify-content:space-between;gap:8px;
    padding:10px 13px;cursor:pointer;color:var(--accent);font-size:12.5px;
    font-weight:600;user-select:none}
  .toc-h .tg{font-size:11px;color:var(--muted)}
  .toc ul{list-style:none;margin:0;padding:0 8px 10px;max-height:62vh;overflow:auto}
  .toc li a{display:block;padding:6px 9px;border-radius:7px;color:var(--muted);
    font-size:12.5px;line-height:1.4}
  .toc li a:hover{background:var(--panel2);color:var(--txt);text-decoration:none}
  .toc li a.active{color:var(--accent);background:rgba(0,188,197,.12)}
  .toc.collapsed ul{display:none}
  @media(max-width:1100px){.toc{top:auto;bottom:18px;width:200px}}

@keyframes pvflash{
  0%{border-color:var(--accent);box-shadow:0 0 0 3px rgba(0,188,197,.28)}
  100%{border-color:var(--line);box-shadow:none}
}
.prompt.flash{animation:pvflash .5s ease}

@media (prefers-reduced-motion: reduce){
  *{transition:none!important;animation:none!important;scroll-behavior:auto!important}
}
</style>
</head>
<body>
<nav class="toc" id="toc">
  <div class="toc-h" id="tocH"><span>跳转</span><span class="tg" id="tocTg">▾</span></div>
  <ul id="tocList"></ul>
</nav>
<header>
  <div>
    <h1><span class="ac">Terminal</span>Config · 配置总览</h1>
    <div class="sub">终端配置 · 单一真源可视化预览（PowerShell + Git Bash + WezTerm）</div>
    <div class="badge">单一真源：live 软链接 → 项目仓库</div>
  </div>
  <div class="meta">生成时间 {{GEN}}<br>共 {{THEMECOUNT}} 套主题 · 当前 {{THEME}}</div>
</header>
<main>

  <div class="card deploy">
    <h2>部署形态</h2>
    <div>{{DEPLOY}}</div>
    <div style="margin-top:10px;color:var(--muted);font-size:13px">profile 引用方式：</div>
    <pre>{{PROFILELINE}}</pre>
  </div>

  <div class="card">
    <h2>当前主题 · oh-my-posh</h2>
    <div class="theme-now">当前主题：<b id="curThemeLbl">{{THEME}}</b></div>
    <div class="prompt" id="promptBox">{{PROMPT}}</div>
    <div class="theme-meta">点击下方主题胶囊切换预览</div>
    <ul class="themes" id="themeList">{{THEMELIST}}</ul>
  </div>

  <div class="card">
    <h2>工具链</h2>
    {{TOOLS}}
  </div>

  <div class="card handbook">
    <h2>快捷键速查手册</h2>
    <p class="src">跨工具常用快捷键与命令汇总，按工具分组（点击标题可展开/收起）。Git Bash 与 WezTerm 为本机真实配置；PowerShell / Windows Terminal 为通用键位。若你自定义过配置，以你的为准。</p>

    <h3>智能跳转 · zoxide</h3>
    <div class="grp"><table>
      <tr><th>命令</th><th>作用</th></tr>
      <tr><td><code>z &lt;关键词&gt;</code></td><td>按「访问频率 × 时间衰减」跳到常去目录，无需输全路径</td></tr>
      <tr><td><code>z foo bar</code></td><td>多关键词缩小范围，精准定位</td></tr>
      <tr><td><code>zi</code></td><td>交互列表，上下键挑选（想不起名字时用）</td></tr>
      <tr><td><code>z -</code></td><td>回上一个目录（等价于 cd -）</td></tr>
      <tr><td><code>zoxide remove &lt;路径&gt;</code></td><td>删掉记错的高权重目录</td></tr>
    </table></div>

    <h3>模糊搜索 · fzf / PSFzf（PowerShell）</h3>
    <div class="grp"><table>
      <tr><th>快捷键</th><th>作用</th></tr>
      <tr><td><kbd>Ctrl</kbd>+<kbd>R</kbd></td><td>历史命令模糊搜索（已在 $PROFILE 绑定 PSFzf）</td></tr>
      <tr><td><kbd>Ctrl</kbd>+<kbd>T</kbd></td><td>文件 / Provider 选择并插入路径（已在 $PROFILE 绑定 PSFzf）</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>C</kbd></td><td>选目录跳转（PSFzf 默认，若启用）</td></tr>
    </table></div>

    <h3>提示符 · oh-my-posh</h3>
    <div class="grp"><table>
      <tr><th>命令</th><th>作用</th></tr>
      <tr><td><code>oh-my-posh print preview</code></td><td>预览当前配置效果</td></tr>
      <tr><td><code>oh-my-posh enable reload</code></td><td>开实时刷新，改完存盘立刻看到</td></tr>
      <tr><td><code>oh-my-posh config export --config &lt;主题&gt; --output ~/x.omp.json</code></td><td>导出本地配置慢慢精修（启动更快）</td></tr>
      <tr><td><code>. $PROFILE</code></td><td>改完 $PROFILE 重新加载生效</td></tr>
    </table></div>

    <h3>终端模拟器 · Windows Terminal</h3>
    <div class="grp"><table>
      <tr><th>快捷键</th><th>作用</th></tr>
      <tr><td><kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>,</kbd></td><td>打开设置（文章原文）</td></tr>
      <tr><td><kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>T</kbd></td><td>新标签页</td></tr>
      <tr><td><kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>W</kbd></td><td>关闭标签</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>Shift</kbd>+<kbd>-</kbd></td><td>横向分屏</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>Shift</kbd>+<kbd>=</kbd></td><td>纵向分屏</td></tr>
      <tr><td><kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>P</kbd></td><td>命令面板</td></tr>
      <tr><td><kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>F</kbd></td><td>查找</td></tr>
    </table></div>

    <h3>终端模拟器 · WezTerm（本机自定义）</h3>
    <p class="src">真源：<code>Wezterm\config\bindings.lua</code>（本仓库）；运行态 <code>%USERPROFILE%\.config\wezterm\config</code> 是指向它的目录 junction。本机 Windows 下 <b>SUPER = Alt</b>、<b>SUPER_REV = Alt|Ctrl</b>，<b>LEADER = Ctrl+Alt+Space</b>；且已 <code>disable_default_key_bindings = true</code>，下面即<b>全部</b>有效键位（官方默认全被关闭）。改完按 <code>Ctrl+Alt+Space</code> 无意义，重载配置用命令 <code>wezterm reload</code>（或重启）。</p>

    <div class="grp"><p class="src"><strong>启动器 / 命令面板 / 杂项</strong></p><table>
      <tr><th>快捷键</th><th>作用</th></tr>
      <tr><td><kbd>F1</kbd></td><td>复制模式</td></tr>
      <tr><td><kbd>F2</kbd></td><td>命令面板</td></tr>
      <tr><td><kbd>F3</kbd></td><td>启动器（Launcher）</td></tr>
      <tr><td><kbd>F4</kbd></td><td>标签页启动器（FUZZY|TABS）</td></tr>
      <tr><td><kbd>F5</kbd></td><td>工作区启动器（FUZZY|WORKSPACES）</td></tr>
      <tr><td><kbd>F11</kbd></td><td>全屏切换</td></tr>
      <tr><td><kbd>F12</kbd></td><td>调试浮层</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>f</kbd></td><td>搜索（大小写不敏感）</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>Ctrl</kbd>+<kbd>u</kbd></td><td>快速选择并打开光标下链接</td></tr>
    </table></div>

    <div class="grp"><p class="src"><strong>复制 / 粘贴</strong></p><table>
      <tr><th>快捷键</th><th>作用</th></tr>
      <tr><td><kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>c</kbd></td><td>复制到剪贴板</td></tr>
      <tr><td><kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>v</kbd></td><td>从剪贴板粘贴</td></tr>
    </table></div>

    <div class="grp"><p class="src"><strong>标签</strong></p><table>
      <tr><th>快捷键</th><th>作用</th></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>t</kbd></td><td>新标签（默认域）</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>Ctrl</kbd>+<kbd>t</kbd></td><td>新标签（wsl:ubuntu-fish）</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>Ctrl</kbd>+<kbd>w</kbd></td><td>关闭当前标签（不确认）</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>[</kbd> / <kbd>]</kbd></td><td>上一 / 下一标签</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>Ctrl</kbd>+<kbd>[</kbd> / <kbd>]</kbd></td><td>标签左移 / 右移</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>0</kbd></td><td>手动改当前标签名</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>Ctrl</kbd>+<kbd>0</kbd></td><td>重置标签名</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>9</kbd></td><td>显示 / 隐藏标签栏</td></tr>
    </table></div>

    <div class="grp"><p class="src"><strong>窗口</strong></p><table>
      <tr><th>快捷键</th><th>作用</th></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>n</kbd></td><td>新窗口</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>Ctrl</kbd>+<kbd>Enter</kbd></td><td>最大化窗口</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>-</kbd> / <kbd>=</kbd></td><td>缩小 / 放大字号</td></tr>
    </table></div>

    <div class="grp"><p class="src"><strong>窗格</strong></p><table>
      <tr><th>快捷键</th><th>作用</th></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>\</kbd></td><td>垂直分屏</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>Ctrl</kbd>+<kbd>\</kbd></td><td>水平分屏</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>Enter</kbd></td><td>缩放（最大化）当前窗格</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>w</kbd></td><td>关闭当前窗格（不确认）</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>Ctrl</kbd>+<kbd>h</kbd>/<kbd>j</kbd>/<kbd>k</kbd>/<kbd>l</kbd></td><td>在窗格间 左 / 下 / 上 / 右 移动</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>Ctrl</kbd>+<kbd>p</kbd></td><td>选择窗格并交换</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>u</kbd> / <kbd>d</kbd></td><td>上 / 下滚动 5 行</td></tr>
      <tr><td><kbd>PageUp</kbd> / <kbd>PageDown</kbd></td><td>翻页滚动</td></tr>
    </table></div>

    <div class="grp"><p class="src"><strong>背景壁纸（backdrops）</strong></p><table>
      <tr><th>快捷键</th><th>作用</th></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>/</kbd></td><td>随机壁纸</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>,</kbd> / <kbd>.</kbd></td><td>上一张 / 下一张壁纸</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>Ctrl</kbd>+<kbd>/</kbd></td><td>选择壁纸（模糊列表）</td></tr>
      <tr><td><kbd>Alt</kbd>+<kbd>b</kbd></td><td>切换壁纸焦点</td></tr>
    </table></div>

    <div class="grp"><p class="src"><strong>组合键表（先按 LEADER = Ctrl+Alt+Space，再按下列键）</strong></p><table>
      <tr><th>序列</th><th>作用</th></tr>
      <tr><td><kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>Space</kbd> 然后 <kbd>f</kbd></td><td>进「字号调整」表：k 放大 / j 缩小 / r 重置 / Esc,q 退出</td></tr>
      <tr><td><kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>Space</kbd> 然后 <kbd>p</kbd></td><td>进「窗格大小调整」表：h/j/k/l 调整 / Esc,q 退出</td></tr>
    </table></div>

    <div class="grp"><p class="src"><strong>鼠标</strong></p><table>
      <tr><th>操作</th><th>作用</th></tr>
      <tr><td><kbd>Ctrl</kbd>+ 点击</td><td>打开光标下链接</td></tr>
    </table></div>
  </div>

  <div class="card">
    <h2>Git Bash 配置（单一真源 · 模块化）</h2>
    <div>{{BASHDEPLOY}}</div>
    <div style="margin-top:10px;color:var(--muted);font-size:13px">权威源：<code>Bash/.bashrc</code>（入口）+ <code>Bash/lib/*.sh</code>（模块）· Prompt 由 oh-my-posh 渲染，主题与 PowerShell 同款（<code>themes/{{BASHTHEME}}.omp.json</code>）</div>
    <div class="grp"><table><tr><th>模块</th><th>职责</th></tr>{{BASHLIB}}</table></div>
    <div class="theme-meta" style="margin-top:6px">入口 <code>Bash/.bashrc</code>（仅非交互守卫 + 解析仓库根 + 按序加载模块）：</div>
    <pre style="max-height:260px">{{BASHSRC}}</pre>
    <div class="theme-meta" style="margin-top:14px">Prompt 效果示例（主题 {{BASHTHEME}}）：</div>
    <div class="prompt">{{GITCURRENTPROMPT}}</div>
    <p class="src" style="margin-top:10px">Git Bash 与 PowerShell 共用同一套 oh-my-posh 主题与 zoxide 目录库；<code>z</code> / <code>zi</code> 两边通用。以后只改仓库内 <code>Bash/</code>，运行态自动跟随。</p>
  </div>

  <div class="card">
    <h2>WezTerm 配置（定制层真源 · 基座留 upstream）</h2>
    <div>{{WTDEPLOY}}</div>
    <div class="grp"><table><tr><th>仓库真源目录</th><th>收录</th><th>运行态链接</th><th>状态</th></tr>{{WTROWS}}</table></div>
    <div style="margin-top:10px;color:var(--muted);font-size:13px">{{WTCUSTOM}} 版本 <code>{{WTVERSION}}</code>。</div>
    <p class="src" style="margin-top:10px">基座（入口 <code>wezterm.lua</code>、<code>utils/</code>、<code>colors/</code>、<code>backdrops/</code> 与 <code>.git</code>）保留在 <code>~/.config/wezterm</code> 的 upstream clone，不入本仓库、可继续 fetch 追更。代价：upstream 对 <code>config/</code>、<code>events/</code> 的更新会被 junction 遮蔽，追更需手动 diff。取舍与取证见 <code>docs/.ai/decision-log.md</code> 的 <code>DEC-004</code>。</p>
  </div>

  <div class="card">
    <h2>终端配置清单（尺寸 · 字体 · 关键项）</h2>
    <div class="grp"><table>
      <tr><th>项</th><th>WezTerm</th><th>PowerShell</th><th>Git Bash</th></tr>
      {{CONFIGROWS}}
    </table></div>
    <p class="src">{{HOSTLINE}}。取数口径：WezTerm 一列由生成时解析 <code>Wezterm/config/fonts.lua</code>、<code>appearance.lua</code> 得到；「未设置」表示全树检索不到该键（不是没查）；PowerShell 与 Git Bash 的 <code>profile</code> / <code>.bashrc</code> 不设字体与窗口尺寸，这几项只能由宿主决定，本仓库唯一锁定字体的地方是打开本仓库时生效的 <code>.vscode/settings.json</code>。</p>
  </div>

  <div class="grid2">
    <div class="card">
      <h2>PSReadLine 键位</h2>
      <table><tr><th>快捷键</th><th>功能</th></tr>{{KEYROWS}}</table>
    </div>
    <div class="card">
      <h2>别名</h2>
      <table>{{ALIASROWS}}</table>
      <div style="margin-top:14px;color:var(--muted);font-size:12.5px">环境变量：cargo bin 注入 PATH（若存在）</div>
    </div>
  </div>

  <div class="grid2">
    <div class="card">
      <h2>Profile 函数</h2>
      <div>{{PROFFNS}}</div>
      <div style="margin-top:12px;color:var(--muted);font-size:12.5px">含 ErgeAIA 像素 Logo 与易经 fortune 欢迎屏（仅交互式宿主）</div>
    </div>
    <div class="card">
      <h2>函数组（懒加载，实现见 TerminalConfig.Profile）</h2>
      <div>{{TOOLFNS}}</div>
      <div style="margin-top:12px;color:var(--muted);font-size:12.5px">首次调用才解析实现（stub 已注册），省启动时间；开关见 <code>erge profile</code></div>
    </div>
  </div>

  <div class="grid2">
    <div class="card">
      <h2>Modules/（收编自 live）</h2>
      <table>{{MODROWS}}</table>
    </div>
    <div class="card">
      <h2>Scripts/</h2>
      <table>{{SCRIPTROWS}}</table>
    </div>
  </div>

  <div class="grid2">
    <div class="card">
      <h2>powershell.config.json</h2>
      <pre>{{CFGJSON}}</pre>
    </div>
    <div class="card">
      <h2>OKLCH 配色板</h2>
      <div class="swatches">{{COLORS}}</div>
    </div>
  </div>

  <div class="card">
    <h2>变更日志</h2>
    <div class="changelog">{{CL}}</div>
    <div style="margin-top:14px"><a href="CHANGELOG.md">查看完整 CHANGELOG.md →</a></div>
  </div>

</main>
<footer>由 tools/New-ConfigPreview.ps1 实时生成 · 数据全部读取自项目 PowerShell/ 与 Bash/，与单一真源同步</footer>
<script>{{THEMESCRIPT}}</script>
</body>
</html>
'@

$html = $template
$html = $html -replace '{{GEN}}',       $genTime
$html = $html -replace '{{DEPLOY}}',    $deployStatus
$html = $html -replace '{{PROFILELINE}}',[System.Net.WebUtility]::HtmlEncode($profileLine)
$html = $html -replace '{{THEME}}',     $currentTheme
$html = $html -replace '{{THEMECOUNT}}', $themeCount
$html = $html -replace '{{PROMPT}}',    $previewBlocks
$html = $html -replace '{{THEMELIST}}', $listItems
$html = $html -replace '{{TOOLS}}',     $toolCards
$html = $html -replace '{{KEYROWS}}',   $keyRows
$html = $html -replace '{{ALIASROWS}}', $aliasRows
$html = $html -replace '{{PROFFNS}}',   $profFnList
$html = $html -replace '{{TOOLFNS}}',   $toolFnList
$html = $html -replace '{{MODROWS}}',   $modRows
$html = $html -replace '{{SCRIPTROWS}}',$scriptRows
$html = $html -replace '{{CFGJSON}}',   $configJson
$html = $html -replace '{{COLORS}}',    $colorRows
$html = $html -replace '{{CL}}',         $clHtml
$html = $html -replace '{{FONTSTACK}}', $fontStack
$html = $html -replace '{{THEMESCRIPT}}', $themeScript
$html = $html.Replace('{{GITBASHTHEME}}', $gitBashTheme)
$html = $html.Replace('{{GITCURRENTPROMPT}}', $curRendered)
$html = $html.Replace('{{BASHDEPLOY}}', $bashDeploy)
$html = $html.Replace('{{BASHTHEME}}', $bashTheme)
$html = $html.Replace('{{BASHSRC}}', $bashSrc)
$html = $html.Replace('{{BASHLIB}}', $bashLibRows)
$html = $html.Replace('{{WTDEPLOY}}',  $wtDeploy)
$html = $html.Replace('{{WTROWS}}',    $wtRows)
$html = $html.Replace('{{WTTOTAL}}',   $wtTotal)
$html = $html.Replace('{{WTCUSTOM}}',  $wtCustomText)
$html = $html.Replace('{{WTVERSION}}', $wtVersion)
$html = $html.Replace('{{CONFIGROWS}}', $configRows)
$html = $html.Replace('{{HOSTLINE}}', $wtHostText)

Set-Content -Path $outHtml -Value $html -Encoding UTF8
Write-Host "OK: 已生成 $outHtml ($([int]((Get-Item $outHtml).Length/1KB)) KB) · 主题=$currentTheme · 部署=$($liveTarget ? 'junction' : '未部署')"
