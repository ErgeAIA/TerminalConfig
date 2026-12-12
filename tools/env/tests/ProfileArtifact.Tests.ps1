#Requires -Version 7.0
<#
.SYNOPSIS
  PowerShell 启动产物（New-ProfileArtifact -Target PowerShell）与指纹判断的单测。

.DESCRIPTION
  只验证生成结果与新鲜度算法，不 dot-source 产物（那会加载 PSReadLine / oh-my-posh，
  属于环境相关行为，交给 tools/Snapshot-Env.ps1 与真机验收覆盖）。
#>
BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
    $script:Generator = Join-Path $script:RepoRoot 'tools\profile\New-ProfileArtifact.ps1'
    $script:ManifestPath = Join-Path $script:RepoRoot 'tools\profile\groups.json'
    $script:LocalPath = Join-Path $script:RepoRoot 'profile.local.json'
    . (Join-Path $script:RepoRoot 'tools\profile\Test-ProfileArtifactFresh.ps1')

    function Write-TestHeaderArtifact {
        param([string]$Path, [string[]]$Body = @('# code'))
        $lines = @(
            '# TerminalConfig profile artifact v1'
            ("# repo`t" + $script:RepoRoot)
        ) + $Body
        [System.IO.File]::WriteAllText($Path, ($lines -join "`n") + "`n", [System.Text.UTF8Encoding]::new($false))
    }
}

Describe 'PowerShell 启动产物生成' {
    It '生成带指纹头与 # code 终止行的产物，且自身可通过新鲜度检查' {
        $cache = Join-Path $TestDrive 'cache-default'
        & $script:Generator -Target PowerShell -CacheDir $cache | Out-Null
        $artifact = Join-Path $cache 'profile.generated.ps1'
        $artifact | Should -Exist

        $lines = [System.IO.File]::ReadAllLines($artifact)
        $lines[0] | Should -Be '# TerminalConfig profile artifact v1'
        $lines[1] | Should -Be ("# repo`t" + $script:RepoRoot)
        $lines | Should -Contain '# code'
        @($lines | Where-Object { $_ -match '^# tool\toh-my-posh\t' }).Count | Should -BeGreaterThan 0

        Test-ProfileArtifactFresh -Path $artifact -RepoRoot $script:RepoRoot | Should -BeTrue
        @(Get-ChildItem -LiteralPath $cache -Filter '*.tmp').Count | Should -Be 0
    }

    It '产物可被 PowerShell 解析（无语法错误）' {
        $cache = Join-Path $TestDrive 'cache-parse'
        & $script:Generator -Target PowerShell -CacheDir $cache | Out-Null
        $artifact = Join-Path $cache 'profile.generated.ps1'

        $errors = $null
        $tokens = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($artifact, [ref]$tokens, [ref]$errors)
        @($errors).Count | Should -Be 0
    }

    It '用户关闭的组不进入产物，其余组仍在' {
        $cache = Join-Path $TestDrive 'cache-disabled'
        $local = Join-Path $TestDrive 'profile.local.json'
        $json = '{"schemaVersion":1,"disabled":["keybind.menu-complete"],"enabled":[]}'
        [System.IO.File]::WriteAllText($local, $json, [System.Text.UTF8Encoding]::new($false))

        & $script:Generator -Target PowerShell -CacheDir $cache -LocalPath $local 6>&1 | Out-Null
        $content = Get-Content -LiteralPath (Join-Path $cache 'profile.generated.ps1') -Raw

        $content | Should -Not -Match "Chord 'Tab'"
        $content | Should -Match "Chord 'UpArrow'"
        $content | Should -Match 'function global:erge'
    }

    It '产物包含已启用组的集成初始化（zoxide / 预测器 / OnIdle）' {
        $cache = Join-Path $TestDrive 'cache-integration'
        & $script:Generator -Target PowerShell -CacheDir $cache | Out-Null
        $content = Get-Content -LiteralPath (Join-Path $cache 'profile.generated.ps1') -Raw

        # zoxide 可用时生成器内嵌其 init 输出（含 __zoxide_hook）；干净 runner 上没有 zoxide，
        # 按设计退化为开窗时懒加载，因此按本机能力断言对应形态。
        if (Get-Command zoxide -CommandType Application -ErrorAction Ignore) {
            $content | Should -Match '__zoxide_hook'
        }
        else {
            $content | Should -Match 'zoxide init powershell'
        }
        $content | Should -Match 'ZoxidePredictor'
        $content | Should -Match 'PowerShell\.OnIdle'
        $content | Should -Match 'Set-PSReadLineOption -PredictionSource HistoryAndPlugin'
    }
}

Describe '启动产物指纹判断' {
    It '文件 mtime/size 未变时判为新鲜' {
        $inputFile = Join-Path $TestDrive 'input.txt'
        [System.IO.File]::WriteAllText($inputFile, 'hello')
        $item = Get-Item -LiteralPath $inputFile
        $artifact = Join-Path $TestDrive 'fp-fresh.ps1'
        Write-TestHeaderArtifact -Path $artifact -Body @(
            ("# file`t{0}`t{1}`t{2}" -f $inputFile, $item.LastWriteTimeUtc.Ticks, $item.Length)
            '# code'
        )

        Test-ProfileArtifactFresh -Path $artifact -RepoRoot $script:RepoRoot | Should -BeTrue
    }

    It '输入文件 size 变化后判为过期' {
        $inputFile = Join-Path $TestDrive 'input-size.txt'
        [System.IO.File]::WriteAllText($inputFile, 'hello')
        $item = Get-Item -LiteralPath $inputFile
        $artifact = Join-Path $TestDrive 'fp-size.ps1'
        Write-TestHeaderArtifact -Path $artifact -Body @(
            ("# file`t{0}`t{1}`t{2}" -f $inputFile, $item.LastWriteTimeUtc.Ticks, $item.Length)
            '# code'
        )

        Add-Content -LiteralPath $inputFile -Value 'more'
        Test-ProfileArtifactFresh -Path $artifact -RepoRoot $script:RepoRoot | Should -BeFalse
    }

    It '输入文件 mtime 变化后判为过期' {
        $inputFile = Join-Path $TestDrive 'input-mtime.txt'
        [System.IO.File]::WriteAllText($inputFile, 'hello')
        $item = Get-Item -LiteralPath $inputFile
        $artifact = Join-Path $TestDrive 'fp-mtime.ps1'
        Write-TestHeaderArtifact -Path $artifact -Body @(
            ("# file`t{0}`t{1}`t{2}" -f $inputFile, $item.LastWriteTimeUtc.Ticks, $item.Length)
            '# code'
        )

        (Get-Item -LiteralPath $inputFile).LastWriteTimeUtc = $item.LastWriteTimeUtc.AddSeconds(5)
        Test-ProfileArtifactFresh -Path $artifact -RepoRoot $script:RepoRoot | Should -BeFalse
    }

    It '生成时缺失的文件后来出现也判为过期' {
        $inputFile = Join-Path $TestDrive 'not-yet.txt'
        Remove-Item -LiteralPath $inputFile -ErrorAction Ignore
        $artifact = Join-Path $TestDrive 'fp-missing.ps1'
        Write-TestHeaderArtifact -Path $artifact -Body @(
            ("# file`t{0}`tmissing" -f $inputFile)
            '# code'
        )

        Test-ProfileArtifactFresh -Path $artifact -RepoRoot $script:RepoRoot | Should -BeTrue
        [System.IO.File]::WriteAllText($inputFile, 'now here')
        Test-ProfileArtifactFresh -Path $artifact -RepoRoot $script:RepoRoot | Should -BeFalse
    }

    It '仓库路径不一致或缺少 # code 时判为过期' {
        $artifact = Join-Path $TestDrive 'fp-broken.ps1'
        Write-TestHeaderArtifact -Path $artifact
        Test-ProfileArtifactFresh -Path $artifact -RepoRoot ($script:RepoRoot + '\other') | Should -BeFalse

        [System.IO.File]::WriteAllText($artifact, "# TerminalConfig profile artifact v1`n# repo`t$($script:RepoRoot)`n")
        Test-ProfileArtifactFresh -Path $artifact -RepoRoot $script:RepoRoot | Should -BeFalse
    }
}

Describe '提示符引擎产物（starship / oh-my-posh）' {
    BeforeAll {
        $script:StarshipLocal = Join-Path $TestDrive 'starship.local.json'
        $json = '{"schemaVersion":1,"disabled":["brand.prompt"],"enabled":["brand.prompt.starship"]}'
        [System.IO.File]::WriteAllText($script:StarshipLocal, $json, [System.Text.UTF8Encoding]::new($false))
        $script:StarshipToml = Join-Path $script:RepoRoot 'Shared\starship.toml'
    }

    It '启用 starship 时产物含 STARSHIP_CONFIG 与 starship init，且无 omp init' {
        $cache = Join-Path $TestDrive 'cache-starship'
        & $script:Generator -Target PowerShell -CacheDir $cache -LocalPath $script:StarshipLocal 6>&1 | Out-Null
        $content = Get-Content -LiteralPath (Join-Path $cache 'profile.generated.ps1') -Raw

        $content | Should -Match 'STARSHIP_CONFIG'
        $content | Should -Match ([regex]::Escape($script:StarshipToml))
        $content | Should -Match 'starship init powershell|New-Module starship'
        $content | Should -Not -Match 'oh-my-posh init'
        # starship 可执行文件与 toml 都必须进入指纹（缺失时不强求 exe 行）
        $content | Should -Match ([regex]::Escape("# file`t$($script:StarshipToml)`t"))
        if (Get-Command starship -CommandType Application -ErrorAction Ignore) {
            $content | Should -Match ([regex]::Escape('starship.exe'))
        }
    }

    It '启用 brand.prompt 时产物含 omp init，且无 starship 段' {
        $cache = Join-Path $TestDrive 'cache-omp'
        & $script:Generator -Target PowerShell -CacheDir $cache 6>&1 | Out-Null
        $content = Get-Content -LiteralPath (Join-Path $cache 'profile.generated.ps1') -Raw

        $content | Should -Match 'oh-my-posh'
        $content | Should -Not -Match 'STARSHIP_CONFIG'
        $content | Should -Not -Match 'New-Module starship'
    }

    It '05-groups 按选择生成互斥提示符 flag（两个方向）' {
        $outDir = Join-Path $TestDrive 'bashout'
        New-Item -ItemType Directory -Path $outDir -Force | Out-Null

        & $script:Generator -Target Bash -BashOutputDir $outDir -LocalPath $script:StarshipLocal 6>&1 | Out-Null
        $content = Get-Content -LiteralPath (Join-Path $outDir '05-groups.sh') -Raw
        $content | Should -Match '_ERGE_GROUP_brand_prompt_starship=1'
        $content | Should -Match '_ERGE_GROUP_brand_prompt=0'

        & $script:Generator -Target Bash -BashOutputDir $outDir 6>&1 | Out-Null
        $content = Get-Content -LiteralPath (Join-Path $outDir '05-groups.sh') -Raw
        $content | Should -Match '_ERGE_GROUP_brand_prompt=1'
        $content | Should -Match '_ERGE_GROUP_brand_prompt_starship=0'
    }
}
