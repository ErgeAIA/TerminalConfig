# tools/env/tests/Invoke-Tests.ps1 —— 运行 Pester 单测（可选 PSScriptAnalyzer）
# 用法：
#   pwsh -NoProfile -File tools\env\tests\Invoke-Tests.ps1
#   pwsh -NoProfile -File tools\env\tests\Invoke-Tests.ps1 -Install -Lint
# 开发依赖装在 %LOCALAPPDATA%\TerminalConfig\devmodules，不进入仓库。
[CmdletBinding()]
param(
    [switch]$Install,
    [switch]$Lint
)

$ErrorActionPreference = 'Stop'
$devModules = Join-Path $env:LOCALAPPDATA 'TerminalConfig\devmodules'

if ($Install) {
    New-Item -ItemType Directory -Path $devModules -Force | Out-Null
    Save-Module -Name Pester -MinimumVersion 5.0 -Path $devModules -Force
    Save-Module -Name PSScriptAnalyzer -Path $devModules -Force
}

$env:PSModulePath = $devModules + ';' + $env:PSModulePath

$pester = Get-Module -ListAvailable -Name Pester |
    Where-Object { $_.Version -ge [version]'5.0.0' } |
    Sort-Object Version -Descending |
    Select-Object -First 1
if (-not $pester) {
    throw "未找到 Pester 5+。先运行：pwsh -NoProfile -File tools\env\tests\Invoke-Tests.ps1 -Install"
}
Import-Module $pester.Path -Force

$result = Invoke-Pester -Path @(
    (Join-Path $PSScriptRoot 'TerminalEnv.Tests.ps1'),
    (Join-Path $PSScriptRoot 'TerminalEnv.Apply.Tests.ps1'),
    (Join-Path $PSScriptRoot 'BootstrapCommon.Tests.ps1'),
    (Join-Path $PSScriptRoot 'Bootstrap.Tests.ps1'),
    (Join-Path $PSScriptRoot 'WingetBootstrap.Tests.ps1'),
    (Join-Path $PSScriptRoot 'ProfileGroups.Tests.ps1'),
    (Join-Path $PSScriptRoot 'ProfileArtifact.Tests.ps1'),
    (Join-Path $PSScriptRoot 'Theme.Tests.ps1'),
    (Join-Path $PSScriptRoot 'PromptRuntime.Tests.ps1'),
    (Join-Path $PSScriptRoot 'Tools.Tests.ps1'),
    (Join-Path $PSScriptRoot 'ToolsRuntime.Tests.ps1'),
    (Join-Path $PSScriptRoot 'Preview.Tests.ps1')
) -Output Detailed -PassThru
$failed = $result.FailedCount

if ($Lint) {
    $analyzer = Get-Module -ListAvailable -Name PSScriptAnalyzer |
        Sort-Object Version -Descending |
        Select-Object -First 1
    if (-not $analyzer) {
        throw "未找到 PSScriptAnalyzer。先运行：pwsh -NoProfile -File tools\env\tests\Invoke-Tests.ps1 -Install"
    }
    Import-Module $analyzer.Path -Force

    $envDir = Split-Path $PSScriptRoot -Parent
    $toolsDir = Split-Path $envDir -Parent
    $targets = @(
        (Join-Path $envDir 'TerminalEnv.psm1'),
        (Join-Path $envDir 'TerminalEnv.Apply.psm1'),
        (Join-Path $envDir 'BootstrapCommon.psm1'),
        (Join-Path $envDir 'PwshBootstrap.psm1'),
        (Join-Path $envDir 'WingetBootstrap.psm1'),
        (Join-Path $toolsDir 'Invoke-EnvCheck.ps1'),
        (Join-Path $toolsDir 'Invoke-EnvSetup.ps1'),
        (Join-Path $toolsDir 'Bootstrap.ps1'),
        (Join-Path $toolsDir 'New-ConfigPreview.ps1'),
        (Join-Path $toolsDir 'preview\TerminalPreview.psm1')
    )
    $issues = @($targets | ForEach-Object { Invoke-ScriptAnalyzer -Path $_ -Severity Warning, Error })
    if ($issues.Count -gt 0) {
        $issues | Select-Object RuleName, ScriptName, Line, Message | Format-List
        $failed += $issues.Count
    } else {
        Write-Host 'PSScriptAnalyzer: clean' -ForegroundColor Green
    }
}

if ($failed -gt 0) { exit 1 }
