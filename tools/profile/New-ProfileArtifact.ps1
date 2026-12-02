#Requires -Version 7.0
<#
.SYNOPSIS
  由真源生成 Bash 侧产物（DEC-015 / DEC-016）。

.DESCRIPTION
  真源只有两处：
    PowerShell/Modules/TerminalConfig.Palette/  —— 色值
    tools/profile/groups.json + profile.local.json —— 分组与用户选择

  生成两件产物：
    Bash/lib/00-colors.sh —— 语义色名与旧变量名（旧名指向语义名，迁移期兼容）
    Bash/lib/05-groups.sh —— 该用户启用的 Bash 侧分组

  为什么生成而不是运行时读 JSON：bash 冷启动路径上不能有依赖（jq 未装时
  分组会静默不加载，属最坏失败形态）。生成物漂移由两道闸消除：
  每次 Deploy 重新生成；CI 重新生成后与已提交文件比对，不一致即失败。

.PARAMETER Check
  只比对不写入。产物过期时退出码 1（供 CI 使用）。

.EXAMPLE
  pwsh -NoProfile -File tools/profile/New-ProfileArtifact.ps1
  pwsh -NoProfile -File tools/profile/New-ProfileArtifact.ps1 -Check
#>
[CmdletBinding()]
param(
    [switch]$Check
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$paletteModule = Join-Path $repoRoot 'PowerShell\Modules\TerminalConfig.Palette\TerminalConfig.Palette.psd1'
$groupsModule = Join-Path $repoRoot 'PowerShell\Modules\TerminalConfig.Groups\TerminalConfig.Groups.psm1'
$manifestPath = Join-Path $repoRoot 'tools\profile\groups.json'
$localPath = Join-Path $repoRoot 'profile.local.json'

Import-Module $paletteModule -Force
Import-Module $groupsModule -Force

function New-GroupsArtifact {
    <#
    .SYNOPSIS
        生成 Bash/lib/05-groups.sh 的内容。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)]$Manifest, $Selection)

    $plan = Get-ProfilePlan -Manifest $Manifest -Selection $Selection -Shell @('bash')
    $loaded = @($plan.Groups | Where-Object { $_.Status -eq 'loaded' })
    $disabled = @($plan.Groups | Where-Object { $_.Status -eq 'disabled' })

    $lines = @(
        '# =========================================='
        '# 分组开关（Bash 侧）'
        '# 模块：05-groups.sh'
        '#'
        '# 本文件由 tools/profile/New-ProfileArtifact.ps1 从 groups.json + profile.local.json 生成，'
        '# 请勿手改。要开关某组：erge profile disable|enable <id>（或直接改 profile.local.json）后重跑 Deploy。'
        '# =========================================='
        ''
    )

    foreach ($entry in $loaded) {
        $flag = ($entry.Id -replace '[.\-]', '_')
        $lines += "_ERGE_GROUP_${flag}=1"
    }
    $lines += ''
    foreach ($entry in $disabled) {
        $flag = ($entry.Id -replace '[.\-]', '_')
        $lines += "_ERGE_GROUP_${flag}=0"
    }
    $lines += ''

    # 分组带的 Bash 别名（manifest 里 type=bashAlias）
    $aliases = @()
    foreach ($entry in $loaded) {
        foreach ($item in @($entry.Group.items)) {
            if ("$($item.type)" -eq 'bashAlias') {
                $aliases += "alias $($item.name)='$($item.definition)'"
            }
        }
    }
    if ($aliases.Count -gt 0) {
        $lines += '# 分组声明的别名'
        $lines += $aliases
        $lines += ''
    }

    $lines += "# 生成时启用的 Bash 分组数：$($loaded.Count)"
    return ($lines -join "`n")
}

$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
$selection = Get-ProfileLocalSelection -Path $localPath

$artifacts = [ordered]@{
    (Join-Path $repoRoot 'Bash\lib\00-colors.sh') = (New-ErgeBashColors)
    (Join-Path $repoRoot 'Bash\lib\05-groups.sh') = (New-GroupsArtifact -Manifest $manifest -Selection $selection)
}

$stale = @()
foreach ($path in $artifacts.Keys) {
    $expected = $artifacts[$path].TrimEnd() + "`n"
    $actual = if (Test-Path -LiteralPath $path) { (Get-Content -LiteralPath $path -Raw -Encoding UTF8) } else { $null }
    if ($actual -ceq $expected) { continue }

    $stale += $path
    if (-not $Check) {
        [System.IO.File]::WriteAllText($path, $expected, [System.Text.UTF8Encoding]::new($false))
    }
}

if ($Check) {
    if ($stale.Count -eq 0) {
        Write-Output 'OK 生成物与真源一致'
        exit 0
    }
    foreach ($path in $stale) { Write-Output "STALE $path" }
    Write-Output ("SUMMARY stale={0}（重跑 pwsh -NoProfile -File tools/profile/New-ProfileArtifact.ps1 重新生成）" -f $stale.Count)
    exit 1
}

foreach ($path in $stale) { Write-Output "WROTE $path" }
if ($stale.Count -eq 0) { Write-Output 'OK 生成物已是最新' }
