# tools/Bootstrap.ps1 —— 新机 / 新 Windows 用户一键引导
# 运行：pwsh -NoProfile -File tools\Bootstrap.ps1
#   0) 检查 PowerShell 7，缺失则用 winget 安装并提示重跑
#   1) 检查并安装缺失依赖：oh-my-posh / zoxide / bat / fzf / JetBrainsMono NF
#   2) 调用 Deploy.ps1，建立当前账户的 live 链接
#   3) 尽力自动配置 Windows Terminal：默认 profile → PowerShell 7、字体 → JetBrainsMono NF
# 幂等：已满足的步骤自动跳过。字体安装与部分 winget 包可能需要管理员权限。
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent

function Write-Step([string]$Message) { Write-Host "[bootstrap] $Message" -ForegroundColor Cyan }
function Write-Warn([string]$Message) { Write-Host "[bootstrap] $Message" -ForegroundColor Yellow }

function Update-SessionPath {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = (@($machine, $user) | Where-Object { $_ }) -join ';'
}

function Test-CommandExists([string]$Name) {
    return [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

function Install-WingetPackage([string]$Id) {
    Write-Step "安装 $Id ..."
    & winget install --id $Id --exact --source winget --silent --disable-interactivity --accept-package-agreements --accept-source-agreements
    if ($LASTEXITCODE -ne 0) {
        Write-Warn "$Id 安装失败（退出码 $LASTEXITCODE），请手动安装后重跑"
    }
    Update-SessionPath
}

Write-Host '=== TerminalConfig 引导 ===' -ForegroundColor Cyan
Update-SessionPath

# ---------- 0) PowerShell 7 ----------
if (-not (Test-CommandExists 'pwsh')) {
    if (Test-CommandExists 'winget') {
        Write-Warn '未检测到 PowerShell 7，先安装 Microsoft.PowerShell ...'
        & winget install --id Microsoft.PowerShell --exact --source winget --silent --disable-interactivity --accept-package-agreements --accept-source-agreements
        Update-SessionPath
    } else {
        Write-Warn '未找到 winget，无法自动安装 PowerShell 7'
    }
    Write-Warn 'PowerShell 7 安装后请新开一个 pwsh 窗口，重新运行本脚本'
    exit 1
}
Write-Step "PowerShell 7 已就绪（$(pwsh --version)）"

if (-not (Test-CommandExists 'winget')) {
    Write-Warn '未找到 winget（App Installer），依赖需手动安装；仍会继续建链接与配置终端'
}

# ---------- 1) 运行时依赖 ----------
$deps = @(
    @{ Command = 'oh-my-posh'; Id = 'JanDeDobbeleer.OhMyPosh' },
    @{ Command = 'zoxide'; Id = 'ajeetdsouza.zoxide' },
    @{ Command = 'bat'; Id = 'sharkdp.bat' },
    @{ Command = 'fzf'; Id = 'junegunn.fzf' }
)
foreach ($dep in $deps) {
    if (Test-CommandExists $dep.Command) {
        Write-Step "$($dep.Command) 已安装，跳过"
    } elseif (Test-CommandExists 'winget') {
        Install-WingetPackage $dep.Id
        if (-not (Test-CommandExists $dep.Command)) {
            Write-Warn "$($dep.Command) 仍未出现在 PATH 中，请新开终端确认或手动安装"
        }
    } else {
        Write-Warn "$($dep.Command) 缺失且无 winget，请手动安装"
    }
}

# ---------- 1b) Nerd Font ----------
Add-Type -AssemblyName System.Drawing
$hasNerdFont = (New-Object System.Drawing.Text.InstalledFontCollection).Families |
    Where-Object { $_.Name -eq 'JetBrainsMono NF' }
if ($hasNerdFont) {
    Write-Step 'JetBrainsMono NF 已安装，跳过'
} elseif (Test-CommandExists 'winget') {
    Install-WingetPackage 'DEVCOM.JetBrainsMonoNerdFont'
} else {
    Write-Warn 'JetBrainsMono NF 缺失且无 winget，请手动安装'
}

# ---------- 2) live 链接 ----------
Write-Step '建立 live 链接（Documents\PowerShell / .bashrc / .bash_profile）...'
& (Join-Path $PSScriptRoot 'Deploy.ps1')

# ---------- 3) Windows Terminal 宿主配置 ----------
$ps7Guid = '{574e775e-4f2a-5b96-ac1e-a2962a402336}'
$wtSettings = Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json'
if (-not (Test-Path -LiteralPath $wtSettings)) {
    Write-Warn '未找到 Windows Terminal 设置，跳过宿主配置（如已安装请在设置里手动选默认 profile 与字体）'
} else {
    $json = $null
    try {
        $json = Get-Content -LiteralPath $wtSettings -Raw | ConvertFrom-Json
    } catch {
        Write-Warn 'settings.json 含注释或格式无法解析，跳过自动改写；请手动把默认 profile 设为 PowerShell 7、字体设为 JetBrainsMono NF'
    }

    if ($json) {
        $changed = $false
        $profiles = $json.profiles

        $ps7 = @($profiles.list) |
            Where-Object { $_.guid -eq $ps7Guid -or $_.source -eq 'Windows.Terminal.PowershellCore' } |
            Select-Object -First 1
        if (-not $ps7) {
            Write-Warn 'WT 配置中没有 PowerShell 7 profile，跳过默认 profile 设置'
        } elseif ($json.defaultProfile -ne $ps7.guid) {
            Write-Step "默认 profile：$($json.defaultProfile) -> $($ps7.guid)（PowerShell 7）"
            $json.defaultProfile = $ps7.guid
            $changed = $true
        }

        if (-not $profiles.PSObject.Properties['defaults']) {
            $profiles | Add-Member -NotePropertyName defaults -NotePropertyValue ([PSCustomObject]@{})
        }
        if (-not $profiles.defaults.PSObject.Properties['font']) {
            $profiles.defaults | Add-Member -NotePropertyName font -NotePropertyValue ([PSCustomObject]@{})
        }
        $face = $profiles.defaults.font.face
        if (-not $face) {
            $profiles.defaults.font | Add-Member -NotePropertyName face -NotePropertyValue 'JetBrainsMono NF' -Force
            Write-Step 'WT 默认字体：设为 JetBrainsMono NF'
            $changed = $true
        } elseif ($face -ne 'JetBrainsMono NF') {
            Write-Warn "WT 默认字体已是 '$face'，保留不动（需要 Nerd 字形请手动改为 JetBrainsMono NF）"
        }

        if ($changed) {
            $bak = $wtSettings + '.bak-' + (Get-Date -Format 'yyyyMMdd-HHmmss')
            Copy-Item -LiteralPath $wtSettings -Destination $bak -Force
            $text = $json | ConvertTo-Json -Depth 100
            [System.IO.File]::WriteAllText($wtSettings, $text, (New-Object System.Text.UTF8Encoding($false)))
            Write-Step "已写入 WT 设置（备份：$bak）"
        } else {
            Write-Step 'WT 设置已符合要求，未改动'
        }
    }
}

Write-Host '=== 完成 ===' -ForegroundColor Cyan
Write-Step '请新开 Windows Terminal 窗口验证：欢迎屏、提示符、z 跳转、Ctrl+t / Ctrl+r'
