---
title: Project Progress
type: project-progress
project: TerminalConfig
updated: 2026-09-22
description: >
  项目开发进度实时记录：阶段、分支、代码状态、最近进展。每次会话更新。
  AI 在本文件新增进展或修改当前状态后，必须同步更新 frontmatter 的 updated 字段为当日日期（YYYY-MM-DD）。
---

# Project Progress

> 记录当前任务状态、分支和最近进展。每次会话更新。
> 新进展插在「当前状态」之后、旧「最后更新」之前。

---

## 当前状态

- **当前分支**：main（跟踪 origin/main，已与远程同步；HEAD 5c920a8，累计 6 次提交）
- **阶段**：初始化完成、进入维护期；PowerShell 与 Git Bash 两终端已收编，WezTerm 为下一个待收编终端
- **代码**：PowerShell/ 含生效主配置 + erge-tools.ps1 懒加载工具函数 + erge-cyberpunk.omp.json 自定义主题 + themes/ 11 套备选（当前生效 unicorn）+ 收编自 live 的 Modules/、Scripts/、powershell.config.json；Bash/ 为 `.bashrc` 入口 + lib/ 七个模块（00-colors…60-prompt）；tools/ 含 Deploy.ps1 与 New-ConfigPreview.ps1
- **工具链**：PowerShell 7+ / oh-my-posh / zoxide / PSFzf / bat / nvidia-smi（均运行时依赖，未锁定版本）
- **最后更新**：2026-09-22 文档漂移校正会话（vibe-sync + handoff + 首次 distill）
  - 以 git 客观源核对并覆盖本文件可变区：首提交早已完成（累计 6 提交、与 origin/main 同步），目录已由 Profile/ 改名 PowerShell/，「待首提交」条目作废
  - 更正 2026-09-20 条目的一处虚报：`CHANGELOG.en.md` 从未进入 git 历史，实际只维护中文 `CHANGELOG.md`（`.changelog-manager.json` 的 `primaryLang` 为 zh）；经用户拍板确认只维护中文，不补建英文版
  - 实测核验运行态真源链接：`Documents\PowerShell` 为 JUNCTION → 仓库 `PowerShell/`；`~/.bashrc` 为符号链接 → 仓库 `Bash/.bashrc`；二者均指向本仓库，「项目即唯一真源」成立
  - 核验 `config-preview.html` 是否落后：跑 `tools/New-ConfigPreview.ps1` 重跑，14 增 14 删全部为生成时间戳与内嵌的实时 git status 段，源码信息零变化 → 判定产物未落后，已 `git restore` 撤销重跑以免提交噪声 diff
  - 落首份交接文档 `docs/handoff/handoff-2026-09-22.md`（此前该目录仅有 `.gitkeep`）
  - 首次经验蒸馏：建 `docs/.ai/experience/` 总索引与 changelog 台账，新增 terminal 域条目 🔴R1 🔴R2 🟡T1 🟡T2 🟡T3 🟡T4 🟢G1
  - `docs/.ai/debug-log.md` 本轮未追加：无「反复调试才定位根因」的阻塞级 bug，本轮发现均为核对类结论
- **最后更新**：2026-09-20 完成 vibe-init 初始化，建立协作契约与过程文档
  - 从 PSScript 收编 PowerShell 配置到 TerminalConfig/Profile，旧资料归档到 archive/
  - 生成 AGENTS.md（半程合成）与 docs/.ai/ 过程文档
  - git init 建立仓库；codegraph init 建立索引（暂无已跟踪文件，待首提交后填充）
  - 建立 CHANGELOG.md / CHANGELOG.en.md（Keep a Changelog 双语）记录项目变更
  - 评估后删除 `archive/` 归档目录（旧资料含会误导 AI 的旧 AGENTS.md/CLAUDE.md）；原始 PSScript 目录仍保留作备份
  - 配置 git remote origin = https://github.com/ErgeAIA/TerminalConfig.git（更新流程：本地 commit 经 review 后直接 push）
  - 部署改为目录 junction 软连接：把 live 系统 profile 目录链接到项目 Profile/，项目成唯一权威源；收编 live 独有 Modules/、Scripts/、powershell.config.json 入项目；live 现运行项目 unicorn 主题（回滚备份存项目根 `.live_backup_*`）
- **下一步**：收编 WezTerm 配置为仓库第三真源（README 已标注待收编）；本机 `~/.config/wezterm` 自带独立 `.git/`，并入方式（收进本仓库 / 保留独立仓库仅做软链接）须先由用户拍板
- **本阶段禁止**：直接改动 `$PROFILE` 指向的副本或 `~/.bashrc` 副本而不经 PowerShell/ 与 Bash/ 真源（二者现为指向本仓库的软链接，改之即改项目）；用户拍板前不动 `~/.config/wezterm` 及其 `.git/`
