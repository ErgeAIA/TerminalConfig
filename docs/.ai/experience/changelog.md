---
title: 经验库变更日志
type: experience-changelog
project: TerminalConfig
updated: 2026-12-11
description: >
  每轮蒸馏一条：原料、覆盖主题、产出与有意跳过；兼作蒸馏台账，用于避免重复蒸馏。
  AI 在本文件新增或修改任何条目后，必须同步更新 frontmatter 的 updated 字段为当日日期（YYYY-MM-DD）。
---

# 变更日志与蒸馏台账

> 每轮蒸馏追加一条，**兼台账**：写新条目之前先读本文件，比对本轮原料是否已蒸过。
> 只追加，不删除历史。

---

<!--
追加格式（字段定义、三种「原料」写法与复蒸判定，唯一真源 = references/distill-experience.md 的「防重复蒸馏」节）：

## YYYY-MM-DD · <轮次主题>

- **原料**：<语义来源清单：读过哪些文件与命令 + 区间；已提交写 A..B，尚未提交写 A..工作区，首次蒸馏写 HEAD..工作区> · DEC-NNN · BUG-NNN
- **覆盖主题**：
- **产出**：新增 T16；T12 扩展；新增 R13
- **有意跳过**：<评估过但决定不蒸的来源，必须穷举声明；确实没有则写「无」——没写等于没看过>
-->

## 2026-12-11 · 终端优化 Phase 1（Bash 启动加速）修订 T1 / T6

- **原料**：`Bash/lib/01-cache.sh`、`10-logo.sh`、`20-fortune.sh`、`30-welcome.sh`、`50-zoxide.sh`、`60-prompt.sh`、`tools/Measure-Startup.ps1`（工作区）· DEC-019 · 实测 `bash --login -i -c exit` 10 轮、`oh-my-posh debug`、`zoxide init bash` 原样输出
- **覆盖主题**：terminal（cross-shell-rendering）
- **产出**：T1 改写（列数改为 `$COLUMNS` + `checkwinsize` 优先，`stty size` 仅降级且用 `read` 解析）；T6 更新（zoxide 0.11.0 已修上游 `__zoxide_pwd`，覆盖函数转为缓存层）
- **有意跳过**：
  - 缓存目录与原子写入的具体实现——项目参数，判据已落 DEC-019，不抽象成跨项目规则
  - omp 每次提示符 ~200–290ms 的 segment 耗时——版本与机器相关的事实，规则未稳定，待 Phase 后续观察
  - `clear` 仍为外部进程——已列入待拍板，未形成结论前不蒸馏

## 2026-10-03 · zoxide × Git Bash 兼容性调研

- **原料**：实跑命令：`zoxide --version`（0.10.0，WinGet）、`Get-Command bash`（解析到 WSL）、`& "C:\Program Files\Git\bin\bash.exe" -c "zoxide init bash"`（原版 `__zoxide_pwd` 输出垃圾路径）、覆盖函数对比、PROMPT_COMMAND 链验证（`[__zoxide_hook, _omp_hook]`）、端到端 record/query/`z` 跳转（强制 `-o history`）、`%LOCALAPPDATA%\zoxide\db.zo` 共享确认；文件实读：`Bash/.bashrc`、`Bash/lib/50-zoxide.sh`、`Bash/lib/60-prompt.sh`、`PowerShell/Microsoft.PowerShell_profile.ps1:159-160`
- **覆盖主题**：terminal（cross-shell-rendering）
- **产出**：新增 T5（`bash` 解析到 WSL）、T6（上游 shell-init 在 MSYS 下不可盲信）
- **有意跳过**：
  - `Bash/lib/40-aliases.sh` 的 `PATH=/c/Users/GigaByte/.local/bin`（bsk CLI）——项目参数非规则
  - zoxide 与 oh-my-posh 的版本未锁定现状——事实而非规则，缺 Why 与反例
  - `__zoxide_pwd` 修复的代码本身——已落 T6 的 How，且覆盖函数与上游等价，不另立条目

## 2026-09-22 · 首次蒸馏：存量盘点（含漂移校正轮）

- **原料**：`8e4e744..5c920a8`（项目全部 6 次提交）· `docs/.ai/decision-log.md` 的 `DEC-001`/`DEC-002`/`DEC-003` · `docs/.ai/project-progress.md` 两条「最后更新」· `tools/Deploy.ps1`、`Bash/.bashrc`、`Bash/lib/10-logo.sh`、`Bash/lib/50-zoxide.sh`、`Bash/lib/60-prompt.sh`、`PowerShell/Microsoft.PowerShell_profile.ps1`、`tools/New-ConfigPreview.ps1` 实读 · 实跑命令：`git log`、`git status --short`、`cmd //c dir /AL`、`fsutil reparsepoint query`、`pwsh -NoProfile -File tools/New-ConfigPreview.ps1` 及其 `git diff` 逐行核对
- **覆盖主题**：terminal（single-source-links、cross-shell-rendering）
- **产出**：新增 R1、R2、T1、T2、T3、T4、G1；建立本台账与 `terminal/` 域目录
- **有意跳过**：
  - `DEC-002`（删除 `archive/`）——一次性清理决定，无跨项目成立的规则
  - `5c920a8` 的修复本身——现象与根因属单点环境坑，抽象后的判据已并入 T3，原始诊断按规则不搬进条目
  - `60-prompt.sh` 的「兼容 `PowerShell/` 与旧 `Profile/` 两种目录名」——过渡期兼容代码，是待清理项不是经验
  - `CHANGELOG.en.md` 从未落地一事——用户已拍板只维护中文，属项目参数，非规则
  - `debug-log.md`——本轮无条目，无原料可用
  - OKLCH 色板与 ANSI 24-bit 颜色写法（`Microsoft.PowerShell_profile.ps1:25-36`、`Bash/lib/00-colors.sh`）——配色属项目参数，且尚未沉淀出「反复成立」的判据
  - 工具链版本未锁定（oh-my-posh / zoxide / PSFzf / bat）——现状是事实而非规则，缺 Why 与反例
