---
title: 配置总览页 GitHub 徽章（DEC-034）
type: handoff
project: TerminalConfig
updated: 2026-12-12
description: >
  hero 右栏新增 GitHub 仓库徽章：桌面右对齐在 stamp 之上，移动端跟随信息流；
  内联 SVG、零外部资源；Pester 189/189，本地提交未推送。
---

# 交接：配置总览页 GitHub 徽章

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `tools/preview/preview.template.html` | 新增 `.hero-side` 列容器、`.gh-badge` 样式与 32px/40px 两档高度；徽章 HTML 置于 stamp 之前；≤720px 左对齐、触控高度 40px（721–1000px 仍右对齐） |
| `tools/env/tests/Preview.Tests.ps1` | 新增「GitHub 徽章：安全外链、内联 SVG、无外链图片或脚本」用例 |
| `DESIGN.md` | frontmatter 组件表新增 `github-badge`；Components 段补说明 |
| `config-preview.html` | 重新生成（260.6 KB，stable `0d275163643b`） |
| `docs/.ai/decision-log.md` / `project-progress.md` | DEC-034 与本轮进度 |

## 行为与实测

- 链接：`https://github.com/ErgeAIA/TerminalConfig`，`target="_blank"`、`rel="noopener noreferrer"`、`aria-label="在 GitHub 打开 ErgeAIA/TerminalConfig"`。
- 桌面 1440：徽章 32px 高，右边缘与 stamp 对齐（rightDelta=0），底边距 stamp 顶边 22.5px；不进入左栏标题/verdict 区域。
- 1440/1162/1024/820/721/720/390 七档：`scrollWidth == clientWidth`、无控制台错误、徽章与左栏身份区无重叠；721–1000px 折叠单列仍右对齐（rightDelta=0），720/390 徽章高 40px。
- 390：徽章 40px 高，位于主题切换按钮下方、stamp 之上，首屏可见。
- hover：边框 `rgb(242,87,15)`、文字 `rgb(255,179,128)`、无下划线；focus-visible：solid 2px `rgb(217,92,30)`、offset 3px。
- 离线：仅 `<a href>` 出站导航，无 `<img>` / 外链 script / shields.io；守卫的 anchor 剥离规则未改。

## 门禁原始输出

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check
OK: 页面与清单真源一致（260.6 KB · stable=0d275163643b）
EXIT=0

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast
OK: 夜灯 40 组全部达标（最低 3.91:1）
OK: 晨光 40 组全部达标（最低 3.45:1）
EXIT=0

$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 189, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean
EXIT=0
```

## 截图

- `docs/assets/preview/gh-badge-night-1440.jpg`
- `docs/assets/preview/gh-badge-dawn-1440.jpg`
- `docs/assets/preview/gh-badge-night-390.jpg`
- `docs/assets/preview/gh-badge-hover-night-1440.jpg`
- `docs/assets/preview/gh-badge-focus-night-1440.jpg`

## 未处理

- 本地提交，未推送；GitHub Actions 未验证。
- Owner 对徽章位置与观感的验收未做。
