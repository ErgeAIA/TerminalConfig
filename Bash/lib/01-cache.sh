# ==========================================
# 共享缓存目录（Bash 侧）
# 模块：01-cache.sh
#
# 缓存根与 PowerShell 侧共用同一约定：%LOCALAPPDATA%\TerminalConfig\cache
# Bash 侧用 cygpath 解析一次并缓存结果（整个 shell 生命周期最多一次 fork），
# 解析失败回退 $HOME/.cache/terminalconfig。
# ==========================================

_ERGE_CACHE_DIR=""

_erge_cache_dir() {
    [ -n "$_ERGE_CACHE_DIR" ] && return 0
    local base dir=""
    if [ -n "${LOCALAPPDATA:-}" ] && command -v cygpath >/dev/null 2>&1; then
        base=$(cygpath -u "$LOCALAPPDATA" 2>/dev/null)
        [ -n "$base" ] && dir="$base/TerminalConfig/cache"
    fi
    [ -n "$dir" ] || dir="$HOME/.cache/terminalconfig"
    _ERGE_CACHE_DIR="$dir"
}

_erge_cache_mkdir() {
    [ -d "$_ERGE_CACHE_DIR" ] || \command mkdir -p "$_ERGE_CACHE_DIR" 2>/dev/null
}

# 原子写入：临时文件 + mv。写入失败只影响缓存，不影响启动。
_erge_cache_write() {
    local path=$1 content=$2 tmp
    _erge_cache_dir
    _erge_cache_mkdir
    tmp="${path}.tmp.$$"
    if \builtin printf '%s\n' "$content" > "$tmp" 2>/dev/null; then
        \command mv -f "$tmp" "$path" 2>/dev/null || \command rm -f "$tmp" 2>/dev/null
    fi
}
