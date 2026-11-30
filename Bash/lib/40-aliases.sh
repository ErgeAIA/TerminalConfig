# ==========================================
# 常用别名与 PATH
# 模块：40-aliases.sh
# ==========================================
alias ll='ls -la --color=auto'
alias la='ls -A --color=auto'
alias grep='grep --color=auto'

export PATH="$HOME/.local/bin:$PATH"  # bsk CLI（跟随当前用户，换机不用改）
