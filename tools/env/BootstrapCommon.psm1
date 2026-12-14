# tools/env/BootstrapCommon.psm1 —— Bootstrap 公共工具（可测试）
# 提供三类纯逻辑 / 薄封装：
#   1) 用户 PATH 文本合并：保留原始顺序与空段、保留 %VAR% 原文，按原注册表类型写回；
#   2) 唯一临时文件路径：每次调用生成带 GUID 的路径，避免固定名并发互踩；
#   3) SHA-256 摘要解析与文件校验：支持发布方单行摘要与 hashes.sha256 风格的多行清单。
Set-StrictMode -Version Latest

$script:PathMaximumLength = 32767

function Join-BootstrapPathText {
    [CmdletBinding()]
    param(
        [AllowNull()][AllowEmptyString()][string]$Original,
        [Parameter(Mandatory)][string]$Directory
    )

    $target = $Directory.TrimEnd('\')
    if (-not $target) { return $Original }
    if ([string]::IsNullOrEmpty($Original)) { return $target }

    # 逐段比较，但不重排、不过滤空段：命中（忽略大小写与末尾反斜杠）即原样返回。
    foreach ($part in $Original.Split(';')) {
        if ($part.Trim().TrimEnd('\') -ieq $target) { return $Original }
    }

    # 直接拼接原文，保留原有空段语义；原文以 ';' 结尾时也不吞掉那个空段。
    return $Original + ';' + $target
}

function Get-BootstrapUserPathValue {
    [CmdletBinding()]
    param(
        [string]$SubKey = 'Environment',
        [string]$ValueName = 'Path'
    )

    $empty = [pscustomobject]@{
        Raw    = ''
        Kind   = [Microsoft.Win32.RegistryValueKind]::String
        Exists = $false
    }

    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($SubKey, $false)
    if (-not $key) { return $empty }
    try {
        # DoNotExpandEnvironmentNames 保留 %USERPROFILE% 这类原文，写回时才不会变成绝对路径。
        $raw = $key.GetValue($ValueName, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        $kind = [Microsoft.Win32.RegistryValueKind]::String
        try { $kind = $key.GetValueKind($ValueName) } catch { Write-Verbose "无法读取 $ValueName 的注册表类型：$($_.Exception.Message)" }
        if ($null -eq $raw) { return $empty }
        return [pscustomobject]@{
            Raw    = [string]$raw
            Kind   = $kind
            Exists = $true
        }
    } finally {
        $key.Dispose()
    }
}

function Set-BootstrapUserPathValue {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [AllowEmptyString()][string]$Value,
        [Microsoft.Win32.RegistryValueKind]$Kind = [Microsoft.Win32.RegistryValueKind]::String,
        [string]$SubKey = 'Environment',
        [string]$ValueName = 'Path'
    )

    # 只保留 PATH 应有的两种类型：原文是 REG_EXPAND_SZ 就按 REG_EXPAND_SZ 写回，否则按 REG_SZ。
    $writeKind = if ($Kind -eq [Microsoft.Win32.RegistryValueKind]::ExpandString) {
        [Microsoft.Win32.RegistryValueKind]::ExpandString
    } else {
        [Microsoft.Win32.RegistryValueKind]::String
    }

    if (-not $PSCmdlet.ShouldProcess("HKCU:\$SubKey\$ValueName", '写入用户 PATH')) { return }

    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($SubKey, $true)
    if (-not $key) { $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($SubKey) }
    try {
        $key.SetValue($ValueName, $Value, $writeKind)
    } finally {
        $key.Dispose()
    }
}

function Add-BootstrapUserPath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Directory,
        [string]$SubKey = 'Environment',
        [string]$ValueName = 'Path'
    )

    $current = Get-BootstrapUserPathValue -SubKey $SubKey -ValueName $ValueName
    $merged = Join-BootstrapPathText -Original $current.Raw -Directory $Directory
    $result = [pscustomobject]@{
        Changed        = $false
        LengthExceeded = $false
        Length         = $merged.Length
        Kind           = $current.Kind
        Raw            = $current.Raw
        Merged         = $merged
    }

    if ($merged -eq $current.Raw) { return $result }

    if ($merged.Length -gt $script:PathMaximumLength) {
        $result.LengthExceeded = $true
        Write-Warning ('用户 PATH 合并后为 {0} 字符，超过 {1} 字符上限，已跳过写入；请手动把 {2} 加入用户 PATH。' -f $merged.Length, $script:PathMaximumLength, $Directory)
        return $result
    }

    Set-BootstrapUserPathValue -Value $merged -Kind $current.Kind -SubKey $SubKey -ValueName $ValueName
    $result.Changed = $true
    return $result
}

function Get-BootstrapTempFilePath {
    [CmdletBinding()]
    param([AllowEmptyString()][string]$Extension = '')

    $suffix = ''
    if ($Extension) {
        $suffix = if ($Extension.StartsWith('.')) { $Extension } else { '.' + $Extension }
    }
    return Join-Path ([IO.Path]::GetTempPath()) ('bootstrap-{0}{1}' -f [guid]::NewGuid().ToString('N'), $suffix)
}

function Read-BootstrapTextFile {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)

    $bytes = [IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        return [Text.Encoding]::UTF8.GetString($bytes, 3, $bytes.Length - 3)
    }
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
        return [Text.Encoding]::Unicode.GetString($bytes, 2, $bytes.Length - 2)
    }
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF) {
        return [Text.Encoding]::BigEndianUnicode.GetString($bytes, 2, $bytes.Length - 2)
    }
    return [Text.Encoding]::UTF8.GetString($bytes)
}

function Get-BootstrapHashFromText {
    [CmdletBinding()]
    param(
        [AllowNull()][AllowEmptyString()][string]$Text,
        [AllowEmptyString()][string]$FileName
    )

    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }

    foreach ($line in ($Text -split "`r?`n")) {
        if ($line -notmatch '(?<hash>[0-9A-Fa-f]{64})') { continue }
        $candidate = $Matches['hash']
        if ($FileName -and $line.IndexOf($FileName, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
        return $candidate.ToLowerInvariant()
    }
    return $null
}

function Get-BootstrapFileHash {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)

    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Test-BootstrapFileHash {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [AllowNull()][AllowEmptyString()][string]$ExpectedHash
    )

    # 返回 $null 表示没有可信摘要（未校验），$true / $false 表示校验结果。
    if ([string]::IsNullOrWhiteSpace($ExpectedHash)) { return $null }
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    return ((Get-BootstrapFileHash -Path $Path) -eq $ExpectedHash.Trim().ToLowerInvariant())
}

Export-ModuleMember -Function Join-BootstrapPathText, Get-BootstrapUserPathValue, Set-BootstrapUserPathValue, Add-BootstrapUserPath, Get-BootstrapTempFilePath, Read-BootstrapTextFile, Get-BootstrapHashFromText, Get-BootstrapFileHash, Test-BootstrapFileHash
