---
title: GitHub 徽章移入眉标行并新增 Star 一下（DEC-041）
type: handoff
project: TerminalConfig
updated: 2026-12-13
description: >
  GitHub 入口从 hero-controls 移到眉标行末，与版本号、「Star 一下」合为一个链接；
  hero 最后一行只留主题切换。Pester 207/207，本地提交未推送。
---

# 交接：GitHub 徽章移入眉标行 + Star 一下

## 背景

Owner 反馈（item 51）：DEC-037 的 GitHub 徽章仍占 hero 最后一行，要求移到顶部眉标，
与版本号和「Star 一下」合并为一个醒目的仓库入口。本轮只改位置、形态与相关测试/文档，
不改链接地址、VERSION 单源、主题切换和页面其它区域。

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `tools/preview/preview.template.html` | 眉标改为 `● B站·宝藏二哥AIA · TERMINALCONFIG · <14px SVG> GitHub v{{VERSION}} · Star 一下`。「GitHub v{{VERSION}} · Star 一下」整体为 `<a class="gh-link">`（仓库 href、`target="_blank"`、`rel="noopener noreferrer"`、aria-label 说明可打开并 Star）。新增 `.eyebrow-gh` / `.eyebrow .gh-link` 的 `white-space:nowrap` 与 14px 图标 `vertical-align:middle`。`.hero-controls` 删除 `.hero-meta`，只保留 theme-switch；删除 `.gh-badge` / `.gh-version` / `.hero-meta` 样式及 ≤720px、≤430px 旧规则 |
| `tools/env/tests/Preview.Tests.ps1` | 原「GitHub 徽章」用例改为眉标断言：repo href、安全属性、14px SVG、`Star 一下`、版本与 Star 同组、组不拆散、hover 下划线规则；「徽章紧跟主题切换」用例改为 hero-controls 仅含 theme-switch + 旧类名零残留；`VERSION` 单源用例改断言眉标内 `GitHub vX.Y.Z · Star 一下`。总数仍 207，未删减其它断言 |
| `DESIGN.md` | 组件表 `github-badge` / `version-label` 改为 `eyebrow-repo-link`；Layout 与 Components 段改写为眉标行末链、14px 图标、nowrap 分组、hover/focus 下划线 |
| `PRODUCT.md` | 版本标识与眉标两条能力/品牌承诺同步 |
| `docs/.ai/decision-log.md` | DEC-041 |
| `docs/.ai/project-progress.md` | 本轮进展 |
| `CHANGELOG.md` | 2026-12-13「变更」条目 |
| `config-preview.html` | 重新生成（262.2 KB，stable `58e4df19295f`） |
| `docs/assets/preview/eyebrow-gh-*.jpg` | 1440 夜灯/晨光、390 夜灯、hover、focus 截图 |

## 行为

- 桌面（1440 / 1162 / 1024 / 820 / 721 / 720）：眉标单行（高 20.6px）；1162 眉标右缘 533.5，右栏 stamp 左缘 706，无挤压或换行；≤1000px hero 折叠后 stamp 落到下方。
- hover / focus-visible：整段 `GitHub v0.1.0 · Star 一下`（含图标）出现下划线；focus 复用全局 `solid 2px rgb(217,92,30)` 焦点环。默认无下划线。
- 390：第一行 `● B站·宝藏二哥AIA · TERMINALCONFIG`，第二行 `· [图标] GitHub v0.1.0 · Star 一下`；`GitHub v0.1.0 · Star 一下` 链接仅 1 个行盒、未被拆散；页面 `scrollWidth==clientWidth=390`。
- 图标 14×14，与文字中心差 1.1px。
- 版本仍来自仓库根 `VERSION`（生成期 `{{VERSION}}` 注入 `v0.1.0`），未硬编码。

## 门禁原始输出

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check
OK: 页面与清单真源一致（262.2 KB · stable=58e4df19295f）
EXIT=0

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast
OK: 夜灯 40 组全部达标（最低 3.91:1）
OK: 晨光 40 组全部达标（最低 3.45:1）
EXIT=0

$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 207, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean
EXIT=0
```

Playwright（Chrome channel）实测：

```text
1440 夜灯/晨光：眉标高 20.6px、单行；link 1 个行盒；scrollWidth==clientWidth=1440
              link 文本 `GitHub v0.1.0 · Star 一下`；href/target/rel/aria-label 完整
              controls 子元素仅 ["theme-switch"]；stamp 左缘 706、眉标右缘 663.5（1440）
1162：眉标右缘 533.5，stamp 左缘 706；单行
1024：hero 折叠，stamp 落到 x=24 y=251.2；眉标单行
820/721/720：单行；720 眉标右缘 525.5、stamp 右缘 704
390 夜灯：眉标高 41.3px（两行）；GitHub 组 y=48.6 整体换行；link 行盒数 1
         页面 scrollWidth==clientWidth=390；控制台 0 错误
hover：text-decoration-line=underline
Tab×3 focus：activeElement=A.gh-link；outline solid 2px rgb(217,92,30)；下划线
图标中心 50.3 vs 文字中心 49.2（差 1.1px）
```

## 截图

- `docs/assets/preview/eyebrow-gh-night-1440.jpg`
- `docs/assets/preview/eyebrow-gh-dawn-1440.jpg`
- `docs/assets/preview/eyebrow-gh-night-390.jpg`
- `docs/assets/preview/eyebrow-gh-hover-night-1440.jpg`
- `docs/assets/preview/eyebrow-gh-focus-night-1440.jpg`

## 未处理

- 本地提交，不推送；GitHub Actions 未运行。
- Owner 对眉标观感与「Star 一下」文案的验收未做。
- 1162/1024 未触发停止条件：眉标与右栏 provenance 无重叠或挤压。
