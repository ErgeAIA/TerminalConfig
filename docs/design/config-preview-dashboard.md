---
title: 配置总览页重设计：从文件清单到情境仪表盘
type: design
project: TerminalConfig
updated: 2026-12-12
description: >
  第一性原理下的问题清单、现状审计、信息架构与数据出处表。
  生成器与页面的实现依据；验收时逐条对照。
---

# 配置总览页重设计：从文件清单到情境仪表盘

## 0. 第一性原理

页面不是“把仓库内容抄成网页”，而是回答一个问题：

> **不打开终端、不读任何 .md，Owner 能否在 10 秒内判断“我的终端配置现在是什么状态、哪里需要处理、下一步做什么”？**

因此它是**情境仪表盘**（situation dashboard）：先给判断，再给证据，最后给出处。文件清单、模块列表、配置原文只在能回答固定问题时才出现。

## 1. 问题清单（按使用频率排序，最终 8 条）

| # | 页面必须回答的问题 | 谁、在什么场景会问 |
| - | ------------------ | ------------------ |
| Q1 | 现在健康吗？缺什么、漂移什么、哪些可选未装？退出码意味着什么？ | Owner：每次回到这台机器、拉取仓库后、装完东西后 |
| Q2 | 现在启用了哪些分组？哪些被关闭/跳过/出错？提示符用的是哪个引擎？ | Owner：改配置前、某个功能“没生效”时、切换 starship 时 |
| Q3 | 生效链接真的就位吗（PowerShell / Bash / WezTerm）？ | Owner：换机、移动仓库、`$PROFILE` 行为异常时 |
| Q4 | 我的提示符与主题长什么样？怎么换？ | Owner：审美调整、试验新主题、向别人展示时 |
| Q5 | 我常用的键位、别名、命令在哪里？（能搜到、能复制） | Owner：日常使用中临时查一个键或命令 |
| Q6 | 最近改了什么？（只看要点，不读全文） | Owner：隔一段时间回来、发版前回顾 |
| Q7 | 某个东西要改，改哪个文件？ | Owner：动手改配置前 |
| Q8 | 缓存/产物是否新鲜？启动大概多快？ | Owner：感觉开窗变慢、改完配置怀疑没生效时 |

未入选的问题（明确不做）：模块文件数、Scripts 清单、powershell.config.json 原文、Windows Terminal 通用快捷键、完整 Bash 源码。它们不能推动“状态判断/下一步动作”。

## 2. 现状审计（旧页面每张卡片的处置）

| 旧卡片 | 对应问题 | 处置 | 理由 |
| ------ | -------- | ---- | ---- |
| 部署形态 | Q3 | 合并进「生效链接」面板 | 同一事实（live 是否为链接）只应出现一处 |
| 当前主题 · oh-my-posh | Q4 | 保留并扩为「提示符与主题」 | 增加引擎判定、starship 预览、切换命令 |
| 工具链 | Q1/Q5 部分 | 删除卡片，数据并入健康清单与速查 | 工具是否可用由 `deps.json` 体检回答；命令由速查回答 |
| 快捷键速查手册 | Q5 | 拆分：仓库真源键位进「速查」，WezTerm 全表进附录 | Windows Terminal 通用键位不是本仓库真源，删除 |
| Git Bash 配置 | Q3/Q7 | 删除卡片；链接进「生效链接」，模块职责进文件地图 | 原文堆在页面上不回答任何固定问题 |
| WezTerm 配置 | Q3/Q7 | 删除卡片；链接进面板，键位进附录，改法进文件地图 | 与上同 |
| 终端配置清单（尺寸·字体） | 无 | 删除 | 8 个问题都不需要；字体/尺寸以 `Wezterm/config/fonts.lua` 指针回答 |
| PSReadLine 键位 | Q5 | 合并进「速查」 | 统一搜索/复制 |
| 别名 | Q5 | 合并进「速查」 | 统一搜索/复制 |
| Profile 函数 | Q5 | 合并进「速查」 | 统一搜索/复制 |
| 函数组 | Q5 | 合并进「速查」 | 与分组状态合并展示 |
| Modules/ | 无 | 删除 | “数据存在所以展示”的典型 |
| Scripts/ | 无 | 删除 | 同上；空目录也不构成状态 |
| powershell.config.json | 无 | 删除 | 改动入口进文件地图 |
| OKLCH 配色板 | Q7 辅助 | 降为附录折叠 | 只有改配色时需要 |
| 变更日志（全量） | Q6 | 保留最近日期，旧日期折叠 | 只给要点 |
| — | Q1 | 新增：状态判决 + 需要你处理 | 页面第一屏的核心 |
| — | Q8 | 新增：缓存新鲜度 + 启动耗时 | 旧页面完全没有 |
| — | Q7 | 新增：文件地图 | 旧页面只能靠读源码猜 |
| — | 全部 | 新增：数据出处表 + 对比度报告 | 让状态可核验 |

## 3. 信息架构

```text
01 状态区 #status
   判决（健康/待处理/未检测）+ 退出码含义 + 四项计数（健康/必装/可选/检测总数；漂移用「含在必装」胶囊）
   需要你处理（只列有动作的事项，每条一条可复制命令；没有则写“无需处理”）
   健康明细（必装项、可选未装；健康的必装项折叠）

02 当前配置 #config
   提示符与主题（引擎、当前主题、真实渲染、主题切换预览、切换命令）
   启用分组（on/off/skipped/ERR 计数 + 全部组列表 + 原因）
   生效链接（PowerShell / Bash / WezTerm 五处链接的实况与期望）
   缓存与启动（profile.generated.ps1 新鲜度、Git Bash 启动 p50/p95）

03 工具 #tools
   覆盖 tools/env/deps.json 的全部依赖；每个工具一个折叠块（默认折叠，标题即工具名）
   每个块：一句话定位、2 条用途、2 条常用命令、安装/修复命令、必装/可选与当前状态
   状态取自 EnvCheck，不另做判定；需要处理时链接回 01

04 速查 #quick
   一个搜索框 + 类型过滤（键位/别名/命令/工具/分组/WezTerm/帮助）
   键盘可达：/ 聚焦、Esc 清空、↑↓ 在结果间移动
   每条可复制；来源标注组 id 或文件:行

05 变更摘要 #changes
   最近日期的 CHANGELOG 要点；旧日期折叠；最近提交

06 出处 / 附录 #appendix
   文件地图（改什么 → 改哪里）
   数据出处表（每个数字/状态的来源）
   页面主题令牌与对比度摘要（逐组明细由 -Contrast 输出）
   WezTerm 键位全表
   重新生成与 -Check 命令
```

首屏（1440×900）必须同时出现：判决、需要你处理、四项计数。390px 宽时判决最先出现。

## 4. 数据出处表

| 页面数据 | 来源（file:line / 命令） |
| -------- | ------------------------ |
| 健康状态、缺失/漂移/可选、退出码 | `pwsh -NoProfile -File tools/Invoke-EnvCheck.ps1 -Json`（`environment` / `items` / `plan` / `exitCode`） |
| 依赖总数、必装/可选划分、安装命令 | `tools/env/deps.json` 的 `dependencies[]`（`required` / `wingetId` / `repair`） |
| 工具定位、用途、常用命令、安装方式 | `tools/env/deps.json` 的 `dependencies[]` 的 `summary` / `why[]` / `usage[]` / `install` |
| 工具当前状态 | EnvCheck `items[]` 的 `State` / `Detected`，按 `id` 关联；页面只展示，不重新判定 |
| 分组 on/off/skipped | `tools/profile/groups.json` + `tools/profile/help.json` 经 `Get-ProfileManifest` 合并；`profile.local.json` 经 `Get-ProfileLocalSelection`；`Get-ProfilePlan` 输出 `Status` |
| 提示符引擎与主题 | `groups.json` 的 `brand.prompt` / `brand.prompt.starship` 的 `Status` 与 `items[]` |
| 提示符真实渲染 | `oh-my-posh print primary --config <theme> --shell pwsh`；starship 用 `starship prompt --config Shared/starship.toml`，ANSI 转 HTML |
| 主题清单 | `PowerShell/themes/*.omp.json` + `PowerShell/erge-cyberpunk.omp.json` |
| 生效链接 | `Get-Item -Force` 读 5 个路径的 `LinkType` / `Target`，与仓库路径比较 |
| 缓存新鲜度 | `%LOCALAPPDATA%\TerminalConfig\cache\profile.generated.ps1` 头部指纹 + `tools/profile/Test-ProfileArtifactFresh.ps1` |
| 启动耗时 | `pwsh -NoProfile -File tools/Measure-Startup.ps1 -Rounds 5`（Git Bash 登录 shell） |
| 最近变更 | `CHANGELOG.md` 的 `## YYYY-MM-DD` / `### 分类` / `- 条目`；`git log -1 --format=%s` |
| 键位/别名/函数/命令 | `groups.json` 的 `items[]`（`psreadline` / `alias` / `function`）与 `help[]`；Bash 别名解析 `Bash/lib/40-aliases.sh`、`Bash/lib/45-tools.sh` |
| WezTerm 键位 | `Wezterm/config/bindings.lua`，解析 `key` / `mods` / `action` 与行号 |
| 页面配色 | `tools/preview/erge-theme.json`（ThemeVault `themes/erge/{dark,light}/palette.md` 的本地快照）；终端侧仍为 `PowerShell/Modules/TerminalConfig.Palette/TerminalConfig.Palette.psm1` |
| 生成时间 / HEAD | 生成时 `Get-Date`；`git rev-parse --short HEAD` / `git status --porcelain` |

不可得的数据一律写“未检测”，不写成事实。

## 5. 颜色与对比度口径

- 页面 chrome 使用 ThemeVault `erge` 两套主题：夜灯（dark，默认）与晨光（light），本地快照为 `tools/preview/erge-theme.json`。Owner 2026-12-12 决定页面与终端分别取源；终端侧仍用 `TerminalConfig.Palette`，本页不读取也不改写它。
- 语义令牌固定为 bg / bg-surface / bg-surface-2 / card / text / text-muted / text-dim / border / hairline / accent / accent-hover / accent-foreground / accent-text / brand / brand-text / nav-active-text / focus / ok / warn / danger / info / pill-text。
- 夜灯状态色使用主题的 `*-on-dark` 派生（ok 80% / warn 82% / danger 78% / info 74% 与白色混合）；晨光使用主题基础状态色。填充胶囊统一用 `pill-text`（夜灯近黑、晨光纸白），避免 ThemeVault 记录过的晨光浅底绿/红徽标 1.4:1 问题。
- 品牌色分两档，取值写在 `tools/preview/erge-theme.json` 的 `brandLarge` / `brandText`：大字与装饰档 `--brand`（夜灯 `#F2570F` 主色、晨光 `#B84A14` 即 `accent-deep`，Owner 2026-12-12 拍板）用于标题强调词、eyebrow 圆点、顶栏渐变与激活导航下划线，门槛 3:1；小字档 `--brand-text`（两套主题均为 `accent-secondary`）用于 eyebrow 文本、subhead、分组标题、速查标签、变更日期、列表符号、details 箭头与移动端序号，门槛 4.5:1。
- 激活导航文字单独一档 `--nav-active-text`（`erge-theme.json` 的 `navActiveText`）：夜灯 `#FFC6A0`（`#FFB380` 与白 25% 混合，比小字档浅一档）、晨光 `#B04610`（比 `accent-secondary` 更醒目的品牌橙档），用于 13px 的激活 tab 文字；2px 激活下划线仍用 `--brand`。因 sticky 导航可能浮在任意表面之上，该档对 bg / bg-surface / bg-surface-2 / card 四种表面均断言 4.5:1。
- 晨光不使用原始 accent `#FF6A2B` 作任何文字或装饰：对纸面仅 2.56:1（bg-surface 2.41 / bg-surface-2 2.34 / card 2.86），大字档改用同族 `accent-deep`（4.27–5.21:1），小字档用 `accent-secondary`（6.30–7.69:1）。
- 生成器 `-Contrast` 逐套输出所有实际使用的组合与比值，并输出两套主题各自最低值；任一项不达标即失败。夜灯/晨光正文小字门槛 4.5:1，大字/非文字 3:1。品牌两档 + 激活导航文字各对 bg / bg-surface / bg-surface-2 / card 四种表面断言，故每套主题 40 组（正文等 28 组 + 品牌两档 8 组 + 激活导航文字 4 组）。

## 5.5 稳定投影与 `-Check` 的边界

`-Check` 比对的是**稳定投影**（页面内嵌 `tc-stable` 的规范化 JSON 哈希），不是整页字节：

- 纳入：`tools/env/deps.json`（含每个依赖的 `summary` / `why[]` / `usage[]` / `install`，以 `guideHash` 纳入）、`groups.json`、`help.json`（含每组 `items[]` 的实际键位/别名/函数/主题声明）、`tools/preview/erge-theme.json` 内容哈希、主题文件内容哈希、`tools/preview/preview.template.html` 内容哈希。
- 不纳入：机器实况（EnvCheck 结果、live 链接、启动耗时、缓存状态）与 `profile.local.json` 用户选择层。前者是生成时快照；后者被 gitignore，CI 干净 runner 没有该文件，纳入会让门禁必然失败。
- 因此 `-Check` 保证「提交页面的仓库真源投影没漂移」，不保证「别人的机器与作者机器状态一致」。页面在 stamp、分组区和页脚均标注「本机生成时快照」；环境变化后需重新生成。
- 若改动了 `groups.json` 的 items、`erge-theme.json`、任何终端主题文件内容或模板，`-Check` 必须失败；`Preview.Tests.ps1` 对这四类改动各有回归用例。

## 6. 验收映射

| 验收项 | 证据 |
| ------ | ---- |
| 8 个问题一眼可答 | 3 档宽度截图 + 页面锚点/文案位置 |
| 数据一致性 | `tools/env/tests/Preview.Tests.ps1`；`New-ConfigPreview.ps1 -Check`；CI 步骤 |
| 对比度 | `pwsh -File tools/New-ConfigPreview.ps1 -Contrast` 全量输出 |
| 工具覆盖 | `Preview.Tests.ps1` 的「工具章节与 deps.json 契约」：字段契约、21 项全覆盖、默认折叠、搜索命中、命令可复制 |
| 视觉/响应式 | Playwright 390/820/1440 截图；无横向滚动断言 |
| 独立答题 | 无上下文评审 bot 仅看页面回答 8 题，记录正确率与耗时 |
| 性能 | 页面 ≤320KB、零外部请求、交互 <100ms |
| 门禁 | Pester / PSScriptAnalyzer / Test-GroupManifest / New-ProfileArtifact -Check |
