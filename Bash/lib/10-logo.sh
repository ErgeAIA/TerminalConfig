# ==========================================
# ErgeAIA 像素 Logo（自动水平居中；窗口过窄时降级为单行，避免折行）
# 模块：10-logo.sh
# ==========================================
# 让 bash 在每次外部命令后刷新 COLUMNS/LINES（0 子进程）
shopt -s checkwinsize

_erge_logo() {
    # 分组开关：brand.logo 被关掉时不渲染（05-groups.sh 由 Deploy 生成）
    [ "${_ERGE_GROUP_brand_logo:-1}" = "1" ] || return 0
    # 语义名优先，旧名兜底（调色板迁移期两者同值）
    local colors=("${brand:-$electricPurple}" "${accent:-$neonPink}" "${info:-$neonCyan}" "${link:-$cyberBlue}" "${highlight:-$neonYellow}")
    local lines=(
        '████  ███   ████  ███    ██  ██  ██ '
        '█     █  █  █     █  █  █  █ ██ █  █'
        '███   ███   █ ██  ███   ███  ██ ███ '
        '█     █ █   █  █  █     █  █ ██ █  █'
        '████  █  █  ████  ████  █  █ ██ █  █'
    )
    local width=36   # 方块 Logo 固定宽度（字符数）

    # 终端列数：$COLUMNS 优先（checkwinsize 维护，0 子进程）；
    # 为空/0 时才降级 stty size，输出用 read 内建解析（1 个子进程，不再挂 awk）
    local cols=${COLUMNS:-0}
    if (( cols <= 0 )) && [ -t 1 ]; then
        local size
        size=$(stty size 2>/dev/null)
        [ -n "$size" ] && read -r _ cols <<< "$size"
    fi
    (( cols > 0 )) 2>/dev/null || cols=80

    printf '\n'

    # 窗口过窄：方块 Logo 会被折行，改用单行紧凑标识
    if (( cols < width + 2 )); then
        local fw=9
        local fp=$(( (cols - fw) / 2 )); (( fp < 0 )) && fp=0
        printf '%*s%s⚡ ERGEAIA%s\n\n' "$fp" '' "$electricPurple" "$reset"
        return
    fi

    # 水平居中：与 PowerShell 的 Get-CenteredIndent 一致（(窗口宽 - 内容宽) / 2）
    local indent=$(( (cols - width) / 2 ))
    for i in "${!lines[@]}"; do
        printf '%*s%s%s%s\n' "$indent" '' "${colors[$i]}" "${lines[$i]}" "$reset"
    done
    printf '\n'
}
