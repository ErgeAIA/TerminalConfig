# ==========================================
# Prompt 美化：oh-my-posh（与 PowerShell 同款主题）
# 模块：60-prompt.sh
# ==========================================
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

if command -v oh-my-posh >/dev/null 2>&1; then
    eval "$(oh-my-posh init bash --config "$_erge_theme")"
else
    PROMPT_COMMAND="_erge_prompt"
fi
