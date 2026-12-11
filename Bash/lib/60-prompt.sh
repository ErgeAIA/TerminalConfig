# ==========================================
# Prompt 美化：oh-my-posh（与 PowerShell 同款主题）
# 模块：60-prompt.sh
# ==========================================
# 分组开关（05-groups.sh 由 Deploy 生成）
[ "${_ERGE_GROUP_brand_prompt:-1}" = "1" ] || return 0

# 主题文件位置（兼容 PowerShell/ 与旧 Profile/ 两种目录名）
_erge_theme="$TERMINAL_CONFIG_ROOT/PowerShell/themes/unicorn.omp.json"
[ -f "$_erge_theme" ] || _erge_theme="$TERMINAL_CONFIG_ROOT/Profile/themes/unicorn.omp.json"

# 自定义 Prompt（仅当 oh-my-posh 不可用时降级使用）
_erge_prompt() {
    local time
    time=$(date '+%H:%M:%S')
    local p="${PWD/$HOME/~}"
    if (( ${#p} > 60 )); then
        p="...${p: -57}"
    fi

    PS1="\n\[${gray}\][${time}]\[${reset}\] "
    PS1+="\[${electricPurple}\]⚡ 宝藏二哥AIA\[${reset}\] "
    PS1+="\[${neonYellow}\]>> ${p}\[${reset}\]\n"
    PS1+="\[${neonPink}\]❯\[${neonWhite}\]❯\[${reset}\] "
}

# 每 shell 生成一个会话 ID（纯内建，不 fork）
_erge_new_sid() {
    local a=$RANDOM b=$RANDOM c=$RANDOM d=$RANDOM e=$RANDOM f=$RANDOM g=$RANDOM
    printf '%04x%04x-4%03x-%04x-%04x%04x%04x' \
        "$a" "$b" "$((c & 0x0fff))" "$((d & 0x3fff | 0x8000))" "$e" "$f" "$g"
}

# 读取 omp init 缓存：把占位 ID 换成本次会话 ID 后逐行 eval
_erge_omp_source_cache() {
    local line sid
    sid=$(_erge_new_sid)
    while IFS= read -r line; do
        case "$line" in
            '# '*) continue ;;
            *__ERGE_SID__*) line=${line//__ERGE_SID__/$sid} ;;
        esac
        eval "$line"
    done < "$1"
}

if command -v oh-my-posh >/dev/null 2>&1; then
    # init 输出按「oh-my-posh.exe mtime + 主题 mtime + 路径」缓存，
    # 命中时只 source 缓存（省掉一次 oh-my-posh 进程启动）；
    # 缺失/过期/损坏一律回退到原 eval 写法。
    _erge_cache_dir
    _omp_cache="$_ERGE_CACHE_DIR/omp-init.bash"
    _omp_exe=$(command -v oh-my-posh 2>/dev/null) || _omp_exe=""
    _omp_cached=0
    if [ -r "$_omp_cache" ] && [ -n "$_omp_exe" ] \
        && [ "$_omp_cache" -nt "$_omp_exe" ] && [ "$_omp_cache" -nt "$_erge_theme" ]; then
        { IFS= read -r _omp_h1; IFS= read -r _omp_h2; IFS= read -r _omp_h3; } < "$_omp_cache"
        if [ "$_omp_h1" = "# erge-omp-init v1" ] \
            && [ "$_omp_h2" = "# omp: $_omp_exe" ] \
            && [ "$_omp_h3" = "# theme: $_erge_theme" ]; then
            _erge_omp_source_cache "$_omp_cache"
            _omp_cached=1
        fi
    fi

    if [ "$_omp_cached" = "0" ]; then
        _omp_init=$(oh-my-posh init bash --config "$_erge_theme" 2>/dev/null)
        if [ -n "$_omp_init" ]; then
            eval "$_omp_init"
            # 缓存时把本次 UUID 换成占位符，供每个新 shell 注入自己的会话 ID
            # init 输出是单行、分号分隔；只替换 SESSION_ID 段，其余原样保留
            _omp_segs=()
            IFS=';' read -r -a _omp_segs <<< "$_omp_init"
            for _omp_i in "${!_omp_segs[@]}"; do
                [[ ${_omp_segs[_omp_i]} == *POSH_SESSION_ID=* ]] \
                    && _omp_segs[_omp_i]='export POSH_SESSION_ID="__ERGE_SID__"'
            done
            _omp_body=""
            for _omp_i in "${!_omp_segs[@]}"; do
                [ "$_omp_i" -gt 0 ] && _omp_body+=";"
                _omp_body+="${_omp_segs[_omp_i]}"
            done
            _erge_cache_write "$_omp_cache" "$(
                \builtin printf '# erge-omp-init v1\n# omp: %s\n# theme: %s\n%s' \
                    "$_omp_exe" "$_erge_theme" "$_omp_body"
            )"
        else
            eval "$(oh-my-posh init bash --config "$_erge_theme")"
        fi
    fi
    unset _omp_cache _omp_exe _omp_cached _omp_init _omp_body _omp_segs _omp_i _omp_h1 _omp_h2 _omp_h3

    # 缓存损坏兜底：hook 未定义时退回原写法
    if ! declare -F _omp_hook >/dev/null 2>&1; then
        eval "$(oh-my-posh init bash --config "$_erge_theme" 2>/dev/null)"
    fi
    # 仍不可用（oh-my-posh 异常）则降级为自绘提示符
    if ! declare -F _omp_hook >/dev/null 2>&1; then
        PROMPT_COMMAND="_erge_prompt"
    fi
else
    PROMPT_COMMAND="_erge_prompt"
fi
