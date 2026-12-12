---
title: 配置总览页徽章与主题切换同排 + 版本号（DEC-035）
type: handoff
project: TerminalConfig
updated: 2026-12-12
description: >
  VERSION（0.1.0）成为页面版本单源；GitHub 徽章移入 hero 左栏最后一行，
  与夜灯/晨光切换同排（切换靠左、徽章 + v0.1.0 靠右，垂直居中）；
  Pester 192/192，本地提交未推送。
---

# 交接：徽章与主题切换同排 + 版本号

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `VERSION`（仓库根，新增） | `0.1.0`，SemVer，页面版本唯一来源；`CHANGELOG.md` 格式不变、不作为版本源 |
| `tools/preview/TerminalPreview.psm1` | 新增 `Get-PreviewVersion`（缺失/非 `X.Y.Z` 即抛）；快照新增 `Version`；稳定投影 `schemaVersion` 5 + `version`；`Test-PreviewPage` 增加可选 `-VersionPath`；导出 `Get-PreviewVersion` |
| `tools/preview/preview.template.html` | 新增 `.hero-controls`：theme-switch 靠左、`.hero-meta`（徽章 + 版本）靠右、垂直居中；删除右栏徽章；≤430px 允许换行（gap 10px）；版本 12px `--text-dim` |
| `tools/env/tests/Preview.Tests.ps1` | schemaVersion 断言 4 → 5；新增 3 项：VERSION 单源与格式、徽章/版本同排落位、VERSION 变化使 `-Check` 失败 |
| `DESIGN.md` / `PRODUCT.md` | 组件表新增 `version-label`；Layout / Components / 能力 / 约束 / 证据同步 |
| `config-preview.html` | 重新生成（261 KB，stable `54cc8f70e336`） |
| `docs/.ai/decision-log.md` / `project-progress.md` | DEC-035 与本轮进度 |

## 行为

- 桌面：hero 左栏最后一行 `theme-switch` 靠左、`gh-badge` + `gh-version` 靠右；1440 实测三者垂直中心同为 y=190.7，meta 右边缘与左栏右边缘同为 687.6。
- 390：两者仍在同一行（间距 101px）；≤430px 换行规则存在但当前文案宽度不触发，换行时两者成组、gap 10px。
- 徽章链接与安全属性不变：`https://github.com/ErgeAIA/TerminalConfig`、`target="_blank"`、`rel="noopener noreferrer"`、`aria-label`。
- 版本号纯文本、不链接；等有 release 后再链到 releases 页。

## 门禁原始输出

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check
OK: 页面与清单真源一致（261 KB · stable=54cc8f70e336）
EXIT=0

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast
OK: 夜灯 40 组全部达标（最低 3.91:1）
OK: 晨光 40 组全部达标（最低 3.45:1）
EXIT=0

$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 192, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean
EXIT=0
```

## 截图

- `docs/assets/preview/version-badge-night-1440.jpg`
- `docs/assets/preview/version-badge-dawn-1440.jpg`
- `docs/assets/preview/version-badge-night-390.jpg`

## 未处理

- 本地提交，未推送；GitHub Actions 未运行。
- Owner 对同排布局与版本号观感的验收未做。
- item 43（主题预览联动与 `erge profile theme`）未开始，需独立 dispatch 与提交。
