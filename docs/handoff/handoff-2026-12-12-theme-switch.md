---
title: 主题预览联动「主题文件」+ erge profile theme（DEC-036）
type: handoff
project: TerminalConfig
updated: 2026-12-12
description: >
  点击主题 pill 后「主题文件」显示所选主题真实路径，新增「预览：<id>」/「返回当前」
  与可复制切换命令；新增 erge profile theme [<id>]；Pester 202/202，本地提交未推送。
---

# 交接：主题预览联动 + `erge profile theme`

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `PowerShell/Modules/TerminalConfig.Groups/TerminalConfig.Groups.psm1` | 新增 `Get-ProfileThemeCatalog`（枚举 `PowerShell/themes/*.omp.json`）、`Get-ProfilePoshTheme`（读 `brand.prompt` → `poshTheme.theme`）、`Set-ProfilePoshTheme`（校验、幂等、保留 BOM/换行/缩进/末尾换行写回）；导出 |
| `PowerShell/Modules/TerminalConfig.Profile/TerminalConfig.Profile.psm1` | `Show-ErgeProfile` 新增 `theme [<id>]` 子命令：无参列表 + 当前标记；带 id 切换；未知主题报错并列出可选值；切换后重建 PowerShell/Bash 产物；`list` 提示与未知子命令帮助同步 |
| `tools/preview/TerminalPreview.psm1` | `Get-PreviewThemeSet` 只枚举 themes 目录，新增 `File` / `Command` / `CurrentFile` / `CurrentCommand`；`Format-PreviewThemePanelHtml` 增加 `themeFileLbl`、预览态、返回当前、动态命令与「怎么换」说明；导出该格式化函数 |
| `tools/preview/preview.template.html` | 新增 `.theme-preview-state` / `.theme-reset` / `.theme-cmd-list` 样式；主题 JS 改为预览态逻辑，不再改写 `curThemeLbl` |
| `tools/env/tests/Theme.Tests.ps1` | 新增 8 项：主题列表真源、当前值解析、未知主题不写、单行写回格式、幂等、命令输出与参数校验 |
| `tools/env/tests/Preview.Tests.ps1` | 新增 5 项主题联动；品牌小字档选择器计数 10 → 12 |
| `tools/env/tests/Invoke-Tests.ps1` | 注册 `Theme.Tests.ps1` |
| 文档 | `docs/design/profile-groups.md`（poshTheme 说明）、`README.md`、`docs/getting-started.md`、`DESIGN.md`（Theme panel）、DEC-036、本交接 |
| `config-preview.html` | 重新生成（264.8 KB，stable `85d6d3a1e712`） |

## 行为

- 主题 pill 来自 `PowerShell/themes/*.omp.json`；根目录 `erge-cyberpunk.omp.json` 不进入列表（不在 `themes/<id>.omp.json` 约定内）。
- 点击 `jandedobbeleer`：主题文件 → `PowerShell/themes/jandedobbeleer.omp.json`；预览态显示「预览：jandedobbeleer」；切换命令 → `erge profile theme jandedobbeleer`；「当前主题」仍为 `unicorn`。
- 点「返回当前」：文件、命令、预览态恢复；当前 pill 重新高亮。
- `erge profile theme`：列出 11 套主题，`●` 标出当前；`erge profile theme <id>` 只改 `groups.json` 一行，重建两侧产物，输出「已切换，重启 shell 生效」；未知主题不写文件；切到当前主题不产生 diff。

## 门禁原始输出

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check
OK: 页面与清单真源一致（264.8 KB · stable=85d6d3a1e712）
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

## 截图

- `docs/assets/preview/theme-switch-jandedobbeleer-night-1440.jpg`（点击后）
- `docs/assets/preview/theme-switch-reset-night-1440.jpg`（返回当前后）
- `docs/assets/preview/theme-switch-current-night-1440.jpg`（初始态）

## 未处理

- 本地提交，未推送；GitHub Actions 未运行。
- 未在本机把默认主题真正切走（写回逻辑在临时副本上验证）；Owner 对预览联动与新 shell 观感的验收未做。
