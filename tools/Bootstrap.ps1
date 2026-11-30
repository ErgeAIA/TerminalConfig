# tools/Bootstrap.ps1 —— 新机 / 新 Windows 用户一键引导（非交互）
# 运行：pwsh -NoProfile -File tools\Bootstrap.ps1
#   0) 确保运行在 PowerShell 7：缺失则用 winget 安装，并以 pwsh 自动重跑
#   1) 按 tools/env/deps.json 检测 → 计划 → 执行（安装依赖、重建链接、写入 Windows Terminal 设置）
#   2) 复检并输出仍需人工处理的项
# 幂等：已满足的步骤自动跳过；需管理员权限的项在普通会话下标为「需人工」。
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = '命令行引导需要进度输出')]
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

function Write-Step([string]$Message) { Write-Host "[bootstrap] $Message" -ForegroundColor Cyan }
function Write-Warn([string]$Message) { Write-Host "[bootstrap] $Message" -ForegroundColor Yellow }

function Sync-SessionPath {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = (@($machine, $user) | Where-Object { $_ }) -join ';'
}

function Test-CommandAvailable([string]$Name) {
    return [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

Write-Host '=== TerminalConfig 引导 ===' -ForegroundColor Cyan
Sync-SessionPath

# ---------- 0) 确保运行在 PowerShell 7 ----------
if ($PSVersionTable.PSEdition -ne 'Core') {
    if (-not (Test-CommandAvailable 'pwsh') -and (Test-CommandAvailable 'winget')) {
        Write-Warn '未检测到 PowerShell 7，先安装 Microsoft.PowerShell ...'
        & winget install --id Microsoft.PowerShell --exact --source winget --silent --disable-interactivity --accept-package-agreements --accept-source-agreements
        Sync-SessionPath
    }
    if (-not (Test-CommandAvailable 'pwsh')) {
        Write-Warn 'PowerShell 7 仍不可用：请安装后新开 pwsh 窗口重跑，或手动完成依赖安装'
        exit 2
    }
    Write-Step '以 PowerShell 7 重新启动引导 ...'
    & pwsh -NoProfile -File $PSCommandPath
    exit $LASTEXITCODE
}
Write-Step "PowerShell 7 已就绪（$($PSVersionTable.PSVersion)）"

Import-Module (Join-Path $PSScriptRoot 'env\TerminalEnv.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'env\TerminalEnv.Apply.psm1') -Force

# ---------- 1) 检测 → 计划 → 执行 ----------
$state = @(Get-TerminalEnvState)
$plan = ConvertTo-TerminalEnvPlan -State $state
if ($plan.Actions.Count -eq 0) {
    Write-Step '环境已符合清单要求，无需变更'
} else {
    $outcome = Invoke-TerminalEnvPlan -State $state -Actions $plan.Actions
    Sync-SessionPath
    foreach ($result in $outcome.Results) {
        $color = switch ($result.Status) {
            'Succeeded' { 'Green' }
            'Failed' { 'Red' }
            default { 'Yellow' }
        }
        Write-Host ("[bootstrap] {0,-10} {1} — {2}" -f $result.Status, $result.Name, $result.Message) -ForegroundColor $color
    }
    Write-Step "执行日志：$($outcome.LogPath)"
}

# ---------- 2) 复检 ----------
$stateAfter = @(Get-TerminalEnvState)
$code = Get-TerminalEnvExitCode -State $stateAfter
$requiredIssues = @($stateAfter | Where-Object { $_.Required -and $_.State -ne 'Ok' })
if ($requiredIssues.Count -eq 0) {
    Write-Step '全部必装项已就绪'
} else {
    Write-Warn ("仍有 {0} 项需处理：" -f $requiredIssues.Count)
    foreach ($item in $requiredIssues) {
        Write-Warn ("  {0}（{1}）— {2}" -f $item.Name, $item.State, $(if ($item.Detail) { $item.Detail } else { '请手动处理' }))
    }
}

Write-Host '=== 完成 ===' -ForegroundColor Cyan
Write-Step '请新开 Windows Terminal 窗口验证：欢迎屏、提示符、z 跳转、Ctrl+t / Ctrl+r'
exit $code
