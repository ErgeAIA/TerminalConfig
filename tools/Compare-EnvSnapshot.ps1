#Requires -Version 7.0
<#
.SYNOPSIS
  比对两份环境快照，输出逐条差异（等价性裁判）。

.DESCRIPTION
  把 JSON 压平成「点路径 → 值」再比对，数组按其中的 key/name/command/index 字段定位，
  避免因顺序变化产生噪声。

  默认忽略 startup 段：那是采样噪声，不是状态。
  退出码：0 = 无差异，1 = 有差异，2 = 输入不可用。

.EXAMPLE
  pwsh -NoProfile -File tools/Compare-EnvSnapshot.ps1 -Before tests/snapshots/pwsh-bare.json -After tests/snapshots/pwsh-profile.json
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Before,
    [Parameter(Mandatory)][string]$After,
    [switch]$IncludeStartup,
    [switch]$ShowUnchanged,
    [string]$OutFile
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

foreach ($p in @($Before, $After)) {
    if (-not (Test-Path $p)) { Write-Error "快照不存在：$p"; exit 2 }
}

$script:Ignores = @()
if (-not $IncludeStartup) { $script:Ignores += 'startup' }

function Test-Ignored {
    param([string]$Path)
    foreach ($i in $script:Ignores) {
        if ($Path -eq $i -or $Path.StartsWith("$i.", [System.StringComparison]::Ordinal)) { return $true }
    }
    return $false
}

function ConvertTo-FlatMap {
    param($Node, [string]$Prefix)
    $map = [ordered]@{}
    if ($null -eq $Node) { $map[$Prefix] = $null; return $map }

    if ($Node -is [System.Management.Automation.PSCustomObject] -or $Node -is [System.Collections.IDictionary]) {
        $props = if ($Node -is [System.Collections.IDictionary]) { $Node.Keys } else { $Node.PSObject.Properties.Name }
        if (@($props).Count -eq 0) { $map[$Prefix] = '{}'; return $map }
        foreach ($k in $props) {
            $child = if ($Node -is [System.Collections.IDictionary]) { $Node[$k] } else { $Node.$k }
            $childPath = if ($Prefix) { "$Prefix.$k" } else { "$k" }
            if (Test-Ignored $childPath) { continue }
            foreach ($kv in (ConvertTo-FlatMap -Node $child -Prefix $childPath).GetEnumerator()) { $map[$kv.Key] = $kv.Value }
        }
        return $map
    }

    if ($Node -is [System.Collections.IEnumerable] -and $Node -isnot [string]) {
        $items = @($Node)
        if ($items.Count -eq 0) { $map[$Prefix] = '[]'; return $map }
        $i = 0
        foreach ($item in $items) {
            $idField = $null
            if ($item -is [System.Management.Automation.PSCustomObject] -or $item -is [System.Collections.IDictionary]) {
                foreach ($candidate in @('key', 'name', 'command', 'index', 'sourceIdentifier', 'kind', 'id')) {
                    $has = if ($item -is [System.Collections.IDictionary]) { $item.Contains($candidate) } else { $null -ne $item.PSObject.Properties[$candidate] }
                    if ($has) { $idField = $candidate; break }
                }
            }
            $segment = if ($idField) { "[$idField=$($item.$idField)]" } else { "[$i]" }
            $childPath = if ($Prefix) { "$Prefix$segment" } else { $segment }
            if (Test-Ignored $childPath) { continue }
            foreach ($kv in (ConvertTo-FlatMap -Node $item -Prefix $childPath).GetEnumerator()) { $map[$kv.Key] = $kv.Value }
            $i++
        }
        return $map
    }

    $map[$Prefix] = "$Node"
    return $map
}

function Read-Snapshot {
    param([string]$Path)
    $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    if (-not $raw) { Write-Error "快照为空：$Path"; exit 2 }
    return ($raw | ConvertFrom-Json)
}

$beforeMap = ConvertTo-FlatMap -Node (Read-Snapshot $Before) -Prefix ''
$afterMap = ConvertTo-FlatMap -Node (Read-Snapshot $After) -Prefix ''

$allKeys = @($beforeMap.Keys) + @($afterMap.Keys) | Sort-Object -Unique

$removed = New-Object System.Collections.Generic.List[string]
$added = New-Object System.Collections.Generic.List[string]
$changed = New-Object System.Collections.Generic.List[string]
$same = New-Object System.Collections.Generic.List[string]

foreach ($k in $allKeys) {
    $inBefore = $beforeMap.Contains($k)
    $inAfter = $afterMap.Contains($k)
    if ($inBefore -and -not $inAfter) { $removed.Add("$k  =>  $($beforeMap[$k])"); continue }
    if ($inAfter -and -not $inBefore) { $added.Add("$k  =>  $($afterMap[$k])"); continue }
    if ("$($beforeMap[$k])" -ceq "$($afterMap[$k])") {
        if ($ShowUnchanged) { $same.Add($k) }
        continue
    }
    $changed.Add("$k  :  $($beforeMap[$k])  ->  $($afterMap[$k])")
}

$lines = New-Object System.Collections.Generic.List[string]
$lines.Add("# snapshot diff")
$lines.Add("before: $Before")
$lines.Add("after : $After")
$lines.Add("ignored: $(if ($script:Ignores.Count) { $script:Ignores -join ', ' } else { '(none)' })")
$lines.Add("")
$lines.Add("removed ($($removed.Count))")
$removed | ForEach-Object { $lines.Add("  - $_") }
$lines.Add("")
$lines.Add("added ($($added.Count))")
$added | ForEach-Object { $lines.Add("  + $_") }
$lines.Add("")
$lines.Add("changed ($($changed.Count))")
$changed | ForEach-Object { $lines.Add("  ~ $_") }
if ($ShowUnchanged) {
    $lines.Add("")
    $lines.Add("unchanged ($($same.Count))")
    $same | ForEach-Object { $lines.Add("  = $_") }
}

$report = ($lines -join "`n") + "`n"
if ($OutFile) {
    [System.IO.File]::WriteAllText($OutFile, $report, [System.Text.UTF8Encoding]::new($false))
}
Write-Output $report.TrimEnd()

$total = $removed.Count + $added.Count + $changed.Count
Write-Output ("SUMMARY removed={0} added={1} changed={2}" -f $removed.Count, $added.Count, $changed.Count)
exit $(if ($total -gt 0) { 1 } else { 0 })
