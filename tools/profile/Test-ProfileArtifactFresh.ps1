#Requires -Version 7.0
<#
.SYNOPSIS
  判断 PowerShell 启动产物是否新鲜（profile 热路径与单测共用）。

.DESCRIPTION
  只比较产物头部记录的「输入文件 mtime(Ticks) + size」与仓库路径：
  不读 JSON、不导入模块、不探测外部工具版本，每次开窗执行也只花几毫秒。

  头部格式由 tools/profile/New-ProfileArtifact.ps1 写入：
    # TerminalConfig profile artifact v1
    # repo<TAB><repoRoot>
    # file<TAB><path><TAB><ticks><TAB><size>    （生成时文件缺失写 # file<TAB><path><TAB>missing）
    # tool<TAB><name><TAB><version><TAB><path>  （仅供诊断，不参与判断）
    # code

  本文件只定义函数，dot-source 时无副作用（避免 profile 加载时被顶部代码打扰）。
#>

function Test-ProfileArtifactFresh {
    <#
    .SYNOPSIS
        产物存在、头部完整、仓库路径一致且全部输入文件 mtime/size 未变时返回 $true。
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$RepoRoot
    )

    if (-not (Test-Path -LiteralPath $Path)) { return $false }

    $lines = $null
    try { $lines = [System.IO.File]::ReadAllLines($Path) } catch { return $false }
    if ($null -eq $lines -or $lines.Count -lt 3) { return $false }
    if ($lines[0] -ne '# TerminalConfig profile artifact v1') { return $false }
    if ($lines[1] -ne ("# repo`t" + $RepoRoot)) { return $false }

    $sawCode = $false
    for ($i = 2; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        if ($line -eq '# code') { $sawCode = $true; break }
        if (-not $line.StartsWith("# file`t")) { continue }

        $parts = $line.Split("`t")
        if ($parts.Count -lt 3) { return $false }

        $item = Get-Item -LiteralPath $parts[1] -Force -ErrorAction Ignore
        if ($parts[2] -eq 'missing') {
            if ($item) { return $false }
            continue
        }
        if (-not $item -or $parts.Count -lt 4) { return $false }
        if ("$($item.LastWriteTimeUtc.Ticks)" -ne $parts[2]) { return $false }
        if ("$($item.Length)" -ne $parts[3]) { return $false }
    }
    return $sawCode
}
