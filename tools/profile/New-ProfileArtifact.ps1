#Requires -Version 7.0
<#
.SYNOPSIS
  由真源生成 Bash 侧产物（DEC-015 / DEC-016）。

.DESCRIPTION
  真源只有两处：
    PowerShell/Modules/TerminalConfig.Palette/  —— 色值
    tools/profile/groups.json + tools/profile/help.json + profile.local.json —— 分组与用户选择

  生成两件产物：
    Bash/lib/00-colors.sh —— 语义色名与旧变量名（旧名指向语义名，迁移期兼容）
    Bash/lib/05-groups.sh —— 该用户启用的 Bash 侧分组

  为什么生成而不是运行时读 JSON：bash 冷启动路径上不能有依赖（jq 未装时
  分组会静默不加载，属最坏失败形态）。生成物漂移由两道闸消除：
  每次 Deploy 重新生成；CI 重新生成后与已提交文件比对，不一致即失败。

.PARAMETER Check
  只比对不写入。产物过期时退出码 1（供 CI 使用）。

  另生成 PowerShell 启动产物（不入库）：
    %LOCALAPPDATA%\TerminalConfig\cache\profile.generated.ps1
  开窗时 profile 只比指纹（输入文件 mtime/size）后直接 dot-source；产物缺失或过期
  时由 profile 调用本脚本的 -Target PowerShell 重建。

.PARAMETER Check
  只比对不写入（仅针对入库的 Bash 产物）。产物过期时退出码 1（供 CI 使用）。

.PARAMETER Target
  All（默认，Bash + PowerShell）、Bash（只写入库产物）、PowerShell（只写启动产物）。

.PARAMETER CacheDir
  PowerShell 启动产物的输出目录。默认 %LOCALAPPDATA%\TerminalConfig\cache；
  单测可指向临时目录，避免覆盖本机正在使用的产物。

.EXAMPLE
  pwsh -NoProfile -File tools/profile/New-ProfileArtifact.ps1
  pwsh -NoProfile -File tools/profile/New-ProfileArtifact.ps1 -Check
  pwsh -NoProfile -File tools/profile/New-ProfileArtifact.ps1 -Target PowerShell
#>
[CmdletBinding()]
param(
    [switch]$Check,
    [ValidateSet('All', 'Bash', 'PowerShell')]
    [string]$Target = 'All',
    [string]$CacheDir,
    [string]$ManifestPath,
    [string]$HelpPath,
    [string]$LocalPath,
    # Bash 生成物的输出目录；默认仓库 Bash/lib。单测指向临时目录，避免改入库文件。
    [string]$BashOutputDir
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$paletteModule = Join-Path $repoRoot 'PowerShell\Modules\TerminalConfig.Palette\TerminalConfig.Palette.psd1'
$groupsModule = Join-Path $repoRoot 'PowerShell\Modules\TerminalConfig.Groups\TerminalConfig.Groups.psm1'
$profileModule = Join-Path $repoRoot 'PowerShell\Modules\TerminalConfig.Profile\TerminalConfig.Profile.psd1'
# 参数与内部变量同名（PowerShell 大小写不敏感）：给了就用参数，没给才落默认
$manifestPath = if ($ManifestPath) { $ManifestPath } else { Join-Path $repoRoot 'tools\profile\groups.json' }
$helpPath = if ($HelpPath) { $HelpPath } else { Join-Path $repoRoot 'tools\profile\help.json' }
$localPath = if ($LocalPath) { $LocalPath } else { Join-Path $repoRoot 'profile.local.json' }

Import-Module $paletteModule -Force
Import-Module $groupsModule -Force
# 生成器复用加载器的实现：硬件标签、zoxide 补全/预测器代码只在模块里维护一份
Import-Module $profileModule -Force

function New-GroupsArtifact {
    <#
    .SYNOPSIS
        生成 Bash/lib/05-groups.sh 的内容。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)]$Manifest, $Selection)

    $plan = Get-ProfilePlan -Manifest $Manifest -Selection $Selection -Shell @('bash')
    $loaded = @($plan.Groups | Where-Object { $_.Status -eq 'loaded' })
    $disabled = @($plan.Groups | Where-Object { $_.Status -eq 'disabled' })

    $lines = @(
        '# =========================================='
        '# 分组开关（Bash 侧）'
        '# 模块：05-groups.sh'
        '#'
        '# 本文件由 tools/profile/New-ProfileArtifact.ps1 从 groups.json + profile.local.json 生成，'
        '# 请勿手改。要开关某组：erge profile disable|enable <id>（或直接改 profile.local.json）后重跑 Deploy。'
        '# =========================================='
        ''
    )

    foreach ($entry in $loaded) {
        $flag = ($entry.Id -replace '[.\-]', '_')
        $lines += "_ERGE_GROUP_${flag}=1"
    }
    $lines += ''
    foreach ($entry in $disabled) {
        $flag = ($entry.Id -replace '[.\-]', '_')
        $lines += "_ERGE_GROUP_${flag}=0"
    }
    $lines += ''

    # 分组带的 Bash 别名（manifest 里 type=bashAlias）
    $aliases = @()
    foreach ($entry in $loaded) {
        foreach ($item in @($entry.Group.items)) {
            if ("$($item.type)" -eq 'bashAlias') {
                $aliases += "alias $($item.name)='$($item.definition)'"
            }
        }
    }
    if ($aliases.Count -gt 0) {
        $lines += '# 分组声明的别名'
        $lines += $aliases
        $lines += ''
    }

    $lines += "# 生成时启用的 Bash 分组数：$($loaded.Count)"
    return ($lines -join "`n")
}

# ---------------------------------------------------------------- PowerShell 启动产物

function Get-ArtifactFileLine {
    <#
    .SYNOPSIS
        指纹头的一行：路径 + mtime(Ticks) + size；生成时不存在则写 missing。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Path)

    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Ignore
    if (-not $item) { return ("# file`t{0}`tmissing" -f $Path) }
    return ("# file`t{0}`t{1}`t{2}" -f $Path, $item.LastWriteTimeUtc.Ticks, $item.Length)
}

function Get-ArtifactToolLine {
    <#
    .SYNOPSIS
        工具版本行。只在生成期执行 --version；开窗路径不会调用它。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Name,
        [string[]]$VersionArgs = @('--version')
    )

    $cmd = Get-Command $Name -CommandType Application -ErrorAction Ignore
    if (-not $cmd) { return ("# tool`t{0}`tmissing" -f $Name) }
    $version = 'unknown'
    try {
        $raw = & $cmd.Source @VersionArgs 2>$null | Where-Object { $_ -and "$_".Trim() } | Select-Object -First 1
        if ($raw) { $version = ("$raw".Trim() -split "`n")[0].Trim() }
    }
    catch { }
    return ("# tool`t{0}`t{1}`t{2}" -f $Name, $version, $cmd.Source)
}

function Write-ArtifactFile {
    <#
    .SYNOPSIS
        临时文件 + Move-Item 原子落盘。两个终端同时重建时各自写自己的临时文件，
        最终 rename 只会看到完整内容，不会出现半截产物。
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Content
    )

    $dir = Split-Path $Path -Parent
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $tmp = '{0}.{1}.tmp' -f $Path, $PID
    [System.IO.File]::WriteAllText($tmp, $Content, [System.Text.UTF8Encoding]::new($false))
    Move-Item -LiteralPath $tmp -Destination $Path -Force
}

function New-PwshArtifact {
    <#
    .SYNOPSIS
        生成 PowerShell 启动产物（只含已启用的组）。

    .DESCRIPTION
        内容顺序与 Invoke-ProfilePlan 的 stage 顺序一致：
        keybinding → alias → prompt(oh-my-posh) → zoxide/predictor/PSFzf → function stubs → welcome。
        oh-my-posh / zoxide 的 init 输出在生成期捕获并内嵌，开窗不再启动这两个子进程；
        它们的可执行文件与 init 脚本都会进入指纹，升级后下次生成自动更新。
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]$Manifest,
        $Selection,
        [Parameter(Mandatory)][string]$RepoRoot,
        [Parameter(Mandatory)][string]$CacheDir,
        [Parameter(Mandatory)][string]$ManifestPath,
        [Parameter(Mandatory)][string]$HelpPath,
        [Parameter(Mandatory)][string]$LocalPath
    )

    $plan = Get-ProfilePlan -Manifest $Manifest -Selection $Selection -Shell @('pwsh')
    $loaded = @($plan.Groups | Where-Object { $_.Status -eq 'loaded' })
    $loadedIds = @($loaded | ForEach-Object { $_.Id })
    $palette = Get-ErgePalette -Format Plain

    $profileModuleDir = Join-Path $RepoRoot 'PowerShell\Modules'
    $profilePsd1 = Join-Path $profileModuleDir 'TerminalConfig.Profile\TerminalConfig.Profile.psd1'
    $profilePsd1Esc = $profilePsd1.Replace("'", "''")

    $inputPaths = [System.Collections.Generic.List[string]]::new()
    $inputPaths.Add($ManifestPath)
    $inputPaths.Add($HelpPath)
    $inputPaths.Add($LocalPath)
    $inputPaths.Add((Join-Path $RepoRoot 'PowerShell\Microsoft.PowerShell_profile.ps1'))
    $inputPaths.Add($PSCommandPath)
    $inputPaths.Add((Join-Path $RepoRoot 'tools\profile\Test-ProfileArtifactFresh.ps1'))
    foreach ($rel in @(
            'TerminalConfig.Palette\TerminalConfig.Palette.psm1',
            'TerminalConfig.Palette\TerminalConfig.Palette.psd1',
            'TerminalConfig.Groups\TerminalConfig.Groups.psm1',
            'TerminalConfig.Profile\TerminalConfig.Profile.psm1',
            'TerminalConfig.Profile\TerminalConfig.Profile.psd1'
        )) {
        $inputPaths.Add((Join-Path $profileModuleDir $rel))
    }

    $code = [System.Collections.Generic.List[string]]::new()

    # ---- 键位（PSFzf 的 Ctrl+t / Ctrl+r 由 PSFzf 模块导入时自行注册，这里跳过） ----
    $keybinds = @()
    foreach ($entry in $loaded) {
        foreach ($item in @($entry.Group.items)) {
            if ("$($item.type)" -ne 'psreadline') { continue }
            if ("$($item.function)" -like 'PSFzf*') { continue }
            $chord = "$($item.chord)".Replace("'", "''")
            $fn = "$($item.function)".Replace("'", "''")
            $keybinds += "    Set-PSReadLineKeyHandler -Chord '$chord' -Function $fn | Out-Null"
        }
    }
    if ($keybinds.Count -gt 0) {
        $code.Add('# --- keybindings ---')
        $code.Add('try {')
        foreach ($line in $keybinds) { $code.Add($line) }
        $code.Add('} catch { }')
        $code.Add('')
    }

    # ---- 别名（命令不存在时静默跳过，与旧路径一致） ----
    $aliases = @()
    foreach ($entry in $loaded) {
        foreach ($item in @($entry.Group.items)) {
            if ("$($item.type)" -ne 'alias') { continue }
            $name = "$($item.name)".Replace("'", "''")
            $def = "$($item.definition)".Replace("'", "''")
            $aliases += "    if (Get-Command '$def' -CommandType Application, Alias -ErrorAction Ignore) { Set-Alias -Name '$name' -Value '$def' -Scope Global -Force }"
        }
    }
    if ($aliases.Count -gt 0) {
        $code.Add('# --- alias ---')
        $code.Add('try {')
        foreach ($line in $aliases) { $code.Add($line) }
        $code.Add('} catch { }')
        $code.Add('')
    }

    # ---- 提示符：内嵌 oh-my-posh init 输出（会话 ID 留给运行时生成） ----
    $themePath = $null
    $ompInitPath = $null
    $ompLine = $null
    foreach ($entry in $loaded) {
        foreach ($item in @($entry.Group.items)) {
            if ("$($item.type)" -ne 'poshTheme' -or $themePath) { continue }
            $themePath = Join-Path (Join-Path $RepoRoot 'PowerShell') "$($item.theme)"
            $ompCmd = Get-Command oh-my-posh -CommandType Application -ErrorAction Ignore
            if ($ompCmd) {
                try {
                    $raw = (& $ompCmd.Source init pwsh --config $themePath 2>$null | Out-String).Trim()
                    $match = [regex]::Match(
                        $raw,
                        '^(\$env:POSH_SESSION_ID = )"[0-9a-fA-F-]+";\s*(.*)$',
                        [System.Text.RegularExpressions.RegexOptions]::Singleline)
                    if ($match.Success) {
                        $tail = $match.Groups[2].Value
                        $ompLine = '$env:POSH_SESSION_ID = [guid]::NewGuid().ToString(); ' + $tail
                        $initMatch = [regex]::Match($tail, "&\s*'([^']+\.ps1)'")
                        if ($initMatch.Success) { $ompInitPath = $initMatch.Groups[1].Value }
                    }
                }
                catch { }
            }
            if (-not $ompLine) {
                $themeEsc = $themePath.Replace("'", "''")
                $ompLine = "oh-my-posh init pwsh --config '$themeEsc' | Invoke-Expression"
            }
        }
    }
    if ($themePath) { $inputPaths.Add($themePath) }
    if ($ompInitPath) { $inputPaths.Add($ompInitPath) }
    if ($ompLine) {
        $code.Add('# --- prompt (oh-my-posh) ---')
        $code.Add('try {')
        $code.Add('    ' + $ompLine)
        $code.Add('} catch { }')
        $code.Add('')
    }

    # ---- 提示符：内嵌 starship init 输出（--print-full-init 不 fork） ----
    $starshipConfigPath = $null
    $starshipInit = $null
    foreach ($entry in $loaded) {
        foreach ($item in @($entry.Group.items)) {
            if ("$($item.type)" -ne 'starshipTheme' -or $starshipConfigPath) { continue }
            $configRel = "$($item.config)"
            $starshipConfigPath = if ([System.IO.Path]::IsPathRooted($configRel)) { $configRel } else { Join-Path $RepoRoot $configRel }
            $starshipCmd = Get-Command starship -CommandType Application -ErrorAction Ignore
            if ($starshipCmd) {
                $previousConfig = $env:STARSHIP_CONFIG
                try {
                    $env:STARSHIP_CONFIG = $starshipConfigPath
                    $starshipInit = (& $starshipCmd.Source init powershell --print-full-init 2>$null | Out-String).Trim()
                }
                catch { $starshipInit = $null }
                finally {
                    if ($null -eq $previousConfig) { Remove-Item Env:STARSHIP_CONFIG -ErrorAction Ignore }
                    else { $env:STARSHIP_CONFIG = $previousConfig }
                }
            }
            if (-not $starshipInit) {
                $starshipInit = 'Invoke-Expression (& starship init powershell | Out-String)'
            }
        }
    }
    if ($starshipConfigPath) {
        $inputPaths.Add($starshipConfigPath)
        $starshipCmd = Get-Command starship -CommandType Application -ErrorAction Ignore
        if ($starshipCmd) { $inputPaths.Add($starshipCmd.Source) }
        $configEsc = $starshipConfigPath.Replace("'", "''")
        $code.Add('# --- prompt (starship) ---')
        $code.Add("`$env:STARSHIP_CONFIG = '$configEsc'")
        $code.Add('try {')
        foreach ($line in ($starshipInit -split "`r?`n")) { $code.Add('    ' + $line) }
        $code.Add('} catch { }')
        $code.Add('')
    }

    # ---- zoxide：内嵌 init 输出 + TAB 补全 ----
    if ($loadedIds -contains 'integration.zoxide') {
        $zoxideCode = $null
        $zoxideCmd = Get-Command zoxide -CommandType Application -ErrorAction Ignore
        if ($zoxideCmd) {
            $inputPaths.Add($zoxideCmd.Source)
            try { $zoxideCode = (& $zoxideCmd.Source init powershell 2>$null | Out-String).Trim() } catch { }
        }
        $code.Add('# --- zoxide ---')
        $code.Add('try {')
        if ($zoxideCode) {
            foreach ($line in ($zoxideCode -split "`r?`n")) { $code.Add($line) }
        }
        else {
            $code.Add('    Invoke-Expression (& { (zoxide init powershell | Out-String) })')
        }
        $code.Add('} catch { }')
        $code.Add((Get-ZoxideCompleterCode))
        $code.Add('')
    }

    # ---- 预测器 ----
    if ($loadedIds -contains 'integration.predictor') {
        $code.Add('# --- predictor ---')
        foreach ($entry in $loaded) {
            foreach ($item in @($entry.Group.items)) {
                if ("$($item.type)" -eq 'predictorModule') {
                    $modulePath = Join-Path $profileModuleDir "$($item.module)"
                    if (-not (Test-Path -LiteralPath $modulePath)) { continue }
                    $inputPaths.Add($modulePath)
                    $modulePathEsc = $modulePath.Replace("'", "''")
                    $code.Add("try { Import-Module '$modulePathEsc' -Global -ErrorAction Ignore } catch { }")
                    $code.Add('try { Set-PSReadLineOption -PredictionSource HistoryAndPlugin } catch { }')
                }
                elseif ("$($item.type)" -eq 'zoxidePredictor') {
                    $dll = Join-Path $profileModuleDir 'ZoxidePredictor\ZoxidePredictor.dll'
                    if (-not (Test-Path -LiteralPath $dll)) { continue }
                    $inputPaths.Add($dll)
                    foreach ($line in ((Get-ZoxidePredictorCode -DllPath $dll) -split "`r?`n")) { $code.Add($line) }
                }
            }
        }
        $code.Add('')
    }

    # ---- PSFzf：OnIdle 懒加载（与旧路径同一机制） ----
    if ($loadedIds -contains 'integration.psfzf') {
        $code.Add('# --- PSFzf (OnIdle 懒加载) ---')
        $code.Add('$null = Register-EngineEvent -SourceIdentifier PowerShell.OnIdle -MaxTriggerCount 1 -Action {')
        $code.Add('    Import-Module PSFzf')
        $code.Add("    Set-PsFzfOption -PSReadlineChordProvider 'Ctrl+t' -PSReadlineChordReverseHistory 'Ctrl+r'")
        $code.Add('}')
        $code.Add('')
    }

    # ---- fd → fzf 默认命令 ----
    # 运行时守卫：生成期装过 fd 但之后卸载时，新窗口不会残留指向不存在命令的值。
    $fdCmd = Get-Command fd -CommandType Application -ErrorAction Ignore
    if ($fdCmd) { $inputPaths.Add($fdCmd.Source) }
    $code.Add('# --- fzf default command (fd) ---')
    $code.Add('if (Get-Command fd -CommandType Application -ErrorAction Ignore) {')
    $code.Add('    $env:FZF_DEFAULT_COMMAND = ''fd --type f --hidden --follow --exclude .git''')
    $code.Add('    $env:FZF_CTRL_T_COMMAND = ''fd --type f --hidden --follow --exclude .git''')
    $code.Add('}')
    $code.Add('')

    # ---- 函数 stub：首次调用才导入模块 ----
    $stubNames = @()
    foreach ($entry in $loaded) {
        foreach ($item in @($entry.Group.items)) {
            if ("$($item.type)" -eq 'function') { $stubNames += "$($item.name)" }
        }
    }
    if ($stubNames.Count -gt 0) {
        $code.Add('# --- function stubs（首次调用才 Import-Module） ---')
        foreach ($name in $stubNames) {
            if ($name -notmatch '^[A-Za-z][A-Za-z0-9_-]*$') { continue }
            $nameEsc = $name.Replace("'", "''")
            $code.Add("function global:$name {")
            $code.Add('    param()')
            $code.Add("    if (-not (Get-Module -Name TerminalConfig.Profile)) { Import-Module '$profilePsd1Esc' -Global -ErrorAction Stop }")
            $code.Add("    `$impl = Get-Command -Name 'Invoke-ErgeFunction' -Module TerminalConfig.Profile -ErrorAction Stop")
            $code.Add("    & `$impl -Name '$nameEsc' @args")
            $code.Add('}')
        }
        $code.Add('')
    }

    # ---- 欢迎屏：Logo + 黄历 + 硬件（硬件标签读生成期写入的缓存） ----
    $logoEntry = @($loaded | Where-Object { $_.Id -eq 'brand.logo' })
    $hasFortune = $loadedIds -contains 'welcome.fortune'
    $hasHardware = $loadedIds -contains 'welcome.hardware'
    $hardwarePath = Join-Path $CacheDir 'hardware.txt'
    $inputPaths.Add($hardwarePath)

    if ($logoEntry.Count -gt 0 -or $hasFortune -or $hasHardware) {
        $hardwareLabel = ''
        try { $hardwareLabel = Get-ErgeHardwareLabel } catch { $hardwareLabel = '' }
        if ($hardwareLabel) {
            $existingHw = $null
            if (Test-Path -LiteralPath $hardwarePath) {
                try { $existingHw = [System.IO.File]::ReadAllText($hardwarePath).Trim() } catch { $existingHw = $null }
            }
            if ($existingHw -cne $hardwareLabel) {
                Write-ArtifactFile -Path $hardwarePath -Content ($hardwareLabel + "`n")
            }
        }

        $art = if ($logoEntry.Count -gt 0) {
            @($logoEntry[0].Group.items[0].art)
        }
        else {
            @(
                '████  ███   ████  ███    ██  ██  ██ '
                '█     █  █  █     █  █  █  █ ██ █  █'
                '███   ███   █ ██  ███   ███  ██ ███ '
                '█     █ █   █  █  █     █  █ ██ █  █'
                '████  █  █  ████  ████  █  █ ██ █  █'
            )
        }
        $artLines = (($art | ForEach-Object { "        '{0}'" -f $_ }) -join ",`n")

        $welcome = @'
if ($Host.Name -eq 'ConsoleHost') {
    try { Clear-Host } catch { }
    $__tcEsc = [char]27
    $__tcReset = "$__tcEsc[0m"
    $__tcBrand = "$__tcEsc[38;2;__BRAND__m"
    $__tcAccent = "$__tcEsc[38;2;__ACCENT__m"
    $__tcInfo = "$__tcEsc[38;2;__INFO__m"
    $__tcLink = "$__tcEsc[38;2;__LINK__m"
    $__tcOk = "$__tcEsc[38;2;__OK__m"
    $__tcWarn = "$__tcEsc[38;2;__WARN__m"
    $__tcDanger = "$__tcEsc[38;2;__DANGER__m"
    $__tcHighlight = "$__tcEsc[38;2;__HIGHLIGHT__m"
    $__tcMuted = "$__tcEsc[38;2;__MUTED__m"
    $__tcArt = @(
__ART_LINES__
    )
    $__tcColors = @($__tcBrand, $__tcAccent, $__tcInfo, $__tcLink, $__tcHighlight)
    $__tcWidth = 0
    try { $__tcWidth = $Host.UI.RawUI.WindowSize.Width } catch { $__tcWidth = 0 }
    $__tcContentWidth = ($__tcArt | Measure-Object -Property Length -Maximum).Maximum
    $__tcIndent = if ($__tcWidth -gt $__tcContentWidth) { [math]::Max(0, [math]::Floor(($__tcWidth - $__tcContentWidth) / 2)) } else { 0 }
    Write-Host ''
    if ($__tcWidth -gt 0 -and $__tcWidth -lt ($__tcContentWidth + 4)) {
        Write-Host ((' ' * $__tcIndent) + $__tcBrand + '⚡ ERGEAIA' + $__tcReset)
    }
    else {
        for ($__tcI = 0; $__tcI -lt $__tcArt.Count; $__tcI++) {
            Write-Host ((' ' * $__tcIndent) + $__tcColors[$__tcI % $__tcColors.Count] + $__tcArt[$__tcI] + $__tcReset)
        }
    }
    Write-Host ''
__FORTUNE__
__HARDWARE__
    Write-Host ($__tcMuted + '  ==========================================' + $__tcReset)
    Write-Host ''
}
'@

        $fortune = @'
    $__tcStyles = @(
        [pscustomobject]@{ Name = '既济卦'; Yi = '稳定 / 高效 / 满血 / 睡眠'; Ji = '报错 / 等待 / 妥协 / 熬夜'; YiColor = $__tcOk; JiColor = $__tcDanger },
        [pscustomobject]@{ Name = '坤卦'; Yi = '一键生成 / 坐等出图 / 显存绿色 / 头发茂密'; Ji = '手动调参 / 盯着进度 / 显存爆红 / 头发掉光'; YiColor = $__tcOk; JiColor = $__tcAccent },
        [pscustomobject]@{ Name = '乾卦'; Yi = '开新坑 / 写脚本 / 跑通流程 / 快速交付'; Ji = '重复劳动 / 临时返工 / 命名混乱 / 拖延'; YiColor = $__tcInfo; JiColor = $__tcWarn },
        [pscustomobject]@{ Name = '离卦'; Yi = '灵感爆发 / 做演示 / 打磨视觉 / 内容出圈'; Ji = '低电量 / 逻辑断线 / 反复横跳 / 心浮气躁'; YiColor = $__tcHighlight; JiColor = $__tcDanger },
        [pscustomobject]@{ Name = '震卦'; Yi = '马上开干 / 推进项目 / 修复问题 / 清空待办'; Ji = '想太多 / 光看不做 / 无限优化 / 拖到明天'; YiColor = $__tcBrand; JiColor = $__tcAccent }
    )
    $__tcFortune = Get-Random -InputObject $__tcStyles
    Write-Host ($__tcWarn + '  ⚛️ ' + (Get-Date -Format 'yyyy.MM.dd') + ' · 宜折腾 [' + $__tcFortune.Name + ']' + $__tcReset)
    Write-Host ($__tcFortune.YiColor + '  ✅ 宜：' + $__tcFortune.Yi + $__tcReset)
    Write-Host ($__tcFortune.JiColor + '  ⛔ 忌：' + $__tcFortune.Ji + $__tcReset)
    Write-Host ''
    Write-Host ($__tcMuted + '  💡 二哥提示：坑已填平，请开始你的表演～' + $__tcReset)
'@

        $hardware = @'
    $__tcHw = ''
    try { $__tcHw = (Get-Content -LiteralPath '__HW_PATH__' -Raw -ErrorAction Stop).Trim() } catch { $__tcHw = '' }
    if ($__tcHw) { Write-Host ($__tcLink + '  🖥️ 硬件：' + $__tcHw + '  |  🌡️ 状态：冷静就绪' + $__tcReset) }
'@

        $welcome = $welcome.Replace('__ART_LINES__', $artLines)
        $welcome = $welcome.Replace('__BRAND__', "$($palette['brand'])")
        $welcome = $welcome.Replace('__ACCENT__', "$($palette['accent'])")
        $welcome = $welcome.Replace('__INFO__', "$($palette['info'])")
        $welcome = $welcome.Replace('__LINK__', "$($palette['link'])")
        $welcome = $welcome.Replace('__OK__', "$($palette['ok'])")
        $welcome = $welcome.Replace('__WARN__', "$($palette['warn'])")
        $welcome = $welcome.Replace('__DANGER__', "$($palette['danger'])")
        $welcome = $welcome.Replace('__HIGHLIGHT__', "$($palette['highlight'])")
        $welcome = $welcome.Replace('__MUTED__', "$($palette['muted'])")
        $welcome = $welcome.Replace('__FORTUNE__', $(if ($hasFortune) { $fortune } else { '' }))
        $welcome = $welcome.Replace(
            '__HARDWARE__',
            $(if ($hasHardware) { $hardware.Replace('__HW_PATH__', $hardwarePath.Replace("'", "''")) } else { '' }))
        $code.Add('# --- welcome ---')
        foreach ($line in ($welcome -split "`r?`n")) { $code.Add($line) }
        $code.Add('')
    }

    # ---- 工具版本行（仅生成期记录，供诊断；开窗不探测） ----
    $toolLines = @(
        (Get-ArtifactToolLine -Name 'oh-my-posh')
        (Get-ArtifactToolLine -Name 'starship')
        (Get-ArtifactToolLine -Name 'zoxide')
        (Get-ArtifactToolLine -Name 'bat')
    )
    foreach ($toolName in @('oh-my-posh', 'zoxide')) {
        $cmd = Get-Command $toolName -CommandType Application -ErrorAction Ignore
        if ($cmd) { $inputPaths.Add($cmd.Source) }
    }

    # ---- 组装：指纹头 + # code 终止行 + 产物内容 ----
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('# TerminalConfig profile artifact v1')
    $lines.Add("# repo`t$RepoRoot")
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($path in $inputPaths) {
        if (-not $path) { continue }
        if (-not $seen.Add($path)) { continue }
        $lines.Add((Get-ArtifactFileLine -Path $path))
    }
    foreach ($toolLine in $toolLines) { $lines.Add($toolLine) }
    $lines.Add('# code')
    foreach ($line in $code) { $lines.Add($line) }

    $content = ($lines -join "`n") + "`n"
    $artifactPath = Join-Path $CacheDir 'profile.generated.ps1'
    $written = $false
    $existing = $null
    if (Test-Path -LiteralPath $artifactPath) {
        try { $existing = [System.IO.File]::ReadAllText($artifactPath) } catch { $existing = $null }
    }
    if ($existing -cne $content) {
        Write-ArtifactFile -Path $artifactPath -Content $content
        $written = $true
    }

    return [pscustomobject]@{
        Path    = $artifactPath
        Written = $written
        Bytes   = $content.Length
    }
}


$manifest = Get-ProfileManifest -ManifestPath $manifestPath -HelpPath $helpPath
$selection = Get-ProfileLocalSelection -Path $localPath

$stale = @()
if ($Target -in @('All', 'Bash')) {
    $bashOutputDir = if ($BashOutputDir) { $BashOutputDir } else { Join-Path $repoRoot 'Bash\lib' }
    $artifacts = [ordered]@{
        (Join-Path $bashOutputDir '00-colors.sh') = (New-ErgeBashColors)
        (Join-Path $bashOutputDir '05-groups.sh') = (New-GroupsArtifact -Manifest $manifest -Selection $selection)
    }

    foreach ($path in $artifacts.Keys) {
        $expected = $artifacts[$path].TrimEnd() + "`n"
        $actual = if (Test-Path -LiteralPath $path) { (Get-Content -LiteralPath $path -Raw -Encoding UTF8) } else { $null }
        if ($actual -ceq $expected) { continue }

        $stale += $path
        if (-not $Check) {
            [System.IO.File]::WriteAllText($path, $expected, [System.Text.UTF8Encoding]::new($false))
        }
    }
}

if ($Check) {
    if ($stale.Count -eq 0) {
        Write-Output 'OK 生成物与真源一致'
        exit 0
    }
    foreach ($path in $stale) { Write-Output "STALE $path" }
    Write-Output ("SUMMARY stale={0}（重跑 pwsh -NoProfile -File tools/profile/New-ProfileArtifact.ps1 重新生成）" -f $stale.Count)
    exit 1
}

foreach ($path in $stale) { Write-Output "WROTE $path" }

if ($Target -in @('All', 'PowerShell')) {
    if (-not $CacheDir) {
        $CacheDir = if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'TerminalConfig\cache' } else { Join-Path $HOME '.cache/terminalconfig' }
    }
    $result = New-PwshArtifact -Manifest $manifest -Selection $selection -RepoRoot $repoRoot `
        -CacheDir $CacheDir -ManifestPath $manifestPath -HelpPath $helpPath -LocalPath $localPath
    if ($result.Written) { Write-Output ("WROTE {0}" -f $result.Path) }
    else { Write-Output ("OK {0}" -f $result.Path) }
}
elseif ($stale.Count -eq 0) {
    Write-Output 'OK 生成物已是最新'
}
