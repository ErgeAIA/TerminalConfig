# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

## Users

- **主要用户：公开仓库的陌生 Windows 开发者。** 他们第一次 clone `TerminalConfig`、按 README/deploy 流程完成后打开 `config-preview.html`，用于判断「我的机器现在是什么状态、哪里要处理、下一步做什么」，再决定是否继续配置或排查。
- **次要用户：仓库 Owner 本人。** 页面由本机生成，同时充当日常自检与速查面板。
- 使用场景：新机初始化后、拉取仓库后、装完/升级依赖后、某个功能「没生效」时、需要临时查键位或命令时。

## Product Purpose

终端配置仓库（PowerShell / Git Bash / WezTerm 的单一真源）的**情境仪表盘**：在不打开终端、不读任何 Markdown 的前提下，用一个自包含 HTML 页面回答「健康与否、当前配置、下一步动作、常用速查、最近变更」。

成功意味着：
- 陌生用户在他人机器上也能读懂并行动（不依赖作者本机状态）；
- 用户不必先知道工具名，也能从「工具」章节看懂每个依赖是什么、为什么需要、常用命令与安装方式；
- 页面所示即真实状态（生成期从真源计算，可核验）；
- 健康、速查、展示三类需求并列成立（当前「状态 → 配置 → 速查 → 变更 → 出处」分层即正确取舍）。

## Positioning

同类配置仓库通常只给 README 或脚本输出；本产品把「环境体检 + 分组计划 + live 链接 + 产物新鲜度 + 主题预览 + 变更摘要」在生成期合成一页可离线打开的仪表盘，且用 `-Check` 与 CI 保证页面不会落后于真源。一个邻居产品无法诚实复制的点：**页面 chrome 与终端侧同属 ErgeAIA 品牌色族，页面取 ThemeVault `erge` 夜灯/晨光，终端侧仍取 `TerminalConfig.Palette`，两套色值各自有真源、互不覆盖。**

## Operating Context

- Windows 10/11；PowerShell 7、Git Bash、WezTerm；依赖由 `tools/env/deps.json` 声明、`Invoke-EnvCheck.ps1` 检测。
- 页面在仓库本机生成（`tools/New-ConfigPreview.ps1`），随仓库提交；用户直接以 `file://` 打开，离线可用。
- 与本产品配套的日常动作：`Bootstrap.ps1` / `Deploy.ps1` / `Invoke-EnvSetup.ps1` / `erge`。
- 生成时数据来源包括：`Invoke-EnvCheck.ps1 -Json`、`groups.json` + `help.json` + `profile.local.json` 的计划、五处 live 链接实况、`profile.generated.ps1` 指纹、`Measure-Startup`、`CHANGELOG.md`、git HEAD。

## Capabilities and Constraints

已确认的能力：
- 健康区：EnvCheck 结论与退出码语义、缺失/漂移/可选未装、可复制修复命令。
- 配置区：提示符引擎与主题（oh-my-posh / starship）、分组 on/off/skipped/ERR、live 链接状态、缓存新鲜度与启动耗时。
- 工具区：覆盖 `deps.json` 全部依赖，每个工具给出定位、用途、常用命令、安装方式与当前状态；默认折叠，命令可复制。
- 速查区：键位、别名、命令、工具、分组、WezTerm 键位一次搜索、可复制。
- 变更与出处：CHANGELOG 要点、文件地图、数据出处表、对比度报告。
- 版本标识：眉标行末（`TERMINALCONFIG` 之后）一个 GitHub 链接，含 14px 内联图标、`GitHub vX.Y.Z` 与 `· Star 一下`；版本号在生成期读仓库根 `VERSION`，页面不硬编码。hero 最后一行只保留夜灯/晨光切换。

约束（后续设计必须保留）：
- **单文件离线**：单个 HTML/CSS/JS，无 CDN、无框架、无运行时网络请求。
- **页面 chrome 用 ThemeVault 夜灯/晨光**：页面颜色取自 `tools/preview/erge-theme.json`（ThemeVault `themes/erge/{dark,light}/palette.md` 的本地快照），夜灯为默认、晨光可显式切换，两套主题都过 WCAG AA。终端侧仍用 `PowerShell/Modules/TerminalConfig.Palette`，页面不直接读取终端调色板。
- **生成期真实数据**：所有数字/状态在生成期从真源计算并写下出处；拿不到时标「未检测」，不得编造。
- **不依赖 Markdown**：用户不需要读任何 `.md`，页面自己回答状态与做法。
- 页面是本机生成时快照：`profile.local.json` 等机器专属状态会随生成者不同；必须明确标注，不能让陌生用户误以为是自己机器的状态。
- `-Check` 稳定投影覆盖清单/主题/模板/条目/版本号；选择层不纳入投影（页面已标注边界）。

## Brand Commitments

- 名称：TerminalConfig；品牌字 ERGEAIA。
- 眉标（eyebrow）：`B站·宝藏二哥AIA · TERMINALCONFIG · GitHub vX.Y.Z · Star 一下`；其中「B站·宝藏二哥AIA」链到 B 站空间（`https://space.bilibili.com/67221461`，新标签打开），「GitHub vX.Y.Z · Star 一下」整体链到仓库（`https://github.com/ErgeAIA/TerminalConfig`，新标签打开，`rel="noopener noreferrer"`）；两段均默认无下划线、hover / focus-visible 出现下划线，中文名不跟随 2px 字距。
- 配色：页面 chrome 使用 ThemeVault `erge` 主题——夜灯（dark，默认）与晨光（light），语义令牌见 `tools/preview/erge-theme.json`；品牌色分两档：大字/装饰用 `--brand`（夜灯 `#F2570F`、晨光 `#B84A14`），小字用 `--brand-text`（两套主题均为 `accent-secondary`），激活导航文字另用 `--nav-active-text`（夜灯 `#FFC6A0`、晨光 `#B04610`）；终端侧仍使用仓库色源 `TerminalConfig.Palette`（brand / accent / info / link / ok / warn / danger / highlight / text / muted）。Owner 2026-12-12 决定页面与终端分别取源。
- 中文界面；等宽字体优先 JetBrainsMono NF，系统回退。
- 视觉与终端保持同一套 ErgeAIA 品牌语言；页面不另造脱离品牌族的第二套设计，也不覆盖终端调色板。

## Evidence on Hand

- 生成器与数据/渲染模块：`tools/New-ConfigPreview.ps1`、`tools/preview/TerminalPreview.psm1`、`tools/preview/preview.template.html`
- 页面主题令牌：`tools/preview/erge-theme.json`（ThemeVault `erge` 夜灯/晨光快照）
- 产物：`config-preview.html`（约 261 KB）
- 版本真源：仓库根 `VERSION`（SemVer，当前 `0.1.0`）
- 设计与审计：`docs/design/config-preview-dashboard.md`（问题清单、旧卡片审计、IA、出处表）
- 验收截图：`docs/assets/preview/dashboard-{390,820,1440}.jpg`、`*-fold.jpg`、`theme-{night,dawn}-1440.jpg`、`tools-{night,dawn}-{collapsed,expanded}-1440.jpg`
- 工具说明真源：`tools/env/deps.json` 的 `summary` / `why[]` / `usage[]` / `install`
- 门禁：`tools/env/tests/Preview.Tests.ps1`、CI「配置总览页数据一致性与对比度」步骤
- 上游真源：`tools/env/deps.json`、`tools/profile/groups.json`、`tools/profile/help.json`、`CHANGELOG.md`、五处 live 链接与缓存目录

## Product Principles

1. **先判断，后证据**：先给状态结论与下一步动作，再给明细与出处；不把数据完整性当作目的。
2. **真源生成，不手写**：页面上每个数字与状态都必须可追溯到生成期命令或 file:line。
3. **陌生人可读**：不假设作者机器；机器专属状态明确标为「本机生成时快照」。
4. **离线自足**：单文件、零外部请求；不能因为断网或缺依赖而失去核心判断。
5. **门禁即承诺**：`-Check`、测试与 CI 是产品的一部分；页面落后于真源视为缺陷。

## Accessibility & Inclusion

- 夜灯与晨光两套主题的正文与背景、状态色与面板组合、品牌两档都达到 WCAG AA（正文与小字品牌档 4.5:1，大字/装饰品牌档 3:1）；`-Contrast` 脚本逐套断言并输出各自最低值（现为 36 组/主题）。
- 深底状态色使用主题的 `*-on-dark` 派生规则；浅底不使用会与晨光纸面冲突的低对比绿/红徽标（ThemeVault 记录过的 1.4:1 问题不复现）。
- 键盘可达：夜灯/晨光切换按钮原生可聚焦、`aria-pressed` 同步；跳转链接、焦点可见、速查搜索支持键盘操作；状态不只靠颜色表达（配文字标签）。