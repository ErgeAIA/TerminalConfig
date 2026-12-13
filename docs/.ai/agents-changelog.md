---
title: AGENTS.md Changelog
type: agents-changelog
project: TerminalConfig
updated: 2026-12-13
description: >
  AGENTS.md 的变更记录，AGENTS.md 每改动一次就追加一行，不随日常开发更新。
  只追加，不删除或改写历史。AI 在本文件新增或修改任何条目后，必须同步更新 frontmatter 的 updated 字段为当日日期（YYYY-MM-DD）。
---

# AGENTS.md Changelog

> **AGENTS.md 每改动一次，必须在此追加一行**；无对应记录即视为静默丢失。
> 模式：半程合成
> 来源文件：无（项目原无标准契约文件）
> 格式：一行一条 `<旧值> → keep|update|drop|merge → <新值/去处/原因>`
> 全新初始化无旧约定可处置时，写一行 `<无旧约定> → 全新初始化 → 直建当前 AGENTS.md`

---

<无旧标准契约> → 半程合成 → 从 README.md/代码/archive 摘录现行约定沉淀入 AGENTS.md（Profile/ 为真源、部署=复制三件套、主题 $PSScriptRoot 引用、旧资料归档 archive/）
<(新增)> → update → Conventions 新增「推送远程流程：本地 commit 经 review 后 git push origin main（跟踪 main）」
Profile/ 为真源 → update → PowerShell/（目录改名，live junction 重建指向新路径）
部署=复制三件套 → drop → tools/Deploy.ps1（改为软链接部署：`Documents\PowerShell` 目录 junction + `~/.bashrc` 文件符号链接）
<(新增)> → update → Toolchain 新增「Git Bash → Bash/.bashrc（入口）+ Bash/lib/*.sh（模块）」；Commands 新增「生成配置总览页 pwsh -File tools\New-ConfigPreview.ps1」；Conventions 更新「生效配置位于 PowerShell/ 与 Bash/」
生效配置位于 PowerShell/ 与 Bash/ → update → Conventions 该行扩为「PowerShell/、Bash/ 与 Wezterm/」三真源，并补「Wezterm 基座文件不在本仓库，改基座须先与用户确认」（WezTerm 定制层收编，见 DEC-004）
<(新增)> → update → Toolchain 新增 WezTerm 行（版本 `wezterm --version` 实测）；Commands 部署行补 `~/.config/wezterm/{config,events}` junction；References 新增「见 Wezterm/」（后三处属事实区/清单补项）
Commands 部署行「`~/.bashrc` 符号链接 → `Bash/.bashrc`」→ update → 扩为「`~/.bashrc` 与 `~/.bash_profile` 符号链接 → `Bash/{.bashrc,.bash_profile}`」（收编游离的登录 shell 入口 loader，Deploy.ps1 新增 2b 段，见 2026-10-03 进度条目）
Toolchain 行「bat | 未锁定」→ update → 「bat | 0.26.1（`bat --version` 实测）」（2026-11-18 用 winget 装上 sharkdp.bat 0.26.1，profile 的 `cat`→`bat` 别名随之生效，见同日前进度条目）
Conventions 推送行「本地 commit 并经 review 后直接 `git push`」→ update → 「本地提交 review 无误即直接 `git push` 到 origin/main，不需每次停下等用户授权；仅 review 未通过/有未决项/历史改写或强推时才暂停」（2026-11-18 用户拍板：推送不再逐次授权）
Toolchain 无 fzf 行 → update → 新增「fzf | 未锁定 | 同上（PSFzf 2.x 运行时依赖，winget `junegunn.fzf`）」（2026-11-30 新机部署实测：PSFzf 2.7.12 导入必须有 fzf，原依赖清单遗漏，见 DEC-006）
Commands 无引导命令 → update → 新增「新机 / 新用户一键引导 pwsh -NoProfile -File tools\Bootstrap.ps1（依赖安装 + Deploy + WT 设置，幂等）」（2026-11-30 可移植性改造，见 DEC-007）
Commands 无体检命令 → update → 新增「环境体检（只读）pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1 [-Json]」（2026-11-30 阶段 1，见 DEC-008）
Commands 无单测命令 → update → 新增「运行环境模块单测 pwsh -NoProfile -File tools\env\tests\Invoke-Tests.ps1 -Lint」（开发依赖落 `%LOCALAPPDATA%\TerminalConfig\devmodules`，见 DEC-008）
Commands 引导行「检查并安装缺失依赖（pwsh 7 / oh-my-posh / zoxide / bat / fzf / Nerd Font）→ 调用 Deploy.ps1 → 尽力自动配置 WT」→ update → 「确保 pwsh 7（缺失先装并自动重跑）→ 按 tools/env/deps.json 检测并执行安装/修复/配置 → 复检并列出需人工项；幂等」（阶段 2 改为清单驱动，见 DEC-009）
Commands 无交互式安装行 → update → 新增「交互式安装 / 修复 pwsh -NoProfile -File tools\Invoke-EnvSetup.ps1 [-Yes] [-Only id1,id2] [-WhatIf]」（2026-11-30 阶段 2，见 DEC-009）
PowerShell/Modules/ 第三方模块清单（AGENTS.md 未逐项列举）→ drop → 删除 6 个零引用模块 Terminal-Icons / Microsoft.PowerToys.Configure / NerdFonts / DynamicParams / Fonts / Admin；AGENTS.md 正文无需改（模块目录仍属「生效配置位于 PowerShell/」契约面，见 DEC-022）
<(无)> → keep → AGENTS.md 未改：Phase 6A 新增的是可选依赖 starship（tools/env/deps.json）与 brand.prompt.starship 组，Toolchain 表只列固定工具链；starship 未锁定版本、默认关闭，暂不进入该表（DEC-023）
<(无)> → keep → AGENTS.md 未改：Phase 6B+6C 新增 eza / ripgrep / fd / delta / bottom / nvitop 均为可选依赖（deps.json）与 tools.modern-cli 组，Toolchain 表只列必装固定工具链；这些工具未锁定版本、默认行为不依赖它们（DEC-024）
<(无)> → update → 新增「Testing & Gates」章节：运行态 Pester 用例必须用合成快照 fixture，禁止断言本机实时生成物；`-EnvCheckOverride` 仍需过滤 live 链接注入的 `wezterm-*` 动作；新增/修改用例须在干净 runner 通过；状态分支由 `Preview.Tests.ps1`「状态分支守卫」组覆盖；反面案例 DEC-045、DEC-047（BUG-005 / BUG-006）
