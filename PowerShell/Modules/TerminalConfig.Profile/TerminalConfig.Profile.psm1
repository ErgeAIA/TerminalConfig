#Requires -Version 7.0
<#
.SYNOPSIS
  配置分组加载器：把 Get-ProfilePlan 的计划变成实际生效的配置（唯一产生副作用的地方）。

.DESCRIPTION
  设计见 docs/design/profile-groups.md 第 5、6 节。两条硬约束：

  1. 逐组 try/catch —— 单组失败不影响其余组（Phase 0 实测旧 profile 不是失败软着陆的，
     一条终止错误会截断其后全部配置）。
  2. 加载顺序由 kind/load 派生的 Stage 决定，不靠 manifest 书写顺序 ——
     welcome 会 Clear-Host，必须排在渲染类之后。

  状态分三档，语义不同，不得混用：
    loaded   —— 已应用
    disabled —— 用户关闭或默认关闭（预期内）
    skipped  —— 依赖缺失（预期内，需给安装入口）
    failed   —— 执行出错（缺陷，需给错误原文）
#>

$script:Status = [ordered]@{}
$script:Palette = $null
$script:Manifest = $null
$script:LogoArt = @()
$script:WelcomeFortune = $false
$script:WelcomeHardware = $false
# 需要在「全局作用域」执行的代码（字符串）。模块里定义 global: 函数仍会把函数
# 绑到模块的会话状态上（实测 moduleName=TerminalConfig.Profile），只有回到
# 调用方执行字符串才真正落在 global。profile 负责取出并 Invoke-Expression。
$script:PendingCode = New-Object System.Collections.Generic.List[string]
$script:KeybindCode = New-Object System.Collections.Generic.List[string]

function Resolve-ErgeRealPath {
    <#
    .SYNOPSIS
        把 junction / 符号链接解析成真实路径（逐级，最多 8 层）。
    .DESCRIPTION
        live 部署下 profile 经 `Documents\PowerShell`（junction -> 仓库 PowerShell/）加载，
        $PSScriptRoot 因此是 `...\Documents\PowerShell\Modules\...`。
        直接用父目录推仓库根会得到 `...\Documents`，分组清单必然找不到。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Path)

    $resolved = $Path
    for ($i = 0; $i -lt 8; $i++) {
        $item = Get-Item -LiteralPath $resolved -Force -ErrorAction Ignore
        if (-not $item -or -not $item.LinkTarget) { break }
        $target = $item.LinkTarget
        if (-not [System.IO.Path]::IsPathRooted($target)) {
            $target = Join-Path (Split-Path $resolved -Parent) $target
        }
        $resolved = [System.IO.Path]::GetFullPath($target)
    }
    return $resolved
}

function Find-ErgeRepoRoot {
    <#
    .SYNOPSIS
        从任意起点向上找仓库根（以 tools/profile/groups.json 为标记）。
    .DESCRIPTION
        先解析链接再向上找；找不到返回 $null，由调用方给出可诊断的错误。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$StartPath)

    $dir = Resolve-ErgeRealPath -Path $StartPath
    for ($i = 0; $i -lt 10; $i++) {
        if (Test-Path -LiteralPath (Join-Path $dir 'tools\profile\groups.json')) { return $dir }
        $parent = Split-Path $dir -Parent
        if (-not $parent -or $parent -eq $dir) { break }
        $dir = $parent
    }
    # 链接解析后仍找不到时，再从解析结果的原路径找一遍（应对链路更深的情况）
    $dir = $StartPath
    for ($i = 0; $i -lt 10; $i++) {
        if (Test-Path -LiteralPath (Join-Path $dir 'tools\profile\groups.json')) { return $dir }
        $parent = Split-Path $dir -Parent
        if (-not $parent -or $parent -eq $dir) { break }
        $dir = $parent
    }
    return $null
}

# 模块在 <repo>/PowerShell/Modules/TerminalConfig.Profile/
# 注意：live 下这段路径经 junction，必须解析真实路径后才能推仓库根。
$script:ModuleDir = $PSScriptRoot
$script:PowerShellDir = Resolve-ErgeRealPath -Path (Split-Path (Split-Path $script:ModuleDir -Parent) -Parent)
$script:RepoRoot = Find-ErgeRepoRoot -StartPath $script:PowerShellDir

function Clear-ErgeHost {
    <#
    .SYNOPSIS
        清屏，并在无真实控制台时静默降级。
    .DESCRIPTION
        管道 / 重定向宿主里 RawUI.CursorPosition 会抛「句柄无效」，属环境限制。
        不兜住会让 go / erge / 欢迎屏整条命令直接失败（实测）。
    #>
    [CmdletBinding()]
    param()
    try { Clear-Host } catch { }
}

function Get-ErgeColors {
    <#
    .SYNOPSIS
        取调色板（首次调用时导入模块并缓存）。
    #>
    [CmdletBinding()]
    param()

    if ($script:Palette) { return $script:Palette }

    $paletteModule = Join-Path $script:ModuleDir '..\TerminalConfig.Palette\TerminalConfig.Palette.psd1'
    Import-Module $paletteModule -Force -ErrorAction Stop
    $script:Palette = Get-ErgePalette
    return $script:Palette
}

# ---------------------------------------------------------------- 计划执行
function Invoke-ProfilePlan {
    <#
    .SYNOPSIS
        按计划逐组应用。失败隔离，记录状态与耗时。
    .PARAMETER Plan
        Get-ProfilePlan 的输出。
    .PARAMETER Stage
        只执行指定 stage（测试用）。省略则执行全部。
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Plan,
        [int]$Stage = -1
    )

    $script:Status = [ordered]@{}
    $script:PendingCode.Clear()
    $script:KeybindCode.Clear()
    $targets = if ($Stage -ge 0) { @($Plan.Groups | Where-Object { $_.Stage -eq $Stage }) } else { @($Plan.Groups) }

    foreach ($entry in $targets) {
        if ($entry.Status -ne 'loaded') {
            # disabled / skipped 不执行，但要留痕，供 doctor 解释
            $script:Status[$entry.Id] = [pscustomobject]@{
                Id     = $entry.Id
                Status = $entry.Status
                Reason = $entry.Reason
                Ms     = 0
            }
            continue
        }

        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        try {
            Invoke-ProfileGroup -Entry $entry
            $sw.Stop()
            $script:Status[$entry.Id] = [pscustomobject]@{
                Id     = $entry.Id
                Status = 'loaded'
                Reason = ''
                Ms     = $sw.ElapsedMilliseconds
            }
        }
        catch {
            $sw.Stop()
            $script:Status[$entry.Id] = [pscustomobject]@{
                Id     = $entry.Id
                Status = 'failed'
                Reason = $_.Exception.Message
                Ms     = $sw.ElapsedMilliseconds
            }
        }
    }
    return $script:Status
}

function Get-ProfilePendingCode {
    <#
    .SYNOPSIS
        取出需在全局作用域执行的代码（oh-my-posh / zoxide init、补全器、预测器、键位、别名）。
    .DESCRIPTION
        加载器在模块作用域运行，而 `function global:x` 仍会绑到模块会话状态；
        只有把代码带回 profile（全局作用域）执行，z、prompt 这些才真的在用户手里。

        返回**单条**合并后的代码：逐条 Invoke-Expression 每条都有解析开销（实测 10 条约 20ms），
        合并成一条只付一次。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    if ($script:PendingCode.Count -eq 0) { return '' }
    return ($script:PendingCode -join "`n")
}

function Get-ProfileStatus {
    <#
    .SYNOPSIS
        返回本次会话各组的加载状态。
    #>
    [CmdletBinding()]
    param()
    return $script:Status
}

function Invoke-InGlobalScope {
    <#
    .SYNOPSIS
        在全局作用域执行脚本块。
    .DESCRIPTION
        加载器在模块作用域里运行，而 oh-my-posh init / zoxide init / Register-ArgumentCompleter
        都必须把函数定义在全局作用域，否则用户敲 z、看到提示符都拿不到东西（症状是
        「不报错、就是没生效」）。做法是把脚本块挂成全局函数再调用：函数的父作用域是
        global，其内部的定义就落在 global 上。
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][scriptblock]$ScriptBlock)

    $name = "__ErgeGlobal_{0}" -f ([guid]::NewGuid().ToString('N'))
    Set-Item -Path "function:global:$name" -Value $ScriptBlock
    try {
        & $name
    }
    finally {
        Remove-Item -Path "function:global:$name" -ErrorAction Ignore
    }
}

function Invoke-ProfileGroup {
    <#
    .SYNOPSIS
        应用单个分组。按 item.type 分派。
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Entry)

    $group = $Entry.Group
    $itemErrors = @()
    foreach ($item in @($group.items)) {
        # 单条目失败也不阻断同组其余条目：例如预测器在无控制台时启用失败，
        # 不应连带跳过同组的 zoxide 初始化。
        try {
            Invoke-ProfileItem -Entry $Entry -Item $item
        }
        catch {
            $itemErrors += "$($item.type): $($_.Exception.Message)"
        }
    }
    if ($script:KeybindCode.Count -gt 0) {
        $script:PendingCode.Add($script:KeybindCode -join "`n")
        $script:KeybindCode.Clear()
    }
    if ($itemErrors.Count -gt 0) {
        Write-Verbose ("组 {0} 有 {1} 个条目失败：{2}" -f $Entry.Id, $itemErrors.Count, ($itemErrors -join ' | '))
    }
}

function Invoke-ProfileItem {
    <#
    .SYNOPSIS
        应用单个条目（由 Invoke-ProfileGroup 逐条调用，便于隔离失败）。
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Entry, [Parameter(Mandatory)]$Item)

    $item = $Item
    switch ("$($item.type)") {
        'psreadline' {
            # PSFzf 的键位由 PSFzf 模块自己注册，这里不重复设置
            if ("$($item.function)" -like 'PSFzf*') { continue }
            # 键位必须在全局作用域设置：模块作用域里设的键位对用户会话不可见。
            # 同组的多条键位合成一条代码，减少 Invoke-Expression 次数。
            $chord = "$($item.chord)".Replace("'", "''")
            $fn = "$($item.function)".Replace("'", "''")
            $script:KeybindCode.Add("Set-PSReadLineKeyHandler -Chord '$chord' -Function $fn | Out-Null")
        }
        'alias' {
            # 命令不存在时静默跳过（bat 未装时 cat 别名不该报错），存在则投递到全局
            if (Get-Command "$($item.definition)" -CommandType Application, Alias -ErrorAction Ignore) {
                $name = "$($item.name)".Replace("'", "''")
                $def = "$($item.definition)".Replace("'", "''")
                $script:PendingCode.Add("Set-Alias -Name '$name' -Value '$def' -Scope Global -Force")
            }
        }
        'function' {
            Register-ErgeFunctionStub -Name "$($item.name)"
        }
        'poshTheme' {
            $theme = (Join-Path $script:PowerShellDir "$($item.theme)").Replace("'", "''")
            $script:PendingCode.Add("oh-my-posh init pwsh --config '$theme' | Invoke-Expression")
        }
        'starshipTheme' {
            # 运行时兜底：静态产物已内嵌 init 输出；旧路径 / 产物重建失败时走这里。
            # 单条 try/catch 隔离：starship 缺失不能连带中断后续 pending 代码（zoxide 等）。
            $config = (Join-Path $script:RepoRoot "$($item.config)").Replace("'", "''")
            $script:PendingCode.Add("`$env:STARSHIP_CONFIG = '$config'; try { Invoke-Expression (& starship init powershell | Out-String) } catch { }")
        }
        'predictorModule' {
            $modulePath = Join-Path (Join-Path $script:PowerShellDir 'Modules') "$($item.module)"
            if (-not (Test-Path -LiteralPath $modulePath)) { return }
            # -Global 必须加：加载器在模块作用域里跑，普通 Import-Module 只让加载器自己看到，
            # PSReadLine 拿不到预测器插件（症状：导入成功但预测仍不可用）。
            Import-Module $modulePath -Global -ErrorAction Ignore
            # 只改 PredictionSource：-EditMode 会把键位重置回默认值，而键位组在更早的
            # stage 已经设好（实测：带上 -EditMode 会让 Tab/Up/Down/Ctrl+w 全部回落）。
            # 无控制台 / 输出被重定向时 PSReadLine 拒绝启用预测，属环境限制而非配置缺陷。
            try { Set-PSReadLineOption -PredictionSource HistoryAndPlugin }
            catch { Write-Verbose "预测不可用（环境限制）：$($_.Exception.Message)" }
        }
        'zoxide' {
            $script:PendingCode.Add('Invoke-Expression (& { (zoxide init powershell | Out-String) })')
            $script:PendingCode.Add((Get-ZoxideCompleterCode))
        }
        'zoxidePredictor' {
            # 只注册预测器：zoxide init 已由 integration.zoxide 做过，重复执行纯属浪费启动时间
            $dll = (Join-Path $script:ModuleDir '..\ZoxidePredictor\ZoxidePredictor.dll').Replace("'", "''")
            $script:PendingCode.Add((Get-ZoxidePredictorCode -DllPath $dll))
        }
        'psfzf' {
            # 懒加载：空闲时才导入，不占启动时间
            $null = Register-EngineEvent -SourceIdentifier PowerShell.OnIdle -MaxTriggerCount 1 -Action {
                Import-Module PSFzf
                Set-PsFzfOption -PSReadlineChordProvider 'Ctrl+t' -PSReadlineChordReverseHistory 'Ctrl+r'
            }
        }
        'logo' {
            # 实际渲染在 welcome 阶段触发，这里只登记内容
            $script:LogoArt = @($item.art)
        }
        'welcome' {
            switch ("$($item.section)") {
                'fortune' { $script:WelcomeFortune = $true }
                'hardware' { $script:WelcomeHardware = $true }
            }
        }
        'help' {
            # 帮助内容由 erge 从 manifest 聚合，无需在此应用
        }
        default {
        Write-Verbose "未处理的 item.type：$($item.type)（组 $($Entry.Id)）"
    }
    }
}

# ---------------------------------------------------------------- 函数 stub 与实现
function Register-ErgeFunctionStub {
    <#
    .SYNOPSIS
        注册懒加载 stub：首次调用时才解析实现，省启动时间。
    .DESCRIPTION
        stub 只做两件事：转调 Invoke-ErgeFunction；失败时给出可诊断的错误而不是静默无输出。
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Name)

    $sb = [scriptblock]::Create(@"
param()
`$impl = Get-Command -Name 'Invoke-ErgeFunction' -Module TerminalConfig.Profile -ErrorAction Stop
& `$impl -Name '$Name' @args
"@)
    Set-Item -Path "function:global:$Name" -Value $sb -Force
}

function Invoke-ErgeFunction {
    <#
    .SYNOPSIS
        函数组的实际实现分派（go / erge / sysmon / vram-watch / ll / la / lt）。
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(ValueFromRemainingArguments)][object[]]$Arguments
    )

    # 无参调用时 $Arguments 是 $null，直接 @Arguments 会展开成一个位置参数 $null，
    # 目标函数没有对应参数就报「找不到接受自变量 '$null' 的位置参数」。
    #
    # 注意不能用 `$rest = if (...) { @() } else { ... }`：把 if 当表达式赋值时，
    # 空数组会被展开成 $null（PowerShell 的已知行为），等于没修。必须分两句赋值。
    $rest = @()
    if ($null -ne $Arguments) { $rest = @($Arguments | Where-Object { $null -ne $_ }) }

    switch ($Name) {
        'go' { Invoke-ErgeEnvInit @rest }
        'erge' {
            # erge profile <子命令> 走分组管理，其余走帮助
            if ($rest.Count -gt 0 -and "$($rest[0])" -eq 'profile') {
                $profileArgs = @()
                if ($rest.Count -gt 1) { $profileArgs = @($rest[1..($rest.Count - 1)]) }
                Show-ErgeProfile -Arguments $profileArgs
            }
            else {
                Show-ErgeHelp @rest
            }
        }
        'sysmon' { Invoke-ErgeSysmon @rest }
        'vram-watch' { Invoke-ErgeVramWatch @rest }
        'll' { Invoke-ErgeLl @rest }
        'la' { Invoke-ErgeLa @rest }
        'lt' { Invoke-ErgeLt @rest }
        default { throw "未知的函数组：$Name" }
    }
}

function Invoke-ErgeEnvInit {
    <#
    .SYNOPSIS
        go：开发环境自检动画。
    #>
    [CmdletBinding()]
    param()

    $palette = Get-ErgeColors
    Clear-ErgeHost
    Write-Host ("`n" + $palette.muted + '  >>> 正在初始化 Erge AI 开发环境... ' + $palette.reset)
    Start-Sleep -Milliseconds 600
    Write-Host ($palette.text + '  >>> 硬件自检：' + (Get-ErgeHardwareLabel) + ' ' + $palette.ok + '[OK]' + $palette.reset)
    Start-Sleep -Milliseconds 400
    if (Get-Command nvidia-smi -CommandType Application -ErrorAction SilentlyContinue) {
        $drv = (nvidia-smi --query-gpu=driver_version --format=csv,noheader 2>$null | Select-Object -First 1)
        $cuda = ([regex]::Match((nvidia-smi 2>$null | Out-String), 'CUDA Version:\s*([\d.]+)')).Groups[1].Value
        Write-Host ($palette.text + '  >>> 驱动版本：' + $drv + $(if ($cuda) { ' | CUDA: ' + $cuda } else { '' }) + ' ' + $palette.ok + '[OK]' + $palette.reset)
    }
    else {
        Write-Host ($palette.muted + '  >>> 驱动版本：未检测到 nvidia-smi，跳过' + $palette.reset)
    }
    Start-Sleep -Milliseconds 400
    Write-Host ($palette.text + '  >>> 系统协议：' + $palette.brand + '赛博黄历模式 已开启' + $palette.reset)
    Start-Sleep -Milliseconds 500
    Write-Host ("`n" + $palette.muted + '  ==================================================' + $palette.reset)
    Write-Host ('      ' + $palette.warn + '今日宜：出大片，爆显存，涨粉丝！' + $palette.reset)
    Write-Host ('      ' + $palette.link + '欢迎来到 Erge 的工作站，咱们开干！' + $palette.reset)
    Write-Host ($palette.muted + '  ==================================================`n ' + $palette.reset)
}

function Select-ErgeHelpEntries {
    <#
    .SYNOPSIS
        按关键词筛选帮助分组（纯函数）：分组 id / title，或条目的 command / desc。
    .DESCRIPTION
        不区分大小写（-like 默认行为）。关键词命中分组 id/title 时展示该组全部条目；
        只命中条目时仅展示命中的条目。多个关键词之间取 OR。
        无关键词时返回全部分组。
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object[]]$Groups,
        [string[]]$Keyword = @()
    )

    $terms = @($Keyword | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
    $rows = @()
    foreach ($group in $Groups) {
        $entries = if ($group.PSObject.Properties['help']) { @($group.help) } else { @() }
        if ($entries.Count -eq 0) { continue }

        if ($terms.Count -eq 0) {
            $rows += [pscustomobject]@{ Group = $group; Entries = $entries; GroupMatched = $false }
            continue
        }

        $groupMatched = $false
        foreach ($term in $terms) {
            if ("$($group.id)" -like "*$term*" -or "$($group.title)" -like "*$term*") { $groupMatched = $true; break }
        }
        if ($groupMatched) {
            $rows += [pscustomobject]@{ Group = $group; Entries = $entries; GroupMatched = $true }
            continue
        }

        $matched = @($entries | Where-Object {
                $cmd = "$($_.command)"
                $desc = "$($_.desc)"
                $hit = $false
                foreach ($term in $terms) {
                    if ($cmd -like "*$term*" -or $desc -like "*$term*") { $hit = $true; break }
                }
                $hit
            })
        if ($matched.Count -gt 0) {
            $rows += [pscustomobject]@{ Group = $group; Entries = $matched; GroupMatched = $false }
        }
    }
    return $rows
}

function Write-ErgeHelpRows {
    <#
    .SYNOPSIS
        渲染筛选后的帮助分组（保持原有对齐与配色风格）。
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Palette,
        [Parameter(Mandatory)][object[]]$Rows
    )

    foreach ($row in $Rows) {
        $group = $row.Group
        $entries = @($row.Entries)
        if ($entries.Count -eq 0) { continue }
        $color = $Palette.link
        if ($entries[0].PSObject.Properties['color'] -and $Palette.Contains($entries[0].color)) {
            $color = $Palette[$entries[0].color]
        }
        Write-Host ("  " + $color + "$($group.title)" + $Palette.reset)
        Write-Host ($Palette.muted + '  ==========================================' + $Palette.reset)
        $width = ($entries | Measure-Object -Property { "$($_.command)".Length } -Maximum).Maximum
        foreach ($entry in $entries) {
            $cmd = "$($entry.command)"
            $pad = ' ' * ([math]::Max(0, $width - $cmd.Length + 4))
            Write-Host ("  " + $Palette.link + $cmd + $Palette.reset + $pad + $Palette.text + "$($entry.desc)" + $Palette.reset)
        }
        Write-Host ''
    }
}

function Write-ErgeHelpCategories {
    <#
    .SYNOPSIS
        列出帮助分类（id + 中文标题 + 条目数）。
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Palette,
        [Parameter(Mandatory)][object[]]$Groups
    )

    $idWidth = [Math]::Max(4, [int](($Groups | Measure-Object -Property { Get-ErgeDisplayWidth -Text "$($_.id)" } -Maximum).Maximum))
    foreach ($group in $Groups) {
        $count = if ($group.PSObject.Properties['help']) { @($group.help).Count } else { 0 }
        $idText = Format-ErgePad -Text "$($group.id)" -Width $idWidth -Align Left
        Write-Host ("  " + $Palette.link + $idText + $Palette.reset + '  ' + $Palette.text + "$($group.title)" + $Palette.reset + $Palette.muted + "  $count 条" + $Palette.reset)
    }
}

function Show-ErgeHelp {
    <#
    .SYNOPSIS
        erge：从合并后的 manifest 聚合渲染命令速查（支持关键词过滤与分类浏览）。
    .PARAMETER Keyword
        位置参数。匹配分组 id / title 与条目的 command / desc，不区分大小写。
        恰好是 list 时等价于 -List（profile 前缀由 Invoke-ErgeFunction 优先路由到分组管理）。
    .PARAMETER List
        只列出已启用的帮助分类（id + 中文标题 + 条目数）。
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0, ValueFromRemainingArguments)][string[]]$Keyword = @(),
        [switch]$List
    )

    $palette = Get-ErgeColors
    Clear-ErgeHost
    Write-ErgeLogo
    Write-Host ''

    # 帮助必须按同一份计划过滤：关掉的组不能还出现在 erge 里
    # （否则表现为「profile 显示 26/29，但 erge 照旧全列」）
    $manifest = Get-ErgeManifest
    $selection = Get-ProfileLocalSelection -Path (Join-Path $script:RepoRoot 'profile.local.json')
    $plan = Get-ProfilePlan -Manifest $manifest -Selection $selection -Shell @('pwsh')
    $enabledIds = @($plan.Groups | Where-Object { $_.Status -eq 'loaded' } | ForEach-Object { $_.Id })

    $helpGroups = @($manifest.groups | Where-Object {
            "$($_.kind)" -eq 'help' -and $enabledIds -contains "$($_.id)"
        })

    if ($helpGroups.Count -eq 0) {
        Write-Host ($palette.muted + '  帮助分类全部被关闭。用 erge profile 查看并重新启用。' + $palette.reset)
        Write-Host ''
        return
    }

    $terms = @($Keyword | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
    $hint = '提示：erge <关键词> 按关键词过滤 · erge list 看分类 · erge profile 管开关'

    if ($List -or ($terms.Count -eq 1 -and $terms[0] -ieq 'list')) {
        Write-Host ("  " + $palette.brand + '命令分类' + $palette.reset + $palette.muted + "  (已启用 $($helpGroups.Count) 类)" + $palette.reset)
        Write-Host ($palette.muted + '  ==========================================' + $palette.reset)
        Write-ErgeHelpCategories -Palette $palette -Groups $helpGroups
        Write-Host ''
        Write-Host ("  " + $palette.muted + $hint + $palette.reset)
        Write-Host ''
        return
    }

    if ($terms.Count -gt 0) {
        $rows = @(Select-ErgeHelpEntries -Groups $helpGroups -Keyword $terms)
        if ($rows.Count -eq 0) {
            Write-Host ("  " + $palette.warn + "没有匹配「$($terms -join ' ')」的条目。" + $palette.reset)
            Write-Host ($palette.muted + '  可用的分类：' + $palette.reset)
            Write-ErgeHelpCategories -Palette $palette -Groups $helpGroups
            Write-Host ''
            Write-Host ("  " + $palette.muted + $hint + $palette.reset)
            Write-Host ''
            return
        }
        Write-Host ("  " + $palette.muted + "关键词「$($terms -join ' ')」匹配 $($rows.Count) 个分类" + $palette.reset)
        Write-Host ''
        Write-ErgeHelpRows -Palette $palette -Rows $rows
        Write-Host ("  " + $palette.muted + $hint + $palette.reset)
        Write-Host ''
        return
    }

    Write-ErgeHelpRows -Palette $palette -Rows @(Select-ErgeHelpEntries -Groups $helpGroups)
    Write-Host ("  " + $palette.muted + $hint + $palette.reset)
    Write-Host ''
}

function Get-ErgeManifest {
    <#
    .SYNOPSIS
        读取分组清单（缓存）。供 erge / doctor / 加载器使用。
    .DESCRIPTION
        help 组已拆到 tools/profile/help.json：这里把两份真源合并成一个 groups 数组，
        后续 enabled/loaded/skipped 判定与 requires 语义保持不变（DEC-021）。
    #>
    [CmdletBinding()]
    param()

    if ($script:Manifest) { return $script:Manifest }
    $path = Join-Path $script:RepoRoot 'tools\profile\groups.json'
    $helpPath = Join-Path $script:RepoRoot 'tools\profile\help.json'
    if (-not (Test-Path -LiteralPath $path)) {
        throw ("分组清单不存在：{0}（仓库根解析为 {1}；若经 junction 加载，检查 Documents\PowerShell 的链接目标）" -f $path, $script:RepoRoot)
    }
    $script:Manifest = Get-ProfileManifest -ManifestPath $path -HelpPath $helpPath
    return $script:Manifest
}

function Get-GpuMemoryInfo {
    <#
    .SYNOPSIS
        读取显存占用（nvidia-smi 缺失时返回 $null）。
    #>
    [CmdletBinding()]
    param()

    try {
        if (-not (Get-Command nvidia-smi -CommandType Application -ErrorAction SilentlyContinue)) { return $null }
        $info = nvidia-smi --query-gpu=memory.used,memory.total --format=csv,noheader,nounits 2>$null
        if (-not $info) { return $null }
        $firstLine = ($info -split "`n")[0].Trim()
        $used, $total = $firstLine -split '\s*,\s*'
        if (-not ($used -and $total)) { return $null }
        $usedInt = [int]$used
        $totalInt = [int]$total
        return [pscustomobject]@{
            Used    = $usedInt
            Total   = $totalInt
            Percent = [math]::Round(($usedInt / $totalInt) * 100, 1)
        }
    }
    catch { return $null }
}

function Resolve-ErgeMonitorBackend {
    <#
    .SYNOPSIS
        纯函数：按可用命令选择监控后端（btm / nvitop / legacy）。
    .DESCRIPTION
        不探测 PATH，只消费调用方传入的可用命令列表，便于单测且不在测试里启动 TUI。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][ValidateSet('sysmon', 'vram-watch')][string]$Kind,
        [string[]]$Available = @()
    )

    if ($Kind -eq 'sysmon' -and @($Available) -contains 'btm') { return 'btm' }
    if ($Kind -eq 'vram-watch' -and @($Available) -contains 'nvitop') { return 'nvitop' }
    return 'legacy'
}

function Get-ErgeMonitorAvailable {
    <#
    .SYNOPSIS
        返回候选监控命令中实际可用的那些（只查命令，不启动进程）。
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([string[]]$Names = @())

    $available = @()
    foreach ($name in $Names) {
        if (Get-Command $name -CommandType Application -ErrorAction Ignore) { $available += $name }
    }
    return $available
}

function Test-ErgeInteractiveConsole {
    <#
    .SYNOPSIS
        当前宿主是否能安全启动交互式 TUI（非交互 / 重定向时返回 $false）。
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    try {
        if ($Host.Name -ne 'ConsoleHost') { return $false }
        if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) { return $false }
        return $true
    }
    catch { return $false }
}

function Invoke-ErgeSysmon {
    <#
    .SYNOPSIS
        sysmon：CPU / 显存综合监控（Ctrl+C 退出）。
    #>
    [CmdletBinding()]
    param()

    $palette = Get-ErgeColors
    $available = Get-ErgeMonitorAvailable -Names @('btm')
    if ((Resolve-ErgeMonitorBackend -Kind 'sysmon' -Available $available) -eq 'btm') {
        Write-Host ($palette.link + '🔍 启动 Erge 系统监控（btm）... (Ctrl+C 退出)' + $palette.reset)
        if (-not (Test-ErgeInteractiveConsole)) {
            Write-Host ($palette.muted + '当前不是交互式终端，未启动 btm；请在 Windows Terminal 中运行 sysmon。' + $palette.reset)
            return
        }
        try { & btm --basic }
        catch [System.Management.Automation.PipelineStoppedException] { }
        catch { Write-Host ($palette.danger + '❌ btm 启动失败: ' + $_.Exception.Message + $palette.reset) }
        return
    }

    Write-Host ($palette.link + '🔍 启动 Erge 系统监控... (Ctrl+C 退出)' + $palette.reset)
    Write-Host ($palette.warn + '💡 可选：安装 bottom 获得更好体验：winget install --id Clement.bottom --exact' + $palette.reset)
    if (-not (Test-ErgeInteractiveConsole)) {
        Write-Host ($palette.muted + '当前不是交互式终端，未启动监控循环。' + $palette.reset)
        return
    }
    try {
        while ($true) {
            Clear-ErgeHost
            Write-Host ($palette.highlight + '⏱️ ' + (Get-Date -Format 'HH:mm:ss') + ' | 🖥️ Erge Monitor' + $palette.reset)
            Write-Host ($palette.muted + '------------------------------------------' + $palette.reset)

            $cpu = (Get-Counter '\Processor(_Total)\% Processor Time' -ErrorAction SilentlyContinue).CounterSamples.CookedValue
            if ($null -ne $cpu) {
                Write-Host ($palette.text + '🧠 CPU: ' + ([math]::Round($cpu, 1)) + '%' + $palette.reset)
            }
            else {
                Write-Host ($palette.muted + '🧠 CPU: 无法获取信息' + $palette.reset)
            }

            $gpu = Get-GpuMemoryInfo
            if ($gpu) {
                $gpuColor = if ($gpu.Percent -gt 90) { $palette.danger } elseif ($gpu.Percent -gt 75) { $palette.warn } else { $palette.ok }
                Write-Host ($gpuColor + '🎮 显存：' + $gpu.Used + 'MB / ' + $gpu.Total + 'MB (' + $gpu.Percent + '%)' + $palette.reset)
            }
            else {
                Write-Host ($palette.muted + '🎮 GPU: 暂时无法获取信息' + $palette.reset)
            }
            Start-Sleep -Seconds 2
        }
    }
    catch [System.Management.Automation.PipelineStoppedException] { }
    catch {
        Write-Host ($palette.danger + '❌ 监控过程中发生错误: ' + $($_.Exception.Message) + $palette.reset)
    }
}

function Invoke-ErgeVramWatch {
    <#
    .SYNOPSIS
        vram-watch：显存监控（Ctrl+C 退出）。
    #>
    [CmdletBinding()]
    param()

    $palette = Get-ErgeColors
    $available = Get-ErgeMonitorAvailable -Names @('nvitop')
    if ((Resolve-ErgeMonitorBackend -Kind 'vram-watch' -Available $available) -eq 'nvitop') {
        Write-Host ($palette.link + '🎮 启动显存监控（nvitop）... (Ctrl+C 退出)' + $palette.reset)
        if (-not (Test-ErgeInteractiveConsole)) {
            Write-Host ($palette.muted + '当前不是交互式终端，未启动 nvitop；请在 Windows Terminal 中运行 vram-watch。' + $palette.reset)
            return
        }
        try { & nvitop }
        catch [System.Management.Automation.PipelineStoppedException] { }
        catch { Write-Host ($palette.danger + '❌ nvitop 启动失败: ' + $_.Exception.Message + $palette.reset) }
        return
    }

    Write-Host ($palette.link + '🎮 启动显存监控... (Ctrl+C 退出)' + $palette.reset)
    Write-Host ($palette.warn + '💡 可选：安装 nvitop 获得更好体验：uv tool install nvitop' + $palette.reset)
    if (-not (Test-ErgeInteractiveConsole)) {
        Write-Host ($palette.muted + '当前不是交互式终端，未启动监控循环。' + $palette.reset)
        return
    }
    try {
        while ($true) {
            Clear-ErgeHost
            Write-Host ($palette.highlight + '⏱️ ' + (Get-Date -Format 'HH:mm:ss') + ' | 🎮 Erge 显存监控' + $palette.reset)
            Write-Host ($palette.muted + '------------------------------------------' + $palette.reset)

            $gpu = Get-GpuMemoryInfo
            if ($gpu) {
                $color = if ($gpu.Percent -gt 90) { $palette.danger } elseif ($gpu.Percent -gt 75) { $palette.warn } else { $palette.ok }
                Write-Host ($color + '已用: ' + $gpu.Used + 'MB / ' + $gpu.Total + 'MB  |  占用: ' + $gpu.Percent + '%' + $palette.reset)
                Write-Host ($palette.muted + '💡 提示: 大于90%建议检查是否有残留进程' + $palette.reset)
            }
            else {
                Write-Host ($palette.muted + '🎮 GPU: 无法获取显存信息' + $palette.reset)
            }
            Start-Sleep -Seconds 2
        }
    }
    catch [System.Management.Automation.PipelineStoppedException] { }
    catch {
        Write-Host ($palette.danger + '❌ 监控过程中发生错误: ' + $($_.Exception.Message) + $palette.reset)
    }
}

function Invoke-ErgeLl {
    <#
    .SYNOPSIS
        ll：长格式 + 隐藏文件 + git 状态（eza 缺失时回退 Get-ChildItem -Force）。
    #>
    [CmdletBinding()]
    param([Parameter(ValueFromRemainingArguments)][string[]]$Path)

    # 无参时 $Path 是 $null，而 @($null).Count = 1；必须先过滤空值再判断默认目录。
    # 也不能用 if 表达式赋值：单元素数组会被展开成标量，@targets splat 时逐字符传给 eza。
    $targets = @($Path | Where-Object { $null -ne $_ -and "$_" -ne '' })
    if ($targets.Count -eq 0) { $targets = @('.') }
    $eza = Get-Command eza -CommandType Application -ErrorAction Ignore
    if ($eza) {
        & $eza.Source --long --all --git --group-directories-first --color=auto @targets
        return
    }
    Get-ChildItem -Path $targets -Force
}

function Invoke-ErgeLa {
    <#
    .SYNOPSIS
        la：全部文件（含隐藏项），eza 缺失时回退 Get-ChildItem -Force。
    #>
    [CmdletBinding()]
    param([Parameter(ValueFromRemainingArguments)][string[]]$Path)

    $targets = @($Path | Where-Object { $null -ne $_ -and "$_" -ne '' })
    if ($targets.Count -eq 0) { $targets = @('.') }
    $eza = Get-Command eza -CommandType Application -ErrorAction Ignore
    if ($eza) {
        & $eza.Source --all --group-directories-first --color=auto @targets
        return
    }
    Get-ChildItem -Path $targets -Force
}

function Invoke-ErgeLt {
    <#
    .SYNOPSIS
        lt：两层目录树（eza 缺失时回退 Get-ChildItem -Recurse -Depth 1）。
    #>
    [CmdletBinding()]
    param([Parameter(ValueFromRemainingArguments)][string[]]$Path)

    $targets = @($Path | Where-Object { $null -ne $_ -and "$_" -ne '' })
    if ($targets.Count -eq 0) { $targets = @('.') }
    $eza = Get-Command eza -CommandType Application -ErrorAction Ignore
    if ($eza) {
        & $eza.Source --tree --level=2 --group-directories-first --color=auto @targets
        return
    }
    Get-ChildItem -Path $targets -Force -Recurse -Depth 1
}

function Invoke-ProfileArtifactRegenerate {
    <#
    .SYNOPSIS
        重生成 PowerShell 启动产物（erge profile enable/disable 后调用）。
    .DESCRIPTION
        PowerShell 产物写 %LOCALAPPDATA%；Bash 产物（Bash/lib/00-colors.sh、
        05-groups.sh）是入库文件，只在用户显式切换分组时重建，不改其它内容。
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [ValidateSet('PowerShell', 'Bash')]
        [string]$Target = 'PowerShell'
    )

    $generator = Join-Path $script:RepoRoot 'tools\profile\New-ProfileArtifact.ps1'
    if (-not (Test-Path -LiteralPath $generator)) { return $false }
    try {
        $pwshExe = (Get-Process -Id $PID).Path
        $null = & $pwshExe -NoProfile -NonInteractive -File $generator -Target $Target 2>&1
        return ($LASTEXITCODE -eq 0)
    }
    catch {
        return $false
    }
}

function Show-ErgeProfile {
    <#
    .SYNOPSIS
        erge profile 的实现：list / disable / enable / doctor / diff。
    #>
    [CmdletBinding()]
    param([Parameter(ValueFromRemainingArguments)][object[]]$Arguments)

    $palette = Get-ErgeColors
    $manifest = Get-ErgeManifest
    $repoRoot = $script:RepoRoot
    $localPath = Join-Path $repoRoot 'profile.local.json'
    $groupsPath = Join-Path $repoRoot 'tools\profile\groups.json'
    $themesDir = Join-Path $repoRoot 'PowerShell\themes'

    $action = if ($Arguments -and $Arguments.Count -gt 0) { "$($Arguments[0])" } else { 'list' }
    # 选择器可以是多个：行号 / 行号区间 / 组 id，可混用并用逗号或空格分隔
    $selector = @()
    if ($Arguments -and $Arguments.Count -gt 1) { $selector = @($Arguments[1..($Arguments.Count - 1)] | ForEach-Object { "$_" }) }

    $selection = Get-ProfileLocalSelection -Path $localPath
    $allIds = @($manifest.groups | ForEach-Object { "$($_.id)" })
    # 行号必须与 list 显示的一致：用与当前会话相同的 shell 视图（pwsh），
    # 否则 list 里混进 bash-only 组，行号与真正加载的计划错位。
    $listPlan = Get-ProfilePlan -Manifest $manifest -Selection $selection -Shell @('pwsh')

    switch ($action) {
        'list' {
            $plan = Get-ProfilePlan -Manifest $manifest -Selection $selection
            Write-Host ''
            Write-Host ($palette.brand + '  配置分组状态' + $palette.reset + $palette.muted + "  (来源：$($selection.Source))" + $palette.reset)
            Write-Host ''
            Get-ProfileStatusText -Plan $plan | ForEach-Object { Write-Host $_ }
            Write-Host ''
            # 说明文字先行：光给命令，用户不知道每条命令是干什么的
            Write-Host ($palette.muted + '  这一页是"我的终端现在开了哪些功能"。' + $palette.reset)
            Write-Host ($palette.muted + '  [on ] 正在生效  [off] 已关闭  [--] 缺依赖被自动跳过  [ERR] 加载出错' + $palette.reset)
            Write-Host ''
            Write-Host ($palette.text + '  想改的话，用下面这几条（按行号或组 id 都行，改完新开终端生效）：' + $palette.reset)
            $hints = @(
                @{ Cmd = 'erge profile disable 3'; Desc = '关掉第 3 行那组' }
                @{ Cmd = 'erge profile disable 3-6,9'; Desc = '一次关掉第 3 到 6 行和第 9 行' }
                @{ Cmd = 'erge profile disable help.ollama'; Desc = '用组 id 关（适合写进脚本）' }
                @{ Cmd = 'erge profile enable 3'; Desc = '重新打开第 3 行那组' }
                @{ Cmd = 'erge profile theme'; Desc = '列出 oh-my-posh 主题，标出当前值' }
                @{ Cmd = 'erge profile doctor'; Desc = '某组没生效？查原因并给安装/关闭命令' }
                @{ Cmd = 'erge profile diff'; Desc = '只看当前生效了哪些' }
            )
            $cmdWidth = ($hints | ForEach-Object { $_.Cmd.Length } | Measure-Object -Maximum).Maximum
            foreach ($hint in $hints) {
                $pad = ' ' * ($cmdWidth - $hint.Cmd.Length + 3)
                Write-Host ('    ' + $palette.link + $hint.Cmd + $palette.reset + $pad + $palette.muted + $hint.Desc + $palette.reset)
            }
            Write-Host ''
        }
        'disable' {
            if ($selector.Count -eq 0) {
                Write-Host ($palette.warn + '  用法：erge profile disable <行号|行号区间|组 id> [...]' + $palette.reset)
                Write-Host ($palette.muted + '  例：erge profile disable 3 · disable 3-6,9 · disable help.ollama' + $palette.reset)
                return
            }
            $resolved = Resolve-ProfileGroupSelector -Plan $listPlan -Selector $selector
            foreach ($err in $resolved.Errors) { Write-Host ($palette.danger + "  $err" + $palette.reset) }
            if ($resolved.Ids.Count -eq 0) { return }

            $change = Resolve-ProfileSelectionChange -Manifest $manifest -Selection $selection -Action 'disable' -Ids $resolved.Ids
            New-ProfileLocalSelection -Path $localPath -Disabled $change.Disabled -Enabled $change.Enabled | Out-Null

            foreach ($id in $resolved.Ids) {
                if ($change.Fallback -contains $id) {
                    Write-Host ($palette.warn + "  $id 是互斥组默认成员：关闭后按规则保持启用（提示符不能为空）" + $palette.reset)
                }
                else {
                    Write-Host ($palette.ok + "  已关闭 $id" + $palette.reset)
                }
            }
            foreach ($note in $change.Notes) {
                Write-Host ($palette.warn + "  $note" + $palette.reset)
            }
            Write-Host ($palette.muted + '  新开终端生效；本次会话仍按启动时的计划运行' + $palette.reset)
            if (Invoke-ProfileArtifactRegenerate -Target PowerShell) {
                Write-Host ($palette.muted + '  已重建 PowerShell 启动产物' + $palette.reset)
            }
            else {
                Write-Host ($palette.warn + '  PowerShell 启动产物重建失败，新开终端会走旧加载路径' + $palette.reset)
            }
            if (Invoke-ProfileArtifactRegenerate -Target Bash) {
                Write-Host ($palette.muted + '  已重建 Bash 产物（Bash/lib/00-colors.sh、05-groups.sh）' + $palette.reset)
            }
            else {
                Write-Host ($palette.warn + '  Bash 产物重建失败，运行 pwsh -NoProfile -File tools\Deploy.ps1 同步' + $palette.reset)
            }
        }
        'enable' {
            if ($selector.Count -eq 0) {
                Write-Host ($palette.warn + '  用法：erge profile enable <行号|行号区间|组 id> [...]' + $palette.reset)
                Write-Host ($palette.muted + '  例：erge profile enable 3 · enable 3-6,9 · enable help.ollama' + $palette.reset)
                return
            }
            $resolved = Resolve-ProfileGroupSelector -Plan $listPlan -Selector $selector
            foreach ($err in $resolved.Errors) { Write-Host ($palette.danger + "  $err" + $palette.reset) }
            if ($resolved.Ids.Count -eq 0) { return }

            $change = Resolve-ProfileSelectionChange -Manifest $manifest -Selection $selection -Action 'enable' -Ids $resolved.Ids
            New-ProfileLocalSelection -Path $localPath -Disabled $change.Disabled -Enabled $change.Enabled | Out-Null

            foreach ($id in $resolved.Ids) {
                Write-Host ($palette.ok + "  已启用 $id" + $palette.reset)
                $group = @($manifest.groups | Where-Object { "$($_.id)" -eq $id })
                if ($group.Count -gt 0) {
                    $reqs = @($group[0].requires)
                    if ($reqs.Count -gt 0) {
                        $envState = Get-ErgeEnvStateMap
                        $missing = @($reqs | Where-Object { $envState.ContainsKey($_) -and -not $envState[$_] })
                        if ($missing.Count -gt 0) {
                            Write-Host ($palette.warn + "    缺依赖：$($missing -join ', ')；会被自动跳过，用 erge profile doctor 查看安装命令" + $palette.reset)
                        }
                    }
                }
            }
            foreach ($note in $change.Notes) {
                Write-Host ($palette.warn + "  $note" + $palette.reset)
            }
            Write-Host ($palette.muted + '  新开终端生效' + $palette.reset)
            if (Invoke-ProfileArtifactRegenerate -Target PowerShell) {
                Write-Host ($palette.muted + '  已重建 PowerShell 启动产物' + $palette.reset)
            }
            else {
                Write-Host ($palette.warn + '  PowerShell 启动产物重建失败，新开终端会走旧加载路径' + $palette.reset)
            }
            if (Invoke-ProfileArtifactRegenerate -Target Bash) {
                Write-Host ($palette.muted + '  已重建 Bash 产物（Bash/lib/00-colors.sh、05-groups.sh）' + $palette.reset)
            }
            else {
                Write-Host ($palette.warn + '  Bash 产物重建失败，运行 pwsh -NoProfile -File tools\Deploy.ps1 同步' + $palette.reset)
            }
        }
        'theme' {
            $catalog = @(Get-ProfileThemeCatalog -ThemesDir $themesDir)
            $current = Get-ProfilePoshTheme -ManifestPath $groupsPath

            if ($selector.Count -gt 1) {
                Write-Host ($palette.warn + '  用法：erge profile theme [<id>]' + $palette.reset)
                Write-Host ($palette.muted + '  例：erge profile theme · erge profile theme jandedobbeleer' + $palette.reset)
                return
            }

            if ($selector.Count -eq 0) {
                Write-Host ''
                Write-Host ($palette.brand + '  oh-my-posh 主题' + $palette.reset + $palette.muted + '  (来源：PowerShell/themes/*.omp.json)' + $palette.reset)
                Write-Host ''
                foreach ($theme in $catalog) {
                    $isCurrent = $current -and "$($theme.Id)" -eq "$($current.ThemeId)"
                    $mark = if ($isCurrent) { $palette.ok + '●' + $palette.reset } else { ' ' }
                    $name = if ($isCurrent) { $palette.ok + $theme.Id + $palette.reset } else { $theme.Id }
                    $suffix = if ($isCurrent) { $palette.muted + '  当前' + $palette.reset } else { '' }
                    Write-Host ('  ' + $mark + ' ' + $name + $suffix)
                }
                Write-Host ''
                Write-Host ($palette.text + '  切换：erge profile theme <id>' + $palette.reset)
                Write-Host ($palette.muted + '  例：erge profile theme jandedobbeleer；重启 shell 生效' + $palette.reset)
                Write-Host ''
                return
            }

            $themeId = "$($selector[0])"
            $result = Set-ProfilePoshTheme -ManifestPath $groupsPath -ThemesDir $themesDir -ThemeId $themeId
            if (-not $result.Ok) {
                Write-Host ($palette.danger + "  $($result.Error)" + $palette.reset)
                if ($result.Available.Count -gt 0) {
                    Write-Host ($palette.muted + "  可选：$($result.Available -join ', ')" + $palette.reset)
                }
                return
            }
            if (-not $result.Changed) {
                Write-Host ($palette.muted + "  已是当前主题：$themeId（未改动）" + $palette.reset)
                return
            }

            Write-Host ($palette.ok + '  已切换，重启 shell 生效' + $palette.reset)
            Write-Host ($palette.muted + "  $($result.Previous) → $themeId · $($result.ThemeFile)" + $palette.reset)
            $brandEntry = @($listPlan.Groups | Where-Object { "$($_.Id)" -eq 'brand.prompt' } | Select-Object -First 1)
            if ($brandEntry.Count -gt 0 -and "$($brandEntry[0].Status)" -ne 'loaded') {
                Write-Host ($palette.warn + '  注意：当前提示符不是 oh-my-posh（brand.prompt 未生效）；先 erge profile enable brand.prompt' + $palette.reset)
            }
            if (Invoke-ProfileArtifactRegenerate -Target PowerShell) {
                Write-Host ($palette.muted + '  已重建 PowerShell 启动产物' + $palette.reset)
            }
            else {
                Write-Host ($palette.warn + '  PowerShell 启动产物重建失败，新开终端会走旧加载路径' + $palette.reset)
            }
            if (Invoke-ProfileArtifactRegenerate -Target Bash) {
                Write-Host ($palette.muted + '  已重建 Bash 产物（Bash/lib/00-colors.sh、05-groups.sh）' + $palette.reset)
            }
            else {
                Write-Host ($palette.warn + '  Bash 产物重建失败，运行 pwsh -NoProfile -File tools\Deploy.ps1 同步' + $palette.reset)
            }
        }
        'doctor' {
            $envState = Get-ErgeEnvStateMap
            $plan = Get-ProfilePlan -Manifest $manifest -Selection $selection -EnvState $envState
            Write-Host ''
            Write-Host ($palette.brand + '  分组体检' + $palette.reset)
            Write-Host ($palette.muted + '  ------------------------------------------' + $palette.reset)
            $catalog = $null
            try { $catalog = Get-Content (Join-Path $repoRoot 'tools\env\deps.json') -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
            Get-ProfileDoctorText -Plan $plan -Catalog $catalog -LocalPath $localPath | ForEach-Object { Write-Host $_ }
            Write-Host ''
        }
        'diff' {
            $envState = Get-ErgeEnvStateMap
            $plan = Get-ProfilePlan -Manifest $manifest -Selection $selection -EnvState $envState
            $loaded = @($plan.Groups | Where-Object { $_.Status -eq 'loaded' })
            Write-Host ''
            Write-Host ($palette.brand + '  当前生效分组' + $palette.reset + $palette.muted + "  $($loaded.Count)/$(@($plan.Groups).Count)" + $palette.reset)
            Write-Host ($palette.muted + '  ------------------------------------------' + $palette.reset)
            $loaded | ForEach-Object { Write-Host ("  " + $palette.ok + $_.Id + $palette.reset + "  $($_.Title)") }
            Write-Host ''
            Write-Host ($palette.muted + '  与基线比对：先跑 tools/Snapshot-Env.ps1，再跑 tools/Compare-EnvSnapshot.ps1' + $palette.reset)
            Write-Host ''
        }
        default {
            Write-Host ($palette.warn + "  未知子命令：$action" + $palette.reset)
            Write-Host ($palette.muted + '  可用：list（默认）· disable <id> · enable <id> · theme [<id>] · doctor · diff' + $palette.reset)
        }
    }
}

function Get-ErgeEnvStateMap {
    <#
    .SYNOPSIS
        把 tools/env 的检测结果转成 id → 是否可用 的哈希表（供 requires 判定）。
    #>
    [CmdletBinding()]
    param()

    $map = @{}
    try {
        $repoRoot = $script:RepoRoot
        $envModule = Join-Path $repoRoot 'tools\env\TerminalEnv.psm1'
        if (-not (Test-Path -LiteralPath $envModule)) { return $map }
        Import-Module $envModule -Force -ErrorAction Stop
        foreach ($item in (Get-TerminalEnvState)) {
            $map["$($item.Id)"] = ("$($item.State)" -eq 'Ok')
        }
    }
    catch {
        Write-Verbose "依赖检测不可用，requires 判定跳过：$($_.Exception.Message)"
    }
    return $map
}

# ---------------------------------------------------------------- 品牌与欢迎屏
function Write-ErgeLogo {
    <#
    .SYNOPSIS
        渲染像素 Logo，按终端宽度居中；窄窗降级为单行。
    #>
    [CmdletBinding()]
    param([string[]]$Art, [switch]$Plain)

    $palette = Get-ErgeColors
    if (-not $Art -or $Art.Count -eq 0) {
        $Art = @(
            '████  ███   ████  ███    ██  ██  ██ '
            '█     █  █  █     █  █  █  █ ██ █  █'
            '███   ███   █ ██  ███   ███  ██ ███ '
            '█     █ █   █  █  █     █  █ ██ █  █'
            '████  █  █  ████  ████  █  █ ██ █  █'
        )
    }
    $colorNames = @('brand', 'accent', 'info', 'link', 'highlight')

    $width = 0
    try { $width = $Host.UI.RawUI.WindowSize.Width } catch { $width = 0 }
    $contentWidth = ($Art | Measure-Object -Property Length -Maximum).Maximum
    $indent = if ($width -gt $contentWidth) { [math]::Max(0, [math]::Floor(($width - $contentWidth) / 2)) } else { 0 }

    Write-Host ''
    if ($width -gt 0 -and $width -lt ($contentWidth + 4)) {
        Write-Host ((' ' * $indent) + $palette.brand + '⚡ ERGEAIA' + $palette.reset)
    }
    else {
        for ($i = 0; $i -lt $Art.Count; $i++) {
            $color = $palette[$colorNames[$i % $colorNames.Count]]
            Write-Host ((' ' * $indent) + $color + $Art[$i] + $palette.reset)
        }
    }
    Write-Host ''
}

function Get-ErgeHardwareLabel {
    <#
    .SYNOPSIS
        启动时探测硬件标签（CPU + 独显/显存），换机换用户零改文件。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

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
            [pscustomobject]@{ Name = $p.DriverDesc; Vram = [uint64]($bytes -as [uint64]) }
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

function Show-ErgeWelcome {
    <#
    .SYNOPSIS
        清屏 + 黄历 + 硬件行。必须最后执行（Clear-Host 会抹掉其后渲染）。
    #>
    [CmdletBinding()]
    param(
        [string[]]$Art,
        [switch]$Fortune,
        [switch]$Hardware
    )

    $palette = Get-ErgeColors
    Clear-ErgeHost
    Write-ErgeLogo -Art $Art

    if ($Fortune) {
        $styles = @(
            [pscustomobject]@{ Name = '既济卦'; Yi = '稳定 / 高效 / 满血 / 睡眠'; Ji = '报错 / 等待 / 妥协 / 熬夜'; YiColor = $palette.ok; JiColor = $palette.danger },
            [pscustomobject]@{ Name = '坤卦'; Yi = '一键生成 / 坐等出图 / 显存绿色 / 头发茂密'; Ji = '手动调参 / 盯着进度 / 显存爆红 / 头发掉光'; YiColor = $palette.ok; JiColor = $palette.accent },
            [pscustomobject]@{ Name = '乾卦'; Yi = '开新坑 / 写脚本 / 跑通流程 / 快速交付'; Ji = '重复劳动 / 临时返工 / 命名混乱 / 拖延'; YiColor = $palette.info; JiColor = $palette.warn },
            [pscustomobject]@{ Name = '离卦'; Yi = '灵感爆发 / 做演示 / 打磨视觉 / 内容出圈'; Ji = '低电量 / 逻辑断线 / 反复横跳 / 心浮气躁'; YiColor = $palette.highlight; JiColor = $palette.danger },
            [pscustomobject]@{ Name = '震卦'; Yi = '马上开干 / 推进项目 / 修复问题 / 清空待办'; Ji = '想太多 / 光看不做 / 无限优化 / 拖到明天'; YiColor = $palette.brand; JiColor = $palette.accent }
        )
        $f = Get-Random -InputObject $styles
        Write-Host ($palette.warn + '  ⚛️ ' + (Get-Date -Format 'yyyy.MM.dd') + ' · 宜折腾 [' + $f.Name + ']' + $palette.reset)
        Write-Host ($f.YiColor + '  ✅ 宜：' + $f.Yi + $palette.reset)
        Write-Host ($f.JiColor + '  ⛔ 忌：' + $f.Ji + $palette.reset)
        Write-Host ''
        Write-Host ($palette.muted + '  💡 二哥提示：坑已填平，请开始你的表演～' + $palette.reset)
    }
    if ($Hardware) {
        Write-Host ($palette.link + '  🖥️ 硬件：' + (Get-ErgeHardwareLabel) + '  |  🌡️ 状态：冷静就绪' + $palette.reset)
    }
    Write-Host ($palette.muted + '  ==========================================' + $palette.reset)
    Write-Host ''
}

# ---------------------------------------------------------------- 集成
function Get-ZoxideCompleterCode {
    <#
    .SYNOPSIS
        生成 z / zi 的 TAB 补全器注册代码（上游 PowerShell init 不生成，与 Bash 侧同口径）。
    .DESCRIPTION
        返回代码字符串而非直接注册：补全器必须落在全局作用域才生效。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return @'
$completer = {
    param($wordToComplete, $commandAst, $cursorPosition)
    if (-not (Get-Command zoxide -ErrorAction Ignore)) { return }
    zoxide query -l -- $wordToComplete 2>$null | ForEach-Object {
        $text = if ($_ -match '\s') { "'" + ($_ -replace "'", "''") + "'" } else { $_ }
        [System.Management.Automation.CompletionResult]::new($text, $_, 'ParameterValue', $_)
    }
}
Register-ArgumentCompleter -CommandName z -ScriptBlock $completer
Register-ArgumentCompleter -CommandName zi -ScriptBlock $completer
'@
}

function Get-ZoxidePredictorCode {
    <#
    .SYNOPSIS
        生成 z / z+空格 专用预测器（DEC-014）的注册代码。DLL 缺失时返回空操作。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$DllPath)

    return @"
if (Test-Path -LiteralPath '$DllPath') {
    try {
        if (-not `$global:__zoxidePredictor) {
            Add-Type -Path '$DllPath'
            `$global:__zoxidePredictor = [TerminalConfig.Prediction.ZoxidePredictor]::new()
            [System.Management.Automation.Subsystem.SubsystemManager]::RegisterSubsystem(
                [System.Management.Automation.Subsystem.SubsystemKind]::CommandPredictor,
                `$global:__zoxidePredictor
            )
        }
    }
    catch { }
}
"@
}

function Register-ZoxideCompleter {
    <#
    .SYNOPSIS
        在当前作用域注册 z / zi 补全器（供测试与手动调用；profile 走 Get-ZoxideCompleterCode）。
    #>
    [CmdletBinding()]
    param()
    Invoke-Expression (Get-ZoxideCompleterCode)
}

function Register-ZoxidePredictor {
    <#
    .SYNOPSIS
        在当前作用域注册 ZoxidePredictor（供测试与手动调用）。
    #>
    [CmdletBinding()]
    param([string]$DllPath)

    if (-not $DllPath) { $DllPath = Join-Path $script:ModuleDir '..\ZoxidePredictor\ZoxidePredictor.dll' }
    Invoke-Expression (Get-ZoxidePredictorCode -DllPath $DllPath)
}


Export-ModuleMember -Function Invoke-ProfilePlan, Invoke-ProfileGroup, Invoke-ProfileItem, Get-ProfileStatus, Get-ErgeColors,
    Write-ErgeLogo, Show-ErgeWelcome, Get-ErgeHardwareLabel, Register-ZoxideCompleter,
    Register-ZoxidePredictor, Register-ErgeFunctionStub, Invoke-ErgeFunction, Invoke-InGlobalScope, Clear-ErgeHost,
    Resolve-ErgeRealPath, Find-ErgeRepoRoot,
    Get-ProfilePendingCode, Get-ZoxideCompleterCode, Get-ZoxidePredictorCode,
    Show-ErgeHelp, Show-ErgeProfile, Get-ErgeManifest, Get-ErgeEnvStateMap, Get-GpuMemoryInfo, Select-ErgeHelpEntries,
    Invoke-ErgeLl, Invoke-ErgeLa, Invoke-ErgeLt, Resolve-ErgeMonitorBackend
