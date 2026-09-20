# ==========================================
# 欢迎界面（调用 10-logo.sh / 20-fortune.sh）
# 模块：30-welcome.sh
# ==========================================
_erge_welcome() {
    clear
    _erge_logo
    _erge_fortune
    printf '\n'
    printf '%s  💡 二哥提示：坑已填平，请开始你的表演～%s\n' "$gray" "$reset"
    printf '%s  🖥️ 硬件：AMD 9700X + RTX 5080 (16GB)  |  🌡️ 状态：冷静就绪%s\n' "$cyberBlue" "$reset"
    printf '%s  ==========================================%s\n\n' "$gray" "$reset"
}

_erge_welcome
