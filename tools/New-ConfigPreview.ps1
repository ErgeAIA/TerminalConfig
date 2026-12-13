# tools/New-ConfigPreview.ps1
# 生成 config-preview.html（配置情境仪表盘）。
# 运行：pwsh -NoProfile -File tools/New-ConfigPreview.ps1
#
# 设计依据：docs/design/config-preview-dashboard.md
# 数据层与渲染层在 tools/preview/TerminalPreview.psm1，模板在 tools/preview/preview.template.html。
# 本文件只做入口：参数、生成、-Check、-Contrast。
#
# 与旧版的区别：旧版把仓库文件清单直接铺成网页；新版先回答“健康吗/哪里要处理”，
# 再给当前配置、速查、变更与出处。数据仍全部在生成期从真源计算。

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'CLI 入口需要彩色摘要')]
[CmdletBinding()]
param(
    [switch]$Check,
    [switch]$Contrast,
    # 分享版：在数据层把仓库路径、用户目录、用户名与主机名替换为 <repo> / C:\Users\<user> / <user> / <host>。
    # 仓库提交的 config-preview.html 必须用 -Share 生成，并用 -Check -Share 校验。
    [switch]$Share,
    [switch]$SkipStartup,
    [switch]$SkipPrompt,
    [ValidateRange(1, 50)]
    [int]$Rounds = 5,
    [string]$OutFile
)

$ErrorActionPreference = 'Stop'
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)
try { [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false) } catch { Write-Verbose "无法切换控制台编码：$($_.Exception.Message)" }

$repoRoot = Split-Path $PSScriptRoot -Parent
$modulePath = Join-Path $PSScriptRoot 'preview\TerminalPreview.psm1'
Import-Module $modulePath -Force

if ($Contrast) {
    $report = Get-PreviewContrastReport -RepoRoot $repoRoot
    $report | Format-Table -AutoSize Theme, Name, FgCss, BgCss, Ratio, Min, Pass | Out-String -Width 260 | Write-Host
    $failed = @($report | Where-Object { -not $_.Pass })
    if ($failed.Count -gt 0) {
        Write-Host "FAIL: $($failed.Count) 组对比度未达 AA" -ForegroundColor Red
        exit 1
    }
    foreach ($id in @('dark', 'light')) {
        $rows = @($report | Where-Object { $_.ThemeId -eq $id })
        $min = ($rows | Measure-Object -Property Ratio -Minimum).Minimum
        $label = if ($rows.Count -gt 0) { $rows[0].Theme } else { $id }
        Write-Host "OK: $label $($rows.Count) 组全部达标（最低 $min`:1）" -ForegroundColor Green
    }
    exit 0
}

$pagePath = Join-Path $repoRoot 'config-preview.html'

if ($Check) {
    $result = Test-PreviewPage -Path $pagePath -RepoRoot $repoRoot -Share:$Share
    if (-not $result.Ok) {
        Write-Host "FAIL: 配置总览页校验未通过（$([math]::Round($result.Size / 1KB, 1)) KB）" -ForegroundColor Red
        foreach ($issue in $result.Issues) { Write-Host "  - $issue" -ForegroundColor Yellow }
        $regen = if ($Share) { 'pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Share' } else { 'pwsh -NoProfile -File tools/New-ConfigPreview.ps1' }
        Write-Host "修复：$regen 后提交 config-preview.html" -ForegroundColor Yellow
        exit 1
    }
    Write-Host "OK: 页面与清单真源一致（$([math]::Round($result.Size / 1KB, 1)) KB · stable=$($result.StableHash.Substring(0, 12))）" -ForegroundColor Green
    exit 0
}

$snapshot = Get-PreviewSnapshot -RepoRoot $repoRoot -Rounds $Rounds -SkipStartup:$SkipStartup -SkipPrompt:$SkipPrompt -Share:$Share
$html = Format-PreviewHtml -Snapshot $snapshot
$target = if ($OutFile) { $OutFile } else { $pagePath }
# 用 LF 写出：模板本身是 LF，Set-Content 在 Windows 上会转成 CRLF，白白增加页面体积。
$html = $html -replace "`r`n", "`n"
[System.IO.File]::WriteAllText($target, $html, [System.Text.UTF8Encoding]::new($false))

$size = (Get-Item -LiteralPath $target).Length
$minDark = ($snapshot.Theme.Themes['dark'].Report | Measure-Object -Property Ratio -Minimum).Minimum
$minLight = ($snapshot.Theme.Themes['light'].Report | Measure-Object -Property Ratio -Minimum).Minimum
$verdict = $snapshot.Verdict.Label
$actions = @($snapshot.Actions).Count
$envCode = if ($null -ne $snapshot.Env.ExitCode) { $snapshot.Env.ExitCode } else { '未检测' }
$promptState = if ($snapshot.Prompt.CurrentHtml -match 'prompt-empty') { '未渲染' } else { "$($snapshot.Prompt.Engine)/$($snapshot.Prompt.CurrentTheme)" }

$mode = if ($Share) { '分享版（已脱敏）' } else { '本机版' }
Write-Host "OK: 已生成 $target ($([math]::Round($size / 1KB, 1)) KB · $mode)" -ForegroundColor Green
Write-Host "  状态=$verdict · 体检退出码=$envCode · 待处理=$actions · 对比度最低=夜灯 $minDark`:1 / 晨光 $minLight`:1"
Write-Host "  主题=$promptState · 分组 on/off/skip=$($snapshot.Plan.Counts.loaded)/$($snapshot.Plan.Counts.disabled)/$($snapshot.Plan.Counts.skipped) · HEAD=$($snapshot.Git.Short)"
exit 0

