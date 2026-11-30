# tools/Invoke-EnvCheck.ps1 —— 终端环境只读体检（detect + plan + verify）
# 运行：pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1 [-Json]
# 不安装、不修改任何宿主文件；退出码：0=健康，1=可自动修复的必装项缺失，2=需人工处理，3=环境不支持。
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = '命令行体检需要颜色与对齐输出')]
[CmdletBinding()]
param(
    [switch]$Json
)

$ErrorActionPreference = 'Stop'

# 从旧 shell 启动时 PATH 可能是陈旧的，先按系统/用户注册表值刷新当前会话（只读）
$machinePath = [Environment]::GetEnvironmentVariable('Path', 'Machine')
$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
$env:Path = (@($machinePath, $userPath) | Where-Object { $_ }) -join ';'

Import-Module (Join-Path $PSScriptRoot 'env\TerminalEnv.psm1') -Force

$info  = Get-TerminalEnvInfo
$state = @(Get-TerminalEnvState)
$plan  = ConvertTo-TerminalEnvPlan -State $state
$code  = Get-TerminalEnvExitCode -State $state

$statusText = @{
    Ok              = 'OK'
    Missing         = '缺失'
    Outdated        = '版本低'
    Misconfigured   = '配置漂移'
    OptionalMissing = '可选未装'
    Unknown         = '未知'
}
$actionText = @{
    None      = '无'
    Install   = '安装'
    Upgrade   = '升级'
    Repair    = '修复'
    Configure = '配置'
    Skip      = '跳过'
    Manual    = '需人工'
}

if ($Json) {
    [pscustomobject]@{
        environment = $info
        items       = $state
        plan        = $plan
        exitCode    = $code
    } | ConvertTo-Json -Depth 8
    exit $code
}

$planById = @{}
foreach ($action in $plan.Actions) { $planById[$action.Id] = $action }

Write-Host ''
Write-Host '=== TerminalConfig 环境体检（只读） ===' -ForegroundColor Cyan
Write-Host ("机器：{0} / {1} · {2}" -f $info.ComputerName, $info.User, $info.OS)
Write-Host ("PowerShell：{0} · 管理员：{1} · 仓库：{2}" -f $info.Pwsh, $(if ($info.IsAdmin) { '是' } else { '否' }), $info.RepoRoot)
Write-Host ''

$rows = foreach ($item in $state) {
    $action = if ($planById.ContainsKey($item.Id)) { $planById[$item.Id] } else { $null }
    $shown = if ($item.Detected) { [string]$item.Detected } else { '-' }
    if ($shown.Length -gt 46) { $shown = '...' + $shown.Substring($shown.Length - 43) }
    [pscustomobject]@{
        '状态' = $statusText[$item.State]
        '依赖' = $item.Name
        '用途' = $item.Purpose
        '当前' = $shown
        '动作' = if ($action) { $actionText[$action.Action] } else { '无' }
    }
}
Write-Host ($rows | Format-Table -AutoSize | Out-String -Width 220)

$summary = $plan.Summary
Write-Host ("汇总：共 {0} 项，健康 {1}，可选未装 {2}，必装待处理 {3}" -f $summary.Total, $summary.Healthy, $summary.OptionalSkipped, $summary.RequiredIssues)

if ($plan.Actions.Count -gt 0) {
    Write-Host ''
    Write-Host '计划：' -ForegroundColor Yellow
    foreach ($action in $plan.Actions) {
        Write-Host ("  [{0}] {1} — {2}" -f $actionText[$action.Action], $action.Name, $action.Detail)
    }
} else {
    Write-Host '计划：无需变更' -ForegroundColor Green
}

$codeText = switch ($code) {
    0 { '0 · 全部健康' }
    1 { '1 · 有必装项待处理（阶段 2 可自动安装/修复）' }
    2 { '2 · 有项目需要人工处理' }
    3 { '3 · 当前环境不支持' }
}
Write-Host ''
Write-Host ("退出码：{0}" -f $codeText)
exit $code
