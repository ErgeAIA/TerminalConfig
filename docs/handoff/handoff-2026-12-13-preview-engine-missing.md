---
title: 主题预览改为清单驱动，修复 CI 干净 runner 的 3 个失败用例（DEC-038 / BUG-004）
type: handoff
project: TerminalConfig
updated: 2026-12-13
description: >
  当前主题与主题文件从 groups.json 的 poshTheme 推导，引擎缺失只降级为
  「已配置 · 未生效」；新增 EngineMissing / ThemeConfigured，主题 pill 按清单
  全量渲染；Pester 206/206，本地提交未推送。
---

# 交接：主题预览改为清单驱动（引擎缺失不再变 unknown）

## 背景

CI run 48995132300 的「环境模块测试与干净运行冒烟」失败 3 条，全部在
`tools/env/tests/Preview.Tests.ps1`。干净 runner 未装 oh-my-posh，计划器把
`brand.prompt` 判为 `skipped`，`Get-PreviewThemeSet` 只在该组 `loaded` 时读清单，
于是当前主题变成 `unknown`、主题文件变成 `—`、所有 pill 的 `data-current=false`。
本机装了 oh-my-posh，所以本地全绿。

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `tools/preview/TerminalPreview.psm1` | `Get-PreviewThemeSet`：`brand.prompt` 为 `loaded` / `skipped` 时都从 `poshTheme` 解析 `CurrentTheme` / `ConfigPath` / `CurrentFile` / `CurrentCommand`；`skipped` 只置 `Engine=none`、`EngineMissing=true`；新增返回字段 `EngineMissing` / `ThemeConfigured`。`Format-PreviewThemePanelHtml`：引擎缺失时引擎写「引擎缺失（未生效）」、主题写「已配置：<主题> · 引擎缺失未生效」；主题 pill 从 `Themes` 清单全量渲染，不再要求有可渲染 HTML，无截图时给出原因。 |
| `tools/env/tests/Preview.Tests.ps1` | 改写 2 条环境相关用例（当前主题、引擎纯逻辑）；新增 1 条引擎缺失回归用例，断言标签、文件路径、切换命令、`data-current`、预览态与「返回当前」DOM；既有断言未删减或跳过。 |
| `docs/.ai/debug-log.md` | BUG-004 |
| `docs/.ai/decision-log.md` | DEC-038 |
| `docs/.ai/project-progress.md` | 本轮进展 |
| `CHANGELOG.md` | 2026-12-13 修复条目 |
| `docs/assets/preview/theme-engine-missing-night-1440.jpg` | 引擎缺失合成页截图 |

## 行为

- `loaded`：与之前一致，当前主题 `unicorn`、文件 `PowerShell/themes/unicorn.omp.json`、引擎 `oh-my-posh`。
- `skipped`（引擎缺失）：当前主题仍为 `unicorn`，文件/命令仍显示；引擎显示「引擎缺失（未生效）」，主题显示「已配置：unicorn · 引擎缺失未生效」，并附「已配置 unicorn，但引擎未安装：缺少依赖：oh-my-posh」。
- 主题 pill：无论是否有截图预览都按 `PowerShell/themes/*.omp.json` 渲染，当前 pill 带 `data-current="true"` 与 `is-current`；无预览时说明「缺少提示符引擎，主题截图预览不可用；点 pill 仍可查看文件与切换命令」。
- `disabled`：用户主动关闭 `brand.prompt` 时仍为 `CurrentTheme=unknown` / `ThemeConfigured=false`，不把关闭的组当作当前主题。
- `erge profile theme` 命令逻辑未改。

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
Tests Passed: 206, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean
EXIT=0
```

引擎缺失合成页（把真实 EnvCheck 清单里的 oh-my-posh 改为 `Missing`，
`Get-PreviewSnapshot -SkipStartup -SkipPrompt -EnvCheckOverride`）：

```text
themeHead: 当前引擎 | 引擎缺失（未生效） | 当前主题 | 已配置：unicorn · 引擎缺失未生效 | 主题文件 | PowerShell/themes/unicorn.omp.json
hasConfiguredLabel: true
hasFile: true
pillCurrent: 1
previewStateHidden: true
resetBtn: 返回当前
consoleErrors: 0
```

## 截图

- `docs/assets/preview/theme-engine-missing-night-1440.jpg`

## 未处理

- 本地提交，未推送；GitHub Actions 未运行。
- 未真实卸载 oh-my-posh；CI 分支用合成计划与 `EnvCheckOverride` 验证。
- Owner 对引擎缺失文案与 pill 在无截图时仍展示的观感验收未做。
