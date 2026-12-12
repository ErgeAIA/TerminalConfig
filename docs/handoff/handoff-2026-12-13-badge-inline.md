---
title: GitHub 徽章移到主题切换后并去胶囊（DEC-037）
type: handoff
project: TerminalConfig
updated: 2026-12-13
description: >
  hero 最后一行改左流向：徽章紧跟夜灯/晨光切换（22px、垂直居中），
  去掉边框/底色/圆角改为文本链接；Pester 205/205，本地提交未推送。
---

# 交接：徽章紧跟主题切换 + 去胶囊

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `tools/preview/preview.template.html` | `.hero-controls` → `justify-content:flex-start;gap:22px`；`.gh-badge` 去掉 `border` / `background` / `border-radius` / 左右 `padding`，改为文本链接；hover/focus-visible 转 `--brand-text` + `--brand` 下划线；≤720px `min-height:40px`（去掉 padding）；≤430px 仅保留 `flex-wrap:wrap`（gap 沿用 22px） |
| `tools/env/tests/Preview.Tests.ps1` | 改写 2 条既有用例：左流向/间距 20–24px；徽章 40px 规则；新增 3 条负向断言（`.gh-badge` 无 border/background/border-radius） |
| `DESIGN.md` | Layout 与「GitHub badge + version」组件说明改为文本链接、左流向、22px 间距 |
| `PRODUCT.md` | 版本标识条改为「切换在前、徽章 + 版本紧随其后（左流向、20–24px、垂直居中）」 |
| `docs/.ai/decision-log.md` / `project-progress.md` | DEC-037 与本轮进度 |
| `config-preview.html` | 重新生成（264.7 KB，stable `0a0cec653193`） |
| `docs/assets/preview/badge-inline-*.jpg` | 1440 夜灯/晨光、390 夜灯 hero 截图 |

## 行为

- 桌面：`theme-switch` 与 `.hero-meta` 同一行左流向，间距 22px；徽章与切换垂直中心相同（差 0）；`.hero-meta` 右边缘不再对齐左栏右边缘。
- 徽章：无边框、无底色、无圆角；32px 高（≤720px 40px），可见部分只有 16px SVG + `GitHub` 文本；hover 时图标与文字转 `--brand-text`，下划线为 `--brand`；focus-visible 复用全局焦点环。
- 版本号：`v0.1.0` 仍为 `--text-dim` / 12px，紧随徽章；链接与 aria-label 未变。
- 390：两者仍同排（无需换行，徽章高 40px）；更窄时允许换行，徽章仍紧跟在切换之后、与版本保持一组。

## 门禁原始输出

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check
OK: 页面与清单真源一致（264.7 KB · stable=0a0cec653193）
EXIT=0

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast
OK: 夜灯 40 组全部达标（最低 3.91:1）
OK: 晨光 40 组全部达标（最低 3.45:1）
EXIT=0

$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 205, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean
EXIT=0
```

Playwright（Chrome channel）实测：

```text
1440 夜灯/晨光：切换→徽章间距 22px；垂直中心差 0；徽章高 32px
border=0px none / background=rgba(0,0,0,0) / border-radius=0px
justify-content=flex-start；scrollWidth==clientWidth=1440；控制台 0 错误
390 夜灯：间距 22px；垂直中心差 0；徽章高 40px；scrollWidth==clientWidth=390
```

## 截图

- `docs/assets/preview/badge-inline-night-1440.jpg`
- `docs/assets/preview/badge-inline-dawn-1440.jpg`
- `docs/assets/preview/badge-inline-night-390.jpg`

## 未处理

- 本地提交，未推送；GitHub Actions 未运行。
- Owner 对新位置与去胶囊观感的验收未做。
