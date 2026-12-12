---
title: 终端优化 Phase 3 收口：erge 速查升级 + 拆分 help.json
type: handoff
project: TerminalConfig
updated: 2026-12-12
description: >
  Phase 3 已落地：修复 erge 关键词过滤报错，新增 erge list，help 组拆到 help.json。
  本文件只写读不到的部分：拆分后的数据流、校验器取舍、实测输出与待确认项。
---

# 交接：终端优化 Phase 3（erge 速查 + help.json）

决策摘要见 `docs/.ai/decision-log.md` 的 `DEC-021`，进度摘要见 `docs/.ai/project-progress.md` 的 2026-12-12 Phase 3 条目，勿复述。

## 本次改动的文件

- 新增 `tools/profile/help.json`：12 个 help 组（原 11 组 + 新增 `help.update`），75 + 4 + 7 = 条目的完整真源。
- 改 `tools/profile/groups.json`：删除 11 个 help 组，剩 18 个非 help 组。
- 改 `PowerShell/Modules/TerminalConfig.Groups/TerminalConfig.Groups.psm1`：
  - 新增 `Get-ProfileManifest -ManifestPath -HelpPath`（合并两份 groups，返回统一 manifest）。
  - `Test-GroupManifest` 新增 `-HelpPath`；逐文件校验 schema，组 id 跨文件唯一；`help.update` 豁免命令重复检查。
- 改 `PowerShell/Modules/TerminalConfig.Profile/TerminalConfig.Profile.psm1`：
  - `Get-ErgeManifest` 改用 `Get-ProfileManifest` 合并。
  - 新增 `Select-ErgeHelpEntries`（纯函数，已导出）与内部渲染函数 `Write-ErgeHelpRows` / `Write-ErgeHelpCategories`。
  - `Show-ErgeHelp` 改为位置关键词 + `-List`；无参底部固定提示行。
- 改 `PowerShell/Modules/TerminalConfig.Profile/TerminalConfig.Profile.psd1`：导出 `Select-ErgeHelpEntries`，描述补 help.json。
- 改 `tools/profile/Test-GroupManifest.ps1`：新增 `-HelpPath`，输出 18/12/30 计数。
- 改 `tools/profile/New-ProfileArtifact.ps1`：新增 `-HelpPath`，计划改用合并 manifest，help.json 进入 PowerShell 产物指纹。
- 改 `tools/env/tests/ProfileGroups.Tests.ps1`：合并 manifest 加载 + 11 个新用例（含严格 JSON 门禁）。
- 复核修正：`groups.json` 拆分后末尾残留逗号（`ConvertFrom-Json` 容忍、node/python 拒绝），已最小删除；新增门禁用 `System.Text.Json.JsonDocument` 默认严格模式分别解析两份清单。
- `tools/New-ConfigPreview.ps1` 未改（已复核）：它只读 groups.json 渲染键位/别名/函数/主题，help 组本就不参与。

## 数据流（拆分后）

```
tools/profile/groups.json (18) ─┐
                                ├─ Get-ProfileManifest ─→ manifest.groups (30)
tools/profile/help.json   (12) ─┘        │
                                         ├─ Get-ProfilePlan ─→ 加载器 / profile 状态 / bash 生成物
                                         └─ Show-ErgeHelp ─→ erge 输出（帮助）
profile.local.json ── disabled/enabled ──┘
```

关键点：`enabled/loaded/skipped` 与 `requires` 判定完全没变；help 组仍是 stage 8、无副作用。开窗静态产物不读 JSON，启动路径不受影响。

## 校验器取舍（易踩坑）

- 原规则「help[].command 全局不得重复」与任务要求冲突：`pnpm self-update` 同时出现在 `help.pnpm` 与 `help.update`。
- 现规则：命令查重按**单个文件**作用域；`help.update` 组整体跳过查重（它是跨分类聚合入口）。组 id 仍跨文件唯一。
- 若后续新增聚合组，记得把组 id 加入豁免，或把聚合关系改成显式字段（当前为最小实现）。

## 实测输出（原始，已去 ANSI）

```
$ pwsh -NoProfile -File tools\profile\Test-GroupManifest.ps1
OK manifest=...\tools\profile\groups.json groups=18 help=...\tools\profile\help.json helpGroups=12 total=30
exit=0

$ node -e "const fs=require('fs'); for (const f of ['tools/profile/groups.json','tools/profile/help.json']) { JSON.parse(fs.readFileSync(f,'utf8')); console.log('JSON OK: '+f); }"
JSON OK: tools/profile/groups.json
JSON OK: tools/profile/help.json

$ pwsh -NoProfile -File tools\env\tests\Invoke-Tests.ps1 -Lint
Tests Passed: 88, Failed: 0, Skipped: 0
PSScriptAnalyzer: clean

$ pwsh -NoProfile -File tools\profile\New-ProfileArtifact.ps1 -Check
OK 生成物与真源一致

$ pwsh -NoProfile -File tools\Measure-Startup.ps1
10 轮：p50=587.5 ms  p95=779.8 ms
```

profile 独立子进程 10 轮（同 Phase 2 方法）：p50 **718.1ms**、p95 790.4ms（Phase 2 实测 755ms）。
加载后 `Get-Module TerminalConfig.*` 为空、`erge` 为 Function stub；产物 `fresh=True`，头部含 help.json，正文无 help 内容。

行为抽查：

```
erge pnpm        → 2 个分类（help.pnpm 21 条；help.update 因 pnpm self-update 条目命中）
erge update      → 2 个分类（help.pnpm 中 desc 含 update 的 3 条；help.update 7 条）
erge 显存        → help.syscheck 的 nvidia-smi 1 条（仅 desc 命中）
erge zzz         → 没有匹配「zzz」的条目 + 可用分类列表
erge list        → 9 个已启用分类（12 - 3 个 disabled），含 id/title/条数
erge profile list→ 分组管理状态表（路由未变）
```

## 已拍板（协调员答复）

1. **help.json 组数**：按 12 组验收（11 个拆分前存量 + 新增 `help.update`）。
2. **关键词命中面**：`erge pnpm` 额外带出 help.update 的 `pnpm self-update` 符合任务单（要求匹配 desc），保留。

## 未验证 / 待确认

1. `erge pnpm`/`update` 的中文对齐在真实终端宽度下的观感，未在交互窗口验证。
2. 既有数据小瑕疵（本次未改）：`help.files` 的 `mkdir Ŀ¼` 是历史乱码（应为「目录」）；任务只要求不改已修的 `pnpm up -g` 条目，故留待确认。

## 恢复方式

- 完全回退：`git revert` 本阶段提交；`profile.local.json` 未入库、未被本次改动。
- 仅回退帮助拆分：把 `help.json` 的 groups 并回 groups.json，并还原 `Get-ErgeManifest` / 生成器的两文件合并；`Show-ErgeHelp` 的过滤逻辑可独立保留。
- 启动产物会在模块 mtime 变化后自动重建，无需手工删除。