# ==========================================
# 黄历数据
# 模块：20-fortune.sh
# ==========================================
_erge_fortune() {
    local names=('既济卦' '坤卦' '乾卦' '离卦' '震卦')
    local yi=(
        '稳定 / 高效 / 满血 / 睡眠'
        '一键生成 / 坐等出图 / 显存绿色 / 头发茂密'
        '开新坑 / 写脚本 / 跑通流程 / 快速交付'
        '灵感爆发 / 做演示 / 打磨视觉 / 内容出圈'
        '马上开干 / 推进项目 / 修复问题 / 清空待办'
    )
    local ji=(
        '报错 / 等待 / 妥协 / 熬夜'
        '手动调参 / 盯着进度 / 显存爆红 / 头发掉光'
        '重复劳动 / 临时返工 / 命名混乱 / 拖延'
        '低电量 / 逻辑断线 / 反复横跳 / 心浮气躁'
        '想太多 / 光看不做 / 无限优化 / 拖到明天'
    )
    local yi_colors=("$neonGreen" "$neonGreen" "$neonCyan" "$neonYellow" "$electricPurple")
    local ji_colors=("$laserRed" "$neonPink" "$fluorescentOrange" "$laserRed" "$neonPink")

    local idx=$((RANDOM % 5))
    local today
    # 内置 printf 取日期，省掉一次 date 子进程
    printf -v today '%(%Y.%m.%d)T' -1

    printf '%s  ⚛️ %s · 宜折腾 [%s]%s\n' "$fluorescentOrange" "$today" "${names[$idx]}" "$reset"
    printf '%s  ✅ 宜：%s%s\n' "${yi_colors[$idx]}" "${yi[$idx]}" "$reset"
    printf '%s  ⛔ 忌：%s%s\n' "${ji_colors[$idx]}" "${ji[$idx]}" "$reset"
}
