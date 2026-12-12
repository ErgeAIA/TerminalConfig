---
title: 终端优化 Phase 5 收口：删除 6 个零引用第三方模块
type: handoff
project: TerminalConfig
updated: 2026-12-12
description: >
  Phase 5 删除 PowerShell/Modules/ 下 6 个零引用第三方模块（全部版本子目录），
  重建总览页并跑全部门禁。本文件记录删除清单、复验证据、门禁原始输出与未验证项。
---

# 交接：终端优化 Phase 5（删除 6 个零引用第三方模块）

决策摘要见 `docs/.ai/decision-log.md` 的 DEC-022；阶段状态见 `docs/.ai/project-progress.md` 的 2026-12-12 Phase 5 条目。

## 本次改动的文件

- 删除 `PowerShell/Modules/` 下 6 个整目录（38 个跟踪文件，工作区实测 1.22 MB）：
  1. `Terminal-Icons/`（0.11.0）
  2. `Microsoft.PowerToys.Configure/`（0.101.2362.0）
  3. `NerdFonts/`（1.1.1、1.1.2）
  4. `DynamicParams/`（1.2.4）
  5. `Fonts/`（1.1.0、1.1.27）
  6. `Admin/`（1.1.0、1.1.6、1.1.13）
- 重新生成 `config-preview.html`（生成器产出，未手改）。
- 更新 `docs/.ai/project-progress.md`、`docs/.ai/decision-log.md`、`docs/.ai/agents-changelog.md`。
- 未改任何 `.ps1` / `.psm1` / `.psd1`、配置、`deps.json`、Bash、Wezterm、README 正文、AGENTS.md 正文；`CHANGELOG.md` 因无 Unreleased 段而未动。

保留模块（未触碰）：`PSFzf`、`CompletionPredictor`、`ZoxidePredictor`、`TerminalConfig.Palette`、`TerminalConfig.Groups`、`TerminalConfig.Profile`。

## 基线（删除前）

```text
$ git status --porcelain        # 空
$ git rev-parse HEAD origin/main
2ca275e41f10ef0a9daa3d45a9f47c9b851a39fd
2ca275e41f10ef0a9daa3d45a9f47c9b851a39fd

$ pwsh -NoProfile -File tools/Invoke-EnvCheck.ps1
汇总：共 14 项，健康 12，可选未装 1，必装待处理 1
退出码：1 · 有必装项待处理（阶段 2 可自动安装/修复）
EXIT=1
```

本机退出码 1 的既有原因：`Windows Terminal 设置` 为「配置漂移」+ `jq` 可选未装，与本次删除无关。

删除前 `Get-Module -ListAvailable` 可见 6 个模块：`Admin` 1.1.13/1.1.6/1.1.0、`DynamicParams` 1.2.4、`Fonts` 1.1.27/1.1.0、`Microsoft.PowerToys.Configure` 0.101.2362.0、`NerdFonts` 1.1.2/1.1.1、`Terminal-Icons` 0.11.0。

## 复验证据

方法：因部署后 `Documents\PowerShell` 是仓库 `PowerShell/` 的 junction、`Modules/` 在 `PSModulePath` 上，模块可凭导出命令名自动加载，故不只查 `Import-Module`，而是按 psd1 导出函数/别名 + 模块名全仓 grep，并排除模块自身目录。

范围：`PowerShell/`、`Bash/`、`tools/`、`Wezterm/`、`docs/`、`.github/`、`README.md`、`AGENTS.md`、`CHANGELOG.md`。

模块名 grep（删除前）：

```text
$ rg -n -i -g '!PowerShell/Modules/{Admin,DynamicParams,Fonts,Microsoft.PowerToys.Configure,NerdFonts,Terminal-Icons}/**' \
    -e 'Terminal-Icons|TerminalIcons|PowerToys|NerdFonts|DynamicParams' <范围>
Wezterm\events\tab-title.lua:10:local nf = wezterm.nerdfonts
Wezterm\events\right-status.lua:6:local nf = wezterm.nerdfonts
Wezterm\events\right-status.lua:9:---Nil-safe Nerd Font glyph lookup. wezterm.nerdfonts is generated from the
Wezterm\events\new-tab-button.lua:6:local nf = wezterm.nerdfonts
Wezterm\events\left-status.lua:4:local nf = wezterm.nerdfonts
```

导出名 grep（删除前）：

```text
$ rg -n -i -g '!PowerShell/Modules/{Admin,DynamicParams,Fonts,Microsoft.PowerToys.Configure,NerdFonts,Terminal-Icons}/**' \
    -e 'Get-Font|Install-Font|Uninstall-Font|Get-Fonts|Install-Fonts|Uninstall-Fonts|Test-Admin|Test-Administrator|IsAdmin|IsAdministrator|New-DynamicParam|New-DynamicParamDictionary|Get-NerdFont|Install-NerdFont|Get-NerdFonts|Install-NerdFonts|Add-TerminalIcons\w*|Format-TerminalIcons|Get-TerminalIcons\w*|Set-TerminalIcons\w*|Remove-TerminalIconsTheme|Show-TerminalIconsTheme|Invoke-TerminalIconsThemeMigration' <范围>
tools\Invoke-EnvCheck.ps1:58:... $info.IsAdmin ...
tools\Invoke-EnvSetup.ps1:94:... $info.IsAdmin ...
tools\env\TerminalEnv.psm1:391:        IsAdmin      = $principal.IsInRole(...)
```

结论：仅两类已预警误报——WezTerm 自带 API `wezterm.nerdfonts` 与 `TerminalEnv.psm1` 的 `IsAdmin` 哈希键（含两处读取），均非被删模块引用。6 个模块真实引用为 0。

删除后同法复验：模块名仅剩上述 5 处 `wezterm.nerdfonts`，导出名仅剩 3 处 `IsAdmin`（排除条件已不需要），无新增命中。

## 门禁原始输出

```text
$ pwsh -NoProfile -File tools/profile/Test-GroupManifest.ps1
OK manifest=...\tools\profile\groups.json groups=18 help=...\tools\profile\help.json helpGroups=12 total=30
EXIT=0

$ pwsh -NoProfile -File tools/profile/New-ProfileArtifact.ps1 -Check
OK 生成物与真源一致
EXIT=0

$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 88, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean
EXIT=0

$ pwsh -NoProfile -File tools/Invoke-EnvCheck.ps1
汇总：共 14 项，健康 12，可选未装 1，必装待处理 1
EXIT=1        # 与删除前基线一致
```

## 总览页重建

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1
OK: 已生成 D:\Workspace\Code\TerminalConfig\config-preview.html (68 KB) · 主题=unicorn · 部署=junction
EXIT=0
```

核对：`config-preview.html` 中 `Terminal-Icons|TerminalIcons|PowerToys|NerdFonts|DynamicParams` 与 `>Fonts<` / `Admin/` 均 0 命中；模块表只余 `CompletionPredictor`、`PSFzf`、`TerminalConfig.Groups`、`TerminalConfig.Palette`、`TerminalConfig.Profile`、`ZoxidePredictor` 六项，其余内容正常。

## 运行时冒烟（非交互）

```text
$ Get-Module -ListAvailable -Name Terminal-Icons,Microsoft.PowerToys.Configure,NerdFonts,DynamicParams,Fonts,Admin
deleted-visible-count=0

$ Get-Module -ListAvailable -Name PSFzf
PSFzf-count=1 versions=PSFzf/2.7.12

$ . .\PowerShell\Microsoft.PowerShell_profile.ps1; Get-Command erge; erge list
erge-type=Function
erge-name=erge
命令分类  (已启用 9 类)   # help.uv / help.uv-tools / help.nav / help.files / help.enhanced /
                          # help.pnpm / help.syscheck / help.monitor / help.update
```

非交互宿主下 ANSI 与 Logo 宽字符显示有丢字/乱码属既有现象（见 Phase 4 交接），命令本身退出正常、条目与分类正确。

## 未验证（由 Owner 手验）

1. 真实交互窗口的提示符观感、z + TAB 补全、Ctrl+t / Ctrl+r、预测器候选渲染、erge 交互体验。
2. 删除模块后长期使用中是否出现此前未暴露的隐式依赖（本次 grep 与自动加载面均已覆盖，但非交互环境无法覆盖全部交互路径）。

## 恢复方式

- 完全回退：`git revert` 本阶段提交。
- 仅恢复某个模块：`git checkout <上一提交> -- PowerShell/Modules/<模块名>`。
- 本次未触碰生效配置与缓存结构，无需重新部署；如已部署，junction 会自动反映删除结果。
