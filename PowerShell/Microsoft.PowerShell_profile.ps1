# ==========================================
# PowerShell 配置入口（薄转发层）
#
# 这里只做四件事：交互式守卫、加载分组加载器、读用户选择、按计划应用。
# 具体内容全部来自 tools/profile/groups.json（真源）与 PowerShell/Modules/。
# 设计见 docs/design/profile-groups.md。
#
# 改配置不要改这个文件：
#   要关/开某组      → erge profile disable|enable <id>
#   要改某组内容      → tools/profile/groups.json
#   要改配色          → PowerShell/Modules/TerminalConfig.Palette/
#   要改某组实现      → PowerShell/Modules/TerminalConfig.Profile/
# ==========================================

# ==========================================
# 快速路径：配置变更时生成的静态产物
#
# tools/profile/New-ProfileArtifact.ps1 在配置变更时把「键位 / 别名 / 提示符 init /
# zoxide / 预测器 / PSFzf / 函数 stub / 欢迎屏」编译成
# %LOCALAPPDATA%\TerminalConfig\cache\profile.generated.ps1。
#
# 开窗热路径只做三件事（不读 JSON、不导模块、不探测工具版本）：
#   1. 比产物头部记录的输入文件 mtime/size；
#   2. 命中 → dot-source 产物；
#   3. 缺失 / 过期 / 加载失败 → 重建后再加载，仍失败则落到下面的旧路径。
#
# 旧路径原样保留（本阶段不删），作为产物不可用时的回退。
# ==========================================
$script:ErgeProfileArtifactLoaded = & {
    param([string]$ProfileRoot)

    function Resolve-ErgeRealPathQuick {
        param([string]$Path)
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

    function Find-ErgeRepoRootQuick {
        param([string]$StartPath)
        $dir = Resolve-ErgeRealPathQuick -Path $StartPath
        for ($i = 0; $i -lt 10; $i++) {
            if (Test-Path -LiteralPath (Join-Path $dir 'tools\profile\groups.json')) { return $dir }
            $parent = Split-Path $dir -Parent
            if (-not $parent -or $parent -eq $dir) { break }
            $dir = $parent
        }
        return $null
    }

    $repoRoot = Find-ErgeRepoRootQuick -StartPath $ProfileRoot
    if (-not $repoRoot) { return $false }

    $freshnessScript = Join-Path $repoRoot 'tools\profile\Test-ProfileArtifactFresh.ps1'
    if (-not (Test-Path -LiteralPath $freshnessScript)) { return $false }
    . $freshnessScript

    $cacheRoot = if ($env:LOCALAPPDATA) {
        Join-Path $env:LOCALAPPDATA 'TerminalConfig\cache'
    }
    else {
        Join-Path $HOME '.cache/terminalconfig'
    }
    $artifact = Join-Path $cacheRoot 'profile.generated.ps1'
    $notice = Join-Path $cacheRoot 'profile.fallback-notice'
    $generator = Join-Path $repoRoot 'tools\profile\New-ProfileArtifact.ps1'

    function Write-ErgeFallbackNotice {
        param([string]$Message)
        # 只提示一次：标记文件存在时不再刷屏
        if (Test-Path -LiteralPath $notice) { return }
        try {
            Write-Host ('  [配置] ' + $Message + '；本次走旧加载路径') -ForegroundColor Yellow
            [System.IO.File]::WriteAllText($notice, (Get-Date -Format 'o'), [System.Text.UTF8Encoding]::new($false))
        }
        catch { }
    }

    $fresh = Test-ProfileArtifactFresh -Path $artifact -RepoRoot $repoRoot
    if (-not $fresh -and (Test-Path -LiteralPath $generator)) {
        try {
            $pwshExe = (Get-Process -Id $PID).Path
            $null = & $pwshExe -NoProfile -NonInteractive -File $generator -Target PowerShell 2>&1
            $fresh = Test-ProfileArtifactFresh -Path $artifact -RepoRoot $repoRoot
        }
        catch {
            $fresh = $false
        }
    }

    if (-not $fresh) {
        Write-ErgeFallbackNotice '启动产物缺失或已过期，重建失败'
        return $false
    }

    try {
        . $artifact
        try { if (Test-Path -LiteralPath $notice) { Remove-Item -LiteralPath $notice -Force -ErrorAction Ignore } } catch { }
        return $true
    }
    catch {
        # 产物头部可能仍然匹配而内容损坏：删掉它，下一次开窗强制重建，
        # 避免每次都落到旧路径。仓库文件不受影响。
        try { Remove-Item -LiteralPath $artifact -Force -ErrorAction Ignore } catch { }
        Write-ErgeFallbackNotice ('启动产物加载失败：' + $_.Exception.Message)
        return $false
    }
} $PSScriptRoot

if ($script:ErgeProfileArtifactLoaded) { return }

$script:IsInteractiveHost = $Host.Name -eq 'ConsoleHost'

# ------------------------------------------
# 非交互式宿主只加载最小集合（别名与路径），其余留给真实窗口
# ------------------------------------------
$script:GroupsModule = Join-Path $PSScriptRoot 'Modules\TerminalConfig.Profile\TerminalConfig.Profile.psd1'

try {
    Import-Module $script:GroupsModule -ErrorAction Stop
}
catch {
    Write-Host ("  [配置] 分组加载器导入失败，回退到最小配置：{0}" -f $_.Exception.Message) -ForegroundColor Yellow
    $script:GroupsModule = $null
}

if (-not $script:GroupsModule) { return }

# ------------------------------------------
# 分组计划：manifest + 用户选择（profile.local.json）→ 有序计划
# 启动期不做依赖检测（会启动子进程，约 1-2 秒）；requires 由 erge profile doctor 判定
# ------------------------------------------
# 用户选择层在仓库根；live 下本文件经 junction 加载，必须解析真实路径再取父目录
$script:RealPowerShellDir = Resolve-ErgeRealPath -Path $PSScriptRoot
$script:LocalSelection = Join-Path (Split-Path $script:RealPowerShellDir -Parent) 'profile.local.json'

$script:Plan = $null
try {
    $manifest = Get-ErgeManifest
    $selection = Get-ProfileLocalSelection -Path $script:LocalSelection
    if ($selection.Warning) { Write-Host ('  [配置] ' + $selection.Warning) -ForegroundColor Yellow }
    $script:Plan = Get-ProfilePlan -Manifest $manifest -Selection $selection -Shell @('pwsh')
}
catch {
    Write-Host ("  [配置] 分组清单读取失败：{0}" -f $_.Exception.Message) -ForegroundColor Yellow
}

# ------------------------------------------
# 应用计划：逐组隔离，单组失败不影响其余组
# ------------------------------------------
if ($script:Plan) {
    $null = Invoke-ProfilePlan -Plan $script:Plan

    # 需要落在全局作用域的代码（oh-my-posh / zoxide init、补全器、预测器导入）：
    # 加载器在模块作用域运行，只有回到这里执行，z、prompt 才真的在用户手里。
    # 逐条隔离：一条失败不影响其余条。
    $pending = Get-ProfilePendingCode
    if ($pending) {
        try { Invoke-Expression $pending }
        catch { Write-Host ('  [配置] 全局初始化片段失败：' + $_.Exception.Message) -ForegroundColor Yellow }
    }

    # 启动横幅与欢迎屏：只有该组已加载且是交互式宿主才执行
    if ($script:IsInteractiveHost) {
        $logoGroup = @($script:Plan.Groups | Where-Object { $_.Id -eq 'brand.logo' -and $_.Status -eq 'loaded' })
        $welcomeGroups = @($script:Plan.Groups | Where-Object {
                $_.Kind -eq 'welcome' -and $_.Status -eq 'loaded'
            })
        if ($logoGroup.Count -gt 0 -or $welcomeGroups.Count -gt 0) {
            $art = @()
            if ($logoGroup.Count -gt 0) { $art = @($logoGroup[0].Group.items[0].art) }
            Show-ErgeWelcome -Art $art `
                -Fortune:($welcomeGroups.Id -contains 'welcome.fortune') `
                -Hardware:($welcomeGroups.Id -contains 'welcome.hardware')
        }
    }
}
