# ==========================================
# 欢迎界面（调用 10-logo.sh / 20-fortune.sh）
# 模块：30-welcome.sh
# ==========================================

# 本机硬件标签（启动时探测，换机/换用户零改文件）
# CPU 取 /proc/cpuinfo；GPU 优先 nvidia-smi，缺失时回退注册表
_erge_hardware() {
    local cpu gpu vram smi name mem line
    cpu=$(awk -F: '/^model name/{gsub(/^[ \t]+|[ \t]+$/,"",$2); print $2; exit}' /proc/cpuinfo 2>/dev/null)
    cpu=$(printf '%s' "$cpu" | sed -e 's/(R)//g' -e 's/(TM)//g' \
        -e 's/^[0-9][0-9]*\(st\|nd\|rd\|th\) Gen //' -e 's/^Intel Core //' \
        -e 's/ CPU$//' -e 's/ with .*$//')

    if command -v nvidia-smi >/dev/null 2>&1; then
        smi=$(nvidia-smi --query-gpu=name,memory.total --format=csv,noheader,nounits 2>/dev/null | head -n 1)
        if [ -n "$smi" ]; then
            name=${smi%%,*}
            mem=$(printf '%s' "${smi##*,}" | tr -d ' ')
            gpu=$(printf '%s' "$name" | sed -e 's/^NVIDIA //' -e 's/^GeForce //' -e 's/^AMD //' -e 's/ GPU$//')
            if [ -n "$mem" ] && [ "$mem" -gt 0 ] 2>/dev/null; then
                vram=" ($((mem / 1024))GB)"
            fi
        fi
    fi

    if [ -z "$gpu" ]; then
        gpu=$(reg query 'HKLM\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}' /s /v DriverDesc 2>/dev/null \
            | awk -F'REG_SZ' '/DriverDesc/{gsub(/^[ \t]+|[ \t]+$/,"",$2); print $2}' \
            | grep -viE 'Microsoft Basic|Remote|Virtual|Parsec|Sunshine' | head -n 1)
        gpu=$(printf '%s' "$gpu" | sed -e 's/^NVIDIA //' -e 's/^GeForce //' -e 's/^AMD //' -e 's/ GPU$//')
    fi

    line="$cpu"
    if [ -n "$gpu" ]; then
        [ -n "$line" ] && line="$line + "
        line="$line$gpu$vram"
    fi
    [ -z "$line" ] && line="本机"
    printf '%s  🖥️ 硬件：%s  |  🌡️ 状态：冷静就绪%s\n' "$cyberBlue" "$line" "$reset"
}

_erge_welcome() {
    # 分组开关（05-groups.sh 由 Deploy 生成）：任意一组启用就渲染欢迎屏
    local any=0
    [ "${_ERGE_GROUP_brand_logo:-1}" = "1" ] && any=1
    [ "${_ERGE_GROUP_welcome_fortune:-1}" = "1" ] && any=1
    [ "${_ERGE_GROUP_welcome_hardware:-1}" = "1" ] && any=1
    [ "$any" = "1" ] || return 0

    clear
    [ "${_ERGE_GROUP_brand_logo:-1}" = "1" ] && _erge_logo
    [ "${_ERGE_GROUP_welcome_fortune:-1}" = "1" ] && _erge_fortune
    printf '\n'
    printf '%s  💡 二哥提示：坑已填平，请开始你的表演～%s\n' "$gray" "$reset"
    [ "${_ERGE_GROUP_welcome_hardware:-1}" = "1" ] && _erge_hardware
    printf '%s  ==========================================%s\n\n' "$gray" "$reset"
}

_erge_welcome
