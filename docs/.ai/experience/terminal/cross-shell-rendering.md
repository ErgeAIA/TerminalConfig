---
title: terminal · 跨 shell 渲染
type: experience
project: TerminalConfig
updated: 2026-12-11
description: >
  终端宽度探测、交互式守门、入库产物的可复现性与居中降级参数。
  AI 在本文件新增或修改任何条目后，必须同步更新 frontmatter 的 updated 字段为当日日期（YYYY-MM-DD）。
---

# terminal · 跨 shell 渲染

## 🟡 T1 — 终端列数优先 `$COLUMNS` + `checkwinsize`，再降级 `stty size`

- **主张**：启动期排版要取终端宽度时，先开 `shopt -s checkwinsize` 并读 `$COLUMNS`（0 子进程）；为空/0 且 stdout 是 tty 时才调一次 `stty size`，用 `read` 内建解析；最后常量兜底。`tput cols` 不再参与，少一个进程且它在部分 MSYS 场景返回固定值。
- **适用**：POSIX shell 与 MSYS / Cygwin 系（Git Bash）里按宽度做的对齐、居中、折行判断。PowerShell 前提不同——用 `$Host.UI.RawUI.WindowSize.Width`（取不到则返回 0 即不居中），不要照搬命令。
- **Why**：启动期每 fork 一个 `stty`/`awk` 都是几十毫秒的 Windows 进程开销；`checkwinsize` 让 bash 在外部命令结束后自行更新 `COLUMNS`，正常交互窗口里启动后即已可用。保留 tty 判定与 `stty` 降级是为了覆盖 `COLUMNS` 尚未初始化的首次启动与非导出场景（2026-12-11 实测：`COLUMNS=120` → 缩进 42，`COLUMNS` 为空 → 降级 80）。
- **How**：`shopt -s checkwinsize` → `cols=${COLUMNS:-0}` → `if (( cols <= 0 )) && [ -t 1 ]; then size=$(stty size 2>/dev/null); [ -n "$size" ] && read -r _ cols <<< "$size"; fi` → `(( cols > 0 )) || cols=80`。见 `Bash/lib/10-logo.sh`。
- **反例**：只读 `$COLUMNS` 且不开 `checkwinsize`。用户把窗口拉窄后 `COLUMNS` 不更新，宽度仍是旧值，Logo 居中偏出并被折行；或每次启动都 `stty size | awk`，多两个进程、多几十毫秒，纯为拿一个 bash 已经维护的数字。

## 🟡 T2 — 交互式专属的启动逻辑，入口第一行就用 `[ -t 1 ]` 守门

- **主张**：终端排版、颜色、清屏这类只对交互式 shell 有意义的逻辑，必须在入口最前面判终端并 `return`，而不是让每个功能模块各自防御。
- **适用**：shell 启动文件（`.bashrc`、profile）与任何被 scp、CI、编辑器后台任务间接拉起 shell 的场景；跨平台成立。
- **Why**：非交互调用读的是管道，`stty` / `tput` 返回错误或假值，输出还会混进协议数据里；把判定收在入口一处，模块内就不必重复防御。
- **How**：`[[ "$-" != *i* ]] && return` 作为 `Bash/.bashrc` 的首条实质语句（`Bash/.bashrc:10`）；宽度探测再叠一层 `[ -t 1 ]`（见 T1）；PowerShell 侧用宿主判定 `$script:IsInteractiveHost = $Host.Name -eq 'ConsoleHost'`（`PowerShell/Microsoft.PowerShell_profile.ps1:11`），守卫键位设置与欢迎屏（同文件 `:41`、`:151`）。
- **反例**：入口不设守卫，`scp` 拉远端 shell 时欢迎屏与像素 Logo 被当作协议数据发出，传输直接失败。

## 🟡 T3 — 入库产物不得嵌入生成时刻的可变状态

- **主张**：生成物若把时钟读数、当前工作区状态（版本控制状态、分支、未提交数）写进内容，就必须接受它每次重跑都变、提交即过时。
- **适用**：把生成物纳入版本库的所有项目（预览页、快照、状态徽章、文档站）。纯构建产物（不入库）不适用。
- **Why**：这类 diff 不携带任何信息，会把审查从「读 diff」降级成「先猜哪些是噪声」；更糟的是产物显示的状态在提交那一刻已失效，读者据此做判断。
- **How**：三选一——生成时注入固定输入（时间戳取 commit 时间、屏蔽版本状态段）；产物不入库改为按需生成；维持现状但在生成物里明写「本文件为快照，状态截至生成时刻」。本项目当前落在第三种的未声明状态：`tools/New-ConfigPreview.ps1` 渲染真实提示符，oh-my-posh 的 git 状态段与「生成时间」一并进了 `config-preview.html`（实测于 2026-09-22 的重跑 diff）。
- **反例**：见到产物「落后于源码」就重跑并提交，换来一屏只有时间戳和状态段在变的噪声 diff，而真正的落后从未被证实。

## 🟢 G1 — 欢迎屏居中与降级参数（仅本项目）

- **主张**：方块像素 Logo 按固定 36 字符宽计，居中偏移取 `(列数 - 36) / 2`；列数小于 38 时放弃方块，降级为单行标识并同样居中。
- **适用**：本仓库 PowerShell 与 Git Bash 两侧的欢迎屏。换项目必须按新内容宽度重算，禁止盲抄 36 与 38。
- **Why**：宽度写死来自 Logo 字面量本身（两侧同一份 5 行方块），不随终端变；阈值多留 2 列是给边距，小于它方块就会被折行，折行后的错位比降级成单行更难看了。
- **How**：`Bash/lib/10-logo.sh:14`（`local width=36`）、`:28`（`if (( cols < width + 2 ))`）、`:36`（`local indent=$(( (cols - width) / 2 ))`）；PowerShell 对侧为 `Get-CenteredIndent`（`PowerShell/Microsoft.PowerShell_profile.ps1:60-67`，取不到宽度返回 0 即左对齐）。
- **反例**：以为宽度可由内容行数推出而省掉降级分支——窄窗口下方块 Logo 折行，五行变十行且每行错位，欢迎屏整体不可读。

## 🟢 G2 — 集成终端图标 tofu 先查宿主 `terminal.integrated.fontFamily`（仅本项目）

- **主张**：oh-my-posh 提示符出现方块 tofu（如 unicorn 主题时间段前的时钟图标）时，问题在宿主集成终端的字体设置，不在仓库配置——VS Code 系宿主里 `editor.fontFamily` 与 `terminal.integrated.fontFamily` 是两个互不相通的设置，后者缺省回落到无 Nerd 字形的系统字体。
- **适用**：CodeBuddy / VS Code 等宿主的集成终端跑 oh-my-posh / starship 等 Nerd Font 主题的场景。
- **Why**：`PowerShell/themes/unicorn.omp.json:81` 的时间段模板内嵌 PUA 私有区时钟字形，只有 Nerd Font 含该字形；宿主 `settings.json` 只设了 `terminal.integrated.fontSize` 没设 `fontFamily`，于是「编辑器正常、终端 tofu」，且容易误判成主题或仓库配置问题而白改一轮。
- **How**：宿主 `settings.json` 补 `"terminal.integrated.fontFamily": "'JetBrainsMono NF', 'MesloLGS NF', monospace"`；family 名必须以系统实枚为准（本机为 Nerd Fonts v3 命名 `JetBrainsMono NF` / `JetBrainsMono NFM` / `MesloLGS NF`，**不存在** `JetBrainsMono Nerd Font` 这个 family），用字体注册表（`HKCU/HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts`）或 `InstalledFontCollection` 核对后再写，勿凭记忆填名。
- **反例**：把 Nerd Font 追加进 `editor.fontFamily` 链、或反复改仓库主题换图标——仓库侧不控制宿主渲染字体，改了也不生效（2026-09-24 实例：先前「字体还是不对」即此因）。

## 🟡 T5 — Windows 上 `bash` 一词可能解析到 WSL，跨 shell 调试前先定位真实 shell

- **主张**：在 Windows 宿主（PowerShell / cmd）里写 `bash` 或做探测时，`C:\Windows\system32\bash.exe`（WSL 入口）可能在 PATH 中排在 Git Bash 之前。凡要验证 Git Bash / MSYS 行为，一律用 `C:\Program Files\Git\bin\bash.exe` 全路径，或先 `Get-Command bash` / `which bash` 定位，不要假设 `bash` 就是 Git Bash。
- **适用**：Windows 上任何「要跑 Git Bash / MSYS 行为」的脚本与自动化；跨平台成立的是「先定位再执行」，具体命令随平台换。
- **Why**：实测本机 `Get-Command bash` → `C:\Windows\system32\bash.exe`（WSL），其 PATH 与工具集和 Git Bash 完全不同（`zoxide init bash` 在 WSL 里直接 127「未找到命令」）；Git Bash 真实位置为 `C:\Program Files\Git\bin\bash.exe`。
- **How**：定位用 `Get-Command bash | Select Source` / `Test-Path "C:\Program Files\Git\bin\bash.exe"`；并且 PowerShell 管道会吞掉 Git Bash 的 stdout（Bad file descriptor），把输出重定向到文件再读，或避免经 PowerShell 中间层（2026-10-03 实测）。
- **反例**：用 `bash -c "zoxide init bash"` 验证 Git Bash 的 zoxide 配置，得到「zoxide 未找到」，误判为 Git Bash 里没装 zoxide。

## 🟡 T6 — 上游 shell-init 生成脚本在 MSYS 下不可盲信，须实测再信任

- **主张**：zoxide 0.10.0 的 `zoxide init bash` 在 Git Bash / MSYS 下生成的 `__zoxide_pwd` 有引号 bug——`\command cygpath -w "\builtin pwd -L"` 把 `\builtin pwd -L` 当字面量传给 cygpath，实测返回垃圾路径 `D:\builtin pwd -L`（而非当前目录），导致 cd 历史记录失败。正确写法是 `\command cygpath -w "$(\builtin pwd -L)"`。**zoxide 0.11.0 已修复**（2026-12-11 实测 init 输出即为正确写法），升级后必须重新 dump init 再判断覆盖是否仍必要。
- **适用**：MSYS / Cygwin 环境集成 zoxide 及其他会生成 shell 初始化代码的工具（starship、fzf 等同类）；升级 zoxide 后须复验 init 输出。
- **Why**：生成代码里的命令替换被双引号错误吞掉，属上游在 MSYS 下缺少实测所致；本仓库 `Bash/lib/50-zoxide.sh` 曾在 eval 之后用同名函数覆盖修复。0.11.0 起该覆盖仅为「PWD→Windows 路径缓存」服务，不再承担修 bug 职责。
- **How**：`eval "$(zoxide init bash)"` 后直接调一次 `__zoxide_pwd` 看是否返回真实路径；覆盖必须放在 `eval`/`source` 之后（hook 在每次提示符时才运行）；同时确认 PROMPT_COMMAND 链未被后加载的 init 覆盖——2026-12-11 实测 omp 33.4.2 用数组追加，`[__zoxide_hook, _omp_hook]` 成立。
- **反例**：信任 init 输出不做实测，cd 记录静默失效且无报错；或升级 zoxide 后仍照抄旧 bug 注释、不重新 dump init，误以为覆盖不可删。
