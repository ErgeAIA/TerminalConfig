# ==========================================
# 可选现代 CLI 工具（eza / fd）
# 模块：45-tools.sh
#
# 全部为可选依赖：未安装时零报错，不改变默认行为。
#   eza 可用 → ll / la / lt 覆盖 40-aliases.sh 的静态 ls 别名
#   eza 缺失 → 保持 40-aliases.sh 现有 ll / la，lt 不定义
#   fd 可用  → 为 fzf 提供默认文件来源（保留用户已自定义的值）
# 启动路径只用 shell 内建 command -v，不产生常驻子进程。
# ==========================================

if [ "${_ERGE_GROUP_tools_modern_cli:-1}" = "1" ] && command -v eza >/dev/null 2>&1; then
    alias ll='eza --long --all --git --group-directories-first --color=auto'
    alias la='eza --all --group-directories-first --color=auto'
    alias lt='eza --tree --level=2 --group-directories-first --color=auto'
fi

if command -v fd >/dev/null 2>&1; then
    export FZF_DEFAULT_COMMAND="${FZF_DEFAULT_COMMAND:-fd --type f --hidden --follow --exclude .git}"
    export FZF_CTRL_T_COMMAND="${FZF_CTRL_T_COMMAND:-fd --type f --hidden --follow --exclude .git}"
fi
