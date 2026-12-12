---
title: 终端优化 Phase 6A 收口：双提示符引擎（Starship 与 oh-my-posh 并存）
type: handoff
project: TerminalConfig
updated: 2026-12-12
description: >
  在保留 brand.prompt（oh-my-posh + unicorn，默认）的前提下新增互斥可选引擎
  brand.prompt.starship（无字体依赖），双端产物与互斥切换落地。本文件记录改动、
  门禁原始输出、切换/回退实测与未验证项。
---

# 交接：终端优化 Phase 6A（双提示符引擎）

决策摘要见 `docs/.ai/decision-log.md` 的 DEC-023；阶段状态见 `docs/.ai/project-progress.md` 的 2026-12-12 Phase 6A 条目。

## 本次改动的文件

- `tools/env/deps.json`：新增可选依赖 `starship`（`Starship.Starship`，`required:false`）。
- `tools/profile/groups.json`：`brand.prompt` 增加 `exclusiveGroup:"prompt"`；新增 `brand.prompt.starship`（default false）。
- `tools/profile/help.json`：新增 `help.prompt`（3 条切换命令）。
- `Shared/starship.toml`（新增）：无 Nerd Font 依赖的紧凑提示符配置。
- `PowerShell/Modules/TerminalConfig.Groups/TerminalConfig.Groups.psm1`：`starshipTheme` 类型、`exclusiveGroup` 校验、`Resolve-ProfileSelectionChange`。
- `PowerShell/Modules/TerminalConfig.Profile/TerminalConfig.Profile.psm1`：`starshipTheme` 加载 stage；`erge profile enable|disable` 互斥与回退；双端产物重建。
- `tools/profile/New-ProfileArtifact.ps1`：内嵌 starship init、导出 `STARSHIP_CONFIG`、指纹纳入 exe/toml、新增 `-BashOutputDir`。
- `Bash/lib/60-prompt.sh`：三段化（starship → omp → 自绘）。
- `Bash/lib/05-groups.sh`（生成物，已重生成）。
- `tools/env/tests/ProfileGroups.Tests.ps1`、`tools/env/tests/ProfileArtifact.Tests.ps1`：新增 15 项测试。
- `README.md`、`docs/getting-started.md`、`config-preview.html`（重生成）。
- `docs/.ai/project-progress.md`、`docs/.ai/decision-log.md`、`docs/.ai/agents-changelog.md`。
- 未改 `AGENTS.md`、Wezterm、6B/6C 内容与 `deps.json` 其它项。

## 基线

```text
$ git status --porcelain        # 空
$ git rev-parse HEAD origin/main
5495129a10abdbee84ff0e23470dacdf62dd53bc
5495129a10abdbee84ff0e23470dacdf62dd53bc

$ pwsh -NoProfile -File tools/Invoke-EnvCheck.ps1
汇总：共 14 项，健康 12，可选未装 1，必装待处理 1
退出码：1 · 有必装项待处理（阶段 2 可自动安装/修复）
EXIT=1

$ pwsh -NoProfile -File tools/Measure-Startup.ps1 -Rounds 10
10 轮：p50=652.6 ms  p95=2222.1 ms  min=599.5 ms  max=2222.1 ms
```

本机退出码 1 的既有原因：`Windows Terminal 设置` 配置漂移 + `jq` 可选未装。

## 安装 starship

```text
$ winget install --id Starship.Starship --exact --source winget --silent --disable-interactivity --accept-package-agreements --accept-source-agreements
已找到 starship [Starship.Starship] 版本 1.28.0
正在下载 https://github.com/starship/starship/releases/download/v1.28.0/starship-x86_64-pc-windows-msvc.msi
已成功验证安装程序哈希
正在启动程序包安装...
已成功安装
EXIT=0

$ starship --version
starship 1.28.0
branch:main
commit_hash:ba23125
build_time:2026-12-06 14:20:17 +00:00
build_env:rustc 1.100.1 (20ddd017e 2025-11-25),stable-x86_64-pc-windows-msvc
```

## 门禁与单测

```text
$ pwsh -NoProfile -File tools/profile/Test-GroupManifest.ps1
OK manifest=...\tools\profile\groups.json groups=19 help=...\tools\profile\help.json helpGroups=13 total=32
EXIT=0

$ pwsh -NoProfile -File tools/profile/New-ProfileArtifact.ps1 -Check
OK 生成物与真源一致
EXIT=0

$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 103, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean
EXIT=0
```

测试数量：88 → 103（新增 15 项：互斥校验 6、切换/回退 6、产物 3）。

## 切换实测（启用 starship）

```text
$ erge profile enable brand.prompt.starship
  已启用 brand.prompt.starship
  互斥组「prompt」只能启用一个：已自动关闭 brand.prompt
  新开终端生效
  已重建 PowerShell 启动产物
  已重建 Bash 产物（Bash/lib/00-colors.sh、05-groups.sh）
```

`profile.local.json`：

```json
{
  "schemaVersion": 1,
  "disabled": ["brand.prompt", "help.ollama", "help.openclaw", "help.wsl"],
  "enabled": ["brand.prompt.starship"]
}
```

`Bash/lib/05-groups.sh`：

```text
_ERGE_GROUP_brand_prompt_starship=1
_ERGE_GROUP_brand_prompt=0
```

PowerShell 产物 grep：

```text
41:$env:STARSHIP_CONFIG = 'D:\Workspace\Code\TerminalConfig\Shared\starship.toml'
47:    $null = New-Module starship {
145:        function global:prompt {
14:# file	D:\Workspace\Code\TerminalConfig\Shared\starship.toml	639326531142296344	1339
15:# file	C:\Program Files\starship\bin\starship.exe	639321350140000000	13941024
22:# tool	starship	starship 1.28.0	C:\Program Files\starship\bin\starship.exe
```

无 `oh-my-posh init` 段。

`erge profile list` 对应两行：

```text
     6  [off]  brand.prompt            提示符品牌字（oh-my-posh unicorn）  <- 用户在 profile.local.json 中关闭
     7  [on ]  brand.prompt.starship   提示符（starship，无字体依赖）
```

提示符原始输出（临时 Git 仓库，含分支与改动）：

```text
$ STARSHIP_CONFIG='D:\Workspace\Code\TerminalConfig\Shared\starship.toml' starship prompt --cmd-duration=1500
^[[1;36mM-bM-^@M-&\tc-prompt-test^[[0m ^[[1;35mgit:feature/test^[[0m ^[[1;31m~?^[[0m ^[[1;33mpy v3.15.3^[[0m ^[[1;32mnode v24.22.1^[[0m ^[[1;33m1s^[[0m
^[[1;32mM-bM-^]M-/^[[0m
```

码点检查（同一输出）：

```text
U+000A U+001B U+0020 U+002D U+002E U+002F U+0030 U+0031 U+0032 U+0033 U+0034 U+0035 U+0036 U+003A U+003B U+003F U+005B U+005C U+0061 U+0063 U+0064 U+0065 U+0066 U+0067 U+0069 U+006D U+006E U+006F U+0070 U+0072 U+0073 U+0074 U+0075 U+0076 U+0079 U+007E U+2026 U+276F
PUA=0
```

仅 ASCII + `…`（U+2026）+ `❯`（U+276F），无 Nerd Font 私用区字形。

生成产物在非交互 pwsh 中 dot-source 后调用 `prompt`，输出与上面一致（PUA=0）。

## 回退实测（关闭唯一成员）

```text
$ erge profile disable brand.prompt.starship
  已关闭 brand.prompt.starship
  提示符不能为空：互斥组「prompt」已回退到默认成员 brand.prompt
  新开终端生效；本次会话仍按启动时的计划运行
  已重建 PowerShell 启动产物
  已重建 Bash 产物（Bash/lib/00-colors.sh、05-groups.sh）
```

`05-groups.sh` 恢复 `_ERGE_GROUP_brand_prompt=1` / `_ERGE_GROUP_brand_prompt_starship=0`；PS 产物恢复 `# --- prompt (oh-my-posh) ---`（含 `POSH_SESSION_ID` 与 init.ps1 路径），无 `STARSHIP_CONFIG`、无 `New-Module starship`。

随后把 `profile.local.json` 恢复为原始内容（disabled = help.ollama / help.openclaw / help.wsl，enabled = []），重生成产物并复核：

```text
$ pwsh -NoProfile -File tools/profile/New-ProfileArtifact.ps1 -Check
OK 生成物与真源一致
EXIT=0

$ pwsh -NoProfile -File tools/Invoke-EnvCheck.ps1
汇总：共 15 项，健康 13，可选未装 1，必装待处理 1
退出码：1 · 有必装项待处理（阶段 2 可自动安装/修复）
EXIT=1        # 与基线退出码一致；项数 14→15 是新增 starship（已安装，健康）
```

## Bash 启动耗时

```text
基线（改动前）10 轮：p50=652.6 ms
改动后 15 轮：p50=678.8 ms / 699.5 ms / 727.0 ms
把 60-prompt.sh 临时还原为 HEAD 版本后 15 轮：p50=700.7 ms
```

结论：同量级噪声；默认组不启用 starship，60-prompt 只多两次变量赋值与一次 `[ ... ]` 判断，未触发 starship 分支。未超过停止条件的 10% 门槛。

## 总览页

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1
OK: 已生成 D:\Workspace\Code\TerminalConfig\config-preview.html (68 KB) · 主题=unicorn · 部署=junction
EXIT=0
```

## 未验证（由 Owner 手验）

1. 真实交互窗口中的提示符观感：字体方块、换行、颜色、命令耗时刷新。
2. starship 真实缺失场景：单测覆盖「requires 未满足 → skipped」，但未在本机卸载 starship 实测。
3. Bash starship 分支的启动耗时：默认组不启用该分支，未单独测量。

## 恢复方式

- 完全回退：`git revert` 本阶段提交。
- 仅恢复默认提示符：`erge profile enable brand.prompt`（会同时重建双端产物）。
- 删除 starship：`winget uninstall --id Starship.Starship --exact`；starship 组会因 requires 未满足被跳过，默认组不受影响。
