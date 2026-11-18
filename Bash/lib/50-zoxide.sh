# ==========================================
# zoxide（智能目录跳转，与 PowerShell 共用目录库）
# 模块：50-zoxide.sh
# ==========================================
eval "$(zoxide init bash)"

# 修复 zoxide 0.10.0 在 Git Bash/MSYS 下生成的 __zoxide_pwd 缺少命令替换，
# 会把字面量 "\builtin pwd -L" 传给 cygpath，导致 cd 记录失败（not a directory）
function __zoxide_pwd() {
    \command cygpath -w "$(\builtin pwd -L)"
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
