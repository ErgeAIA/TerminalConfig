---
title: 终端优化 Phase 4 收口：新用户上手指南 + README 第一屏
type: handoff
project: TerminalConfig
updated: 2026-12-12
description: >
  Phase 4 为纯文档阶段：新增 docs/getting-started.md，重构 README 第一屏。
  本文件记录只读实跑输出、事实核对方法、未实跑项与回退方式。
---

# 交接：终端优化 Phase 4（新用户上手指南 + README 第一屏）

决策摘要见 `docs/.ai/project-progress.md` 的 2026-12-12 Phase 4 条目；完整「文档条目 → 文件:行」核对表在 `docs/getting-started.md` 文末，本文不复述全表，只记录核对方法与结果。

## 本次改动的文件

- 新增 `docs/getting-started.md`（新用户 5 步路径 + 排错 + 事实核对表）。
- 改 `README.md`：第一屏改为「一句话定位 + 新用户 3 步快速开始 + 核心功能速览」；原目录树、部署、体检、安装、测试、CI、干净环境清单整体下移到「维护者视角」，内容只下移、未删除；目录树补 `help.json` 与 `docs/getting-started.md`，维护者区新增「清单与生成物门禁」两条现有命令。
- 改 `docs/.ai/project-progress.md`：当前阶段与新增进展条目。
- 未改 `tools/`、`PowerShell/`、`Bash/`、`Wezterm/`、`AGENTS.md`、任何清单或配置。

## 事实核对方法

1. 先读实现再写文档，不照抄计划文档：逐个打开 `tools/Invoke-EnvCheck.ps1`、`tools/Invoke-EnvSetup.ps1`、`tools/Bootstrap.ps1`、`tools/Deploy.ps1`、`tools/env/TerminalEnv.psm1`、`tools/env/TerminalEnv.Apply.psm1`、`tools/env/deps.json`、`TerminalConfig.Profile.psm1`、`groups.json` / `help.json`、`Bash/lib/01-cache.sh` 等。
2. 每条命令、参数、退出码、状态词、缓存文件名都在文档文末给出 `文件:行`；找不到出处的表述不写。
3. 特别纠正了三类容易照抄错的说法：
   - 体检退出码不是简单的 0/1/2/3「等级」：`1` 的条件是「有必装项未 OK，且其中至少一项带 wingetId 或 repair」；`2` 是「这些未 OK 的必装项都没有自动处理路径」。
   - `erge profile` 实际只有 `list`（默认）/ `disable` / `enable` / `doctor` / `diff`，没有其他子命令。
   - `Ctrl+t` / `Ctrl+r` 的分组 `shells` 只有 `pwsh`，Bash 侧没有 fzf 绑定。
4. 明确写「仓库没有」的能力，而不是编命令：PowerShell 侧没有独立的一键缓存刷新入口；仓库没有内置的「无 Nerd Font」提示符主题（临时方案是关闭 `brand.prompt` 回落默认提示符）；主题切换要同时改 `groups.json` 与 `Bash/lib/60-prompt.sh`。

## 只读实跑（原始输出摘要，已去 ANSI）

### 1) `pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1`

```text
=== TerminalConfig 环境体检（只读） ===
机器：MELI55A / GigaByte · Microsoft Windows 11 专业版 10.0.26300
PowerShell：7.7.1 · 管理员：否 · 仓库：D:\Workspace\Code\TerminalConfig

状态     依赖                        用途                                     当前        动作
OK       PowerShell 7                ...                                      7.7.1       无
OK       oh-my-posh                  ...                                      33.4.2      无
OK       zoxide                      ...                                      0.11.0      无
OK       fzf                         ...                                      0.75.0      无
OK       bat                         ...                                      0.27.0      无
OK       JetBrainsMono NF            ...                                      JetBrainsMono NF  无
OK       Git Bash                    ...                                      C:\Program Files\Git\bin\bash.exe  无
OK       PSFzf 模块                  ...                                      2.7.12      无
OK       PowerShell 配置链接         ...                                      D:\Workspace\Code\TerminalConfig\PowerShell  无
OK       Git Bash .bashrc 链接       ...                                      D:\Workspace\Code\TerminalConfig\Bash\.bashrc  无
OK       Git Bash .bash_profile 链接 ...                                      ...TerminalConfig\Bash\.bash_profile  无
配置漂移 Windows Terminal 设置      ...                                      ...LocalState\settings.json  配置
OK       nvidia-smi                  ...                                      610.88      无
可选未装 jq                          ...                                      -           跳过

汇总：共 14 项，健康 12，可选未装 1，必装待处理 1

计划：
  [配置] Windows Terminal 设置 — 运行 tools\Bootstrap.ps1 重新写入 Windows Terminal 设置
  [跳过] jq — 可选依赖，未安装不影响核心功能

退出码：1 · 有必装项待处理（阶段 2 可自动安装/修复）
EXIT=1
```

说明：本机 `wt-settings` 为 `配置漂移`（当前默认字体不是 `JetBrainsMono NF`），因此退出码 1；这不是文档或代码回归。

### 2) `pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1 -Json`

用 PowerShell 自身解析核对（原始 JSON 重定向后用 node 读会因控制台编码显示乱码，结构仍正确）：

```text
keys=environment,items,plan,exitCode
items=14 exitCode=1
非 OK 项：wt-settings（Required=True, State=Misconfigured, RepairType=bootstrap-settings）
          jq（Required=False, State=OptionalMissing, WingetId=jqlang.jq）
EXIT=1
```

### 3) `pwsh -NoProfile -File tools\Invoke-EnvSetup.ps1 -WhatIf`

```text
=== TerminalConfig 环境安装 / 修复 ===
机器：MELI55A / GigaByte · 管理员：否

  [x]  1. Windows Terminal 设置（必装）— 配置：设置 Windows Terminal 的默认 profile 与字体
  [x]  2. jq（可选）— 安装：开发/CI 工具：校验分组清单、比对生成物（不在 bash 启动路径上）

（-WhatIf：以下动作不会真正执行）
执行中 ...
What if: 正在对目标“...\LocalState\settings.json”执行操作“写入 Windows Terminal 设置：默认字体 → JetBrainsMono NF”。
What if: 正在对目标“jq”执行操作“winget install --id jqlang.jq --exact”。

执行结果：
  WhatIf     Windows Terminal 设置 — 未写入（WhatIf）
  WhatIf     jq — 未执行（WhatIf）

（WhatIf 结束，未改动系统）
EXIT=0
```

### 4) `erge profile list` / `erge list` / `erge pnpm`

```text
$ . .\PowerShell\Microsoft.PowerShell_profile.ps1; erge profile list
  配置分组状态  (来源：local)
  序号  状态   分组                    说明
     1  [on ]  keybind.delete-char     ...
     ...
    20  [off]  help.ollama             Ollama 本地模型  <- 用户在 profile.local.json 中关闭
    21  [off]  help.openclaw           OpenClaw 助手    <- 用户在 profile.local.json 中关闭
    27  [off]  help.wsl                WSL2 子系统     <- 用户在 profile.local.json 中关闭
    28  [on ]  integration.psfzf       PSFzf 模块（Ctrl+t / Ctrl+r 的运行时）
    29  [on ]  keybind.fzf-files       Ctrl+t 模糊选文件
    30  [on ]  keybind.fzf-history     Ctrl+r 模糊搜历史
EXIT=0

$ erge list
  命令分类  (已启用 9 类)
  help.uv        UV 包管理        6 条
  help.uv-tools  UV 工具管理      4 条
  help.nav       基础导航         5 条
  help.files     文件操作         6 条
  help.enhanced  高频增强命令     8 条
  help.pnpm      pnpm / npm 包管理 21 条
  help.syscheck  系统/环境检查    7 条
  help.monitor   监控工具         1 条
  help.update    全局更新         7 条
  提示：erge <关键词> 按关键词过滤 · erge list 看分类 · erge profile 管开关
EXIT=0

$ erge pnpm
  关键词「pnpm」匹配 2 个分类
  pnpm / npm 包管理（21 条，含 pnpm self-update）
  全局更新（1 条：pnpm self-update）
EXIT=0
```

说明：非交互管道下 ANSI 与部分宽字符显示为乱码/丢字（如 Logo、emoji），命令本身退出 0，条目与分类正确。

### 5) 门禁

```text
$ pwsh -NoProfile -File tools/profile/Test-GroupManifest.ps1
OK manifest=...\tools\profile\groups.json groups=18 help=...\tools\profile\help.json helpGroups=12 total=30
EXIT=0

$ pwsh -NoProfile -File tools/profile/New-ProfileArtifact.ps1 -Check
OK 生成物与真源一致
EXIT=0

$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 88, Failed: 0, Skipped: 0
PSScriptAnalyzer: clean
EXIT=0
```

## 未实跑（不可逆）与静态核对结论

- `Bootstrap.ps1`、`Deploy.ps1`、真实 winget 安装均**未执行**。
- 静态核对结论：`Bootstrap` 无参数；依次做「确保 pwsh 7 → 清单检测/执行 → 复检 → 列人工项」，退出码复用 `Get-TerminalEnvExitCode`；`Deploy` 无参数，先重生成两侧产物（调用生成器默认 `-Target All`），再建 4 类链接，已存在链接时跳过，真实文件/目录先备份（`Documents\PowerShell` 非链接时只警告不覆盖），WezTerm 未安装时跳过。
- 文档里对这两条命令的描述均能在上述代码位置逐行对应（见 `docs/getting-started.md` 文末表）。

## 未验证 / 待确认

1. 真实新用户从克隆到可用的完整体验（尤其 winget 网络失败、管理员项、字体刷新）未在干净环境实跑。
2. 真实交互窗口的提示符/字体观感、`Ctrl+t` / `Ctrl+r` 首次按键延迟，仍属非交互环境盲区。
3. 文档把「关闭 `brand.prompt` 回落默认提示符」作为无字体依赖的临时方案；该观感未在真实窗口确认。

## 恢复方式

- 完全回退：`git revert` 本阶段提交。
- 仅回退 README：`git checkout <上一提交> -- README.md`；`docs/getting-started.md` 可单独删除。
- 本阶段未触碰生效配置与缓存；无需重新部署。
