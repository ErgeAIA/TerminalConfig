#!/usr/bin/env bash
# ==========================================
# Git Bash 侧状态采集器（只读）
# 输出 SECTION<TAB>KEY<TAB>VALUE，由 tools/Snapshot-Env.ps1 组装成 JSON。
#
# 必须由交互式登录 shell 执行，否则 Bash/.bashrc 的
# `[[ "$-" != *i* ]] && return` 守卫会直接返回：
#   bash --login -i tools/snapshot-env.sh
#
# @@BEGIN@@ / @@END@@ 之间的内容才是数据 —— 启动横幅（Logo + 黄历）在
# 脚本执行前就已打到 stdout，靠标记剪掉。
# ==========================================
set -u
export LC_ALL=C

emit() {
    local section="$1" key="$2" value="${3-}"
    # 值内的制表符/换行会破坏 TSV，压成空格
    key=${key//$'\t'/ }
    key=${key//$'\n'/ }
    value=${value//$'\t'/ }
    value=${value//$'\n'/ }
    printf '%s\t%s\t%s\n' "$section" "$key" "$value"
}

printf '@@BEGIN@@\n'

emit meta bashVersion "$BASH_VERSION"
emit meta shellOpts "$-"
emit meta executable "$BASH"

# --- 变量 ---------------------------------------------------------------
emit var PROMPT_COMMAND "${PROMPT_COMMAND[*]-}"
emit var HISTCONTROL "${HISTCONTROL-}"
emit var HISTSIZE "${HISTSIZE-}"
emit var HISTFILESIZE "${HISTFILESIZE-}"
emit var TERMINAL_CONFIG_ROOT "${TERMINAL_CONFIG_ROOT-}"
emit var BASH_CFG_DIR "${BASH_CFG_DIR-}"

# --- PATH ---------------------------------------------------------------
i=0
IFS=':' read -r -a _path_parts <<< "${PATH-}"
for entry in "${_path_parts[@]}"; do
    [ -n "$entry" ] && emit envpath "$i" "$entry"
    i=$((i + 1))
done
unset i entry _path_parts

# --- readline 键位 ------------------------------------------------------
# bind -p 输出形如： "\C-t": transpose-chars
while IFS= read -r line; do
    case "$line" in
        \"*\":\ *)
            key=${line%%\": *}
            func=${line#*\": }
            key=${key#\"}
            emit binding "$key" "$func"
            ;;
    esac
done < <(bind -p 2>/dev/null)

# --- 别名 / 补全 / 函数 / 选项 -----------------------------------------
while IFS= read -r line; do
    case "$line" in
        alias\ *)
            rest=${line#alias }
            name=${rest%%=*}
            value=${rest#*=}
            value=${value#\'}
            value=${value%\'}
            emit alias "$name" "$value"
            ;;
    esac
done < <(alias -p 2>/dev/null)

while IFS= read -r line; do
    case "$line" in
        complete\ *)
            # complete -p 的最后一段是被补全的命令名
            emit complete "${line##* }" "$line"
            ;;
    esac
done < <(complete -p 2>/dev/null)

while IFS= read -r name; do
    [ -n "$name" ] && emit function "$name" ""
done < <(declare -F 2>/dev/null | awk '{print $3}' | sort)

while IFS= read -r line; do
    name=${line%%$'\t'*}
    value=${line#*$'\t'}
    emit setopt "$name" "$value"
done < <(set -o | awk 'NF>=2 {print $1"\t"$2}' | sort)

# --- 命令探测 -----------------------------------------------------------
probe_cmd() {
    local name="$1"; shift
    local path
    path=$(command -v "$name" 2>/dev/null) || return 0
    emit command "$name.path" "$path"
    local version=""
    version=$("$name" "$@" 2>/dev/null | head -n 1) || version=""
    emit command "$name.version" "$version"
}

probe_cmd oh-my-posh --version
probe_cmd zoxide --version
probe_cmd bat --version
probe_cmd fzf --version
probe_cmd git --version
probe_cmd jq --version
probe_cmd uv --version
probe_cmd node --version

# --- 关键别名的解析类型（zoxide 的 z 是函数还是别名）--------------------
for name in z zi vim ll cat; do
    if type -t "$name" >/dev/null 2>&1; then
        emit type "$name" "$(type -t "$name")"
    fi
done

printf '@@END@@\n'
