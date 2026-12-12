---
title: 首屏新增「生成者机器快照」标识与重生成命令（DEC-039）
type: handoff
project: TerminalConfig
updated: 2026-12-13
description: >
  hero 右栏信息组第一块加「生成者机器快照 · 非你的机器」与说明，紧跟可复制的
  pwsh -NoProfile -File tools\New-ConfigPreview.ps1；Pester 207/207，本地提交未推送。
---

# 交接：首屏「生成者机器快照」标识

## 背景

仓库后续开源。陌生人打开提交的 `config-preview.html` 时，页面展示的是生成者机器的
健康状态、分组、链接与启动数据；此前只有 02 区块导语与页脚的小字说明，首屏容易被
误认为打开者自己的机器。Owner 拍板在首屏加可见标识与生成命令。

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `tools/preview/preview.template.html` | hero 右栏 `.hero-side` 新增第一块 `.snapshot-note`：2px `--warn` 左边框、13px `--brand-text`「生成者机器快照 · 非你的机器」、12px `--text-muted`「数据来自生成者的机器，不检测你的终端」；下方 `.cmd` + 原生复制按钮（`aria-label`、复用 `[data-copy]`）与命令 `pwsh -NoProfile -File tools\New-ConfigPreview.ps1`，说明「在你的机器上运行，生成属于你的这页」。`.stamp` 增加 `width:100%`，与快照块左边框对齐 |
| `tools/env/tests/Preview.Tests.ps1` | 新增 1 条用例：文案、位于 stamp 之前、命令、`data-copy`、`aria-label`、可见文本（无 `aria-hidden`）、两套主题 4.5:1；品牌小字档选择器计数 12 → 13（新增 `.snapshot-flag`），阈值与既有断言未改 |
| `DESIGN.md` | 组件表新增 `snapshot-note`；Layout 写明右栏首块与命令；Components 新增 Snapshot attribution；Don't 增加「不得藏进小字/折叠区」 |
| `docs/.ai/decision-log.md` | DEC-039 |
| `docs/.ai/project-progress.md` | 本轮进展 |
| `CHANGELOG.md` | 2026-12-13 新增条目 |
| `config-preview.html` | 重新生成（261.7 KB，stable `083d3d93523a`） |
| `docs/assets/preview/snapshot-attribution-*.jpg` | 1440 夜灯/晨光、390 夜灯首屏截图 |

## 行为

- 桌面：快照块位于 hero 右栏最上方，stamp 紧随其后；两者左边框同为 x=822.5，右边缘对齐。
- 标识：13px / 700 / `--brand-text`，两行说明 12px / `--text-muted`；不是仅颜色或图标。
- 命令：复用标准命令行的复制交互，按钮为原生 `<button>`、`tabindex=0`、带 `aria-label`；点击后写入剪贴板并把「已复制：…」写入 aria-live，不执行命令。
- 移动端：≤1000px 随 hero 折叠为单列；≤720px 正常信息流；390px 命令折成两行，无横向滚动。
- 无新增网络请求、无新颜色令牌、未改主题切换/GitHub 徽章/工具章节/字号体系。

## 门禁原始输出

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check
OK: 页面与清单真源一致（261.7 KB · stable=083d3d93523a）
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
1440 夜灯/晨光：标识 13px，rgb(255,179,128) / rgb(140,58,18)；快照块与 stamp 左边框 x=822.5
              命令区 scrollWidth==clientWidth（443/443）；复制按钮 45×32、BUTTON、tabIndex=0
              scrollWidth==clientWidth=1440；控制台 0 错误
390 夜灯：标识 y=230.9（首屏内）、13px；命令区 337/337 无横向溢出
          scrollWidth==clientWidth=390；首屏可见
copy-check：focused=copy；点击后 text=已复制；live=已复制：pwsh -NoProfile -File tools\New-ConfigPreview.ps1
```

## 截图

- `docs/assets/preview/snapshot-attribution-night-1440.jpg`
- `docs/assets/preview/snapshot-attribution-dawn-1440.jpg`
- `docs/assets/preview/snapshot-attribution-night-390.jpg`

## 未处理

- 本地提交，未推送；GitHub Actions 未运行。
- Owner 对标识位置与观感的验收未做。
- 页面体积由上一版 264.7 KB 变为 261.7 KB，差异来自本机环境实况（工具状态/时间戳），与本改动无关。
