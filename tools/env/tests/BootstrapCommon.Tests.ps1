# tools/env/tests/BootstrapCommon.Tests.ps1 —— Bootstrap 公共工具（PATH / 临时名 / 哈希）
# 注册表用例只写 HKCU 下的临时测试键，不触碰真实用户 PATH。
BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\BootstrapCommon.psm1') -Force
}

Describe 'Bootstrap 公共 · PATH 文本合并' {
    It '追加目录时保留原有顺序与空段' {
        $merged = Join-BootstrapPathText -Original 'C:\A;;D:\B;' -Directory 'E:\C'
        $merged | Should -BeExactly 'C:\A;;D:\B;;E:\C'
    }

    It '保留 %VAR% 原文，不展开为绝对路径' {
        $merged = Join-BootstrapPathText -Original 'C:\A;%USERPROFILE%\bin' -Directory 'D:\Tools\Pwsh7\'
        $merged | Should -BeExactly 'C:\A;%USERPROFILE%\bin;D:\Tools\Pwsh7'
    }

    It '已包含目标目录时不重复追加（忽略大小写与末尾反斜杠）' {
        Join-BootstrapPathText -Original 'C:\A;d:\tools\pwsh7\' -Directory 'D:\Tools\Pwsh7' |
            Should -BeExactly 'C:\A;d:\tools\pwsh7\'
        Join-BootstrapPathText -Original 'C:\A' -Directory 'c:\a' |
            Should -BeExactly 'C:\A'
    }

    It '原值为空时直接返回目标目录' {
        Join-BootstrapPathText -Original '' -Directory 'D:\Tools\Pwsh7\' |
            Should -BeExactly 'D:\Tools\Pwsh7'
    }
}

Describe 'Bootstrap 公共 · 临时文件路径' {
    It '每次生成不同的 GUID 名称，且保留扩展名' {
        $first = Get-BootstrapTempFilePath -Extension '.msi'
        $second = Get-BootstrapTempFilePath -Extension '.msi'
        $first | Should -Not -BeExactly $second
        $first | Should -Match '\.msi$'
        $second | Should -Match '\.msi$'
        [IO.Path]::GetDirectoryName($first) |
            Should -BeExactly ([IO.Path]::GetTempPath().TrimEnd('\'))
    }

    It '不传扩展名时生成无后缀目录占位路径' {
        Get-BootstrapTempFilePath | Should -Match 'bootstrap-[0-9a-f]{32}$'
    }
}

Describe 'Bootstrap 公共 · SHA-256 摘要解析与校验' {
    It '解析发布方单行 64 字节摘要（大小写归一）' {
        $text = "B2E5161A4E767B18965712A709DDB1B9C01E277A315DEB0E125637FA2E627A3C`n"
        Get-BootstrapHashFromText -Text $text |
            Should -BeExactly 'b2e5161a4e767b18965712a709ddb1b9c01e277a315deb0e125637fa2e627a3c'
    }

    It '按文件名从 hashes.sha256 风格清单取对应行' {
        $arm = 'a' * 64
        $msi = 'b' * 64
        $zip = 'c' * 64
        $text = @(
            "$arm  *PowerShell-7.6.11-win-arm64.msi"
            "$msi  *PowerShell-7.6.11-win-x64.msi"
            "$zip  *PowerShell-7.6.11-win-x64.zip"
        ) -join "`n"

        Get-BootstrapHashFromText -Text $text -FileName 'PowerShell-7.6.11-win-x64.msi' | Should -BeExactly $msi
        Get-BootstrapHashFromText -Text $text -FileName 'PowerShell-7.6.11-win-x64.zip' | Should -BeExactly $zip
        Get-BootstrapHashFromText -Text $text -FileName 'PowerShell-7.6.11-win-x86.msi' | Should -BeNullOrEmpty
    }

    It '读取 UTF-16（BOM）摘要文件' {
        $path = Join-Path $TestDrive 'hashes.sha256'
        $hash = 'd' * 64
        Set-Content -LiteralPath $path -Value "$hash  *PowerShell-7.6.11-win-x64.msi" -Encoding Unicode

        $text = Read-BootstrapTextFile -Path $path
        $text | Should -Match $hash
        Get-BootstrapHashFromText -Text $text -FileName 'PowerShell-7.6.11-win-x64.msi' | Should -BeExactly $hash
    }

    It '文件哈希匹配返回 True，不匹配返回 False，无摘要返回空' {
        $path = Join-Path $TestDrive 'asset.bin'
        [IO.File]::WriteAllBytes($path, [Text.Encoding]::UTF8.GetBytes('payload'))

        $actual = Get-BootstrapFileHash -Path $path
        $actual | Should -Match '^[0-9a-f]{64}$'
        Test-BootstrapFileHash -Path $path -ExpectedHash $actual | Should -BeTrue
        Test-BootstrapFileHash -Path $path -ExpectedHash ('0' * 64) | Should -BeFalse
        Test-BootstrapFileHash -Path $path -ExpectedHash '' | Should -BeNullOrEmpty
    }
}

Describe 'Bootstrap 公共 · 用户 PATH 注册表读写（临时键）' -Skip:($env:OS -ne 'Windows_NT') {
    BeforeEach {
        $script:TestSubKey = 'Software\TerminalConfig\Tests\PathBootstrap-' + [guid]::NewGuid().ToString('N')
        New-Item -Path ('HKCU:\' + $script:TestSubKey) -Force | Out-Null
    }

    AfterEach {
        Remove-Item -Path ('HKCU:\' + $script:TestSubKey) -Recurse -Force -ErrorAction Ignore
    }

    It '读取原始值保留 %VAR% 原文与 REG_EXPAND_SZ 类型' {
        New-ItemProperty -Path ('HKCU:\' + $script:TestSubKey) -Name 'Path' `
            -Value 'C:\A;%USERPROFILE%\bin' -PropertyType ExpandString -Force | Out-Null

        $value = Get-BootstrapUserPathValue -SubKey $script:TestSubKey
        $value.Exists | Should -BeTrue
        $value.Raw | Should -BeExactly 'C:\A;%USERPROFILE%\bin'
        $value.Kind | Should -Be ([Microsoft.Win32.RegistryValueKind]::ExpandString)
    }

    It '写回 REG_EXPAND_SZ 时保留类型、%VAR% 与空段，重复调用不重复追加' {
        New-ItemProperty -Path ('HKCU:\' + $script:TestSubKey) -Name 'Path' `
            -Value 'C:\A;;%USERPROFILE%\bin' -PropertyType ExpandString -Force | Out-Null

        $first = Add-BootstrapUserPath -Directory 'D:\Tools\Pwsh7\' -SubKey $script:TestSubKey
        $first.Changed | Should -BeTrue
        $first.LengthExceeded | Should -BeFalse

        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($script:TestSubKey, $false)
        try {
            $key.GetValue('Path', $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) |
                Should -BeExactly 'C:\A;;%USERPROFILE%\bin;D:\Tools\Pwsh7'
            $key.GetValueKind('Path') | Should -Be ([Microsoft.Win32.RegistryValueKind]::ExpandString)
        } finally {
            $key.Dispose()
        }

        $second = Add-BootstrapUserPath -Directory 'd:\tools\pwsh7' -SubKey $script:TestSubKey
        $second.Changed | Should -BeFalse
    }

    It '原值为 REG_SZ 时写回仍为 REG_SZ' {
        New-ItemProperty -Path ('HKCU:\' + $script:TestSubKey) -Name 'Path' `
            -Value 'C:\Only' -PropertyType String -Force | Out-Null

        $result = Add-BootstrapUserPath -Directory 'D:\Tools\Pwsh7' -SubKey $script:TestSubKey
        $result.Changed | Should -BeTrue

        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($script:TestSubKey, $false)
        try {
            $key.GetValue('Path') | Should -BeExactly 'C:\Only;D:\Tools\Pwsh7'
            $key.GetValueKind('Path') | Should -Be ([Microsoft.Win32.RegistryValueKind]::String)
        } finally {
            $key.Dispose()
        }
    }

    It '合并后超过 32767 字符时跳过写入并给出提示' {
        $longPath = 'C:\' + ('a' * 32750)
        New-ItemProperty -Path ('HKCU:\' + $script:TestSubKey) -Name 'Path' `
            -Value $longPath -PropertyType ExpandString -Force | Out-Null

        $result = Add-BootstrapUserPath -Directory 'D:\Tools\Pwsh7' -SubKey $script:TestSubKey `
            -WarningAction SilentlyContinue
        $result.Changed | Should -BeFalse
        $result.LengthExceeded | Should -BeTrue
        $result.Length | Should -BeGreaterThan 32767

        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($script:TestSubKey, $false)
        try {
            $key.GetValue('Path', $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) |
                Should -BeExactly $longPath
        } finally {
            $key.Dispose()
        }
    }
}
