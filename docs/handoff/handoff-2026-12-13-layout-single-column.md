---
title: 布局分栏整改：01/05 单列与快照通栏栏宽
type: handoff
project: TerminalConfig
updated: 2026-12-13
description: >
  配置总览页 01 与 05 改单列、快照通栏固定 32/68，并按统一判据完成全页分栏
  审查；Pester 246/246，页面 295.8 KB，本地提交不推送。
---

# 交接：布局分栏整改（DEC-050）

## 背景

Owner 截图指出三处分栏失衡：01 左侧 verdict 卡被右侧高动作面板拉出大片空白；
快照通栏右侧「首次使用」命令区在部分宽度下局促；05 右侧「最近提交」卡内容量远小于
左侧变更日志。要求按「两栏高度差 ≤ 较短栏 30% 且无截断才保留分栏」的判据整改，
不为了统一而全改单列。

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `tools/preview/preview.template.html` | `.status-grid` → `1fr`；`.changes-grid` → `1fr`，提交卡移到变更日志之上；新增 `@media (min-width:1024px)` 快照通栏 `32fr/68fr`；≤720px 规则未动 |
| `tools/env/tests/Preview.Tests.ps1` | 既有通栏用例新增桌面 32/68 断言；新增布局 Describe 3 条；总数 243 → 246 |
| `config-preview.html` | 重新生成（296.7 KB，stable `2cb14c03f7d0`） |
| `docs/assets/preview/` | 新增 layout-* 章节截图；重拍 README/晨光首屏、og 与展示 01 旧布局的当前页/合成态截图 |
| `DESIGN.md` / `CHANGELOG.md` / `docs/.ai/{decision-log,project-progress}.md` | 记录布局口径与本轮结果 |

## 全页分栏审查表

| 章节 | 现状 | 高度差（1440 / 1024） | 截断 | 决定 |
| ---- | ---- | --------------------- | ---- | ---- |
| 01 健康与待处理 | verdict + 动作面板两栏 | 675.8px（281.9 vs 957.7） | 无 | 改单列 |
| 05 变更 | 变更日志 + 提交卡两栏 | 1340.2px（1526.3 vs 186.1） | 无 | 改单列 |
| 02 当前配置 | prompt/runtime 通栏；groups/links 两栏 | 157.8px（26.4%）/ 177.8px（29.7%） | 无 | 保留两栏 |
| Hero | 身份栏 + 生成信息栏 | 8.9px（5.4%） | 无 | 保留两栏 |
| 03 工具 | 单列折叠块 | — | 无 | 不动 |
| 04 速查 | 单列搜索 + 列表 | — | 无 | 不动 |
| 06 出处 | 单列折叠块 | — | 无 | 不动 |

## 实测数据

Playwright（Chrome headless，1440×900 / 1024×900 / 820×900 / 768×900 / 390×844）：

```text
scrollWidth == clientWidth：所有宽度成立
01 两卡宽度（= 内容列宽）：1440 1132 / 1024 976 / 820 772 / 768 720 / 390 358
快照命令代码区 clientWidth==scrollWidth：1440 353/368；1024 353/368；390 285/285
快照通栏高度：1440 203.6（改前同）/ 1024 236.2（改前同）
01 状态区高度：1440 1077.1（改前 957.7，+119.4）/ 1024 1114（改前 995.9）
05 变更区高度：1440 1539.8（布局改前的 1526.3 因新增 4 条 CHANGELOG 条目而略增）
页面总高：1440 8549（改前 8417，+132，主要来自新增 CHANGELOG 条目）
```

## 门禁（实际输出）

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1
OK: 已生成 ...config-preview.html (296.7 KB)

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check
OK: 页面与清单真源一致（296.7 KB · stable=2cb14c03f7d0）

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast
OK: 夜灯 40 组全部达标（最低 3.91:1）
OK: 晨光 40 组全部达标（最低 3.45:1）

$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 246, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean
```

## 截图

- 章节证据：`docs/assets/preview/layout-snapshot-{night,dawn}-1440.jpg`、`layout-status-{night,dawn}-1440.jpg`、`layout-changes-{night,dawn}-1440.jpg`；`layout-{snapshot,status,changes}-night-{1024,820,768,390}.jpg`
- README 夜灯首屏（文件名以目录实际为准，README 已引用）、`theme-dawn-1440.jpg`、`og-1200x630.jpg`（1200×630）
- 重拍的布局图：`dashboard-{1440,820,390}.jpg` 与 `*-fold.jpg`、`review-p2-firstscreen-*`、`review-p3-*`、`p2-current-*`、`first-use-current-*`
- 合成态证据按当前模板重拍：`p2-{fresh,failed,unsupported,winget-missing}-night-{1440,390}.jpg`、`p2-fresh-actions-night-1440.jpg`、`first-use-{fresh,failed,unsupported}-night-{1440,390}.jpg`、`first-use-fresh-actions-1440.jpg`

## 未验证

- GitHub Actions 未重跑，需推送后确认（预期 246 passed / 3 skipped）。
- >1600 超宽屏、125%/150% 系统缩放未复测。
- 合成状态整页由本地 fixture 生成，不覆盖干净 runner 的视觉差异。

## 下一步

1. 主会话 review 本 commit 后按既有推送流程推送，观察 CI。
2. Owner 若认为满宽动作面板仍偏长，再评估「动作面板内再折叠一层」，本轮未改信息架构。
3. 发版材料 `docs/release/v0.1.0.md` 未改；若需同步布局口径，等主会话合并决定。
