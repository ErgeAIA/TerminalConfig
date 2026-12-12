---
title: 终端优化 Phase 6B+6C 收口：可选现代 CLI 工具链与监控升级
type: handoff
project: TerminalConfig
updated: 2026-12-12
description: >
  以「可选依赖 + 平滑降级」接入 eza / ripgrep / fd / delta 与 bottom / nvitop：
  未装零报错、默认行为不变。本文件记录改动、门禁原始输出、安装与实跑证据、未验证项。
---

# 交接：终端优化 Phase 6B+6C（可选 CLI 与监控升级）

决策摘要见 `docs/.ai/decision-log.md` 的 DEC-024；阶段状态见 `docs/.ai/project-progress.md` 的 2026-12-12 Phase 6B+6C 条目。

## 本次改动的文件

- `tools/env/deps.json`：新增 6 项可选依赖（eza / ripgrep / fd / delta / bottom / nvitop）。
- `tools/profile/groups.json`：新增 `tools.modern-cli`（ll / la / lt）。
- `tools/profile/help.json`：新增 `help.cli`；`help.monitor` 补 4 条。
- `PowerShell/Modules/TerminalConfig.Profile/TerminalConfig.Profile.psm1`：ll/la/lt 实现与分派、监控后端纯函数、btm/nvitop 优先、非 TTY 保护。
- `PowerShell/Modules/TerminalConfig.Profile/TerminalConfig.Profile.psd1`：导出新增函数。
- `tools/profile/New-ProfileArtifact.ps1`：fd → fzf 默认命令（运行时守卫）。
- `Bash/lib/45-tools.sh`（新增）：eza 别名与 fd 的 FZF 变量。
- `Bash/lib/05-groups.sh`（生成物，已重生成）。
- `tools/env/tests/Tools.Tests.ps1`、`tools/env/tests/ToolsRuntime.Tests.ps1`（新增）；`Invoke-Tests.ps1`、`TerminalEnv.Tests.ps1`（登记与 purpose 长度口径）。
- `docs/getting-started.md`：新增「3.5 可选增强」并补 `-Only` id 列表。
- `config-preview.html`（重生成）。
- `docs/.ai/project-progress.md`、`decision-log.md`、`agents-changelog.md`。
- 未改 `README.md`、`AGENTS.md`、Wezterm、Profile 生效配置。

## 基线（改动前）

```text
$ git rev-parse HEAD origin/main
6491fbdeda94facb2db1837ce7c18fe3afe3b695
6491fbdeda94facb2db1837ce7c18fe3afe3b695

$ pwsh -NoProfile -File tools/Invoke-EnvCheck.ps1
汇总：共 15 项，健康 13，可选未装 1，必装待处理 1
退出码：1

$ pwsh -NoProfile -File tools/Invoke-EnvSetup.ps1 -WhatIf
  [x] 1. Windows Terminal 设置（必装）— 配置
  [x] 2. jq（可选）— 安装
EXIT=0

$ pwsh -NoProfile -File tools/Measure-Startup.ps1 -Rounds 10
10 轮：p50=670.9 ms  p95=803.1 ms  min=608.3 ms  max=803.1 ms
```

本机退出码 1 的既有原因：Windows Terminal 设置漂移 + jq 可选未装。

## 未安装基线（改完 deps 后、安装前）

```text
$ pwsh -NoProfile -File tools/Invoke-EnvCheck.ps1
汇总：共 21 项，健康 14，可选未装 6，必装待处理 1
计划：eza / fd / delta / bottom / nvitop / jq 均 [跳过]
EXIT=1

$ pwsh -NoProfile -File tools/Invoke-EnvSetup.ps1 -WhatIf
  [x] 2. eza（可选）  3. fd  4. delta  5. bottom  6. jq
  [!] nvitop — 命令不在 PATH
EXIT=0
```

ripgrep 在本机改动前已安装（16.0.0），因此首次体检即为 `OK`。

## 安装（Owner 已授权）

```text
$ winget install --id eza-community.eza --exact --source winget ...
已成功安装  · 添加了命令行别名： "eza"
$ winget install --id BurntSushi.ripgrep.MSVC --exact ...
找到已安装的现有包。正在尝试升级已安装的包...
找不到可用的升级。
EXIT=43   # 业务性非零：已是最新，不是失败

$ winget install --id sharkdp.fd --exact ...
已成功安装  · 添加了命令行别名： "fd"
$ winget install --id dandavison.delta --exact ...
已成功安装  · 添加了命令行别名： "delta"
$ winget install --id Clement.bottom --exact ...
已成功安装

$ uv tool install nvitop
 + nvitop==1.7.2
Installed 2 executables: nvisel, nvitop
```

版本实测：

```text
eza 0.23.5 [+git]
ripgrep 16.0.0 (rev 669cb4c755)
fd 10.5.2
delta 0.23.0
bottom 0.15.0
nvitop 1.7.2
```

bottom 的 MSI 安装在 `%LOCALAPPDATA%\Apps\bottom\bin\btm.exe`，已写入用户 PATH；旧终端会话需新开窗口。

## 门禁与单测

```text
$ pwsh -NoProfile -File tools/profile/Test-GroupManifest.ps1
OK manifest=...\groups.json groups=20 help=...\help.json helpGroups=14 total=34
EXIT=0

$ pwsh -NoProfile -File tools/profile/New-ProfileArtifact.ps1 -Check
OK 生成物与真源一致
EXIT=0

$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 128, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean
EXIT=0
```

测试数量：109 → 128（新增 19：deps 7（6 项参数化 + 1 计划）、分组 2、eza 函数 2、监控纯函数 2、Bash 运行时 6）。

## 安装后体检

```text
$ pwsh -NoProfile -File tools/Invoke-EnvCheck.ps1
汇总：共 21 项，健康 19，可选未装 1，必装待处理 1
计划：[配置] Windows Terminal 设置 · [跳过] jq
退出码：1
EXIT=1
```

退出码与基线一致；6 项新依赖中 5 项安装后为 `OK`，ripgrep 本就 `OK`。

## 实跑证据（非交互）

PowerShell 加载静态产物后：

```text
---LL(path)---
d----    - 20 Sep 14:28 -I .codebuddy
d----    - 24 Sep 11:39 -I .codegraph
d--h-    - 12 Dec 14:40 -I .git
d----    - 30 Nov 21:35 -- .github
---LA(path)---
.codebuddy
.codegraph
.git
---LT(path)---
D:\Workspace\Code\TerminalConfig
├── Bash
│   └── lib
├── docs
│   ├── design
│   ├── handoff
---FZF---
FZF_DEFAULT_COMMAND=fd --type f --hidden --follow --exclude .git
FZF_CTRL_T_COMMAND=fd --type f --hidden --follow --exclude .git
ll_type=Function lt_type=Function
```

Git Bash source `05-groups.sh` + `40-aliases.sh` + `45-tools.sh` 后：

```text
alias ll='eza --long --all --git --group-directories-first --color=auto'
alias la='eza --all --group-directories-first --color=auto'
alias lt='eza --tree --level=2 --group-directories-first --color=auto'
---LL---（eza 输出，略）
---LT---
D:/Workspace/Code\TerminalConfig
├── Bash
│   └── lib
...
FZF_DEFAULT_COMMAND=fd --type f --hidden --follow --exclude .git
FZF_CTRL_T_COMMAND=fd --type f --hidden --follow --exclude .git
```

监控：

```text
btm=C:\Users\GigaByte\AppData\Local\Apps\bottom\bin\btm.exe
nvitop=C:\Users\GigaByte\.local\bin\nvitop.exe
sysmon_backend=btm
vram_backend=nvitop
---sysmon---
启动 Erge 系统监控（btm）... (Ctrl+C 退出)
当前不是交互式终端，未启动 btm；请在 Windows Terminal 中运行 sysmon。
---vram-watch---
启动显存监控（nvitop）... (Ctrl+C 退出)
当前不是交互式终端，未启动 nvitop；请在 Windows Terminal 中运行 vram-watch。
```

`erge cli` 输出 8 条（rg / fd / eza / delta），`erge monitor` 输出 5 条（sysmon / vram-watch / 两个安装命令 / Ctrl+C）；`erge profile list` 中 `tools.modern-cli` 为 `[on ]`。

## 实测中发现并修复的问题

首轮实跑 `ll <路径>` 时 eza 报 `"D": 系统找不到指定的文件` 等逐字符错误。根因是 `$targets = if (...) { @($Path) } else { @('.') }`：PowerShell 把单元素数组展开成标量字符串，`@targets` splat 时逐字符传给原生命令。已改为显式 `$targets = @($Path)` + 空判断，并在 `Tools.Tests.ps1` 增加「路径必须作为整体出现」的回归断言。

## Bash 启动耗时

```text
基线 10 轮：p50=670.9 ms
改动后 10 轮：p50=669.6 ms  p95=782 ms  min=614.9 ms  max=782 ms
```

无回退；45-tools.sh 只增加两次内建 `command -v` 与若干 alias/export。

## 总览页

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1
OK: 已生成 ...\config-preview.html (68 KB) · 主题=unicorn · 部署=junction
EXIT=0
```

## 未验证（由 Owner 手验）

1. btm / nvitop 的真实 TUI 观感、按键、刷新率与配色。
2. delta 的实际 diff 配色（需用户自行写 `~/.gitconfig`，仓库不自动改）。
3. eza 的 Nerd Font 图标在真实窗口中的显示（本机已装 JetBrainsMono NF，非交互输出看不到字形）。

## 收口修复（BUG-003）：无参数调用无输出

收口验收发现 `Invoke-ErgeLl` / `Invoke-ErgeLa` / `Invoke-ErgeLt` 不带参数时无任何输出，带 `.` 或路径正常。

根因：未绑定的 `[string[]]$Path` 是 `$null`，`@($null).Count` 为 **1**，默认 `@('.')` 不触发；eza 收到空参数退出 0 且不输出，回退分支 `Get-ChildItem -Path @($null)` 也不安全。修复为三个函数统一先过滤空值：

```powershell
$targets = @($Path | Where-Object { $null -ne $_ -and "$_" -ne '' })
if ($targets.Count -eq 0) { $targets = @('.') }
```

新增 2 项测试（有 eza 桩时目标必须是 `.`；无 eza 时 ll/la/lt 都列出当前目录）。修复后：

```text
$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 130, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean

$ pwsh -NoProfile -File tools/profile/Test-GroupManifest.ps1
OK ... groups=20 helpGroups=14 total=34

$ pwsh -NoProfile -File tools/profile/New-ProfileArtifact.ps1 -Check
OK 生成物与真源一致

$ pwsh -NoProfile -File tools/Invoke-EnvCheck.ps1
汇总：共 21 项，健康 19，可选未装 1，必装待处理 1
退出码：1
```

原始复现命令下 `Invoke-ErgeLl` 输出 `.codebuddy` / `.codegraph` / `.git` 等，`la` / `lt` 同样正常。

## 恢复方式

- 完全回退：`git revert` 本阶段提交。
- 只关现代 CLI：`erge profile disable tools.modern-cli`（PowerShell 与 Bash 两侧都不再接管 ll/la/lt）。
- 卸载工具：`winget uninstall --id <id> --exact`；nvitop 用 `uv tool uninstall nvitop`。全部卸载后配置仍零报错。
