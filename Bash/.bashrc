# ==========================================
# 赛博朋克风格 Git Bash 配置 · 入口
# 单一真源：D:\Workspace\Code\TerminalConfig\Bash\.bashrc
# live 位置 C:\Users\GigaByte\.bashrc 为指向本文件的软链接；改这里即生效
# 结构：本文件仅做「非交互守卫 + 解析仓库根 + 加载模块」，
#       具体功能拆分在 lib/*.sh（对齐 PowerShell 的分离式写法）
# ==========================================

# 非交互式 shell 不加载
[[ "$-" != *i* ]] && return

# 仓库根目录（本文件位于 <repo>/Bash/，其上一级即仓库根）
# 从 ~/.bashrc 软链接进入时 $BASH_SOURCE 是软链接路径，需 readlink -f 解析真实路径
_BASH_SRC="${BASH_SOURCE[0]}"
if command -v readlink >/dev/null 2>&1; then
    _BASH_REAL="$(readlink -f "$_BASH_SRC" 2>/dev/null || printf '%s' "$_BASH_SRC")"
else
    _BASH_REAL="$_BASH_SRC"
fi
BASH_CFG_DIR="$(cd "$(dirname "$_BASH_REAL")" && pwd)"
TERMINAL_CONFIG_ROOT="$(cd "$BASH_CFG_DIR/.." && pwd)"

# 按文件名顺序加载模块（00-colors → 60-prompt）
for _erge_mod in "$BASH_CFG_DIR"/lib/*.sh; do
    [ -r "$_erge_mod" ] && source "$_erge_mod"
done
unset _erge_mod
