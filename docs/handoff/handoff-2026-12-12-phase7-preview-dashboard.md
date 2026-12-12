---
title: 配置总览页重设计：情境仪表盘（Phase 7）
type: handoff
project: TerminalConfig
updated: 2026-12-12
description: >
  以 8 个固定问题重建 config-preview.html：首屏健康判决与动作、当前配置、可搜索速查、
  变更摘要、数据出处。记录分析产物、实现、门禁、截图、独立答题与未验证项。
---

# 交接：配置总览页重设计（Phase 7）

设计依据与完整审计：`docs/design/config-preview-dashboard.md`；决策：`docs/.ai/decision-log.md` 的 DEC-025。

## 本次改动

- 新增 `docs/design/config-preview-dashboard.md`：问题清单（8 条）、旧卡片逐项处置、5 段信息架构、数据出处表、验收映射。
- 新增 `tools/preview/TerminalPreview.psm1`：数据采集（EnvCheck / deps / groups+help / plan / 链接 / 缓存 / 启动 / 主题 / CHANGELOG / git）、稳定投影、HTML 渲染、`-Check`、对比度计算。
- 新增 `tools/preview/preview.template.html`：单文件页面模板（深色、无 CDN、无框架、离线、响应式、搜索/复制/主题预览/深链接）。
- 重写 `tools/New-ConfigPreview.ps1` 为薄入口：`-Check`、`-Contrast`、`-SkipStartup`、`-SkipPrompt`、`-Rounds`、`-OutFile`；旧生成器里经过验证的 OMP ANSI 转换与调色板读取迁入模块，未丢功能。
- 重生成 `config-preview.html`（200 KB）。
- 新增 `tools/env/tests/Preview.Tests.ps1`（21 项）并登记到 `tools/env/tests/Invoke-Tests.ps1`（同时把新模块/入口纳入 PSScriptAnalyzer）。
- `.github/workflows/ci.yml` 新增「配置总览页数据一致性与对比度」步骤（`-Check` + `-Contrast`）。
- `docs/getting-started.md` 新增 3.6 节、完成标准第 6 条与事实核对表 3 行。
- `CHANGELOG.md`、`docs/.ai/project-progress.md`、`docs/.ai/decision-log.md` 同步。
- `docs/assets/preview/dashboard-{390,820,1440}.jpg` 与 `-fold.jpg`：验收截图。
- 未改 `AGENTS.md`、PowerShell/、Bash/、Wezterm/ 生效配置。

## 问题清单与页面位置

| # | 问题 | 页面位置 |
| - | ---- | -------- |
| Q1 | 健康吗？缺什么、漂移什么、可选未装？退出码含义？ | `#status` 判决卡 + 四项计数 + 退出码行 + 健康明细 |
| Q2 | 启用了哪些分组？关闭/跳过/ERR？提示符引擎？ | `#config` 的「启用的分组」+「提示符与主题」 |
| Q3 | 五处 live 链接就位吗？指向哪里？ | `#config` 的「生效链接」 |
| Q4 | 提示符/主题长什么样？怎么换？ | `#config` 的「提示符与主题」：真实渲染 + 主题胶囊 + 切换命令 |
| Q5 | 键位/别名/命令在哪？能搜能复制？ | `#quick`：207→205 条速查，类型过滤 + `/` 聚焦 + 点击复制 |
| Q6 | 最近改了什么？ | `#changes`：最新日期全量 + 更早日期折叠 + 最近提交 |
| Q7 | 改什么改哪个文件？ | `#appendix` 文件地图 |
| Q8 | 缓存新鲜吗？启动多快？ | `#config` 的「缓存与启动」 |

## 现状审计（删/合并）

| 旧卡片 | 处置 | 理由 |
| ------ | ---- | ---- |
| 部署形态 | 合并进「生效链接」 | 同一事实只出现一处 |
| 当前主题 | 扩为「提示符与主题」 | 增加引擎判定、starship、预览与命令 |
| 工具链 | 删除，并入健康与速查 | 是否可用由 deps 体检回答；命令由速查回答 |
| 快捷键手册 | 拆分：仓库真源进速查，WezTerm 全表进速查；删除 Windows Terminal 通用键位 | 通用键位不是本仓库真源 |
| Git Bash 配置 | 删除；链接进面板，模块职责进文件地图 | 原文不回答固定问题 |
| WezTerm 配置 | 删除；链接进面板，键位进速查 | 与上同 |
| 终端配置清单 | 删除 | 8 个问题都不需要；字体/尺寸以文件指针回答 |
| PSReadLine 键位 / 别名 / 函数 / 函数组 | 合并进速查 | 统一搜索/复制 |
| Modules/、Scripts/、powershell.config.json | 删除 | “数据存在所以展示” |
| OKLCH 配色板 | 降为附录 | 只在改配色时需要 |
| 变更日志（全量） | 最新日期 + 旧日期折叠 | 只给要点 |
| （新增） | 判决、需要你处理、缓存/启动、文件地图、数据出处、对比度 | 旧页面没有回答 Q1/Q7/Q8 |

## 数据出处（页面附录也有）

| 数据 | 来源 |
| ---- | ---- |
| 健康/退出码/计划 | `pwsh -NoProfile -File tools/Invoke-EnvCheck.ps1 -Json` |
| 依赖项 | `tools/env/deps.json` |
| 分组状态 | `groups.json` + `help.json` 经 `Get-ProfileManifest`；`profile.local.json` 经 `Get-ProfileLocalSelection`；`Get-ProfilePlan` |
| 提示符引擎/主题 | `groups.json` 的 `brand.prompt` / `brand.prompt.starship` |
| 提示符渲染 | `oh-my-posh print primary --config <theme> --shell pwsh` / `starship prompt --config Shared/starship.toml` |
| 链接 | `Get-Item -Force`（Documents\PowerShell、~/.bashrc、~/.bash_profile、~/.config/wezterm/{config,events}） |
| 缓存 | `%LOCALAPPDATA%\TerminalConfig\cache\profile.generated.ps1` 头部 + `Test-ProfileArtifactFresh.ps1` |
| 启动 | `tools/Measure-Startup.ps1 -Rounds 5`（Git Bash 登录 shell） |
| 变更 | `CHANGELOG.md` + `git log -1` |
| WezTerm 键位 | `Wezterm/config/bindings.lua`（解析 key/mods/action 与行号） |
| 配色 | `TerminalConfig.Palette.psm1` |

## `-Check` 语义

页面内嵌 `tc-stable` JSON，内容为**稳定投影**：`deps.json` + `groups.json` + `help.json` + 调色板 + 主题清单。`-Check` 重新计算该投影的规范化 JSON SHA256，与页面内嵌值比对，并检查页面大小 ≤250KB、无外部 `src/href`、关键锚点存在。

不把机器实况（EnvCheck 结果、live 链接、启动耗时、`profile.local.json`）纳入比对：它们是生成时快照，且 `profile.local.json` 被 gitignore；纳入会让干净 CI runner 必然失败。环境漂移由页面生成时间与“重新生成”提示负责。

## 门禁原始输出

```text
$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 149, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean
EXIT=0

$ pwsh -NoProfile -File tools/profile/Test-GroupManifest.ps1
OK manifest=...\groups.json groups=20 help=...\help.json helpGroups=14 total=34
EXIT=0

$ pwsh -NoProfile -File tools/profile/New-ProfileArtifact.ps1 -Check
OK 生成物与真源一致
EXIT=0

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check
OK: 页面与清单真源一致（200 KB · stable=af37fbd59c59）
EXIT=0

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast
21 组全部达标（最低 3.56:1；muted 仅大字/装饰，门槛 3:1）
EXIT=0
```

## 对比度（实际输出）

```text
正文 text / bg            13.62  4.50  True
正文 text / panel         13.02  4.50  True
正文 text / panel2        12.24  4.50  True
小字 dim / bg              8.43  4.50  True
小字 dim / panel           8.06  4.50  True
小字 dim / panel2          7.58  4.50  True
链接 link / panel          6.48  4.50  True
链接 link / bg             6.78  4.50  True
品牌 brand / panel         7.35  4.50  True
accent / panel             6.91  4.50  True
info / panel               8.02  4.50  True
ok / panel                 7.52  4.50  True
warn / panel               7.91  4.50  True
danger / panel             6.07  4.50  True
highlight / panel          8.86  4.50  True
状态胶囊 bg / ok            7.86  4.50  True
状态胶囊 bg / warn          8.28  4.50  True
状态胶囊 bg / danger        6.35  4.50  True
状态胶囊 bg / info          8.39  4.50  True
状态胶囊 bg / brand         7.69  4.50  True
muted / bg（仅大字/装饰）   3.56  3.00  True
```

## 视觉与响应式

- 截图：`docs/assets/preview/dashboard-390.jpg`、`dashboard-820.jpg`、`dashboard-1440.jpg`（全页）与 `*-fold.jpg`（首屏）。
- Playwright 实测：三档 `scrollWidth == clientWidth`（无横向滚动）；无控制台错误；`document.fonts.check('13px "JetBrainsMono NF"') == true`；正文无 U+FFFD 方块。
- 首屏同时出现判决、需要你处理、四项计数（1440×900 与 390×900 均如此）。
- 与旧版对比：旧页 390/820 档 `scrollWidth=953`（有横向滚动），页面高 9.1–10.2k px；新版三档无横向滚动，页面高约 6.5k px。旧版模块/脚本/配置原文/终端尺寸对比/通用快捷键等卡片删除或降为附录，理由见上表。

## 性能

- 页面 200 KB（204,789 bytes）（≤250 KB），零运行时网络请求。
- Playwright 筛选交互 69–81 ms（含 50 ms 等待与 fill 开销；DOM 过滤本身远低于 100 ms）。
- 全量生成约 13 秒：EnvCheck + 11 套主题渲染 + 5 轮启动测量；快速重生成可用 `-SkipStartup -SkipPrompt`。

## 独立答题（无上下文评审 bot）

评审方式：新开一个无上下文的评审 agent，只给 `config-preview.html` 与三张截图，禁止读仓库源码/文档、禁止跑 shell，回答 8 个固定问题并标注依据。

- 首轮：**8/8 可答**（Q1–Q6、Q8 高置信；Q7 中置信）。耗时约 **300 秒**（含工具往返，非纯阅读时间）。
- 首轮发现并已修复：
  1. 四项计数语义重叠（19 健康 + 1 必装 + 1 可选 + 1 漂移 = 22 > 21）。改为 `健康 / 必装待处理 / 可选未装 / 检测总数`（19+1+1=21），漂移改为胶囊“配置漂移 1 项（含在必装待处理）”。
  2. 主题“选择来源”与“主题文件”混淆。提示符面板改标“主题文件”，并加一句“改选择 → groups.json；改外观 → 主题文件”；文件地图同步区分。
  3. 启动耗时与 CHANGELOG 历史值并列且无口径。改为“先预热一次共享缓存，再跑 5 轮”，并注明“本次生成实测；与 CHANGELOG 历史值不直接可比”。
- 复核：评审 agent 重读页面与截图，确认三项均 **resolved**；同时发现 `--mono` 未定义导致正文回退 serif，已补 `:root{--mono:...}` 并重截图，最终复核 **resolved**，无影响 8 题答案的剩余缺陷。
- 最终页面启动耗时：p50 **790 ms**（预热后 5 轮，p95 921.2 ms）。

## 未验证 / 需 Owner 手验

1. 10 秒判断体感：页面信息密度、首屏顺序、术语是否符合 Owner 直觉。
2. 视觉取舍：深色配色、字体、状态色使用是否满意。
3. 三档截图的真机浏览效果（本机 Chrome headless 截图，未在真实窗口滚动）。
4. GitHub Actions 新步骤首跑结果（本地 `-Check` / `-Contrast` 已通过）。
5. `profile.local.json` 选择层变化后页面分组状态会变，但 `-Check` 不覆盖；需重新生成才能看到新状态。

