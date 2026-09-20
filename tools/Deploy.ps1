# tools/Deploy.ps1 —— 把 live 终端配置建成指向本仓库的链接（项目即唯一权威源）
# 运行：pwsh -NoProfile -File tools/Deploy.ps1
#   1) PowerShell 配置目录 C:\Users\<u>\Documents\PowerShell  -> 目录 junction（免提权，mklink /J）
#   2) Git Bash 的 ~/.bashrc                                  -> 文件符号链接（提权不足则降级为 loader 文件）
# 之后只改仓库内 PowerShell/ 与 Bash/，运行态自动跟随。
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent

function To-GitBashPath([string]$p) {
    return (($p -replace '\\','/') -replace '^([A-Za-z]):', '/$1')
}

Write-Host '=== TerminalConfig 部署 ===' -ForegroundColor Cyan

# ---------- 1) PowerShell 配置目录（目录 junction，免提权） ----------
$psLive   = Join-Path $env:USERPROFILE 'Documents\PowerShell'
$psTarget = Join-Path $repoRoot 'PowerShell'
$psItem   = Get-Item $psLive -Force -ErrorAction SilentlyContinue
if ($psItem -and $psItem.LinkType) {
    Write-Host "[pwsh ] 已是 junction -> $($psItem.Target)"
} elseif ($psItem) {
    Write-Host "[pwsh ] 警告：$psLive 已存在且非链接，未改动，请手动处理后重跑" -ForegroundColor Yellow
} else {
    cmd /c mklink /J "$psLive" "$psTarget" | Out-Null
    Write-Host "[pwsh ] junction 已建立 -> $psTarget"
}

# ---------- 2) Git Bash ~/.bashrc（文件符号链接） ----------
$bashLive   = Join-Path $env:USERPROFILE '.bashrc'
$bashTarget = Join-Path $repoRoot 'Bash\.bashrc'
$bItem      = Get-Item $bashLive -Force -ErrorAction SilentlyContinue
if ($bItem -and $bItem.LinkType) {
    Write-Host "[bash ] 已是链接 -> $($bItem.Target)"
} else {
    if ($bItem) {
        $bak = "$bashLive.bak-" + (Get-Date -Format 'yyyyMMdd-HHmmss')
        Move-Item $bashLive $bak -Force
        Write-Host "[bash ] 原文件已备份 -> $bak"
    }
    try {
        New-Item -ItemType SymbolicLink -Path $bashLive -Target $bashTarget -Force | Out-Null
        Write-Host "[bash ] 软链接已建立 -> $bashTarget"
    } catch {
        Write-Host "[bash ] 软链接失败（需管理员或开发者模式）：$($_.Exception.Message)" -ForegroundColor Yellow
        Set-Content -Path $bashLive -Encoding UTF8 -Value @(
            "# 单一真源 loader：真正内容在 $bashTarget",
            "source `"$(To-GitBashPath $bashTarget)`""
        )
        Write-Host "[bash ] 已降级为 loader 文件（内容仍以仓库为真源）"
    }
}

Write-Host '=== 完成 ===' -ForegroundColor Cyan
