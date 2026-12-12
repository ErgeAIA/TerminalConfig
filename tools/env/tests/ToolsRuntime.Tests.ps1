#Requires -Version 7.0
<#
.SYNOPSIS
  Bash/lib/45-tools.sh 的运行时语义（Git Bash 实测；无 Git Bash 时 Skip）。

.DESCRIPTION
  用临时 PATH 桩（假 eza / fd 脚本）断言：
    有 eza + 组开启 → ll / la / lt 指向 eza，参数与 PowerShell 侧一致
    无 eza          → 保持 40-aliases.sh 的 ll / la，lt 不定义
    组关闭          → 即使有 eza 也不接管别名
    有 fd           → 设置 FZF_DEFAULT_COMMAND / FZF_CTRL_T_COMMAND
    无 fd           → 两个变量都不设置
    用户已自定义    → 保留用户值，不覆盖
#>
BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
    $script:Bash = $null
    foreach ($candidate in @(
            'C:\Program Files\Git\bin\bash.exe',
            'C:\Program Files\Git\usr\bin\bash.exe'
        )) {
        if (Test-Path -LiteralPath $candidate) { $script:Bash = $candidate; break }
    }
    if (-not $script:Bash) {
        $cmd = Get-Command bash -CommandType Application -ErrorAction Ignore
        # 排除 WSL 的 System32\bash.exe：它不是 Git Bash，PATH/工具集不同
        if ($cmd -and $cmd.Source -notmatch '\\System32\\') { $script:Bash = $cmd.Source }
    }

    function ConvertTo-ErgeUnixPath {
        param([string]$Path)
        $full = [System.IO.Path]::GetFullPath($Path)
        return ('/' + $full.Substring(0, 1).ToLowerInvariant() + ($full.Substring(2) -replace '\\', '/'))
    }

    function New-ErgeToolBin {
        param([string[]]$Names = @())
        $dir = Join-Path ([System.IO.Path]::GetTempPath()) ("erge-tools-{0}" -f ([guid]::NewGuid().ToString('N')))
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        foreach ($name in $Names) {
            [System.IO.File]::WriteAllText((Join-Path $dir $name), "#!/bin/sh`nexit 0`n")
        }
        if (@($Names).Count -gt 0 -and $script:Bash) {
            $unixDir = ConvertTo-ErgeUnixPath $dir
            & $script:Bash --noprofile --norc -c "chmod +x '$unixDir'/*" 2>&1 | Out-Null
        }
        return $dir
    }

    function Invoke-ToolsHarness {
        param(
            [ValidateSet('0', '1')][string]$Group = '1',
            [switch]$WithEza,
            [switch]$WithFd,
            [string]$PresetFzf = ''
        )

        $cacheHome = Join-Path ([System.IO.Path]::GetTempPath()) ("erge-tools-home-{0}" -f ([guid]::NewGuid().ToString('N')))
        New-Item -ItemType Directory -Path $cacheHome -Force | Out-Null

        $names = @()
        if ($WithEza) { $names += 'eza' }
        if ($WithFd) { $names += 'fd' }
        $bin = New-ErgeToolBin -Names $names

        $homeUnix = ConvertTo-ErgeUnixPath $cacheHome
        $repoUnix = ConvertTo-ErgeUnixPath $script:RepoRoot
        $binUnix = ConvertTo-ErgeUnixPath $bin

        $preset = if ($PresetFzf) {
            "export FZF_DEFAULT_COMMAND='$PresetFzf'`nunset FZF_CTRL_T_COMMAND"
        }
        else {
            'unset FZF_DEFAULT_COMMAND FZF_CTRL_T_COMMAND'
        }

        $scriptText = @'
set +e
export HOME='__HOME__'
unset LOCALAPPDATA
export PATH='__BIN__'
export _ERGE_GROUP_tools_modern_cli='__GROUP__'
__PRESET__
source '__REPO__/Bash/lib/40-aliases.sh'
source '__REPO__/Bash/lib/45-tools.sh'
echo "LL=$(alias ll 2>/dev/null)"
echo "LA=$(alias la 2>/dev/null)"
echo "LT=$(alias lt 2>/dev/null)"
echo "FZF_DEFAULT=${FZF_DEFAULT_COMMAND:-}"
echo "FZF_CTRL_T=${FZF_CTRL_T_COMMAND:-}"
'@

        $scriptText = $scriptText.
            Replace('__HOME__', $homeUnix).
            Replace('__BIN__', $binUnix).
            Replace('__GROUP__', $Group).
            Replace('__REPO__', $repoUnix).
            Replace('__PRESET__', $preset)

        try {
            $out = & $script:Bash --noprofile --norc -c $scriptText 2>&1
            $result = @{}
            foreach ($line in @($out)) {
                if ("$line" -match '^([A-Z_]+)=(.*)$') { $result[$Matches[1]] = $Matches[2] }
            }
            return [pscustomobject]$result
        }
        finally {
            Remove-Item -LiteralPath $cacheHome -Recurse -Force -ErrorAction Ignore
            Remove-Item -LiteralPath $bin -Recurse -Force -ErrorAction Ignore
        }
    }
}

Describe 'Bash 45-tools.sh 运行时语义' {
    It '有 eza 且组开启时 ll / la / lt 指向 eza' {
        if (-not $script:Bash) { Set-ItResult -Skipped -Because '未找到 Git Bash'; return }
        $r = Invoke-ToolsHarness -Group '1' -WithEza
        $r.LL | Should -Match 'eza --long --all --git --group-directories-first --color=auto'
        $r.LA | Should -Match 'eza --all --group-directories-first --color=auto'
        $r.LT | Should -Match 'eza --tree --level=2 --group-directories-first --color=auto'
    }

    It '无 eza 时保持 40-aliases 的 ll / la，且 lt 不定义' {
        if (-not $script:Bash) { Set-ItResult -Skipped -Because '未找到 Git Bash'; return }
        $r = Invoke-ToolsHarness -Group '1'
        $r.LL | Should -Match ([regex]::Escape("alias ll='ls -la --color=auto'"))
        $r.LA | Should -Match ([regex]::Escape("alias la='ls -A --color=auto'"))
        $r.LT | Should -Be ''
    }

    It '组关闭时即使有 eza 也不接管别名' {
        if (-not $script:Bash) { Set-ItResult -Skipped -Because '未找到 Git Bash'; return }
        $r = Invoke-ToolsHarness -Group '0' -WithEza
        $r.LL | Should -Match ([regex]::Escape("alias ll='ls -la --color=auto'"))
        $r.LT | Should -Be ''
    }

    It '有 fd 时设置两个 FZF 变量' {
        if (-not $script:Bash) { Set-ItResult -Skipped -Because '未找到 Git Bash'; return }
        $r = Invoke-ToolsHarness -Group '1' -WithFd
        $r.FZF_DEFAULT | Should -Be 'fd --type f --hidden --follow --exclude .git'
        $r.FZF_CTRL_T | Should -Be 'fd --type f --hidden --follow --exclude .git'
    }

    It '无 fd 时两个 FZF 变量都不设置' {
        if (-not $script:Bash) { Set-ItResult -Skipped -Because '未找到 Git Bash'; return }
        $r = Invoke-ToolsHarness -Group '1'
        $r.FZF_DEFAULT | Should -Be ''
        $r.FZF_CTRL_T | Should -Be ''
    }

    It '用户已有的 FZF_DEFAULT_COMMAND 不被覆盖，缺失的另一个仍补默认' {
        if (-not $script:Bash) { Set-ItResult -Skipped -Because '未找到 Git Bash'; return }
        $r = Invoke-ToolsHarness -Group '1' -WithFd -PresetFzf 'custom-fd'
        $r.FZF_DEFAULT | Should -Be 'custom-fd'
        $r.FZF_CTRL_T | Should -Be 'fd --type f --hidden --follow --exclude .git'
    }
}
