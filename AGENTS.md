<!-- mode: 半程合成 -->

# AGENTS.md

## Permissions

IMPORTANT: TerminalConfig 是 PowerShell 终端配置的唯一真源仓库
YOU MUST 会话开始先读 docs/.ai/ 三件套与 docs/handoff/ 最新一份
YOU MUST 先复述现状与待确认项，再动手
YOU MUST 改码前先读 PowerShell/ 与 Bash/ 下配置与 docs/.ai/decision-log.md
YOU MUST 每次会话更新 docs/.ai/project-progress.md
YOU MUST 改 AGENTS.md 前先读、改后追加 docs/.ai/agents-changelog.md
YOU MUST 改某领域代码前先读 docs/.ai/experience/<领域>/（存在时）
YOU MUST 每次只推进一个阶段，完成即停，等用户验证
禁止自行宣称已修复，修复结果须由用户验证
禁止整文件重写既有文件，只做最小精确补丁
禁止在用户未确认时改动 Profile/ 下的生效配置
禁止不记录就改动 AGENTS.md 的约定

## Toolchain

| 工具 | 精确版本 | 锁定位置 |
| ---- | -------- | -------- |
| PowerShell | 7+ | PowerShell/Microsoft.PowerShell_profile.ps1 |
| Git Bash | 随 Git for Windows | Bash/.bashrc（入口）+ Bash/lib/*.sh（模块） |
| WezTerm | 20260905-153129-092dcf70（`wezterm --version` 实测） | Wezterm/config/ + Wezterm/events/（定制层真源）；基座 wezterm.lua/utils/colors/backdrops 留在 ~/.config/wezterm 的 upstream clone |
| oh-my-posh | 未锁定 | 同上（两侧同款主题 unicorn） |
| zoxide | 未锁定 | 同上 |
| PSFzf | 未锁定 | 同上 |
| fzf | 未锁定 | 同上（PSFzf 2.x 运行时依赖，winget `junegunn.fzf`） |
| bat | 0.26.1（`bat --version` 实测） | 同上 |
| nvidia-smi | 未锁定 | 同上 |

## Commands

| 场景 | 命令原文 | 来源 |
| ---- | -------- | ---- |
| 部署生效配置（软链接） | `pwsh -NoProfile -File tools\Deploy.ps1` | 建立 `Documents\PowerShell` 目录 junction → `PowerShell/`、`~/.bashrc` 与 `~/.bash_profile` 符号链接 → `Bash/{.bashrc,.bash_profile}`、`~/.config/wezterm/{config,events}` 目录 junction → `Wezterm/{config,events}`；运行态为软链接，项目即唯一权威源 |
| 新机 / 新用户一键引导 | `pwsh -NoProfile -File tools\Bootstrap.ps1` | 确保 pwsh 7（缺失先装，并以 pwsh 自动重跑）→ 按 `tools/env/deps.json` 检测并执行安装 / 修复 / 配置 → 复检并列出需人工项；幂等 |
| 交互式安装 / 修复 | `pwsh -NoProfile -File tools\Invoke-EnvSetup.ps1 [-Yes] [-Only id1,id2] [-WhatIf]` | 检测后列清单（默认全选），执行 winget 安装/升级、重建链接、写入 WT 设置；日志写 `%LOCALAPPDATA%\TerminalConfig\logs\setup-<ts>.jsonl`；退出码 0/1/2/3 |
| 环境体检（只读） | `pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1 [-Json]` | 读 `tools/env/deps.json` 逐项检测并生成计划；退出码 0/1/2/3；不安装、不改宿主文件 |
| 运行环境模块单测 | `pwsh -NoProfile -File tools\env\tests\Invoke-Tests.ps1 -Lint` | Pester 5+ 与 PSScriptAnalyzer；开发依赖装到 `%LOCALAPPDATA%\TerminalConfig\devmodules`，不入库 |
| 直接加载仓库配置 | `. D:\Workspace\Code\TerminalConfig\PowerShell\Microsoft.PowerShell_profile.ps1` | README.md |
| 生成配置总览页 | `pwsh -NoProfile -File tools\New-ConfigPreview.ps1` | 产物 `config-preview.html` |

## Testing & Gates

IMPORTANT: 任何涉及运行状态的 Pester 用例必须使用合成快照 fixture（`Get-PreviewSnapshot -EnvCheckOverride` 或显式构造的状态对象），禁止直接断言本机实时生成物（本机 EnvCheck 结果、live 链接、已装引擎、winget 是否存在等）。
- `Get-PreviewSnapshot -EnvCheckOverride` 只替换 EnvCheck 结果，仍会按 live 链接注入 `wezterm-*` 动作；凡期望「零动作 / 健康态」的用例，必须显式清空或过滤这些注入动作。
- 新增或修改的用例必须能在干净 runner（缺依赖、无提示符引擎、非 Windows 状态、无 live 链接）下通过；状态分支请在 `tools/env/tests/Preview.Tests.ps1` 的「状态分支守卫」组里覆盖（全新机器 / EnvCheck 失败 / exit 3）。
- 反面案例：DEC-045、DEC-047 两次 CI 红都是「断言本机健康态」造成的（BUG-005 / BUG-006）；本机全绿不代表干净 runner 全绿。

## Conventions

| 观察到的现象 | 要求 Agent 的行为 |
| ------------ | ----------------- |
| 会话文档体系固定 | 进度写 docs/.ai/project-progress.md；决策写 docs/.ai/decision-log.md；两者只追加不删历史 |
| bug 追加 docs/.ai/debug-log.md | 格式 BUG-NNN；只追加不删历史 |
| 交接写 docs/handoff | 命名 handoff-YYYY-MM-DD-*.md |
| 交接文档同日多份 | 按文件名里的日期取最新（兼容 `YYYY-MM-DD` 与 `YYYYMMDD` 两种写法）；同日多份再取 frontmatter `updated` 最新者，仍不可判则列出问用户 |
| 改 docs/.ai 或 handoff 须同步 updated | 改完立刻把 frontmatter updated 改为当日 |
| 改 AGENTS.md 须留一行变更记录 | 在 docs/.ai/agents-changelog.md 追加「旧值 → 处置 → 去处」，无记录视为静默丢失 |
| 经验库按领域分目录 | 可复用经验落 docs/.ai/experience/<领域>/；正文可改写、历史靠 changelog.md，与 docs/.ai 其余三份的「只追加」不同 |
| 生效配置位于 PowerShell/、Bash/ 与 Wezterm/ | 改配置先改这三处文件，勿直接改 $PROFILE / ~/.bashrc / ~/.config/wezterm/{config,events} 副本（它们是指向仓库的软链接）；Wezterm 基座文件不在本仓库，改基座须先与用户确认 |
| 推送远程流程固定 | 本地提交 review 无误即直接 `git push` 到 origin/main（origin=ErgeAIA/TerminalConfig，跟踪 main），**不需每次停下等用户授权**；仅当 review 未通过、存在未决项或涉及历史改写/强推时才暂停询问；首次推送用 `git push -u origin main` |

## References

见 README.md
见 PowerShell/
见 Bash/
见 Wezterm/
见 docs/.ai/agents-changelog.md
见 docs/.ai/decision-log.md
见 docs/.ai/debug-log.md
见 docs/.ai/experience/
见 docs/.ai/project-progress.md
见 docs/handoff/

## Self-Maintenance

改变规则的 PR 须同步改本文件，否则视为规则漂移
规则写入错误发生处最近作用域，monorepo 进对应子包
命令更名、重构后，提交前核对本文件并更新过期示例
随发布或固定周期清除失效条目
本文件修改走 PR/Review，与代码同等纪律
