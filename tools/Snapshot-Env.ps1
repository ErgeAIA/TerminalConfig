#Requires -Version 7.0
<#
.SYNOPSIS
  采集终端配置的「有效状态」快照，输出键序固定的 JSON，用于重构前后的等价比对。

.DESCRIPTION
  只读：不写宿主文件、不改 live 链接、不装依赖、不联网。
  采集对象是解释器自己的枚举结果（PSReadLine 键位表、别名、函数、模块、预测子系统、
  命令探测、Logo 渲染），而非源码文本。

  可复现性约束（沿用 config-preview.html 的教训）：
  - 快照内不含采集时间戳、不含欢迎屏随机卦象、不含实时 git status、不含窗口宽度缩进。
  - 机器相关绝对路径统一 token 化为 %USERPROFILE% / %REPO% / %LOCALAPPDATA% / %APPDATA%。
  - 启动耗时属于采样噪声，单独位于 startup 段，比对脚本默认忽略。

  已知采集盲区（务必看 tests/snapshots/README.md）：
  - 输出重定向时 PSReadLine 拒绝启用预测，PredictionSource 会退化为 None；
    快照用 capture.outputRedirected 标记该降级，不冒充真实窗口状态。
  - WezTerm 未安装的机器只能记 available:false。

.PARAMETER OutFile
  JSON 输出路径。默认按变体落在 tests/snapshots/pwsh-<bare|profile>.json。

.PARAMETER ProfilePath
  被采集的 profile。默认仓库内 PowerShell/Microsoft.PowerShell_profile.ps1（不必已部署）。

.PARAMETER Bare
  不 dot-source profile，采集裸解释器状态。与默认快照的差集即「profile 实际贡献」。

.PARAMETER IncludeBash
  额外以 Git Bash 登录交互 shell 采集 Bash 侧状态（调用 tools/snapshot-env.sh）。

.PARAMETER SkipStartup
  跳过多轮启动耗时采样。

.PARAMETER StartupRuns
  启动耗时采样轮数，默认 20。

.EXAMPLE
  pwsh -NoProfile -File tools/Snapshot-Env.ps1 -IncludeBash
  pwsh -NoProfile -File tools/Snapshot-Env.ps1 -Bare -SkipStartup
#>
[CmdletBinding()]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidGlobalVars', '', Justification = 'Clear-Host 垫片是全局函数，计数变量必须挂在 global 作用域才能被脚本读回')]
param(
    [string]$OutFile,
    [string]$ProfilePath,
    [switch]$Bare,
    [switch]$IncludeBash,
    [switch]$SkipStartup,
    [int]$StartupRuns = 20
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (-not $ProfilePath) { $ProfilePath = Join-Path $repoRoot 'PowerShell\Microsoft.PowerShell_profile.ps1' }
$variant = if ($Bare) { 'bare' } else { 'profile' }
if (-not $OutFile) { $OutFile = Join-Path $repoRoot ('tests\snapshots\pwsh-{0}.json' -f $variant) }

# ---------------------------------------------------------------- 路径 token 化
$script:TokenMap = [ordered]@{}
foreach ($pair in @(
        @{ Token = '%REPO%'; Value = $repoRoot },
        @{ Token = '%USERPROFILE%'; Value = $env:USERPROFILE },
        @{ Token = '%LOCALAPPDATA%'; Value = $env:LOCALAPPDATA },
        @{ Token = '%APPDATA%'; Value = $env:APPDATA },
        @{ Token = '%ProgramFiles%'; Value = $env:ProgramFiles }
    )) {
    if ($pair.Value) { $script:TokenMap[$pair.Token] = $pair.Value }
}

function ConvertTo-NormalizedValue {
    param($Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [string]) {
        $s = $Value
        # 长前缀优先，避免 %APPDATA% 被 %LOCALAPPDATA% 抢先替换
        foreach ($token in @('%LOCALAPPDATA%', '%APPDATA%', '%USERPROFILE%', '%ProgramFiles%', '%REPO%')) {
            if ($script:TokenMap.Contains($token)) {
                $s = $s.Replace($script:TokenMap[$token], $token)
                $s = $s.Replace($script:TokenMap[$token].Replace('\', '/'), $token)
            }
        }
        return ($s -replace '\s+$', '')
    }
    if ($Value -is [System.Collections.IDictionary]) {
        $out = [ordered]@{}
        foreach ($k in $Value.Keys) { $out[$k] = ConvertTo-NormalizedValue $Value[$k] }
        return $out
    }
    if ($Value -is [System.Collections.IEnumerable]) {
        $list = foreach ($item in $Value) {
            if ($item -is [System.Collections.IEnumerable] -and $item -isnot [string] -and $item -isnot [System.Collections.IDictionary]) {
                , (ConvertTo-NormalizedValue $item)
            }
            else {
                ConvertTo-NormalizedValue $item
            }
        }
        return , @($list)
    }
    if ($Value -is [string] -or $Value -is [int] -or $Value -is [long] -or $Value -is [double] -or $Value -is [bool]) {
        return $Value
    }
    # 未知对象（Type、CmdletInfo 等）一律转字符串：直接交给 ConvertTo-Json 会因引用链过深而截断
    return "$Value"
}

function Get-Sorted {
    param($Items, [string]$Key)
    # 直接对 OrderedDictionary 元素调用 Sort-Object -Property 会抛 ArgumentException（实测），
    # 故先投影成普通对象再排序；键均为 ASCII，结果稳定。
    $pairs = foreach ($item in $Items) {
        [pscustomobject]@{ sortKey = "$($item[$Key])"; value = $item }
    }
    return , @($pairs | Sort-Object -Property sortKey | ForEach-Object { $_.value })
}

# ---------------------------------------------------------------- 各采集段
function Get-PsReadLineSnapshot {
    $section = [ordered]@{ available = $false }
    $opt = Get-PSReadLineOption -ErrorAction Ignore
    if (-not $opt) { return $section }
    $section.available = $true
    $section.options = [ordered]@{
        editMode               = $opt.EditMode.ToString()
        predictionSource       = $opt.PredictionSource.ToString()
        predictionViewStyle    = $opt.PredictionViewStyle.ToString()
        bellStyle              = $opt.BellStyle.ToString()
        historySaveStyle       = $opt.HistorySaveStyle.ToString()
        maximumHistoryCount    = $opt.MaximumHistoryCount
        historyNoDuplicates    = [bool]$opt.HistoryNoDuplicates
        historySearchCaseSensitive = [bool]$opt.HistorySearchCaseSensitive
        completionQueryItems   = $opt.CompletionQueryItems
    }
    $section.historyFile = ConvertTo-NormalizedValue $opt.HistorySavePath

    $bound = Get-PSReadLineKeyHandler -Bound -ErrorAction Ignore | ForEach-Object {
        [ordered]@{ key = $_.Key; function = $_.Function; description = $_.Description }
    }
    $section.bound = Get-Sorted @($bound) 'key'
    $section.unbound = @(Get-PSReadLineKeyHandler -Unbound -ErrorAction Ignore |
            ForEach-Object { $_.Key } | Sort-Object)
    $section.boundCount = $section.bound.Count
    return $section
}

function Get-AliasSnapshot {
    return Get-Sorted @(Get-Alias -ErrorAction Ignore | ForEach-Object {
            [ordered]@{ name = $_.Name; definition = $_.Definition; scope = $_.Options.ToString() }
        }) 'name'
}

function Get-FunctionSnapshot {
    # 只收全局（非模块）函数：1100+ 个模块函数只是「可自动加载」的库存，不是 profile 的实际贡献
    $items = Get-Command -CommandType Function -ErrorAction Ignore |
        Where-Object { -not $_.ModuleName -and $_.Name -notin $script:ToolFunctionNames } |
        ForEach-Object {
        [ordered]@{ name = $_.Name }
    }
    return Get-Sorted @($items) 'name'
}

function Get-ModuleSnapshot {
    return Get-Sorted @(Get-Module -ErrorAction Ignore | ForEach-Object {
            [ordered]@{ name = $_.Name; version = $_.Version.ToString() }
        }) 'name'
}

function Get-SubsystemSnapshot {
    if (-not (Get-Command Get-PSSubsystem -ErrorAction Ignore)) { return @() }
    $items = foreach ($subsystem in (Get-PSSubsystem -ErrorAction Ignore)) {
        foreach ($impl in @($subsystem.Implementations)) {
            [ordered]@{
                kind         = $subsystem.Kind.ToString()
                name         = $impl.Name
                implementation = "$($impl.ImplementationType)"
            }
        }
    }
    return Get-Sorted @($items) 'name'
}

function Get-CommandProbeSnapshot {
    $probes = [ordered]@{
        'pwsh'       = @('--version')
        'oh-my-posh' = @('--version')
        'zoxide'     = @('--version')
        'bat'        = @('--version')
        'fzf'        = @('--version')
        'nvidia-smi' = @('--query-gpu=driver_version', '--format=csv,noheader')
        'wezterm'    = @('--version')
        'jq'         = @('--version')
        'uv'         = @('--version')
        'pnpm'       = @('--version')
        'npm'        = @('--version')
        'python'     = @('--version')
        'ollama'     = @('--version')
        'wsl'        = @('--version')
        'openclaw'   = @('--version')
        'git'        = @('--version')
    }
    $result = [ordered]@{}
    foreach ($name in $probes.Keys) {
        $cmd = Get-Command $name -CommandType Application -ErrorAction Ignore
        if (-not $cmd) {
            $result[$name] = [ordered]@{ present = $false }
            continue
        }
        $exe = @($cmd.Source)[0]
        $version = ''
        try {
            $raw = & $exe @($probes[$name]) 2>$null | Where-Object { $_ -and "$_".Trim() } | Select-Object -First 1
            if ($raw) { $version = ("$raw".Trim() -split "`n")[0].Trim() }
        }
        catch { $version = '' }
        $result[$name] = [ordered]@{
            present = $true
            path    = ConvertTo-NormalizedValue $exe
            version = $version
        }
    }
    return $result
}

function Get-UiSnapshot {
    $ui = [ordered]@{
        logoLines          = @()
        welcomeRendered    = $false
        promptFunctionFrom = ''
        poshTheme          = ConvertTo-NormalizedValue $env:POSH_THEME
    }
    # 兼容两个世代：分组化前的 Show-ErgeAiaLogo、分组化后的 Write-ErgeLogo
    $logoCommand = @('Show-ErgeAiaLogo', 'Write-ErgeLogo') |
        Where-Object { Get-Command $_ -ErrorAction Ignore } |
        Select-Object -First 1
    if ($logoCommand) {
        try {
            # Write-Host 走信息流（6）：InformationRecord 本身 ToString() 为空，
            # 正文在 MessageData.Message 里（实测，不能用 "$_"）。
            # 只留方块字行，并去掉随窗口宽度变化的缩进。
            $lines = & $logoCommand 6>&1 | ForEach-Object {
                $text = if ($_.PSObject.Properties['MessageData'] -and $_.MessageData.PSObject.Properties['Message']) {
                    "$($_.MessageData.Message)"
                }
                else { "$_" }
                $text.Trim()
            } | Where-Object { $_ -match '[\u2588]' }
            $ui.logoLines = @($lines)
        }
        catch { $ui.logoLines = @() }
    }
    # 欢迎屏是否真被调用过：由采集期 Clear-Host 垫片的调用计数推断，
    # 不重新执行（重跑会再打一遍随机卦象，且无控制台时必失败）
    $ui.welcomeRendered = ([int]$global:__snapshotClearHostCalls -gt 0)
    $prompt = Get-Command prompt -ErrorAction Ignore
    if ($prompt) { $ui.promptFunctionFrom = $(if ($prompt.ModuleName) { $prompt.ModuleName } else { 'global' }) }
    return $ui
}

function Get-EventSnapshot {
    $items = foreach ($subscriber in (Get-EventSubscriber -ErrorAction Ignore)) {
        [ordered]@{ sourceIdentifier = $subscriber.SourceIdentifier }
    }
    if (-not $items) { return , @() }
    return Get-Sorted $items 'sourceIdentifier'
}

function Get-StartupSample {
    param([string]$Shell, [string[]]$Arguments, [int]$Runs)
    $times = @()
    foreach ($i in 1..$Runs) {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        try { & $Shell @Arguments *> $null }
        catch { Write-Verbose "startup sample failed: $($_.Exception.Message)" }
        $sw.Stop()
        $times += [math]::Round($sw.Elapsed.TotalMilliseconds, 1)
    }
    $sorted = @($times | Sort-Object)
    $p = { param($q) $sorted[[math]::Min($sorted.Count - 1, [math]::Floor($q * $sorted.Count))] }
    return [ordered]@{
        runs   = $Runs
        min    = $sorted[0]
        p50    = & $p 0.5
        p90    = & $p 0.9
        max    = $sorted[-1]
        method = 'wall-clock: 每轮独立启动一次子进程，计入进程创建开销；pwshProfile 含采集期垫片'
    }
}

function Resolve-GitBash {
    $candidates = @(
        'C:\Program Files\Git\bin\bash.exe',
        'C:\Program Files\Git\usr\bin\bash.exe'
    )
    $git = Get-Command git -CommandType Application -ErrorAction Ignore
    if ($git) {
        $candidates += (Join-Path (Split-Path (Split-Path $git.Source)) 'bin\bash.exe')
        $candidates += (Join-Path (Split-Path (Split-Path (Split-Path $git.Source))) 'bin\bash.exe')
    }
    foreach ($c in $candidates) { if (Test-Path $c) { return $c } }
    return $null
}

function Get-BashSnapshot {
    $bash = Resolve-GitBash
    if (-not $bash) { return [ordered]@{ available = $false; reason = 'Git Bash 未找到（PowerShell 中的 bash 可能解析到 WSL，按经验 T5 不采用）' } }

    $script = Join-Path $repoRoot 'tools\snapshot-env.sh'
    if (-not (Test-Path $script)) { return [ordered]@{ available = $false; reason = 'tools/snapshot-env.sh 缺失' } }

    $raw = & $bash '--login' '-i' $script 2>$null
    $lines = @($raw | ForEach-Object { "$_" })
    $begin = [array]::IndexOf($lines, '@@BEGIN@@')
    $end = [array]::IndexOf($lines, '@@END@@')
    if ($begin -lt 0 -or $end -lt $begin) {
        return [ordered]@{ available = $false; reason = '未取到 @@BEGIN@@/@@END@@ 标记段，交互式 shell 可能未加载 .bashrc' }
    }
    $body = $lines[($begin + 1)..($end - 1)]

    # 用普通数组而非 List[object]：List 元素为 OrderedDictionary 时，@($list) 的参数绑定
    # 会抛 "Argument types do not match"（实测），改成数组累加即可绕开
    $bindings = @()
    $aliases = @()
    $completions = @()
    $functions = @()
    $setOptions = @()
    $pathEntries = @()
    $commands = [ordered]@{}
    $types = [ordered]@{}
    $vars = [ordered]@{}

    foreach ($line in $body) {
        if (-not $line) { continue }
        $parts = $line -split "`t", 3
        if ($parts.Count -lt 3) { continue }
        $section, $key, $value = $parts
        switch ($section) {
            'binding' { $bindings += [ordered]@{ key = $key; function = $value } }
            'alias' { $aliases += [ordered]@{ name = $key; definition = $value } }
            'complete' { $completions += [ordered]@{ command = $key; spec = $value } }
            'function' { $functions += [ordered]@{ name = $key } }
            'setopt' { $setOptions += [ordered]@{ name = $key; state = $value } }
            'envpath' { $pathEntries += [ordered]@{ index = [int]$key; entry = $value } }
            'command' {
                # key 形如 "<命令>.<字段>"，避免在 TSV 里嵌套分隔符
                $dot = $key.LastIndexOf('.')
                if ($dot -gt 0) {
                    $cname = $key.Substring(0, $dot)
                    $field = $key.Substring($dot + 1)
                    if (-not $commands.Contains($cname)) { $commands[$cname] = [ordered]@{} }
                    $commands[$cname][$field] = $value
                }
            }
            'type' { $types[$key] = $value }
            'var' { $vars[$key] = $value }
            default { }
        }
    }

    $sortedPath = foreach ($pair in $pathEntries) { [pscustomobject]@{ sortKey = [int]$pair['index']; value = $pair } }
    $orderedPath = @($sortedPath | Sort-Object -Property sortKey | ForEach-Object { $_.value })

    $result = [ordered]@{
        available   = $true
        executable  = ConvertTo-NormalizedValue $bash
        bindings    = Get-Sorted $bindings 'key'
        aliases     = Get-Sorted $aliases 'name'
        completions = Get-Sorted $completions 'command'
        functions   = Get-Sorted $functions 'name'
        setOptions  = Get-Sorted $setOptions 'name'
        pathEntries = $orderedPath
        commands    = $commands
        types       = $types
        vars        = $vars
    }
    return $result
}

# ---------------------------------------------------------------- 组装
$captured = [ordered]@{}
$global:__snapshotClearHostCalls = 0
# 采集脚本自身的函数必须排除，否则它们会作为「配置贡献」混进函数清单
$script:ToolFunctionNames = @(Get-ChildItem function: -ErrorAction Ignore | Where-Object {
        $_.ScriptBlock.File -eq $PSCommandPath
    } | ForEach-Object { $_.Name })

$captured.meta = [ordered]@{
    schemaVersion = 1
    kind          = 'terminal-config-env-snapshot'
    variant       = $variant
    pwshVersion   = $PSVersionTable.PSVersion.ToString()
    psEdition     = $PSVersionTable.PSEdition
    psReadLine    = $(if ((Get-Module -ListAvailable PSReadLine | Select-Object -First 1)) {
            (Get-Module -ListAvailable PSReadLine | Sort-Object Version -Descending | Select-Object -First 1).Version.ToString()
        } else { '' })
    hostName      = $Host.Name
    osVersion     = [System.Environment]::OSVersion.VersionString
    profilePath   = ConvertTo-NormalizedValue $ProfilePath
    profileGiven  = (-not $Bare)
}

$captured.capture = [ordered]@{
    outputRedirected = [Console]::IsOutputRedirected
    notes            = @()
}

$captured.profile = [ordered]@{ loaded = $false; loadErrorCount = 0; loadFailure = $null; strictMode = '' }
if (-not $Bare) {
    # StrictMode 会传染进 dot-source 的 profile，把它自己写法的 (…).Count 判成错误。
    # 采集阶段临时关掉，恢复后照旧。
    $captured.profile.strictMode = 'Latest'  # 本脚本顶部设定；PowerShell 无 Get-StrictMode 可读回
    Set-StrictMode -Off
    # profile 是按「非终止错误也不该打断」写的；采集时若沿用 Stop，
    # 一条环境相关的终止错误（如重定向下无法启用预测）会截断后半段配置。
    $ErrorActionPreference = 'Continue'

    # 采样环境是管道，PSReadLine 在重定向下会拒绝启用预测并抛终止错误，把 profile 后半段
    # （Logo、欢迎屏、懒加载函数、zoxide 补全）全部截断。这里只做一件事：让
    # Set-PSReadLineOption 失败时去掉 -PredictionSource 重试，使其余参数照常生效。
    # 这不是修配置，是采集期垫片，已记录在 capture.shim，判定等价性时必须带上这个前提。
    $captured.capture.shim = @(
        'Set-PSReadLineOption: 失败时去除 -PredictionSource 重试（仅采集期）',
        'Clear-Host: 置空（管道宿主里 RawUI CursorPosition 会抛句柄无效，会让 profile 中断在欢迎屏）'
    )
    # 先把 cmdlet 加载进来：函数一旦与 cmdlet 同名，Get-Command -CommandType Cmdlet 就查不到它
    Import-Module PSReadLine -ErrorAction Ignore
    function global:Set-PSReadLineOption {
        $cmdlet = Get-Command -Name Set-PSReadLineOption -CommandType Cmdlet -ErrorAction Stop
        try { return (& $cmdlet @args) }
        catch {
            $filtered = @()
            $skipNext = $false
            foreach ($token in $args) {
                if ($skipNext) { $skipNext = $false; continue }
                if ("$token" -eq '-PredictionSource') { $skipNext = $true; continue }
                $filtered += $token
            }
            return (& $cmdlet @filtered)
        }
    }

    # 欢迎屏的 Clear-Host 在无真实控制台时会抛终止错误，把其后的 oh-my-posh / zoxide
    # 初始化一起截断；采集期同样置空并记录。
    function global:Clear-Host { $global:__snapshotClearHostCalls = 1 + [int]$global:__snapshotClearHostCalls }

    $Error.Clear()
    try {
        . $ProfilePath
        $captured.profile.loaded = $true
    }
    catch {
        $captured.profile.loadFailure = ConvertTo-NormalizedValue $_.Exception.Message
    }
    $captured.profile.loadErrorCount = $Error.Count
    Remove-Item function:\Set-PSReadLineOption -ErrorAction Ignore
    Remove-Item function:\Clear-Host -ErrorAction Ignore
    $ErrorActionPreference = 'Stop'
    Set-StrictMode -Version Latest
    if ($captured.profile.loadErrorCount -gt 0) {
        $captured.capture.notes += "profile-load-nonterm-errors: $($captured.profile.loadErrorCount) 条，采样环境相关，不视为配置缺陷" 
    }
}

$captured.psreadline = Get-PsReadLineSnapshot
$captured.aliases = Get-AliasSnapshot
$captured.functions = Get-FunctionSnapshot
$captured.modules = Get-ModuleSnapshot
$captured.subsystems = Get-SubsystemSnapshot
$captured.events = Get-EventSnapshot
$captured.commands = Get-CommandProbeSnapshot
$captured.ui = Get-UiSnapshot
$captured.env = [ordered]@{
    pathEntries = @($env:Path -split ';' | Where-Object { $_ } | ForEach-Object { ConvertTo-NormalizedValue $_ })
}

# 结构性降级标记：不做字符串匹配（本地化文本不可靠），只看状态组合
if ($captured.capture.outputRedirected -and $captured.psreadline.available -and
    $captured.psreadline.options.predictionSource -eq 'None') {
    $captured.capture.notes += 'prediction-disabled-under-output-redirection: 真实窗口的 PredictionSource 未被采集，需人工确认'
}

if ($IncludeBash) { $captured.bash = Get-BashSnapshot }

if (-not $SkipStartup) {
    # 子进程里同样先注入采集期垫片：否则重定向会让 profile 在预测那行提前中断，
    # 测出来的是「半段 profile」的耗时，会系统性低估。
    $escapedProfile = $ProfilePath.Replace("'", "''")
    $profileArg = "function global:Set-PSReadLineOption {}; function global:Clear-Host {}; . '$escapedProfile'"
    $startup = [ordered]@{
        pwshBare    = Get-StartupSample -Shell 'pwsh' -Arguments @('-NoProfile', '-Command', 'exit') -Runs $StartupRuns
        pwshProfile = Get-StartupSample -Shell 'pwsh' -Arguments @('-NoProfile', '-Command', $profileArg) -Runs $StartupRuns
    }
    $bashExe = Resolve-GitBash
    if ($IncludeBash -and $bashExe) {
        $startup.bashLogin = Get-StartupSample -Shell $bashExe -Arguments @('--login', '-i', '-c', 'exit') -Runs $StartupRuns
    }
    $captured.startup = $startup
}

$final = ConvertTo-NormalizedValue $captured

$dir = Split-Path $OutFile -Parent
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
$json = $final | ConvertTo-Json -Depth 40
[System.IO.File]::WriteAllText($OutFile, $json + "`n", [System.Text.UTF8Encoding]::new($false))

# 控制台只打 ASCII 摘要，避免 GBK 控制台把中文搞乱；内容以文件为准
Write-Output ("OK snapshot variant={0} bound={1} aliases={2} functions={3} modules={4} subsys={5} bash={6}" -f `
        $variant,
        $captured.psreadline.boundCount,
        $captured.aliases.Count,
        $captured.functions.Count,
        $captured.modules.Count,
        $captured.subsystems.Count,
        $(if ($captured.Contains('bash') -and $captured.bash.available) { 'yes' } else { 'no' }))
Write-Output ("-> {0}" -f $OutFile)
