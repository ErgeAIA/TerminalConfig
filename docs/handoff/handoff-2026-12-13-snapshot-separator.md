---
title: 快照通栏分隔线与浅底收进内容列（DEC-042）
type: handoff
project: TerminalConfig
updated: 2026-12-13
description: >
  item 52：快照状态带的上/下 1px 分隔线与浅底从整宽改为内容列宽（1180 居中），
  下边线与导航共用一条（去掉 nav 通宽上边框）；Pester 207/207，本地提交未推送。
---

# 交接：快照通栏分隔线与浅底收进内容列

## 背景

Owner 截图（item 52）指出 DEC-040 的快照状态带，其上/下 1px 分隔线与浅底边界横跨
整个视口，而页面内容列是 1180 居中，两侧露出长线，观感差。本轮只处理这一处分隔线
与底色边界，不改文案、复制按钮、快照标识，也不动桌面单行 / ≤720 换行逻辑。

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `tools/preview/preview.template.html` | `.snapshot-bar` 由「整宽 `border-top` + `--bg-surface` 浅底」改为透明整宽占位容器（`border:0;background:transparent`）；`.snapshot-inner`（本就 `max-width:1180px`、`padding:6px 24px`，即内容列）新增 `border-top` + `border-bottom` 1px `--line` 与 `background:var(--bg-surface)`，分隔线与浅底收进内容列 |
| `tools/preview/preview.template.html` | `.jump` 去掉整宽 `border-top`（保留 `border-bottom`）：快照条内容宽的下边线成为与导航共用的唯一一条分隔线，避免「内容宽短线 + 导航整宽长线」两条叠加 |
| `tools/env/tests/Preview.Tests.ps1` | 改写既有快照用例的样式断言：`.snapshot-bar` 不再含 `border-top`/`background:var(--bg-surface)`；`.snapshot-inner` 同时含 `max-width:1180px` + 上下边框 + `--bg-surface`；`.jump` 不含 `border-top`。用例总数仍 207 |
| `DESIGN.md` | Layout 段与 Snapshot attribution 段：由「full-bleed / 1px top border」改为「content-width 上下边线、与导航共用一条下边线」 |
| `docs/.ai/decision-log.md` | DEC-042 |
| `docs/.ai/project-progress.md` | 本轮进展 |
| `CHANGELOG.md` | 2026-12-13「修复」条目 |
| `config-preview.html` | 重新生成（262.5 KB，stable `b00a6243e2a6`） |
| `docs/assets/preview/snapshot-separator-*.jpg` | 1440 夜灯/晨光、1024 夜灯、390 夜灯截图 |

## 停止条件处置

item 52 的停止条件：把边框收进内容列后若与导航分隔线打架，停下报告两种处理
（只留上边线 / 与导航共用一条），不要叠加两条线。实测：仅收上边线会留下导航整宽
下边线（变体 A，两侧仍露长线）；采纳**与导航共用一条**——快照条 content-width 的
下边线即唯一分隔线，去掉导航整宽 `border-top`，无叠加。备选「只留上边线」及其实测
截图保留在本次会话临时目录，如需可回退。

## 行为与实测

- 桌面 1440：快照条 x=130..1310（1180 宽），与 `.hero` 盒子、`.jump-inner` 内框同边，
  误差 0px；上下边线、浅底均止于内容列，两侧为页面底色，无长线。
- 1024：内容列尚未触顶 1180，快照条与 hero/导航同为整宽，边线随内容列整宽（正常）。
- 390：单列换行不变，`scrollWidth==clientWidth=390`，命令 code 折两行，无横向溢出。
- 吸顶：滚动到 1400px 时 `.jump` 固定 top:0，仅余下边框（导航顶部无独立线属本方案已知代价）。

## 门禁原始输出

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check
OK: 页面与清单真源一致（262.5 KB · stable=b00a6243e2a6）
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
1440 夜灯：snapshot-inner x=130 right=1310 w=1180；hero x=130..1310；jump-inner x=130..1310（0px 误差）
          scrollWidth==clientWidth=1440
1024 夜灯：快照条/hero/jump-inner 均 x=0..1024；scrollWidth==clientWidth=1024
390 夜灯：scrollWidth==clientWidth=390；snapshot-inner 单列高 141.4；命令 code 折两行
吸顶(1440, scrollY=1400)：.jump y=0、.jump-inner y=0，仅下边框
```

## 未处理

- 本地提交，不推送；GitHub Actions 未运行。
- Owner 对分隔线收窄与「与导航共用一条」的观感验收未做。
