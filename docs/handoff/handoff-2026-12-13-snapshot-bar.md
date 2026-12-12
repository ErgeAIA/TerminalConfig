---
title: 快照标识改为导航上方通栏（DEC-040）
type: handoff
project: TerminalConfig
updated: 2026-12-13
description: >
  「生成者机器快照」从 hero 右栏移到 hero 与导航之间，改为内容列对齐的通栏状态带；
  桌面 55px 单行，≤720px 命令块换行；Pester 207/207，本地提交未推送。
---

# 交接：快照标识改为导航上方通栏

## 背景

Owner 反馈（item 49）DEC-039 的快照标识块放在 hero 右栏观感不佳，要求移到导航 Tab
上方通栏显示。本轮只调整这一处布局与样式，不改标识文案、复制行为与其它区域。

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `tools/preview/preview.template.html` | 删除 hero 右栏 `.snapshot-note`；在 `</header>` 与 `<nav class="jump">` 之间新增 `<aside class="snapshot-bar" aria-label="生成者机器快照">`。`.snapshot-bar` 为 `--bg-surface` 浅底 + 1px `--line` 上边框，全宽；`.snapshot-inner` 以 `max-width:1180px`、左右 24px 与内容列对齐，桌面单行高 55px。左侧 13px/700 `--brand-text` 标识 + 12.5px `--text-muted` 说明；右侧提示语 + `--code` 底命令盒（`<code>` + 原生 `.copy` 按钮，32px 高、`aria-label`、复用 `[data-copy]`） |
| `tools/preview/preview.template.html` | `@media (max-width:720px)`：`.snapshot-inner` 转单列，提示语一行、`.snapshot-cmd` 占满下一行；`code` 保持 `pre-wrap` + `overflow-wrap:anywhere` |
| `tools/env/tests/Preview.Tests.ps1` | 改写既有 1 条快照用例：断言通栏位于 header 与 jump 之间、hero 右栏不再含 `snapshot`、全页仅 1 个 `.snapshot-flag`、命令/复制按钮/可见文本、样式与三组对比度；用例总数仍 207 |
| `DESIGN.md` | frontmatter 组件改为 `snapshot-bar`；Layout 写明 hero 与导航之间的状态带；Components 改写；Don't 同步为「导航上方状态带」 |
| `docs/.ai/decision-log.md` | DEC-040 |
| `docs/.ai/project-progress.md` | 本轮进展 |
| `CHANGELOG.md` | 2026-12-13「变更」条目 |
| `config-preview.html` | 重新生成（262.5 KB，stable `641fa65044c6`） |
| `docs/assets/preview/snapshot-bar-*.jpg` | 1440 夜灯/晨光、390 夜灯首屏截图 |

## 行为

- 桌面：状态带占满视口宽度，内容从 x=130 起、宽 1180，与 hero/main 内容列一致；位于导航上方，导航滚动吸顶后状态带随页面滚走。
- 右侧命令盒与复制按钮复用全局委托：点击写入剪贴板并把「已复制：…」写入 `#copy-live`，不执行命令。
- ≤720px：标识两行、提示语一行、命令盒独占下一行；390px 命令 code 折成两行，页面 `scrollWidth==clientWidth`。
- 无新增颜色令牌、无网络请求；焦点环沿用全局 `:focus-visible`。

## 门禁原始输出

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check
OK: 页面与清单真源一致（262.5 KB · stable=641fa65044c6）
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
1440 夜灯/晨光：通栏 1440×55，content x=130 / w=1180，nav y=285.7、verdict y=455.9
              标识 13px，rgb(255,179,128) / rgb(140,58,18)
              命令盒 code scrollWidth==clientWidth（368/368）；复制按钮 45×32、BUTTON、tabIndex=0
              页面 scrollWidth==clientWidth=1440；控制台 0 错误
copy-check：focused=copy；text=已复制；live=已复制：pwsh -NoProfile -File tools\New-ConfigPreview.ps1
390 夜灯：通栏 y=443.3、高 140.4，命令盒 358px，code 285/285
         页面 scrollWidth==clientWidth=390；控制台 0 错误
对比 HEAD 基线 verdict：1440 526.1 → 455.9；390 779.7 → 776.7（未下沉）
```

## 截图

- `docs/assets/preview/snapshot-bar-night-1440.jpg`
- `docs/assets/preview/snapshot-bar-dawn-1440.jpg`
- `docs/assets/preview/snapshot-bar-night-390.jpg`

## 未处理

- 本地提交，不推送；GitHub Actions 未运行。
- Owner 对通栏位置与观感的验收未做。
- 页面体积 261.7 → 262.5 KB，差异主要来自本机环境实况（工具状态/时间戳）与新增结构，远低于 300 KB 上限。
