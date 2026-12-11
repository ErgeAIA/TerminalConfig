#Requires -Version 7.0
<#
.SYNOPSIS
  测量 Git Bash 登录交互 shell 的启动耗时（独立子进程，每轮取 Stopwatch）。

.DESCRIPTION
  默认跑 10 轮 `bash --login -i -c exit`，输出每轮毫秒数与 p50/p95。
  用于优化前后对比，不修改任何配置。

.EXAMPLE
  pwsh -NoProfile -File tools\Measure-Startup.ps1
  pwsh -NoProfile -File tools\Measure-Startup.ps1 -Rounds 15
#>
[CmdletBinding()]
param(
    [string]$BashPath = 'C:\Program Files\Git\bin\bash.exe',
    [ValidateRange(1, 100)]
    [int]$Rounds = 10
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $BashPath)) {
    throw "找不到 bash：$BashPath"
}

$samples = [System.Collections.Generic.List[double]]::new()
for ($i = 1; $i -le $Rounds; $i++) {
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    & $BashPath --login -i -c exit 2>$null | Out-Null
    $stopwatch.Stop()
    $ms = [math]::Round($stopwatch.Elapsed.TotalMilliseconds, 1)
    $samples.Add($ms)
    '{0,2}: {1,8} ms' -f $i, $ms
}

$sorted = @($samples | Sort-Object)
function Get-Percentile {
    param([double[]]$Values, [double]$Percentile)
    $index = [math]::Min($Values.Count - 1, [int][math]::Ceiling(($Values.Count - 1) * $Percentile))
    $Values[$index]
}

'{0} 轮：p50={1} ms  p95={2} ms  min={3} ms  max={4} ms' -f `
    $Rounds,
    (Get-Percentile -Values $sorted -Percentile 0.5),
    (Get-Percentile -Values $sorted -Percentile 0.95),
    $sorted[0],
    $sorted[-1]
