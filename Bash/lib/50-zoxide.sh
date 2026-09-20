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
