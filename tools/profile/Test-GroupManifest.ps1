#Requires -Version 7.0
<#
.SYNOPSIS
  校验 tools/profile/groups.json 与 tools/profile/help.json（命令行入口）。
.DESCRIPTION
  退出码：0 = 通过，1 = 有错误，2 = 输入不可用。
.EXAMPLE
  pwsh -NoProfile -File tools/profile/Test-GroupManifest.ps1
#>
[CmdletBinding()]
param(
    [string]$ManifestPath,
    [string]$DepsPath,
    [string]$HelpPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
if (-not $ManifestPath) { $ManifestPath = Join-Path $repoRoot 'tools\profile\groups.json' }
if (-not $DepsPath) { $DepsPath = Join-Path $repoRoot 'tools\env\deps.json' }
if (-not $HelpPath) { $HelpPath = Join-Path $repoRoot 'tools\profile\help.json' }

Import-Module (Join-Path $repoRoot 'PowerShell\Modules\TerminalConfig.Groups\TerminalConfig.Groups.psm1') -Force

try {
    $found = Test-GroupManifest -ManifestPath $ManifestPath -DepsPath $DepsPath -HelpPath $HelpPath
}
catch {
    Write-Output "ERROR: $($_.Exception.Message)"
    exit 2
}
if (@($found).Count -eq 0) {
    $count = @((Get-Content -LiteralPath $ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json).groups).Count
    $helpCount = @((Get-Content -LiteralPath $HelpPath -Raw -Encoding UTF8 | ConvertFrom-Json).groups).Count
    $total = @(Get-ProfileManifest -ManifestPath $ManifestPath -HelpPath $HelpPath).groups.Count
    Write-Output "OK manifest=$ManifestPath groups=$count help=$HelpPath helpGroups=$helpCount total=$total"
    exit 0
}
foreach ($issue in $found) {
    Write-Output ("[{0}] {1}: {2}" -f $issue.Category, $(if ($issue.GroupId) { $issue.GroupId } else { '-' }), $issue.Message)
}
Write-Output ("SUMMARY issues={0}" -f @($found).Count)
exit 1
