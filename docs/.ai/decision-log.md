---
title: Decision Log
type: decision-log
project: TerminalConfig
updated: 2026-09-22
priority: higher-than-prd
description: >
  开发过程决策日志，优先级高于 PRD；冲突时以本文件最新条目为准并回写 PRD/ADR。
  只追加，不删除或改写历史。AI 在本文件新增或修改任何条目后，必须同步更新 frontmatter 的 updated 字段为当日日期（YYYY-MM-DD）。
---

# Decision Log

> 偏离 PRD 或做出重要技术选择时在此追加记录。只追加，不删除或改写历史。
> **优先级高于 PRD**：冲突时以本文件最新决策为准，并回写 PRD/ADR。
> 格式：`## DEC-NNN: 标题`，新条目置顶，NNN 三位递增。
> 字段：`- **日期**：` / `- **背景**：` / `- **决策**：` / `- **验证**：`

## DEC-005: 去掉 WezTerm 启动即最大化，改用显式初始尺寸

- **日期**：2026-09-22
- **背景**：用户反馈 WezTerm 一打开就是最大化、字过小。字号 9.75 是 upstream 作者为小屏设的值；而最大化来自 `events/gui-startup.lua` 里 upstream 写死的 `window:gui_window():maximize()`——它使我在 DEC-004 之后补的 `initial_cols` / `initial_rows` 完全失效（`general.lua` 已设 120x34，但启动事件每次都把窗口拉满）
- **决策**：`fonts.lua` 字号统一为 12（并移除随之不再使用的 `utils.platform` 引用）；`general.lua` 设 `initial_cols = 120`、`initial_rows = 34`；`events/gui-startup.lua` 保留 `mux.spawn_window`（不处理该事件时 WezTerm 也会自建窗口，但保留基座结构以少改动）只删掉 `maximize()` 调用，最大化改由既有键位 `Alt+Ctrl+Enter`（`bindings.lua` 的 `SUPER_REV + Enter` 回调）手动触发。DEC-004 记录的本地定制文件因此由 6 个增至 7 个（新增 `events/gui-startup.lua`），upstream 原样收录降为 5 个
- **验证**：`wezterm show-keys` 加载无 Lua 报错；总览页清单卡的「初始窗口尺寸」格由「未设置」变为指向 `general.lua:13`、`general.lua:14`。**未验证**：新开窗口是否确实以 120x34 出现且横幅 Logo 不再错位——须由用户在 WezTerm 里重开窗口确认（`automatically_reload_config` 只即时改字号，尺寸仅对新窗口生效）
- **已知代价**：改动落在「upstream 原样」文件上，追更该文件时会冲突；这正是 DEC-004 里 junction 遮蔽代价的具体形态

## DEC-004: WezTerm 收编为「仓库存定制层目录 + 基座留 upstream clone」

- **日期**：2026-09-22
- **背景**：`~/.config/wezterm` 不是自有仓库，而是 `github.com/KevinSilvester/wezterm-config` 的**浅克隆**（仅 1 个提交，历史被截断），76M 中 `.git` 38M、`backdrops/` 19M；定制集中在 7 个文件（`config/` 5 个 + `events/right-status.lua` + `.luarc.json`，+159/-93 行）且动手前全部处于未提交状态。照搬 PowerShell/ 的全量入仓会把素材与第三方历史带进本仓库，照搬 `~/.bashrc` 的文件级符号链接则需提权，且 clone 侧 `git checkout`/追更会把链接覆盖回 upstream 版本，定制有静默丢失风险
- **决策**：只把定制层所在目录 `config/`、`events/` 的全量 lua（12 个文件、无素材）收入本仓库 `Wezterm/`，clone 内这两个目录改为指向仓库的**目录 junction**（免提权、与 PowerShell/ 同法，由 tools/Deploy.ps1 幂等建立）；入口 `wezterm.lua`、`utils/`、`colors/`、`backdrops/`、`.git/` 一律保留在 clone 不动，upstream 更新能力不丢。`.luarc.json` 属编辑器配置，不收编
- **验证**：`cmd //c dir /AL ~/.config/wezterm` 显示 `config`、`events` 均为 `<JUNCTION>` 指向 `D:\Workspace\Code\TerminalConfig\Wezterm\*`；`wezterm show-keys` 经链接仍打出 `ALT -→DecreaseFontSize`、`ALT =→IncreaseFontSize`（定制键位即来自仓库副本，原目录已移走），证明改仓库即生效；clone `git status` 干净（经 junction 读回的内容与 HEAD 一致）；迁移前定制已固化为该仓库本地提交 `274fe63`，原目录另有物理备份 `~/.config/wezterm-tree-backup-20260922/`。**GUI 实启**：本环境非交互，仅验到 CLI 侧配置加载，WezTerm 窗口可正常打开由用户 2026-09-22 实测确认。**仍未验证**：upstream 追更时 junction 的遮蔽行为
- **已知代价补充**：`config-preview.html` 的 WezTerm 键位表是「核对真实 `bindings.lua` 后手工填入」的静态内容，生成器不含运行时读取逻辑（README/DEC 均不声称自动同步）；改键位后需手动同步总览页，勿按「产物落后」判定
- **已知代价**：junction 会遮蔽 upstream 对 `config/`、`events/` 的更新，追更需手动 diff；且本仓库收的是「定制层所在目录」而非逐文件定制层，其中 6 个 lua 为 upstream 原样收录（共 12 个，定制 6 个）

## DEC-003: 部署方式改为目录 junction 软连接，项目为唯一权威源

- **日期**：2026-09-20
- **背景**：live 系统 profile 目录（`C:\Users\GigaByte\Documents\PowerShell`）含项目缺失的本地专属内容（Modules/、Scripts/、powershell.config.json），且此前与项目三件套分叉（live=unicorn+绝对路径，项目=erge-cyberpunk+$PSScriptRoot 相对）；复制式部署会双源漂移
- **决策**：先把 live 独有文件收编进项目 Profile/，再清空 live 目录、用目录 junction 把 live 链接回项目 Profile/，使项目成为唯一权威源、运行期经 junction 读取；项目 profile 主题改为 unicorn+$PSScriptRoot 相对引用（live 现运行 unicorn）
- **验证**：live 已是 Junction→D:\Workspace\Code\TerminalConfig\Profile；经链接读取 profile/erge-tools/erge-cyberpunk.omp.json/Modules/Scripts/powershell.config.json 全部命中；新开 pwsh profile 正常加载、oh-my-posh 横幅渲染（相对引用经 junction 命中）

## DEC-001: TerminalConfig 作为终端配置唯一真源

- **日期**：2026-09-20
- **背景**：原 PSScript 项目混杂活跃配置与过期资料，缺乏统一收口，维护困难
- **决策**：以 TerminalConfig 为 PowerShell 终端配置唯一真源；Profile/ 存放当前生效配置，PSScript 旧资料归档到 archive/；主题经 $PSScriptRoot 引用，仓库即真源
- **验证**：Profile/ 含当前生效三件套 + erge-cyberpunk.omp.json + themes/ 备选；archive/ 含 PSScript 旧 README/UPDATE_LOG/AGENTS/color.txt/DevDoc/docs/temp/start-llama-server.ps1

## DEC-002: 删除 archive/ 归档目录

- **日期**：2026-09-20
- **背景**：archive/ 存放从 PSScript 复制来的旧资料，其中旧 AGENTS.md/CLAUDE.md 会误导 AI；其内容与当前 TerminalConfig 无持续关联
- **决策**：删除 archive/；原始 PSScript 目录保留作备份，不依赖 archive/ 作为配置真源
- **验证**：archive/ 已移除；AGENTS.md References 同步移除「见 archive/」；DEC-001 验证项仅作历史记录
