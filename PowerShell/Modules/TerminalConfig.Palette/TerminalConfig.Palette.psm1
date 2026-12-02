#Requires -Version 7.0
<#
.SYNOPSIS
  品牌调色板：PowerShell 与 Git Bash 两侧的唯一色源（DEC-015）。

.DESCRIPTION
  语义名 → ANSI 24-bit 色值。调用方只写语义名，不写色值，改配色只改这里。
  生成物 `Bash/lib/00-colors.sh` 由 New-ErgeBashColors 产出，不再手写。

  迁移期兼容：旧变量名（neonPink 等）由 Get-ErgePalette -Legacy 返回，
  让尚未迁移的脚本继续可用。
#>

$script:PaletteDefinition = [ordered]@{
    brand     = @{ Rgb = '193;137;252'; Legacy = 'electricPurple' }
    accent    = @{ Rgb = '251;108;160'; Legacy = 'neonPink' }
    info      = @{ Rgb = '0;188;197';   Legacy = 'neonCyan' }
    link      = @{ Rgb = '59;156;246';  Legacy = 'cyberBlue' }
    ok        = @{ Rgb = '17;188;109';  Legacy = 'neonGreen' }
    warn      = @{ Rgb = '230;152;37';  Legacy = 'fluorescentOrange' }
    danger    = @{ Rgb = '233;110;80';  Legacy = 'laserRed' }
    highlight = @{ Rgb = '183;184;64';  Legacy = 'neonYellow' }
    text      = @{ Rgb = '219;215;205'; Legacy = 'neonWhite' }
    muted     = @{ Rgb = '102;105;111'; Legacy = 'gray' }
}

function Get-ErgePalette {
    <#
    .SYNOPSIS
        返回语义名 → 颜色码的有序字典。
    .PARAMETER Format
        Ansi（默认，含 ESC 前缀与 reset）或 Plain（仅 "R;G;B"）。
    .PARAMETER Legacy
        同时返回旧变量名到同一色值的映射，供迁移期未改写的脚本使用。
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [ValidateSet('Ansi', 'Plain')]
        [string]$Format = 'Ansi',
        [switch]$Legacy
    )

    $esc = [char]27
    $palette = [ordered]@{}
    foreach ($name in $script:PaletteDefinition.Keys) {
        $rgb = $script:PaletteDefinition[$name].Rgb
        $palette[$name] = if ($Format -eq 'Ansi') { "$esc[38;2;${rgb}m" } else { $rgb }
    }
    if ($Format -eq 'Ansi') {
        $palette['reset'] = "$esc[0m"
        $palette['esc'] = "$esc"
    }
    if ($Legacy) {
        foreach ($name in $script:PaletteDefinition.Keys) {
            $palette[$script:PaletteDefinition[$name].Legacy] = $palette[$name]
        }
    }
    return $palette
}

function Get-ErgePaletteName {
    <#
    .SYNOPSIS
        列出语义名与旧变量名的对照（供文档与测试使用）。
    #>
    [CmdletBinding()]
    param()
    foreach ($name in $script:PaletteDefinition.Keys) {
        [pscustomobject]@{
            Semantic = $name
            Legacy   = $script:PaletteDefinition[$name].Legacy
            Rgb      = $script:PaletteDefinition[$name].Rgb
        }
    }
}

function New-ErgeBashColors {
    <#
    .SYNOPSIS
        生成 Bash/lib/00-colors.sh 的内容（DEC-016 同一生成机制）。
    .DESCRIPTION
        同时输出语义名与旧变量名：10-logo / 30-welcome / 60-prompt 仍引用旧名，
        迁移完成后旧名可删，删之前两侧颜色已经同源。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $lines = @(
        '# =========================================='
        '# 颜色配置（ANSI 24-bit True Color）'
        '# 模块：00-colors.sh'
        '#'
        '# 本文件由 tools/profile/New-ProfileArtifact.ps1 从调色板生成，请勿手改。'
        '# 真源：PowerShell/Modules/TerminalConfig.Palette/TerminalConfig.Palette.psm1'
        '# =========================================='
        "ESC=`$'\033'"
        'reset="${ESC}[0m"'
        ''
    )
    foreach ($name in $script:PaletteDefinition.Keys) {
        $rgb = $script:PaletteDefinition[$name].Rgb
        $legacy = $script:PaletteDefinition[$name].Legacy
        $lines += "# 语义名 $name（旧名 $legacy）"
        $lines += "${name}=`"`${ESC}[38;2;${rgb}m`""
        $lines += $legacy + '="${' + $name + '}"'
        $lines += ''
    }
    return ($lines -join "`n")
}

Export-ModuleMember -Function Get-ErgePalette, Get-ErgePaletteName, New-ErgeBashColors
