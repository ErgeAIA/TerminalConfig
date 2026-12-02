# tools/Deploy.ps1 —— 把 live 终端配置建成指向本仓库的链接（项目即唯一权威源）
# 运行：pwsh -NoProfile -File tools/Deploy.ps1
#   1) PowerShell 配置目录 <系统文档>\PowerShell               -> 目录 junction（免提权，mklink /J；文档目录可能被 OneDrive 重定向）
#   2) Git Bash 的 ~/.bashrc                                  -> 文件符号链接（提权不足则降级为 loader 文件）
#   2b) Git Bash 的 ~/.bash_profile（登录 shell 入口）          -> 文件符号链接（同上；内容为 source ~/.bashrc）
#   3) WezTerm 的 ~/.config/wezterm/{config,events}            -> 目录 junction（定制层真源在本仓库 Wezterm/）
#      WezTerm 基座（wezterm.lua 入口、utils/、colors/、backdrops/）保留在 upstream clone，不搬进本仓库。
# 之后只改仓库内 PowerShell/、Bash/ 与 Wezterm/，运行态自动跟随。
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent

function To-GitBashPath([string]$p) {
    return (($p -replace '\\','/') -replace '^([A-Za-z]):', '/$1')
}

Write-Host '=== TerminalConfig 部署 ===' -ForegroundColor Cyan

# ---------- 0) 生成 Bash 侧产物（DEC-015 / DEC-016） ----------
# 色值与分组开关都由真源生成，运行时零依赖。放在链接之前，确保 bash 起来即读到最新。
$artifactScript = Join-Path $PSScriptRoot 'profile\New-ProfileArtifact.ps1'
if (Test-Path -LiteralPath $artifactScript) {
    & pwsh -NoProfile -File $artifactScript
    if ($LASTEXITCODE -ne 0) { Write-Host '[生成 ] 产物生成失败，请先修好再部署' -ForegroundColor Yellow }
}

# ---------- 1) PowerShell 配置目录（目录 junction，免提权） ----------
$psLive   = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell'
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

# ---------- 2b) Git Bash ~/.bash_profile（登录 shell 入口，文件符号链接） ----------
# Git Bash 以 login shell 启动时优先读 ~/.bash_profile（而非 ~/.bashrc）；
# 本文件作为入口，内容仅 source ~/.bashrc，真正配置仍在仓库 Bash/.bashrc。
$bpLive   = Join-Path $env:USERPROFILE '.bash_profile'
$bpTarget = Join-Path $repoRoot 'Bash\.bash_profile'
$bpItem   = Get-Item $bpLive -Force -ErrorAction SilentlyContinue
if ($bpItem -and $bpItem.LinkType) {
    Write-Host "[bashp] 已是链接 -> $($bpItem.Target)"
} else {
    if ($bpItem) {
        $bak = "$bpLive.bak-" + (Get-Date -Format 'yyyyMMdd-HHmmss')
        Move-Item $bpLive $bak -Force
        Write-Host "[bashp] 原文件已备份 -> $bak"
    }
    try {
        New-Item -ItemType SymbolicLink -Path $bpLive -Target $bpTarget -Force | Out-Null
        Write-Host "[bashp] 软链接已建立 -> $bpTarget"
    } catch {
        Write-Host "[bashp] 软链接失败（需管理员或开发者模式）：$($_.Exception.Message)" -ForegroundColor Yellow
        Set-Content -Path $bpLive -Encoding UTF8 -Value @(
            "# 单一真源 loader：真正内容在 $bpTarget",
            "source `"$(To-GitBashPath $bpTarget)`""
        )
        Write-Host "[bashp] 已降级为 loader 文件（内容仍以仓库为真源）"
    }
}

# ---------- 3) WezTerm 定制层（目录 junction，逐目录处理） ----------
$wtRoot = Join-Path $env:USERPROFILE '.config\wezterm'
if (-not (Test-Path (Join-Path $wtRoot 'wezterm.lua'))) {
    Write-Host '[wezterm] 未找到 ~/.config/wezterm/wezterm.lua，跳过（未安装或未配置 WezTerm）' -ForegroundColor Yellow
} else {
    foreach ($sub in 'config', 'events') {
        $wtLive   = Join-Path $wtRoot $sub
        $wtTarget = Join-Path $repoRoot "Wezterm\$sub"
        $wItem    = Get-Item $wtLive -Force -ErrorAction SilentlyContinue
        if ($wItem -and $wItem.LinkType) {
            Write-Host "[wezterm] $sub 已是链接 -> $($wItem.Target)"
        } elseif ($wItem) {
            $bak = "$wtLive.upstream-" + (Get-Date -Format 'yyyyMMdd-HHmmss')
            Move-Item $wtLive $bak -Force
            Write-Host "[wezterm] $sub 原目录已备份 -> $bak"
            cmd /c mklink /J "$wtLive" "$wtTarget" | Out-Null
            Write-Host "[wezterm] $sub junction 已建立 -> $wtTarget"
        } else {
            cmd /c mklink /J "$wtLive" "$wtTarget" | Out-Null
            Write-Host "[wezterm] $sub junction 已建立 -> $wtTarget"
        }
    }
}

Write-Host '=== 完成 ===' -ForegroundColor Cyan
