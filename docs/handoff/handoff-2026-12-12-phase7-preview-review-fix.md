---
title: 配置总览页复审修复（Phase 7 Review Fix）
type: handoff
project: TerminalConfig
updated: 2026-12-12
description: >
  修复独立复审的 1 Critical / 4 Important / 10 Minor：CI 的 WingetId 阻断、
  git 不可用误报、-Check 覆盖缺口、本机快照口吻、主题测试环境依赖，以及全部边界项。
  本地提交，未推送。
---

# 交接：配置总览页复审修复

复审对象：`096a66c`；结论 Needs changes（1 Critical / 4 Important / 10 Minor），CI run 48964726509 红（Tests 125 passed / 24 failed）。

## 逐条修复位置

| 编号 | 修复 | 位置 |
| ---- | ---- | ---- |
| C1 | action 构造抽成纯函数；按 id 从 `$envItems` 回查 `WingetId`，失败时从 `Detail` 的 `winget ... --id` 兜底；不访问 `$action.WingetId` | `tools/preview/TerminalPreview.psm1:1053` `ConvertTo-PreviewActionList`；调用处 `:1130` |
| C1 测试 | 无 WingetId 属性、有 items、无命令、快照级 Install 四个用例 | `tools/env/tests/Preview.Tests.ps1:170-215` |
| I1 | `Get-PreviewGit` 逐条检查 `$LASTEXITCODE` 与 HEAD/Short；失败 `Available=false / Short=未检测`；页脚与 stamp 不写干净 | `TerminalPreview.psm1:898`；页脚 `:1614`；stamp `:1670` |
| I2 | 稳定投影 v3：group.items 规范化 JSON、主题文件内容哈希、模板哈希 | `TerminalPreview.psm1:808-895`（items `:847`，themeFiles `:864`，templateHash `:889`） |
| I2 测试 | 改 items / 主题内容 / 模板 → 哈希必须变化；`-Check` 正反例 | `Preview.Tests.ps1` 的 `I2` 与 `Test-PreviewPage` 用例 |
| I3 | 页面标注本机生成时快照；分组区注明 `profile.local.json` 不入库；设计文档写明边界 | 模板 `preview.template.html:368`；`TerminalPreview.psm1:1395`、`:1620`、`:1670`；`docs/design/config-preview-dashboard.md` 5.5 |
| I4 | 主题期望由 Plan 状态推导；新增 loaded / skipped 纯逻辑用例 | `Preview.Tests.ps1` 的「当前主题期望由 Plan 状态推导」「主题引擎选择是纯逻辑」 |
| M1 | 对比度只列模板实际使用的 22 组，输出 `FgCss/BgCss`；删除 accent/highlight | `TerminalPreview.psm1:120-180`；入口 `tools/New-ConfigPreview.ps1` 的 `-Contrast` |
| M2 | 内嵌 JSON 统一 `</` → `<\/`；`tc-snapshot` 解析校验 | `TerminalPreview.psm1:45` `ConvertTo-PreviewJsonForHtml`；`Format-PreviewHtml` 替换处 |
| M3 | `Test-PreviewPage` 检查五个锚点与 `tc-snapshot` JSON 的 env/plan/contrast | `TerminalPreview.psm1:1727` |
| M4 | 健康项/分组项/可选工具 id 与标题 HTML 编码 | `TerminalPreview.psm1:1269-1300`、`:1385`；测试「组标题与 id 中的 HTML 特殊字符被转义」 |
| M5 | 恢复 WezTerm 全量键位附录（折叠 details），复用 `.wez-table` | `Format-PreviewWeztermHtml`；模板 `#appendix-wezterm` |
| M6 | 解析器跳过 `--` 注释行；支持 `-Path`；注释/跨行/缺失 action 测试 | `TerminalPreview.psm1:666`；`Preview.Tests.ps1` 的 `WezTerm 解析（M6）` |
| M7 | Bash 别名状态按 eza + `tools.modern-cli` 计算；WezTerm 状态按 live 链接计算 | `TerminalPreview.psm1:927-1030` |
| M8 | EnvCheck 不可用、git 不可用、空分组、特殊字符、产物 missing/stale/fresh、405 行指纹等边界测试 | `Preview.Tests.ps1` 对应 Describe |
| M9 | Git Bash 优先用 `deps.json` 的 `git-bash.detect.target`，其次 `Get-Command bash` | `TerminalPreview.psm1:494-513` |
| M10 | 指纹读取不再截断 400 行，读到 `# code` | `TerminalPreview.psm1:426-490`；405 行测试 |

## 门禁原始输出

```text
$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 171, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean
EXIT=0

$ pwsh -NoProfile -File tools/profile/Test-GroupManifest.ps1
OK manifest=...\groups.json groups=20 help=...\help.json helpGroups=14 total=34
EXIT=0

$ pwsh -NoProfile -File tools/profile/New-ProfileArtifact.ps1 -Check
OK 生成物与真源一致
EXIT=0

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check
OK: 页面与清单真源一致（209.4 KB · stable=842ef012da95）
EXIT=0

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast
22 组全部达标（最低 3.56:1；muted 仅大字/装饰，门槛 3:1）
EXIT=0
```

## 模拟 CI 关键分支

- **有 Install 动作但 action 无 `WingetId` 属性**：`ConvertTo-PreviewActionList` 不抛，命令从 `EnvItems.WingetId` 或 `Detail` 生成；另有 `Get-PreviewSnapshot -EnvCheckOverride` 快照级用例。
- **无 oh-my-posh**：`Get-PreviewThemeSet` 纯逻辑用例覆盖 `brand.prompt=skipped` → `Engine=none / Theme=unknown`；不再断言本机一定为 oh-my-posh。
- **EnvCheck 不可用**：快照 Verdict=unknown、Actions=0、页面写「EnvCheck 未检测」。
- **WezTerm 注释/跨行/缺失 action**：解析器输出 3 条正确绑定，注释 `x` 不进入结果。

## 页面与视觉

- `config-preview.html` 重新生成：209.4 KB（≤250 KB），零外部请求。
- 390/820/1440：`scrollWidth == clientWidth`，无控制台错误，无 U+FFFD；筛选 63–66 ms（含 Playwright 等待）。
- 截图更新：`docs/assets/preview/dashboard-{390,820,1440}.jpg` 与 `-fold.jpg`。
- 自检：stamp、分组区、页脚均出现「本机生成时快照」；主题选择与主题文件路径分开标注；启动耗时注明预热后 5 轮、与 CHANGELOG 历史值不可直接比。

## 未处理 / 未验证

- 未推送：按要求只做本地提交。
- GitHub Actions 复跑结果未验证；本地等价分支已覆盖。
- Owner 对修复后页面视觉与 10 秒体感的验收未做。
- `profile.local.json` 不纳入稳定投影是已知边界（干净 CI 无此文件）；页面已标注，设计文档已写明。
