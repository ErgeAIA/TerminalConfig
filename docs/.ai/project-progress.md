---
title: Project Progress
type: project-progress
project: TerminalConfig
updated: 2026-09-24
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
- **阶段**：三终端（PowerShell / Git Bash / WezTerm）均已收编为真源，进入维护期
- **代码**：PowerShell/ 含生效主配置 + erge-tools.ps1 懒加载工具函数 + erge-cyberpunk.omp.json 自定义主题 + themes/ 11 套备选（当前生效 unicorn）+ 收编自 live 的 Modules/、Scripts/、powershell.config.json；Bash/ 为 `.bashrc` 入口 + lib/ 七个模块（00-colors…60-prompt）；Wezterm/ 为 config/ + events/ 定制层（基座在 upstream clone）；tools/ 含 Deploy.ps1 与 New-ConfigPreview.ps1
- **工具链**：PowerShell 7+ / oh-my-posh / zoxide / PSFzf / bat / nvidia-smi（均运行时依赖，未锁定版本）
- **最后更新**：2026-09-24 CodeBuddy 集成终端 Nerd Font tofu 修复（宿主设置层，仓库配置零改动）
  - 现象：CodeBuddy 集成终端里 unicorn 主题时间段（`PowerShell/themes/unicorn.omp.json:81`）的时钟图标渲染为 tofu（用户截图框注）
  - 根因：`%APPDATA%\CodeBuddy CN\User\settings.json` 只设了 `terminal.integrated.fontSize` 而无 `terminal.integrated.fontFamily`，集成终端回落到无 Nerd 字形的系统默认字体；`editor.fontFamily` 链与集成终端互不相通——此即先前「字体还是不对」的原因
  - 处置：宿主设置补 `"terminal.integrated.fontFamily": "'JetBrainsMono NF', 'MesloLGS NF', monospace"`（最小单行补丁，可随时回退）；family 名经字体注册表 + InstalledFontCollection 双重枚举核实（本机为 Nerd Fonts v3 命名，无 `JetBrainsMono Nerd Font`）
  - 经验落 `docs/.ai/experience/terminal/cross-shell-rendering.md` G2
  - 验证状态：**未验证**——须由用户在 CodeBuddy 里重载/新开集成终端确认时钟图标正常
- **最后更新**：2026-09-22 WezTerm 收编为第三终端真源（DEC-004）
  - 迁移前保护：`~/.config/wezterm` 是 `KevinSilvester/wezterm-config` 的浅克隆，7 个定制文件当时未提交 → 先固化为该仓库本地提交 `274fe63`（不推送）
  - 仓库新增 `Wezterm/config/`、`Wezterm/events/` 共 12 个 lua（与源逐字节 `diff -r` 一致）；基座与 76M 素材、`.git` 全部留在 clone 未动
  - `tools/Deploy.ps1` 加第 3 段：`~/.config/wezterm/{config,events}` 目录 junction 幂等建立，遇真实目录先备份再建链；实跑退出码 0
  - 验证：`dir /AL` 两处均为 `<JUNCTION>` 指向本仓库；`wezterm show-keys` 经链接仍读出 `ALT -/=` 的定制字号键位（原目录已移走，读到的只能是仓库副本）；clone `git status` 干净
  - 原目录物理备份移至 clone 之外：`~/.config/wezterm-tree-backup-20260922/`，以免污染该仓库状态
  - 契约同步：`AGENTS.md` Toolchain 增 WezTerm 行（版本 `wezterm --version` 实测）、Commands 部署行、Conventions 真源范围扩至三终端、References 增 `见 Wezterm/`；留痕见 `docs/.ai/agents-changelog.md`
  - 验证状态：CLI 侧由本次会话实测；WezTerm 窗口可正常打开由用户 2026-09-22 确认。仍未验证的是 upstream 追更时 junction 的遮蔽行为
  - 补总览页缺口：生成器原只探测 PowerShell junction 与 Bash 符号链接，现新增 WezTerm 卡（逐目录链接状态 + 收录数 + `wezterm --version`），并更正 DEC-004 的收录口径为「12 个 lua，定制 6 / upstream 原样 6」（先前把 `.luarc.json` 计入了定制数）
  - 再加「终端配置清单」卡：三终端逐行对比尺寸/字体/内边距/提示符/横幅/配色/真源。WezTerm 值由解析 `fonts.lua`、`appearance.lua` 得到，尺寸项是全树检索 `initial_*` 键的有无结果；PowerShell 与 Git Bash 的字体与尺寸改为读 WT `settings.json` 实况，未设即写「未设」不猜宿主默认值
  - 按用户反馈调 WezTerm 可读性：字号 9.75→12（`Wezterm/config/fonts.lua`，顺带删掉不再使用的 `utils.platform` 引用），新增 `initial_cols = 120` / `initial_rows = 34`（`Wezterm/config/general.lua`）；`wezterm show-keys` 加载无报错，清单卡已回显新值。Logo 错位是否为宿主上报宽度偏大所致，待用户在 WezTerm 内取一次实际列数再定
  - 定位到「打开就最大化」的真因：`events/gui-startup.lua` 里 upstream 写死的 `maximize()` 会盖掉 `initial_*`，已删该调用、最大化留给 `Alt+Ctrl+Enter`；本地定制文件由 6 增至 7（DEC-005）。清单卡的定制文件计数改为由数组长度算出，不再手写数字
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
- **下一步**：等用户开 WezTerm 窗口冒烟验证 GUI 实启（junction 后配置是否正常加载、状态栏与背景图是否照旧）；本轮改动（`716832e` 起）尚未推送，验证通过再议推送；仍待拍板：`config-preview.html` 内嵌生成时刻状态导致不可复现（方案见 handoff-2026-09-22）
- **本阶段禁止**：直接改动 `$PROFILE` 指向的副本、`~/.bashrc` 副本或 `~/.config/wezterm/{config,events}` 而不经 PowerShell/、Bash/、Wezterm/ 真源（它们现为指向本仓库的链接，改之即改项目）；不动 WezTerm 基座（clone 内 `wezterm.lua`、`utils/`、`colors/`、`backdrops/`、`.git/`），改基座须先与用户确认
