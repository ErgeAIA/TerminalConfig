---
title: 测试纪律约定与状态分支守卫
type: handoff
project: TerminalConfig
updated: 2026-12-13
description: >
  AGENTS.md 新增 Testing & Gates 硬约定；Preview.Tests.ps1 新增三种合成状态的
  守卫用例；本机与干净 runner 模拟各 243/243。
---

# 交接：测试纪律约定与状态分支守卫（DEC-049）

## 背景

DEC-045（BUG-005）与 DEC-047（BUG-006）两次 CI 红同源：用例把「本机健康态」写进
断言，干净 runner 缺依赖或缺 live 链接时分支出走，被断言的文案/结构不存在。本单把该
纪律固化进 AGENTS.md，并在 Preview 测试里加守卫组。

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `AGENTS.md` | 新增 `## Testing & Gates` 章节（硬约定 + 反面案例） |
| `tools/env/tests/Preview.Tests.ps1` | 新增 `状态分支守卫（测试纪律：只用合成状态）` Describe 共 3 条；用例总数 240 → 243 |
| `docs/.ai/agents-changelog.md` | 追加本次 AGENTS.md 变更记录，`updated` → 2026-12-13 |
| `docs/.ai/decision-log.md` | 新增 DEC-049 |
| `docs/.ai/project-progress.md` | 新增本次进度 |
| `docs/handoff/` | 本文件 |

### AGENTS.md 的硬约定

任何涉及运行状态的 Pester 用例必须使用合成快照 fixture（`Get-PreviewSnapshot
-EnvCheckOverride` 或显式构造的状态对象），禁止直接断言本机实时生成物；新增/修改的
用例必须能在干净 runner（缺依赖、无引擎、非 Windows、无 live 链接）通过。并写明：
`-EnvCheckOverride` 仍会按 live 链接注入 `wezterm-*` 动作，期望零动作/健康态时须过滤；
反面案例 DEC-045、DEC-047（BUG-005 / BUG-006）。

### 守卫组（3 条）

1. **全新机器（必装全缺失）**：首屏快照条含 Bootstrap + pwsh 两步；动作卡 > 0 且每张
   有非空命令或明确入口；无 all-clear；verdict-next 指向 actions。
2. **EnvCheck 失败**：`data-env-state="unknown"`；无「无需处理 / 生成时无需处理 /
   没有需要你执行的修复动作」；给出 powershell + pwsh 重跑入口；Verdict「未检测」。
3. **exit 3**：`data-env-state="unsupported"`；「仅支持 Windows 10/11」；无
   `winget install`、无 `data-winget="missing"`、无 all-clear；给出重跑入口；
   Verdict「环境不支持」。

守卫 fixture 只用合成 EnvCheck：固定 `-WingetAvailableOverride $true`、过滤
`wezterm-*` 注入动作，不读本机 EnvCheck / live 链接 / winget 存在性。

## 验证（实际输出）

```text
$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 243, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean

# 干净 runner 模拟（deps oh-my-posh detect/verify target 改不存在，按 SHA256 恢复、git diff 空）
Tests Passed: 243, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check
OK: 页面与清单真源一致（295.1 KB · stable=9fb6e3fcc527）

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast
OK: 夜灯 40 组全部达标（最低 3.91:1）
OK: 晨光 40 组全部达标（最低 3.45:1）
```

新增用例：

- `守卫 · 全新机器：首屏含 Bootstrap、动作卡命令非空、无 all-clear`
- `守卫 · EnvCheck 失败：失败面板无「无需处理」且给出重跑入口`
- `守卫 · exit 3：声明环境不支持，不输出 winget 安装与 all-clear`

## 未验证

- GitHub Actions 未重跑，需推送后确认（预期 243 passed / 3 skipped）。
- 未改页面行为、文案、模板与生成器；`-Check` 稳定哈希不变 `9fb6e3fcc527`。

## 下一步

1. 主会话 review 本 commit 后推送，观察 CI 转绿。
2. 后续新增状态分支时，先在守卫组补一条合成态用例，再改模板/渲染。
