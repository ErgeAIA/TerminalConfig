#Requires -Version 7.0
<#
.SYNOPSIS
  配置分组清单的校验器（设计见 docs/design/profile-groups.md 第 3 节）。
.DESCRIPTION
  manifest 是加载器的唯一输入，写错必须在校验阶段暴露，而不是运行时静默降级。
  校验四类：schema / naming / referential / conflict。
#>
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:Kinds = @('keybinding', 'alias', 'function', 'help', 'brand', 'welcome', 'prompt', 'integration')
$script:Shells = @('pwsh', 'bash', 'wezterm')
$script:Loads = @('eager', 'lazy', 'onidle')
$script:ItemTypes = @('psreadline', 'alias', 'function', 'poshTheme', 'starshipTheme', 'zoxide', 'zoxidePredictor', 'psfzf', 'predictorModule', 'logo', 'welcome', 'help', 'bashAlias', 'bashComplete')

function Add-Issue {
    param([System.Collections.Generic.List[object]]$Bag, [string]$Category, [string]$GroupId, [string]$Message)
    $Bag.Add([pscustomobject]@{
            Category = $Category
            GroupId  = $GroupId
            Message  = $Message
        })
}

function Get-ProfileManifest {
    <#
    .SYNOPSIS
        合并两个分组真源（groups.json + help.json）为一个 manifest 对象。
    .DESCRIPTION
        help 组拆到独立文件后，加载器与生成器仍需要一个统一的 groups 数组：
        enabled/loaded/skipped 判定、requires 语义与排序都不变。
        任一文件缺失时按「只有另一份」处理；两份都不存在时抛错。
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ManifestPath,
        [string]$HelpPath
    )

    $paths = @($ManifestPath)
    if ($HelpPath) { $paths += $HelpPath }
    $existing = @($paths | Where-Object { $_ -and (Test-Path -LiteralPath $_) })
    if ($existing.Count -eq 0) { throw "分组清单不存在：$($paths -join ', ')" }

    $groups = New-Object System.Collections.Generic.List[object]
    foreach ($path in $existing) {
        $doc = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($group in @($doc.groups)) { $groups.Add($group) }
    }
    return [pscustomobject]@{
        schemaVersion = 1
        groups        = $groups.ToArray()
    }
}

function Test-GroupManifest {
    <#
    .SYNOPSIS
        校验 manifest，返回问题列表（空数组表示通过）。
    .PARAMETER HelpPath
        可选的第二份清单（tools/profile/help.json）。给了就与 ManifestPath 合并校验：
        组 id 跨文件唯一；help[].command 只在同一文件内查重，且 help.update（聚合入口）
        不参与查重——它有意复用其它分类里的命令。
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)][string]$ManifestPath,
        [Parameter(Mandatory)][string]$DepsPath,
        [string]$HelpPath
    )

    $issues = New-Object System.Collections.Generic.List[object]

    if (-not (Test-Path -LiteralPath $ManifestPath)) { throw "manifest 不存在：$ManifestPath" }
    if (-not (Test-Path -LiteralPath $DepsPath)) { throw "依赖清单不存在：$DepsPath" }
    if ($HelpPath -and -not (Test-Path -LiteralPath $HelpPath)) { throw "help manifest 不存在：$HelpPath" }

    $documents = New-Object System.Collections.Generic.List[object]
    $documents.Add([pscustomobject]@{
            Name = (Split-Path $ManifestPath -Leaf)
            Doc  = (Get-Content -LiteralPath $ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json)
        })
    if ($HelpPath) {
        $documents.Add([pscustomobject]@{
                Name = (Split-Path $HelpPath -Leaf)
                Doc  = (Get-Content -LiteralPath $HelpPath -Raw -Encoding UTF8 | ConvertFrom-Json)
            })
    }
    $deps = Get-Content -LiteralPath $DepsPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $depIds = @($deps.dependencies | ForEach-Object { $_.id })

    # ---- schema（逐个文件） ----
    $groups = New-Object System.Collections.Generic.List[object]
    foreach ($document in $documents) {
        $manifest = $document.Doc
        if (-not $manifest.PSObject.Properties['schemaVersion']) {
            Add-Issue $issues 'schema' '' "$($document.Name) 缺少 schemaVersion"
        }
        elseif ([int]$manifest.schemaVersion -ne 1) {
            Add-Issue $issues 'schema' '' "$($document.Name) schemaVersion 应为 1，实际 $($manifest.schemaVersion)"
        }
        if (-not $manifest.PSObject.Properties['groups']) {
            Add-Issue $issues 'schema' '' "$($document.Name) 缺少 groups 数组"
            continue
        }
        foreach ($group in @($manifest.groups)) { $groups.Add($group) }
    }
    if ($groups.Count -eq 0) { Add-Issue $issues 'schema' '' 'groups 为空' }

    # help[] 命令在同一文件内不得重复（切分错误）；help.update 是跨分类的聚合入口，
    # 与具体分类重复属有意复用（如 pnpm self-update），跳过该组的查重。
    foreach ($document in $documents) {
        if (-not $document.Doc.PSObject.Properties['groups']) { continue }
        $seenFileHelp = @{}
        foreach ($group in @($document.Doc.groups)) {
            if (-not $group.PSObject.Properties['help']) { continue }
            $gid = if ($group.PSObject.Properties['id']) { "$($group.id)" } else { '<无 id>' }
            if ($gid -eq 'help.update') { continue }
            foreach ($entry in @($group.help)) {
                if (-not $entry.PSObject.Properties['command']) { continue }
                $cmd = "$($entry.command)"
                if ($seenFileHelp.ContainsKey($cmd)) {
                    Add-Issue $issues 'conflict' $gid "帮助命令重复：$cmd（已被组 $($seenFileHelp[$cmd]) 占用，说明分组切分错了）"
                }
                else {
                    $seenFileHelp[$cmd] = $gid
                }
            }
        }
    }

    $seenIds = @{}
    $seenChords = @{}

    foreach ($group in $groups) {
        $gid = if ($group.PSObject.Properties['id']) { "$($group.id)" } else { '<无 id>' }

        # id
        if (-not $group.PSObject.Properties['id']) {
            Add-Issue $issues 'schema' $gid '缺少 id'
        }
        elseif ("$($group.id)" -notmatch '^[a-z][a-z0-9]*(\.[a-z][a-z0-9-]*)+$') {
            Add-Issue $issues 'naming' $gid "id 格式非法（应为 <域>.<能力>，全小写点分）：$($group.id)"
        }
        elseif ($seenIds.ContainsKey("$($group.id)")) {
            Add-Issue $issues 'naming' $gid "id 重复：$($group.id)"
        }
        else {
            $seenIds["$($group.id)"] = $true
        }

        # title / kind / shells / load / default
        if (-not $group.PSObject.Properties['title'] -or -not "$($group.title)".Trim()) {
            Add-Issue $issues 'schema' $gid '缺少 title'
        }
        if (-not $group.PSObject.Properties['kind'] -or "$($group.kind)" -notin $script:Kinds) {
            Add-Issue $issues 'schema' $gid "kind 非法：$($group.kind)（允许：$($script:Kinds -join '/')）"
        }
        if (-not $group.PSObject.Properties['shells'] -or @($group.shells).Count -eq 0) {
            Add-Issue $issues 'schema' $gid '缺少 shells'
        }
        else {
            foreach ($shell in @($group.shells)) {
                if ("$shell" -notin $script:Shells) {
                    Add-Issue $issues 'schema' $gid "shells 含未知值：$shell"
                }
            }
        }
        if ($group.PSObject.Properties['load'] -and "$($group.load)" -notin $script:Loads) {
            Add-Issue $issues 'schema' $gid "load 非法：$($group.load)"
        }
        if (-not $group.PSObject.Properties['default']) {
            Add-Issue $issues 'schema' $gid '缺少 default（必须显式声明，避免默认值靠猜）'
        }
        if ($group.PSObject.Properties['exclusiveGroup']) {
            $exclusiveRaw = $group.exclusiveGroup
            if ($exclusiveRaw -isnot [string] -or -not $exclusiveRaw.Trim()) {
                Add-Issue $issues 'schema' $gid 'exclusiveGroup 必须是非空字符串'
            }
        }

        # requires
        $requires = @()
        if ($group.PSObject.Properties['requires']) { $requires = @($group.requires) }
        foreach ($req in $requires) {
            if ("$req" -notin $depIds) {
                Add-Issue $issues 'referential' $gid "requires 指向不存在的依赖：$req（否则「自动跳过」永不触发）"
            }
        }
        if ($group.PSObject.Properties['default'] -and -not [bool]$group.default -and $requires.Count -eq 0) {
            if (-not $group.PSObject.Properties['defaultOffReason'] -or -not "$($group.defaultOffReason)".Trim()) {
                Add-Issue $issues 'schema' $gid 'default=false 的组必须给 defaultOffReason（防止随手关掉用户没要的东西）'
            }
        }

        # items
        $items = @()
        if ($group.PSObject.Properties['items']) { $items = @($group.items) }
        # help 组的内容在 help[] 里，items 为空是合法的
        $helpEntries = @()
        if ($group.PSObject.Properties['help']) { $helpEntries = @($group.help) }
        if ($items.Count -eq 0 -and "$($group.kind)" -ne 'prompt') {
            if ($helpEntries.Count -eq 0) {
                Add-Issue $issues 'schema' $gid 'items 与 help 同时为空（prompt 组除外）'
            }
        }
        foreach ($item in $items) {
            if (-not $item.PSObject.Properties['type'] -or "$($item.type)" -notin $script:ItemTypes) {
                Add-Issue $issues 'schema' $gid "item.type 非法：$($item.type)"
                continue
            }
            if ("$($item.type)" -eq 'psreadline') {
                foreach ($field in @('chord', 'function')) {
                    if (-not $item.PSObject.Properties[$field] -or -not "$($item.$field)".Trim()) {
                        Add-Issue $issues 'schema' $gid "psreadline item 缺少 $field"
                    }
                }
                # 键位冲突：同一 shell 内一个 chord 只能属于一组
                foreach ($shell in @($group.shells)) {
                    $key = "$shell|$($item.chord)"
                    if ($seenChords.ContainsKey($key)) {
                        Add-Issue $issues 'conflict' $gid "键位冲突：$shell 的 $($item.chord) 已被组 $($seenChords[$key]) 占用"
                    }
                    else {
                        $seenChords[$key] = $gid
                    }
                }
            }
            if ("$($item.type)" -eq 'alias') {
                foreach ($field in @('name', 'definition')) {
                    if (-not $item.PSObject.Properties[$field] -or -not "$($item.$field)".Trim()) {
                        Add-Issue $issues 'schema' $gid "alias item 缺少 $field"
                    }
                }
            }
            if ("$($item.type)" -eq 'function') {
                if (-not $item.PSObject.Properties['name'] -or -not "$($item.name)".Trim()) {
                    Add-Issue $issues 'schema' $gid 'function item 缺少 name'
                }
            }
            if ("$($item.type)" -eq 'starshipTheme') {
                if (-not $item.PSObject.Properties['config'] -or -not "$($item.config)".Trim()) {
                    Add-Issue $issues 'schema' $gid 'starshipTheme item 缺少 config'
                }
            }
            if ("$($item.type)" -eq 'help') {
                foreach ($field in @('command', 'desc')) {
                    if (-not $item.PSObject.Properties[$field]) {
                        Add-Issue $issues 'schema' $gid "help item 缺少 $field"
                    }
                }
            }
        }

        # 颜色：只允许语义名，不允许字面色值
        # 颜色只允许语义名：items 与 help 两处都要查（help 组的颜色写在 help[] 里）
        $colorCarriers = @($items) + @($helpEntries)
        foreach ($item in $colorCarriers) {
            if (-not $item.PSObject.Properties['color']) { continue }
            $color = "$($item.color)"
            if ($color.StartsWith('#') -or $color -match '^\d{1,3};\d{1,3};\d{1,3}$' -or $color.Contains([string][char]27)) {
                Add-Issue $issues 'schema' $gid "color 必须是语义名，不得写色值：$color"
            }
        }
    }

    # 互斥组：同一 exclusiveGroup 的成员必须恰好一个 default:true（0 个或 2 个都属配置错误）
    $exclusiveMembers = @{}
    foreach ($group in $groups) {
        if (-not $group.PSObject.Properties['exclusiveGroup']) { continue }
        $name = "$($group.exclusiveGroup)"
        if (-not $name.Trim()) { continue }
        if (-not $exclusiveMembers.ContainsKey($name)) { $exclusiveMembers[$name] = @() }
        $exclusiveMembers[$name] = @($exclusiveMembers[$name]) + $group
    }
    foreach ($name in $exclusiveMembers.Keys) {
        $members = @($exclusiveMembers[$name])
        $defaults = @($members | Where-Object {
                $_.PSObject.Properties['default'] -and [bool]$_.default
            })
        if ($defaults.Count -ne 1) {
            $memberIds = ($members | ForEach-Object { "$($_.id)" }) -join ', '
            Add-Issue $issues 'conflict' '' "exclusiveGroup「$name」必须恰好一个 default:true，实际 $($defaults.Count) 个（成员：$memberIds）"
        }
    }

    # 品牌两处分立：logo 与 prompt 必须同时存在或同时缺失
    $brandIds = @($groups | Where-Object { "$($_.id)" -like 'brand.*' } | ForEach-Object { "$($_.id)" })
    $hasLogo = $brandIds -contains 'brand.logo'
    $hasPrompt = $brandIds -contains 'brand.prompt'
    if ($hasLogo -ne $hasPrompt) {
        Add-Issue $issues 'conflict' '' 'brand.logo 与 brand.prompt 必须成对出现：ErgeAIA 品牌名在两处定义（像素字 + 主题 template），只留一处会导致改名漏改'
    }

    return $issues.ToArray()
}

Export-ModuleMember -Function Test-GroupManifest

# ---------------------------------------------------------------- 选择层与计划
function Get-ProfileLocalSelection {
    <#
    .SYNOPSIS
        读取用户选择层（profile.local.json，gitignore）。缺失或损坏时回退全默认并给出原因。
    .OUTPUTS
        PSCustomObject: Disabled[] / Enabled[] / Source / Warning
    #>
    [CmdletBinding()]
    param([string]$Path)

    $result = [pscustomobject]@{
        Disabled = @()
        Enabled  = @()
        Source   = 'default'
        Warning  = ''
    }
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return $result }

    try {
        $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
        if (-not $raw.Trim()) { return $result }
        $json = $raw | ConvertFrom-Json
        $result.Source = 'local'
        if ($json.PSObject.Properties['disabled']) { $result.Disabled = @($json.disabled) }
        if ($json.PSObject.Properties['enabled']) { $result.Enabled = @($json.enabled) }
    }
    catch {
        $result.Source = 'default'
        $result.Warning = "profile.local.json 无法解析，已回退全默认：$($_.Exception.Message)"
    }
    return $result
}

function Get-ProfilePlan {
    <#
    .SYNOPSIS
        纯函数：manifest + 用户选择 + 环境状态 → 有序加载计划。不产生任何副作用。
    .PARAMETER Manifest
        已解析的 manifest 对象（或路径）。
    .PARAMETER Selection
        Get-ProfileLocalSelection 的结果（或路径）。
    .PARAMETER EnvState
        deps.json id → 是否可用。为空时不做依赖判定（全部视为可用）。
    .OUTPUTS
        PSCustomObject: Groups[]（含 Stage/Status/Reason），StageCount
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Manifest,
        $Selection,
        [hashtable]$EnvState = @{},
        [string[]]$Shell = @('pwsh')
    )

    if ($Manifest -is [string]) {
        $Manifest = Get-Content -LiteralPath $Manifest -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    if ($Selection -is [string]) { $Selection = Get-ProfileLocalSelection -Path $Selection }
    if (-not $Selection) { $Selection = Get-ProfileLocalSelection }

    $disabled = @($Selection.Disabled)
    $enabled = @($Selection.Enabled)

    $planned = foreach ($group in @($Manifest.groups)) {
        $gid = "$($group.id)"

        # 1) 用户选择
        $isOn = [bool]$group.default
        if ($disabled -contains $gid) { $isOn = $false }
        if ($enabled -contains $gid) { $isOn = $true }

        # 2) 该 shell 是否适用
        $applies = @($group.shells) | Where-Object { $_ -in $Shell }
        if (-not $applies) { continue }

        $status = 'loaded'
        $reason = ''

        if (-not $isOn) {
            $status = 'disabled'
            $reason = if ($disabled -contains $gid) { '用户在 profile.local.json 中关闭' } else { '默认关闭' }
        }
        else {
            # 3) 依赖判定
            $missing = @()
            foreach ($req in @($group.requires)) {
                if ($EnvState.ContainsKey("$req") -and -not $EnvState["$req"]) { $missing += "$req" }
            }
            if ($missing.Count -gt 0) {
                $status = 'skipped'
                $reason = "缺少依赖：$($missing -join ', ')"
            }
        }

        [pscustomobject]@{
            Id      = $gid
            Title   = "$($group.title)"
            Kind    = "$($group.kind)"
            Load    = if ($group.PSObject.Properties['load']) { "$($group.load)" } else { 'eager' }
            Stage   = Get-ProfileStage -Kind "$($group.kind)" -Load $(if ($group.PSObject.Properties['load']) { "$($group.load)" } else { 'eager' })
            Status  = $status
            Reason  = $reason
            Group   = $group
        }
    }

    $ordered = @($planned | Sort-Object -Property Stage, Id)
    return [pscustomobject]@{
        Groups     = $ordered
        StageCount = @($ordered | ForEach-Object { $_.Stage } | Sort-Object -Unique).Count
    }
}

function Get-ProfileStage {
    <#
    .SYNOPSIS
        由 kind 与 load 派生加载阶段。顺序理由见 docs/design/profile-groups.md 第 5 节。
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param([string]$Kind, [string]$Load = 'eager')

    if ($Load -eq 'onidle') { return 9 }
    switch ($Kind) {
        'palette'     { return 0 }
        'keybinding'  { return 1 }
        'alias'       { return 2 }
        'prompt'      { return 3 }
        'integration' { return 4 }
        'function'    { return 5 }
        'brand'       { return 6 }
        'welcome'     { return 7 }
        'help'        { return 8 }
        default       { return 5 }
    }
}

function Get-ErgeDisplayWidth {
    <#
    .SYNOPSIS
        计算字符串的终端显示列数（CJK 与常见全角符号按 2 列计）。
    .DESCRIPTION
        String.Length 是字符数，不是列数。中文表头用 PadRight 会错位（实测），
        表格对齐必须以显示列数为准。
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param([string]$Text)

    $width = 0
    foreach ($ch in $Text.ToCharArray()) {
        $code = [int]$ch
        if (($code -ge 0x1100 -and $code -le 0x115F) -or
            ($code -ge 0x2E80 -and $code -le 0x303E) -or
            ($code -ge 0x3041 -and $code -le 0x33FF) -or
            ($code -ge 0x3400 -and $code -le 0x4DBF) -or
            ($code -ge 0x4E00 -and $code -le 0x9FFF) -or
            ($code -ge 0xA000 -and $code -le 0xA4CF) -or
            ($code -ge 0xAC00 -and $code -le 0xD7A3) -or
            ($code -ge 0xF900 -and $code -le 0xFAFF) -or
            ($code -ge 0xFE30 -and $code -le 0xFE6F) -or
            ($code -ge 0xFF00 -and $code -le 0xFF60) -or
            ($code -ge 0xFFE0 -and $code -le 0xFFE6)) {
            $width += 2
        }
        else {
            $width += 1
        }
    }
    return $width
}

function Format-ErgePad {
    <#
    .SYNOPSIS
        按显示列数左/右补齐（中文按 2 列计）。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [string]$Text = '',
        [Parameter(Mandatory)][int]$Width,
        [ValidateSet('Left', 'Right')][string]$Align = 'Right'
    )

    $pad = [Math]::Max(0, $Width - (Get-ErgeDisplayWidth -Text $Text))
    if ($Align -eq 'Right') { return (' ' * $pad) + $Text }
    return $Text + (' ' * $pad)
}

function Get-ProfileStatusText {
    <#
    .SYNOPSIS
        把计划渲染成带表头与行号的状态表（erge profile 的正文）。
    .DESCRIPTION
        行号是 disable/enable 的快捷选择器，因此必须与 Get-ProfilePlan 的排序一致且稳定：
        排序键是 (Stage, Id)，与各组状态无关，关掉一组不会让其余行号变动。
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)]$Plan)

    $entries = @($Plan.Groups)
    $icon = @{ loaded = '[on ]'; disabled = '[off]'; skipped = '[--]'; failed = '[ERR]' }

    # 行号列宽：至少容下「序号」两字（4 列），并随条目数增长
    $numCol = [Math]::Max(4, ("$($entries.Count)").Length + 2)
    $idWidth = [Math]::Max(4, ($entries | Measure-Object -Property { (Get-ErgeDisplayWidth -Text "$($_.Id)") } -Maximum).Maximum)

    $lines = @()
    $lines += ('  {0}  {1}  {2}  说明' -f `
        (Format-ErgePad -Text '序号' -Width $numCol -Align Right), `
        (Format-ErgePad -Text '状态' -Width 5 -Align Left), `
        (Format-ErgePad -Text '分组' -Width $idWidth -Align Left))
    $lines += ('  {0}  {1}  {2}  {3}' -f ('-' * $numCol), '-----', ('-' * $idWidth), ('-' * 24))

    for ($i = 0; $i -lt $entries.Count; $i++) {
        $entry = $entries[$i]
        $mark = if ($icon.ContainsKey($entry.Status)) { $icon[$entry.Status] } else { '[ ? ]' }
        $line = '  {0}  {1}  {2}  {3}' -f `
            (Format-ErgePad -Text "$($i + 1)" -Width $numCol -Align Right), `
            (Format-ErgePad -Text $mark -Width 5 -Align Left), `
            (Format-ErgePad -Text "$($entry.Id)" -Width $idWidth -Align Left), `
            $entry.Title
        if ($entry.Reason) { $line += "  <- $($entry.Reason)" }
        $lines += $line
    }
    return $lines
}

function Resolve-ProfileGroupSelector {
    <#
    .SYNOPSIS
        把用户输入的选择器解析成组 id 列表。
    .DESCRIPTION
        支持三种写法，可混用：
          行号      3
          行号区间  3-6（顺序无关，3-6 与 6-3 等价）
          组 id     keybind.menu-complete
        行号以 Get-ProfileStatusText 显示的表为准（与 Get-ProfilePlan 排序一致）。
    .OUTPUTS
        PSCustomObject: Ids[]（去重保序）/ Errors[]（人类可读的失败原因）
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Plan,
        [string[]]$Selector = @()
    )

    $entries = @($Plan.Groups)
    $ids = New-Object System.Collections.Generic.List[string]
    $errors = New-Object System.Collections.Generic.List[string]

    if ($entries.Count -eq 0) {
        $errors.Add('当前没有可操作的分组')
        return [pscustomobject]@{ Ids = @(); Errors = @($errors) }
    }

    foreach ($raw in $Selector) {
        foreach ($token in ("$raw" -split '[,，\s]+' | Where-Object { $_ })) {
            if ($token -match '^(\d+)$') {
                $n = [int]$Matches[1]
                if ($n -ge 1 -and $n -le $entries.Count) { $ids.Add("$($entries[$n - 1].Id)") }
                else { $errors.Add("行号超出范围：$n（有效 1-$($entries.Count)）") }
                continue
            }
            if ($token -match '^(\d+)-(\d+)$') {
                $from = [int]$Matches[1]
                $to = [int]$Matches[2]
                if ($from -gt $to) { $tmp = $from; $from = $to; $to = $tmp }
                if ($from -lt 1 -or $to -gt $entries.Count) {
                    $errors.Add("行号区间超出范围：$token（有效 1-$($entries.Count)）")
                }
                else {
                    for ($i = $from; $i -le $to; $i++) { $ids.Add("$($entries[$i - 1].Id)") }
                }
                continue
            }
            if (@($entries | ForEach-Object { "$($_.Id)" }) -contains $token) { $ids.Add($token) }
            else { $errors.Add("没有这个组：$token（用 erge profile 查看行号与 id）") }
        }
    }

    return [pscustomobject]@{
        Ids    = @($ids | Select-Object -Unique)
        Errors = @($errors)
    }
}

function Get-ProfileDoctorText {
    <#
    .SYNOPSIS
        体检输出：发现问题 → 原因 → 方案 → 可执行入口。
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]$Plan,
        $Catalog,
        [string]$LocalPath
    )

    $lines = @()
    $problems = @($Plan.Groups | Where-Object { $_.Status -in @('skipped', 'failed') })
    if ($problems.Count -eq 0) {
        $lines += '  没有发现问题：所有启用组的依赖都已满足。'
    }
    else {
        $byWinget = @{}
        if ($Catalog) {
            foreach ($dep in @($Catalog.dependencies)) {
                if ($dep.PSObject.Properties['wingetId'] -and $dep.wingetId) { $byWinget["$($dep.id)"] = "$($dep.wingetId)" }
            }
        }
        foreach ($p in $problems) {
            $lines += "  $($p.Id)：$($p.Reason)"
            foreach ($req in @($p.Group.requires)) {
                if ($byWinget.ContainsKey("$req")) {
                    $lines += "      安装入口：winget install --id $($byWinget[$req]) --exact"
                }
            }
            $lines += "      如果不需要这组：erge profile disable $($p.Id)"
        }
    }
    if ($LocalPath -and -not (Test-Path -LiteralPath $LocalPath)) {
        $lines += "  提示：还没有 $LocalPath，当前全部按 manifest 默认值运行。"
    }
    return $lines
}

function New-ProfileLocalSelection {
    <#
    .SYNOPSIS
        写入用户选择层。只动 disabled/enabled 两个数组，保留文件其余字段。
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$Path,
        [string[]]$Disabled,
        [string[]]$Enabled
    )

    $doc = [ordered]@{ schemaVersion = 1; disabled = @(); enabled = @() }
    if (Test-Path -LiteralPath $Path) {
        try {
            $existing = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($existing.PSObject.Properties['disabled']) { $doc.disabled = @($existing.disabled) }
            if ($existing.PSObject.Properties['enabled']) { $doc.enabled = @($existing.enabled) }
        }
        catch { Write-Warning "现有 profile.local.json 无法解析，将被重写：$($_.Exception.Message)" }
    }
    if ($PSBoundParameters.ContainsKey('Disabled')) { $doc.disabled = @($Disabled | Sort-Object -Unique) }
    if ($PSBoundParameters.ContainsKey('Enabled')) { $doc.enabled = @($Enabled | Sort-Object -Unique) }

    if ($PSCmdlet.ShouldProcess($Path, '写入用户选择层')) {
        $json = ([pscustomobject]$doc) | ConvertTo-Json -Depth 6
        [System.IO.File]::WriteAllText($Path, $json + "`n", [System.Text.UTF8Encoding]::new($false))
    }
    return [pscustomobject]$doc
}

function Get-ProfileThemeCatalog {
    <#
    .SYNOPSIS
        列出 PowerShell/themes/*.omp.json 的可用主题（真源，不硬编码）。
    .OUTPUTS
        PSCustomObject[]: Id / File（绝对路径）/ Relative（仓库相对路径，正斜杠）
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ThemesDir)

    if (-not (Test-Path -LiteralPath $ThemesDir)) { return @() }
    $items = foreach ($file in @(Get-ChildItem -LiteralPath $ThemesDir -Filter '*.omp.json' -File | Sort-Object Name)) {
        $id = $file.BaseName -replace '\.omp$', ''
        [pscustomobject]@{
            Id       = $id
            File     = $file.FullName
            Relative = "PowerShell/themes/$($file.Name)"
        }
    }
    return @($items)
}

function Get-ProfilePoshTheme {
    <#
    .SYNOPSIS
        读取 groups.json 中 brand.prompt 的 poshTheme 选择。
    .OUTPUTS
        PSCustomObject: GroupId / Theme（清单里的相对值）/ ThemeId；找不到时 $null
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ManifestPath)

    if (-not (Test-Path -LiteralPath $ManifestPath)) { throw "分组清单不存在：$ManifestPath" }
    $doc = Get-Content -LiteralPath $ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $group = @($doc.groups | Where-Object { "$($_.id)" -eq 'brand.prompt' } | Select-Object -First 1)
    if ($group.Count -eq 0) { return $null }
    $item = @($group[0].items | Where-Object { "$($_.type)" -eq 'poshTheme' } | Select-Object -First 1)
    if ($item.Count -eq 0) { return $null }

    $relative = "$($item[0].theme)" -replace '\\', '/'
    $id = [System.IO.Path]::GetFileNameWithoutExtension([System.IO.Path]::GetFileNameWithoutExtension($relative))
    return [pscustomobject]@{
        GroupId = 'brand.prompt'
        Theme   = $relative
        ThemeId = $id
    }
}

function Set-ProfilePoshTheme {
    <#
    .SYNOPSIS
        把 groups.json 中 brand.prompt 的 poshTheme 切到指定主题。
    .DESCRIPTION
        只改一个字段，但保持文件格式稳定：保留 BOM、换行风格与末尾换行。
        ConvertTo-Json 往返后除目标行外逐字一致（有回归测试锁定）。
        主题必须存在于 ThemesDir（PowerShell/themes/*.omp.json），未知主题不写文件。
        切到当前主题时直接返回 Changed=$false，文件字节不变（幂等）。
    .OUTPUTS
        PSCustomObject: Ok / Changed / Error / Previous / Theme / ThemeFile / Available[]
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$ManifestPath,
        [Parameter(Mandatory)][string]$ThemesDir,
        [Parameter(Mandatory)][string]$ThemeId
    )

    $result = [pscustomobject]@{
        Ok        = $false
        Changed   = $false
        Error     = ''
        Previous  = ''
        Theme     = $ThemeId
        ThemeFile = ''
        Available = @()
    }

    $catalog = @(Get-ProfileThemeCatalog -ThemesDir $ThemesDir)
    $result.Available = @($catalog | ForEach-Object { "$($_.Id)" })
    $match = @($catalog | Where-Object { "$($_.Id)" -eq $ThemeId } | Select-Object -First 1)
    if ($match.Count -eq 0) {
        $result.Error = "未知主题：$ThemeId"
        return $result
    }
    $result.ThemeFile = "$($match[0].Relative)"

    $current = Get-ProfilePoshTheme -ManifestPath $ManifestPath
    if (-not $current) {
        $result.Error = 'groups.json 中找不到 brand.prompt 的 poshTheme item'
        return $result
    }
    $result.Previous = "$($current.ThemeId)"

    $desired = "themes/$ThemeId.omp.json"
    if ($current.Theme -eq $desired) {
        $result.Ok = $true
        return $result
    }

    # 读原始字节：保留 BOM 与换行风格，避免切换主题时产生无关 diff。
    $bytes = [System.IO.File]::ReadAllBytes($ManifestPath)
    $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
    $text = [System.Text.Encoding]::UTF8.GetString($bytes)
    if ($text.Length -gt 0 -and $text[0] -eq [char]0xFEFF) { $text = $text.Substring(1) }
    $newline = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $hadTrailingNewline = $text.EndsWith("`n")

    $doc = $text | ConvertFrom-Json
    $group = @($doc.groups | Where-Object { "$($_.id)" -eq 'brand.prompt' } | Select-Object -First 1)
    $item = @($group[0].items | Where-Object { "$($_.type)" -eq 'poshTheme' } | Select-Object -First 1)
    $item[0].theme = $desired

    $json = ($doc | ConvertTo-Json -Depth 6)
    $json = $json -replace "`r`n", "`n"
    if ($newline -eq "`r`n") { $json = $json -replace "`n", "`r`n" }
    if ($hadTrailingNewline) {
        if (-not $json.EndsWith("`n")) { $json += $newline }
    }
    else {
        $json = $json.TrimEnd([char]0x0D, [char]0x0A)
    }

    if ($PSCmdlet.ShouldProcess($ManifestPath, "切换 oh-my-posh 主题到 $ThemeId")) {
        [System.IO.File]::WriteAllText($ManifestPath, $json, [System.Text.UTF8Encoding]::new($hasBom))
    }
    $result.Ok = $true
    $result.Changed = $true
    return $result
}

function Test-ProfileGroupSelected {
    <#
    .SYNOPSIS
        判断某组在给定选择层下是否开启（default 被 disabled/enabled 覆盖）。
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]$Group,
        [string[]]$Disabled = @(),
        [string[]]$Enabled = @()
    )

    $id = "$($Group.id)"
    $isOn = $Group.PSObject.Properties['default'] -and [bool]$Group.default
    if ($Disabled -contains $id) { $isOn = $false }
    if ($Enabled -contains $id) { $isOn = $true }
    return [bool]$isOn
}

function Resolve-ProfileSelectionChange {
    <#
    .SYNOPSIS
        计算 enable/disable 后的选择层（含 exclusiveGroup 互斥与回退）。纯函数，不写文件。
    .DESCRIPTION
        互斥组（如提示符的 brand.prompt / brand.prompt.starship）同一时刻只能启用一个：
          enable  某成员时，自动把同组其它已启用成员写进 disabled 并从 enabled 移除；
          disable 某成员后若同组一个都不剩，回退到该组 default:true 的成员，
                  保证提示符不为空。
        多个 id 一次传入时按输入顺序处理，同一互斥组内最后一个生效。
    .OUTPUTS
        PSCustomObject: Disabled[] / Enabled[] / SwitchedOff[] / Fallback[] / Notes[]
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Manifest,
        $Selection,
        [Parameter(Mandatory)][ValidateSet('enable', 'disable')][string]$Action,
        [Parameter(Mandatory)][string[]]$Ids
    )

    if ($Selection -is [string]) { $Selection = Get-ProfileLocalSelection -Path $Selection }
    if (-not $Selection) { $Selection = Get-ProfileLocalSelection }

    $disabled = @(@($Selection.Disabled) | ForEach-Object { "$_" } | Where-Object { $_ })
    $enabled = @(@($Selection.Enabled) | ForEach-Object { "$_" } | Where-Object { $_ })
    $switchedOff = @()
    $fallbacks = @()
    $notes = @()

    $groups = @($Manifest.groups)
    $requested = @($Ids)
    $groupsById = @{}
    foreach ($g in $groups) { $groupsById["$($g.id)"] = $g }

    foreach ($id in $Ids) {
        if (-not $groupsById.ContainsKey($id)) { continue }
        $group = $groupsById[$id]

        if ($Action -eq 'enable') {
            $disabled = @($disabled | Where-Object { $_ -ne $id })
            $enabled = @(@($enabled + $id) | Select-Object -Unique)
        }
        else {
            $enabled = @($enabled | Where-Object { $_ -ne $id })
            $disabled = @(@($disabled + $id) | Select-Object -Unique)
        }

        if (-not $group.PSObject.Properties['exclusiveGroup']) { continue }
        $exclusive = "$($group.exclusiveGroup)"
        if (-not $exclusive.Trim()) { continue }
        $members = @($groups | Where-Object {
                $_.PSObject.Properties['exclusiveGroup'] -and "$($_.exclusiveGroup)" -eq $exclusive
            })

        if ($Action -eq 'enable') {
            foreach ($member in $members) {
                $mid = "$($member.id)"
                if ($mid -eq $id) { continue }
                if (Test-ProfileGroupSelected -Group $member -Disabled $disabled -Enabled $enabled) {
                    $enabled = @($enabled | Where-Object { $_ -ne $mid })
                    $disabled = @(@($disabled + $mid) | Select-Object -Unique)
                    $switchedOff = @($switchedOff + $mid)
                    $notes = @($notes + "互斥组「$exclusive」只能启用一个：已自动关闭 $mid")
                }
            }
        }
        else {
            $anyOn = $false
            foreach ($member in $members) {
                if (Test-ProfileGroupSelected -Group $member -Disabled $disabled -Enabled $enabled) {
                    $anyOn = $true
                    break
                }
            }
            if (-not $anyOn) {
                $defaultMember = @($members | Where-Object {
                        $_.PSObject.Properties['default'] -and [bool]$_.default
                    }) | Select-Object -First 1
                if ($defaultMember) {
                    $mid = "$($defaultMember.id)"
                    $disabled = @($disabled | Where-Object { $_ -ne $mid })
                    $enabled = @($enabled | Where-Object { $_ -ne $mid })
                    $fallbacks = @($fallbacks + $mid)
                    # 回退成员就是本次要关的成员时，由调用方给「保持启用」提示，避免「已关闭」与「已回退」自相矛盾
                    if ($requested -notcontains $mid) {
                        $notes = @($notes + "提示符不能为空：互斥组「$exclusive」已回退到默认成员 $mid")
                    }
                }
            }
        }
    }

    return [pscustomobject]@{
        Disabled    = @($disabled | Sort-Object -Unique)
        Enabled     = @($enabled | Sort-Object -Unique)
        SwitchedOff = @($switchedOff | Select-Object -Unique)
        Fallback    = @($fallbacks | Select-Object -Unique)
        Notes       = @($notes)
    }
}

Export-ModuleMember -Function Get-ErgeDisplayWidth, Format-ErgePad, Test-GroupManifest, Get-ProfileManifest, Get-ProfilePlan, Get-ProfileLocalSelection, Get-ProfileStage, Get-ProfileStatusText, Resolve-ProfileGroupSelector, Get-ProfileDoctorText, New-ProfileLocalSelection, Get-ProfileThemeCatalog, Get-ProfilePoshTheme, Set-ProfilePoshTheme, Resolve-ProfileSelectionChange
