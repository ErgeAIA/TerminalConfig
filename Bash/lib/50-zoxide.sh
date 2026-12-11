# ==========================================
# zoxide（智能目录跳转，与 PowerShell 共用目录库）
# 模块：50-zoxide.sh
# ==========================================
# 分组开关（05-groups.sh 由 Deploy 生成）
[ "${_ERGE_GROUP_integration_zoxide:-1}" = "1" ] || return 0

# init 输出按「zoxide.exe mtime + 路径 + 缓存格式版本」缓存：
# 命中时只 source 缓存（0 外部进程），缺失/过期/损坏才回退到原 eval 写法。
_erge_cache_dir
_zoxide_cache="$_ERGE_CACHE_DIR/zoxide-init.bash"
_zoxide_exe=$(command -v zoxide 2>/dev/null) || _zoxide_exe=""
_zoxide_cached=0
if [ -r "$_zoxide_cache" ] && [ -n "$_zoxide_exe" ] && [ "$_zoxide_cache" -nt "$_zoxide_exe" ]; then
    { IFS= read -r _zoxide_h1; IFS= read -r _zoxide_h2; } < "$_zoxide_cache"
    if [ "$_zoxide_h1" = "# erge-zoxide-init v1" ] && [ "$_zoxide_h2" = "# zoxide: $_zoxide_exe" ]; then
        \builtin source "$_zoxide_cache"
        _zoxide_cached=1
    fi
fi

if [ "$_zoxide_cached" = "0" ]; then
    _zoxide_init=$(zoxide init bash 2>/dev/null)
    if [ -n "$_zoxide_init" ]; then
        eval "$_zoxide_init"
        _erge_cache_write "$_zoxide_cache" "$(
            \builtin printf '# erge-zoxide-init v1\n# zoxide: %s\n# version: %s\n%s\n' \
                "$_zoxide_exe" "$(zoxide --version 2>/dev/null)" "$_zoxide_init"
        )"
    else
        eval "$(zoxide init bash)"
    fi
fi
unset _zoxide_cache _zoxide_exe _zoxide_cached _zoxide_init _zoxide_h1 _zoxide_h2

# 缓存损坏时兜底：确保 init 产生的 hook 真的存在
if ! declare -F __zoxide_hook >/dev/null 2>&1; then
    eval "$(zoxide init bash 2>/dev/null)"
fi

# __zoxide_pwd：缓存上一次 PWD → Windows 路径。PWD 未变时 0 外部进程，
# 真正 cd 到新目录时才调用一次 cygpath。zoxide 0.11.0 已自行修复 MSYS 引号 bug，
# 这里保留同名覆盖仅为了这层缓存（上游修复情况见 handoff 记录）。
_erge_zoxide_pwd_src=""
_erge_zoxide_pwd_win=""
function __zoxide_pwd() {
    local p=${PWD:-}
    [ -n "$p" ] || p=$(\builtin pwd -L)
    if [ -n "$_erge_zoxide_pwd_src" ] && [ "$p" = "$_erge_zoxide_pwd_src" ]; then
        \builtin printf '%s\n' "$_erge_zoxide_pwd_win"
        return 0
    fi
    local w
    w=$(\command cygpath -w "$p" 2>/dev/null) || return 1
    _erge_zoxide_pwd_src="$p"
    _erge_zoxide_pwd_win="$w"
    \builtin printf '%s\n' "$w"
}

# 上游 __zoxide_hook 用 "$(__zoxide_pwd)" 取值，命令替换跑在子 shell 里，
# 函数内写的缓存活不过子 shell。这里按上游逻辑重写 hook，让缓存变量留在
# 当前 shell：PWD 未变时不 fork 任何进程，真正 cd 后才调一次 cygpath。
function __zoxide_hook() {
    \builtin local -r retval="$?"
    __zoxide_hook_ok=1
    local p=${PWD:-} w
    [ -n "$p" ] || p=$(\builtin pwd -L)
    if [ -n "$_erge_zoxide_pwd_src" ] && [ "$p" = "$_erge_zoxide_pwd_src" ]; then
        return "$retval"
    fi
    w=$(\command cygpath -w "$p" 2>/dev/null) || return "$retval"
    _erge_zoxide_pwd_src="$p"
    _erge_zoxide_pwd_win="$w"
    if [[ ${__zoxide_oldpwd} != "${w}" ]]; then
        __zoxide_oldpwd="${w}"
        if [[ -o history ]]; then
            \command zoxide add -- "${__zoxide_oldpwd}"
        fi
    fi
    return "$retval"
}

# z / zi 的 TAB 补全：官方 zoxide init 不生成 bash 补全（contrib/completions/zoxide.bash 也只覆盖
# zoxide 命令本身），这里按前缀从共享目录库补全；行读取避免路径含空格被分词
function _zoxide_complete_z() {
    local cur
    cur="${COMP_WORDS[COMP_CWORD]}"
    COMPREPLY=()
    while IFS= read -r line; do
        COMPREPLY+=("$line")
    done < <(zoxide query -l -- "$cur" 2>/dev/null)
}
complete -F _zoxide_complete_z -o bashdefault -o default z
complete -F _zoxide_complete_z -o bashdefault -o default zi
