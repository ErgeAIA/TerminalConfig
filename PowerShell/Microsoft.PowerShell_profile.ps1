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
