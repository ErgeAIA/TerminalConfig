#Requires -Version 7.0
<#
.SYNOPSIS
  Bash/lib/60-prompt.sh 的运行时语义矩阵（Git Bash 实测；无 Git Bash 时 Skip）。

.DESCRIPTION
  回归背景：删除旧的 brand.prompt 早退后，两组都关时仍会加载 oh-my-posh。
  这里用真实的 Git Bash 跑一个最小 harness（不加载 .bashrc），断言：
    两组都关        → 不加载 omp / starship，不改 PROMPT_COMMAND
    brand=1 + omp   → 走 omp
    brand=1 无 omp  → 自绘 _erge_prompt
    starship=1 可用 → 走 starship 并导出 STARSHIP_CONFIG
    starship=1 缺失且 brand=0 → 保持默认提示符（不得私自启用已关闭的 brand.prompt）
    两组都开        → starship 优先
  工具可用性用 shell 函数桩替代真实可执行文件，保证 CI 与开发机结果一致。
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

    function Invoke-PromptHarness {
        param(
            [ValidateSet('0', '1')][string]$Brand = '1',
            [ValidateSet('0', '1')][string]$Starship = '0',
            [switch]$WithOmp,
            [switch]$WithStarship
        )

        # 变量名不能叫 $home：PowerShell 变量大小写不敏感，会撞只读自动变量 $HOME
        $cacheHome = Join-Path ([System.IO.Path]::GetTempPath()) ("erge-prompt-{0}" -f ([guid]::NewGuid().ToString('N')))
        New-Item -ItemType Directory -Path $cacheHome -Force | Out-Null
        $homeUnix = ConvertTo-ErgeUnixPath $cacheHome
        $repoUnix = ConvertTo-ErgeUnixPath $script:RepoRoot

        $stubs = ''
        if ($WithOmp) {
            $stubs += 'oh-my-posh() { if [ "$1" = init ]; then printf "%s\n" ''_omp_hook() { :; }; PROMPT_COMMAND="_omp_hook"''; fi; }' + "`n"
        }
        if ($WithStarship) {
            $stubs += 'starship() { if [ "$1" = init ]; then printf "%s\n" ''starship_precmd() { :; }''; fi; }' + "`n"
        }

        $scriptText = @'
set +e
export HOME='__HOME__'
unset LOCALAPPDATA
# 隔离宿主 PATH：工具可用性只由下面的 shell 函数桩决定，避免开发机已装 omp/starship 干扰
export PATH='/nonexistent'
export TERMINAL_CONFIG_ROOT='__REPO__'
export _ERGE_GROUP_brand_prompt='__BRAND__'
export _ERGE_GROUP_brand_prompt_starship='__STARSHIP__'
unset PROMPT_COMMAND STARSHIP_CONFIG
__STUBS__
source '__REPO__/Bash/lib/01-cache.sh'
source '__REPO__/Bash/lib/60-prompt.sh'
echo "OMP_HOOK=$(declare -F _omp_hook >/dev/null 2>&1 && echo 1 || echo 0)"
echo "STARSHIP_HOOK=$(declare -F starship_precmd >/dev/null 2>&1 && echo 1 || echo 0)"
echo "SELF_PROMPT=$([ "${PROMPT_COMMAND:-}" = "_erge_prompt" ] && echo 1 || echo 0)"
echo "PROMPT_COMMAND=${PROMPT_COMMAND:-}"
echo "STARSHIP_CONFIG=${STARSHIP_CONFIG:-}"
'@

        $scriptText = $scriptText.
            Replace('__HOME__', $homeUnix).
            Replace('__REPO__', $repoUnix).
            Replace('__BRAND__', $Brand).
            Replace('__STARSHIP__', $Starship).
            Replace('__STUBS__', $stubs)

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
        }
    }
}

Describe 'Bash 60-prompt.sh 运行时语义矩阵' {
    It '两组都关时不加载 omp、不改 PROMPT_COMMAND' {
        if (-not $script:Bash) { Set-ItResult -Skipped -Because '未找到 Git Bash'; return }
        $r = Invoke-PromptHarness -Brand '0' -Starship '0'
        $r.OMP_HOOK | Should -Be '0'
        $r.STARSHIP_HOOK | Should -Be '0'
        $r.SELF_PROMPT | Should -Be '0'
        $r.PROMPT_COMMAND | Should -Be ''
        $r.STARSHIP_CONFIG | Should -Be ''
    }

    It 'brand=1 且 omp 可用时走 omp' {
        if (-not $script:Bash) { Set-ItResult -Skipped -Because '未找到 Git Bash'; return }
        $r = Invoke-PromptHarness -Brand '1' -Starship '0' -WithOmp
        $r.OMP_HOOK | Should -Be '1'
        $r.STARSHIP_HOOK | Should -Be '0'
        $r.SELF_PROMPT | Should -Be '0'
    }

    It 'brand=1 且 omp 缺失时回退自绘提示符' {
        if (-not $script:Bash) { Set-ItResult -Skipped -Because '未找到 Git Bash'; return }
        $r = Invoke-PromptHarness -Brand '1' -Starship '0'
        $r.OMP_HOOK | Should -Be '0'
        $r.SELF_PROMPT | Should -Be '1'
        $r.PROMPT_COMMAND | Should -Be '_erge_prompt'
    }

    It 'starship=1 且可用时走 starship 并导出 STARSHIP_CONFIG' {
        if (-not $script:Bash) { Set-ItResult -Skipped -Because '未找到 Git Bash'; return }
        $r = Invoke-PromptHarness -Brand '0' -Starship '1' -WithStarship
        $r.STARSHIP_HOOK | Should -Be '1'
        $r.OMP_HOOK | Should -Be '0'
        $r.SELF_PROMPT | Should -Be '0'
        $expected = (ConvertTo-ErgeUnixPath $script:RepoRoot) + '/Shared/starship.toml'
        $r.STARSHIP_CONFIG | Should -Be $expected
    }

    It 'starship=1 但缺失且 brand=0 时保持默认提示符' {
        if (-not $script:Bash) { Set-ItResult -Skipped -Because '未找到 Git Bash'; return }
        $r = Invoke-PromptHarness -Brand '0' -Starship '1'
        $r.OMP_HOOK | Should -Be '0'
        $r.STARSHIP_HOOK | Should -Be '0'
        $r.SELF_PROMPT | Should -Be '0'
        $r.PROMPT_COMMAND | Should -Be ''
    }

    It '两组都开时 starship 优先' {
        if (-not $script:Bash) { Set-ItResult -Skipped -Because '未找到 Git Bash'; return }
        $r = Invoke-PromptHarness -Brand '1' -Starship '1' -WithOmp -WithStarship
        $r.STARSHIP_HOOK | Should -Be '1'
        $r.OMP_HOOK | Should -Be '0'
        $r.SELF_PROMPT | Should -Be '0'
    }
}
