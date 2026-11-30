# ==========================================
# 赛博朋克风格 PowerShell 配置
# OKLCH 优化版 · 感知均匀配色
# 2026-08-29 重构：提示符由 oh-my-posh 渲染（erge-cyberpunk.omp.json），
# 工具函数拆分至 erge-tools.ps1 按需加载，旧 prompt 函数已由主题取代删除
# ==========================================

# ------------------------------------------
# 跨环境兼容性保护
# ------------------------------------------
$script:IsInteractiveHost = $Host.Name -eq 'ConsoleHost'

# ------------------------------------------
# 环境变量配置
# ------------------------------------------
$cargoBin = [System.IO.Path]::Combine($env:USERPROFILE, '.cargo', 'bin')
if ((Test-Path $cargoBin) -and ($env:Path -split ';' | Where-Object { $_ -eq $cargoBin }).Count -eq 0) {
    $env:Path += ";$cargoBin"
}

# ==========================================
# 颜色配置（OKLCH 优化）
# 来源：docs/Color Palette.md
# ==========================================
$esc               = [char]27
$neonPink          = "$esc[38;2;251;108;160m"   # oklch(72% 0.181 360°) 玫红
$neonCyan          = "$esc[38;2;0;188;197m"     # oklch(72% 0.123 201°) 青色
$neonYellow        = "$esc[38;2;183;184;64m"    # oklch(76% 0.140 110°) 黄绿
$neonGreen         = "$esc[38;2;17;188;109m"    # oklch(70% 0.170 155°) 翠绿
$gray              = "$esc[38;2;102;105;111m"   # oklch(52% 0.010 265°) 中灰
$electricPurple    = "$esc[38;2;193;137;252m"   # oklch(73% 0.169 305°) 电紫
$cyberBlue         = "$esc[38;2;59;156;246m"    # oklch(68% 0.160 250°) 赛博蓝
$laserRed          = "$esc[38;2;233;110;80m"    # oklch(68% 0.159 35°)  激光红
$fluorescentOrange = "$esc[38;2;230;152;37m"    # oklch(74% 0.150 70°)  荧光橙
$neonWhite         = "$esc[38;2;219;215;205m"   # oklch(88% 0.014 89°)  暖白
$reset             = "$esc[0m"

# ==========================================
# PSReadLine 配置
# ==========================================
if ($script:IsInteractiveHost) {
    # 预测性 IntelliSense：历史 + 命令补全（zoxide 的 z / zi 目录候选会边输入边出现，按 → 接受）
    Import-Module (Join-Path $PSScriptRoot 'Modules\CompletionPredictor\0.1.1\CompletionPredictor.psd1') -ErrorAction Ignore
    Set-PSReadLineOption -EditMode Windows -PredictionSource HistoryAndPlugin
    # zoxide 专用预测器：补齐 CompletionPredictor 跳过的 z / z + 空格场景
    try {
        if (-not $global:__zoxidePredictor) {
            Add-Type -Path (Join-Path $PSScriptRoot 'Modules\ZoxidePredictor\ZoxidePredictor.dll')
            $global:__zoxidePredictor = [TerminalConfig.Prediction.ZoxidePredictor]::new()
            [System.Management.Automation.Subsystem.SubsystemManager]::RegisterSubsystem(
                [System.Management.Automation.Subsystem.SubsystemKind]::CommandPredictor,
                $global:__zoxidePredictor
            )
        }
    } catch { }
    Set-PSReadLineKeyHandler -Chord Tab -Function MenuComplete
    Set-PSReadLineKeyHandler -Chord Ctrl+d -Function DeleteChar
    Set-PSReadLineKeyHandler -Chord Ctrl+w -Function BackwardDeleteWord
    Set-PSReadLineKeyHandler -Chord UpArrow -Function HistorySearchBackward
    Set-PSReadLineKeyHandler -Chord DownArrow -Function HistorySearchForward
}

# ==========================================
# 实用别名
# ==========================================
if (Get-Command bat -CommandType Application -ErrorAction SilentlyContinue) {
    Set-Alias -Force cat bat
}

# ==========================================
# 工具函数：居中缩进计算
# ==========================================
function Get-CenteredIndent {
    param([int]$ContentWidth)
    try {
        $windowWidth = $Host.UI.RawUI.WindowSize.Width
        return [math]::Max(0, [math]::Floor(($windowWidth - $ContentWidth) / 2))
    }
    catch { return 0 }
}

# ==========================================
# 本机硬件标签（启动时探测，换机/换用户零改文件）
# CPU 读注册表；GPU 取独显优先、显存最大者
# ==========================================
function Get-MachineHardwareLabel {
    $cpu = (Get-ItemProperty 'HKLM:\HARDWARE\DESCRIPTION\System\CentralProcessor\0' -Name ProcessorNameString -ErrorAction Ignore).ProcessorNameString
    if ($cpu) {
        $cpu = $cpu -replace '\((R|TM)\)', '' -replace '^\s*\d+(st|nd|rd|th)\s+Gen\s+', '' -replace '^Intel Core\s+', '' -replace '\s+CPU\b', '' -replace '\s+with\s+.*$', ''
        $cpu = $cpu.Trim()
    }

    $gpu = $null
    $vram = ''
    $classKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
    $pick = Get-ChildItem $classKey -ErrorAction Ignore | ForEach-Object {
        $p = Get-ItemProperty $_.PSPath -ErrorAction Ignore
        if ($p.DriverDesc -and $p.DriverDesc -notmatch 'Microsoft Basic|Remote|Virtual|Parsec|Sunshine') {
            $bytes = $p.'HardwareInformation.qwMemorySize'
            if ($bytes -is [byte[]] -and $bytes.Length -eq 8) { $bytes = [BitConverter]::ToUInt64($bytes, 0) }
            [PSCustomObject]@{ Name = $p.DriverDesc; Vram = [uint64]($bytes -as [uint64]) }
        }
    } | Sort-Object -Property @{ Expression = { if ($_.Name -match 'NVIDIA|Radeon|AMD') { 1 } else { 0 } }; Descending = $true }, @{ Expression = 'Vram'; Descending = $true } | Select-Object -First 1
    if ($pick) {
        $gpu = $pick.Name -replace '\((R|TM)\)', '' -replace '^NVIDIA\s+', '' -replace '^GeForce\s+', '' -replace '^AMD\s+', '' -replace '\s+GPU$', ''
        $gpu = $gpu.Trim()
        if ($pick.Vram -gt 0) { $vram = ' ({0}GB)' -f [math]::Round($pick.Vram / 1GB) }
    }

    $parts = @($cpu, "$gpu$vram") | Where-Object { $_ -and $_.Trim() }
    if ($parts.Count -eq 0) { return '本机' }
    return ($parts -join ' + ')
}

# ==========================================
# ErgeAIA 像素 Logo
# ==========================================
function Write-ErgeLogoLine {
    param([string]$Text, [string]$Color, [int]$Indent)
    Write-Host (" " * $Indent) -NoNewline
    Write-Host ($Color + $Text + $reset)
}

function Show-ErgeAiaLogo {
    param(
        [string[]]$Colors = @($electricPurple, $neonPink, $neonCyan, $cyberBlue, $neonYellow)
    )
    $logoLines = @(
        '████  ███   ████  ███    ██  ██  ██ '
        '█     █  █  █     █  █  █  █ ██ █  █'
        '███   ███   █ ██  ███   ███  ██ ███ '
        '█     █ █   █  █  █     █  █ ██ █  █'
        '████  █  █  ████  ████  █  █ ██ █  █'
    )
    $indent = Get-CenteredIndent -ContentWidth $logoLines[0].Length
    Write-Host ""
    for ($i = 0; $i -lt $logoLines.Count; $i++) {
        Write-ErgeLogoLine -Text $logoLines[$i] -Color $Colors[$i] -Indent $indent
    }
    Write-Host ""
}

# ==========================================
# 欢迎界面
# ==========================================
function Show-WelcomeMessage {
    Clear-Host
    Show-ErgeAiaLogo

    $fortuneStyles = @(
        [PSCustomObject]@{ Name = '既济卦'; Yi = '稳定 / 高效 / 满血 / 睡眠'; Ji = '报错 / 等待 / 妥协 / 熬夜'; YiColor = $neonGreen; JiColor = $laserRed },
        [PSCustomObject]@{ Name = '坤卦'; Yi = '一键生成 / 坐等出图 / 显存绿色 / 头发茂密'; Ji = '手动调参 / 盯着进度 / 显存爆红 / 头发掉光'; YiColor = $neonGreen; JiColor = $neonPink },
        [PSCustomObject]@{ Name = '乾卦'; Yi = '开新坑 / 写脚本 / 跑通流程 / 快速交付'; Ji = '重复劳动 / 临时返工 / 命名混乱 / 拖延'; YiColor = $neonCyan; JiColor = $fluorescentOrange },
        [PSCustomObject]@{ Name = '离卦'; Yi = '灵感爆发 / 做演示 / 打磨视觉 / 内容出圈'; Ji = '低电量 / 逻辑断线 / 反复横跳 / 心浮气躁'; YiColor = $neonYellow; JiColor = $laserRed },
        [PSCustomObject]@{ Name = '震卦'; Yi = '马上开干 / 推进项目 / 修复问题 / 清空待办'; Ji = '想太多 / 光看不做 / 无限优化 / 拖到明天'; YiColor = $electricPurple; JiColor = $neonPink }
    )

    $f = Get-Random -InputObject $fortuneStyles
    Write-Host ($fluorescentOrange + '  ⚛️ ' + $(Get-Date -Format 'yyyy.MM.dd') + ' · 宜折腾 [' + $f.Name + ']' + $reset)
    Write-Host ($f.YiColor + '  ✅ 宜：' + $f.Yi + $reset)
    Write-Host ($f.JiColor + '  ⛔ 忌：' + $f.Ji + $reset)
    Write-Host ''
    Write-Host ($gray + '  💡 二哥提示：坑已填平，请开始你的表演～' + $reset)
    Write-Host ($cyberBlue + '  🖥️ 硬件：' + (Get-MachineHardwareLabel) + '  |  🌡️ 状态：冷静就绪' + $reset)
    Write-Host ($gray + '  ==========================================' + $reset)
    Write-Host ''
}

# ==========================================
# 工具函数（按需加载：首次调用才解析 erge-tools.ps1，省启动时间）
# ==========================================
$global:ErgeToolsPath = Join-Path $PSScriptRoot 'erge-tools.ps1'

function global:go {
    . $global:ErgeToolsPath
    go
}

function global:erge {
    . $global:ErgeToolsPath
    erge
}

function global:sysmon {
    . $global:ErgeToolsPath
    sysmon
}

function global:vram-watch {
    . $global:ErgeToolsPath
    vram-watch
}

# ==========================================
# 启动欢迎界面（仅交互式宿主）
# ==========================================
if ($script:IsInteractiveHost) {
    Show-WelcomeMessage
}

# oh-my-posh 美化（官方 unicorn 主题）
# 主题随仓库走，与 profile 同目录，仓库即唯一真源
oh-my-posh init pwsh --config (Join-Path $PSScriptRoot 'themes\unicorn.omp.json') | Invoke-Expression

# zoxide 智能目录跳转
Invoke-Expression (& { (zoxide init powershell | Out-String) })

# z / zi 的 TAB 补全：上游 PowerShell init 不生成补全，这里按当前输入从共享目录库补全（与 Bash 侧同口径）
$zoxideCompleter = {
    param($wordToComplete, $commandAst, $cursorPosition)
    if (-not (Get-Command zoxide -ErrorAction Ignore)) { return }
    zoxide query -l -- $wordToComplete 2>$null | ForEach-Object {
        $text = if ($_ -match '\s') { "'" + ($_ -replace "'", "''") + "'" } else { $_ }
        [System.Management.Automation.CompletionResult]::new($text, $_, 'ParameterValue', $_)
    }
}
Register-ArgumentCompleter -CommandName z -ScriptBlock $zoxideCompleter
Register-ArgumentCompleter -CommandName zi -ScriptBlock $zoxideCompleter

# PSFzf 模糊搜索（懒加载：首次空闲时才导入，不占启动时间；Ctrl+t 模糊选文件 / Ctrl+r 模糊搜历史）
$null = Register-EngineEvent -SourceIdentifier PowerShell.OnIdle -MaxTriggerCount 1 -Action {
    Import-Module PSFzf
    Set-PsFzfOption -PSReadlineChordProvider 'Ctrl+t' -PSReadlineChordReverseHistory 'Ctrl+r'
}
