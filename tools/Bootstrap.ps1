# tools/Bootstrap.ps1 —— 新机 / 新 Windows 用户一键引导（非交互）
# 运行：pwsh -NoProfile -File tools\Bootstrap.ps1
#   0) 确保运行在 PowerShell 7：缺失则用 winget / 官方 MSI 安装（必要时免管理员 ZIP 回退），并以 pwsh 自动重跑
#   0.5) 确保 winget：缺失则按用户安装 App Installer（MSIX bundle + 必要时依赖），不弹 UAC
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

Write-Host '=== TerminalConfig 引导 ===' -ForegroundColor Cyan
Sync-SessionPath
Import-Module (Join-Path $PSScriptRoot 'env\PwshBootstrap.psm1') -Force

# ---------- 0) 确保运行在 PowerShell 7 ----------
if ($PSVersionTable.PSEdition -ne 'Core') {
    $ensure = Invoke-PwshBootstrapEnsure7 -Progress { param([string]$Message) Write-Host "[bootstrap] $Message" -ForegroundColor Cyan }
    if (-not $ensure.Ready) {
        Write-Warn 'PowerShell 7 仍不可用。可复制执行下面的命令手动安装，然后重跑本脚本：'
        Write-Host "  $($ensure.ManualCommand)" -ForegroundColor Yellow
        exit 2
    }
    Write-Step '以 PowerShell 7 重新启动引导 ...'
    & pwsh -NoProfile -File $PSCommandPath
    exit $LASTEXITCODE
}
Write-Step "PowerShell 7 已就绪（$($PSVersionTable.PSVersion)）"

# ---------- 0.5) 确保 winget（App Installer）----------
Import-Module (Join-Path $PSScriptRoot 'env\WingetBootstrap.psm1') -Force
$winget = Invoke-WingetBootstrapEnsure -Progress { param([string]$Message) Write-Host "[bootstrap] $Message" -ForegroundColor Cyan }
if (-not $winget.Ready) {
    Write-Warn 'winget 仍不可用，依赖安装会跳过；可复制执行下面的命令安装后重跑本脚本：'
    Write-Host "  $($winget.ManualCommand)" -ForegroundColor Yellow
}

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
