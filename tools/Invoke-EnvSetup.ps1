# tools/Invoke-EnvSetup.ps1 —— 交互式安装 / 修复终端环境（detect → 选择 → apply → 复检）
# 用法：
#   pwsh -NoProfile -File tools\Invoke-EnvSetup.ps1              # 交互式清单，默认全选
#   pwsh -NoProfile -File tools\Invoke-EnvSetup.ps1 -Yes         # 全选直接执行
#   pwsh -NoProfile -File tools\Invoke-EnvSetup.ps1 -Only fzf,bat -Yes
#   pwsh -NoProfile -File tools\Invoke-EnvSetup.ps1 -WhatIf      # 只显示将执行的动作，不改动系统
# 退出码：0=所选动作全部成功，1=有动作失败，2=仍有必装项需人工处理，3=环境不支持。
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = '命令行交互需要展示清单与执行结果')]
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [switch]$Yes,
    [string[]]$Only
)

$ErrorActionPreference = 'Stop'

# ---------- 0) 需要 PowerShell 7（链接检测等依赖 PS7 的 Get-Item 能力） ----------
if ($PSVersionTable.PSEdition -ne 'Core') {
    $machinePath = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = (@($machinePath, $userPath) | Where-Object { $_ }) -join ';'
    $pwsh = Get-Command pwsh -ErrorAction Ignore
    if (-not $pwsh) {
        Write-Host '需要 PowerShell 7：请先运行 tools\Bootstrap.ps1 安装后再试。' -ForegroundColor Yellow
        exit 3
    }
    $forward = @()
    if ($Yes) { $forward += '-Yes' }
    if ($Only) { $forward += @('-Only', ($Only -join ',')) }
    if ($WhatIfPreference) { $forward += '-WhatIf' }
    & $pwsh.Source -NoProfile -File $PSCommandPath @forward
    exit $LASTEXITCODE
}

if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
    Write-Host '当前系统不是 Windows，终端环境管理器不适用。' -ForegroundColor Yellow
    exit 3
}

Import-Module (Join-Path $PSScriptRoot 'env\TerminalEnv.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'env\TerminalEnv.Apply.psm1') -Force

Sync-TerminalEnvPath

$stateText = @{
    Ok              = 'OK'
    Missing         = '缺失'
    Outdated        = '版本低'
    Misconfigured   = '配置漂移'
    OptionalMissing = '可选未装'
    Unknown         = '未知'
}
$actionText = @{
    Install   = '安装'
    Upgrade   = '升级'
    Repair    = '修复'
    Configure = '配置'
    Manual    = '需人工'
}

$info  = Get-TerminalEnvInfo
$state = @(Get-TerminalEnvState)

# 可选缺失项也纳入清单：默认全选时会被安装
$asActionable = foreach ($item in $state) {
    if ($item.State -eq 'OptionalMissing') {
        $copy = $item.PSObject.Copy()
        $copy.State = 'Missing'
        $copy
    } else {
        $item
    }
}
$plan = ConvertTo-TerminalEnvPlan -State @($asActionable)
$candidates = @($plan.Actions | Where-Object { $_.Action -ne 'Skip' })

if ($Only) {
    $wanted = @($Only | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $knownIds = @($state | ForEach-Object { $_.Id })
    foreach ($unknown in @($wanted | Where-Object { $knownIds -notcontains $_ })) {
        Write-Host "忽略未知依赖 ID：$unknown" -ForegroundColor Yellow
    }
    $candidates = @($candidates | Where-Object { $wanted -contains $_.Id })
}

$executable = @($candidates | Where-Object { $_.Action -ne 'Manual' })
$manual     = @($candidates | Where-Object { $_.Action -eq 'Manual' })

$stateById = @{}
foreach ($item in $state) { $stateById[$item.Id] = $item }

Write-Host ''
Write-Host '=== TerminalConfig 环境安装 / 修复 ===' -ForegroundColor Cyan
Write-Host ("机器：{0} / {1} · 管理员：{2}" -f $info.ComputerName, $info.User, $(if ($info.IsAdmin) { '是' } else { '否' }))
Write-Host ''

if ($executable.Count -eq 0 -and $manual.Count -eq 0) {
    Write-Host '环境已符合清单要求，无需变更。' -ForegroundColor Green
    exit 0
}

$selected = @($executable | ForEach-Object { $_.Id })

function Write-SelectionList {
    param($Items, $Selection, $StateById, $ActionLabels)
    $number = 0
    foreach ($action in $Items) {
        $number++
        $mark = if ($Selection -contains $action.Id) { 'x' } else { ' ' }
        $item = $StateById[$action.Id]
        $flag = if ($item.Required) { '必装' } else { '可选' }
        $admin = if ($item.Admin) { ' · 需管理员' } else { '' }
        Write-Host ("  [{0}] {1,2}. {2}（{3}{4}）— {5}：{6}" -f $mark, $number, $action.Name, $flag, $admin, $ActionLabels[$action.Action], $item.Purpose)
    }
}

Write-SelectionList -Items $executable -Selection $selected -StateById $stateById -ActionLabels $actionText
foreach ($action in $manual) {
    Write-Host ("  [!] {0} — {1}" -f $action.Name, $action.Detail) -ForegroundColor Yellow
}

if ($WhatIfPreference) {
    Write-Host ''
    Write-Host '（-WhatIf：以下动作不会真正执行）' -ForegroundColor DarkGray
} elseif (-not $Yes) {
    while ($true) {
        $line = Read-Host '回车=执行所选；输入编号（如 1,3-5）切换；a=全选；n=全不选；q=取消'
        if (-not $line -or -not $line.Trim()) { break }
        if ($line.Trim().ToLowerInvariant() -eq 'l') {
            Write-SelectionList -Items $executable -Selection $selected -StateById $stateById -ActionLabels $actionText
            continue
        }
        $edit = Edit-TerminalEnvSelection -Ids @($executable | ForEach-Object { $_.Id }) -Selected $selected -InputLine $line
        if ($edit.Cancel) {
            Write-Host '已取消，未做任何变更。'
            exit 0
        }
        foreach ($bad in $edit.Invalid) {
            Write-Host "  忽略无效输入：$bad" -ForegroundColor Yellow
        }
        $selected = @($edit.Selected)
        Write-Host ''
        Write-SelectionList -Items $executable -Selection $selected -StateById $stateById -ActionLabels $actionText
    }
}

$actions = @($executable | Where-Object { $selected -contains $_.Id })
if ($actions.Count -eq 0) {
    Write-Host '未选择任何可执行项目，退出。'
    exit 0
}

Write-Host ''
Write-Host '执行中 ...' -ForegroundColor Cyan
$outcome = Invoke-TerminalEnvPlan -State $state -Actions $actions -WhatIf:$WhatIfPreference

Write-Host ''
Write-Host '执行结果：' -ForegroundColor Cyan
foreach ($result in $outcome.Results) {
    $color = switch ($result.Status) {
        'Succeeded' { 'Green' }
        'Failed' { 'Red' }
        'WhatIf' { 'DarkGray' }
        default { 'Yellow' }
    }
    Write-Host ("  {0,-10} {1} — {2}" -f $result.Status, $result.Name, $result.Message) -ForegroundColor $color
}

if ($WhatIfPreference) {
    Write-Host ''
    Write-Host '（WhatIf 结束，未改动系统）'
    exit 0
}

Write-Host ''
Write-Host "日志：$($outcome.LogPath)"

Sync-TerminalEnvPath
$after = @(Get-TerminalEnvState)

Write-Host ''
Write-Host '复检（前 → 后）：' -ForegroundColor Cyan
foreach ($afterItem in $after) {
    $before = @($state | Where-Object { $_.Id -eq $afterItem.Id }) | Select-Object -First 1
    $beforeText = if ($before) { $stateText[$before.State] } else { '-' }
    $afterText = $stateText[$afterItem.State]
    $color = if ($afterItem.State -eq 'Ok') { 'Green' } elseif ($afterItem.Required) { 'Yellow' } else { 'DarkGray' }
    Write-Host ("  {0,-12} {1} → {2}" -f $afterItem.Name, $beforeText, $afterText) -ForegroundColor $color
}

$failed = @($outcome.Results | Where-Object { $_.Status -eq 'Failed' })
$remaining = @($after | Where-Object { $_.Required -and $_.State -ne 'Ok' })

Write-Host ''
if ($failed.Count -gt 0) {
    Write-Host ("有 {0} 项执行失败，请查看上方输出与日志。" -f $failed.Count) -ForegroundColor Red
    exit 1
}
if ($remaining.Count -gt 0) {
    Write-Host ("仍有 {0} 项需人工处理：" -f $remaining.Count) -ForegroundColor Yellow
    foreach ($item in $remaining) {
        Write-Host ("  {0} — {1}" -f $item.Name, $(if ($item.Detail) { $item.Detail } else { '请手动处理' })) -ForegroundColor Yellow
    }
    exit 2
}

Write-Host '所选项目已全部完成。' -ForegroundColor Green
exit 0
