---
title: 修复 P2 批次引入的 CI 红（verdict-next 健康态断言）
type: handoff
project: TerminalConfig
updated: 2026-12-13
description: >
  修复 CI run 49080114598 唯一失败用例；只改测试，把健康态 fixture 改为
  合成「无动作」快照，本机与两种干净模拟均 240/240。
---

# 交接：修复 P2 批次引入的 CI 红

## 背景

推送 `9bd5077`（DEC-047）后 GitHub Actions run 49080114598 失败：
「环境模块测试与干净运行冒烟」→「运行 Pester 与 PSScriptAnalyzer」，
236 passed / 1 failed / 3 skipped。唯一失败：

```text
[-] verdict 内有移动端「下一步」主行动，桌面隐藏
at $healthyVerdict | Should -Match 'class="verdict-next" data-verdict-next="first-use"'
tools\env\tests\Preview.Tests.ps1:1419
```

本机 240/240，干净 runner 才失败。与 DEC-045 / BUG-004 同类：用例把本机运行时状态当期望值。

## 根因

`Get-PreviewSnapshot` 的 `-EnvCheckOverride` 只替换 EnvCheck 结果，不替换 live 链接检测。
`Get-PreviewLinkState` 读 `$env:USERPROFILE\.config\wezterm\{config,events}`；缺失时快照在
`$actions` 尾部注入一条 `wezterm-links` Repair 动作（`TerminalPreview.psm1:1462-1473`）。

- 本机：WezTerm 链接就位 → 动作数 0 → `Format-PreviewVerdictNextHtml` 走 `first-use`。
- 干净 runner：无链接 → 动作数 1 → 判定走 `actions` → 断言 `first-use` 失败。

同文件另有两处早已显式规避该注入（`-notlike 'wezterm-*'` / 按 id 取 fzf），本用例漏了。

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `tools/env/tests/Preview.Tests.ps1` | 健康态 fixture 在 `Get-PreviewSnapshot` 后显式 `$healthy.Actions = @()`（沿用 `New-FakeSnapshot` 清空手法），锁定「无动作的健康态」分支；加注释说明 wezterm 注入 |
| `docs/.ai/decision-log.md` | 新增 DEC-048 |
| `docs/.ai/debug-log.md` | 新增 BUG-006 |
| `docs/.ai/project-progress.md` | 新增本次进度 |
| `docs/handoff/` | 本文件 |

未动 `tools/preview/preview.template.html`、`tools/preview/TerminalPreview.psm1`、页面文案与
生成器；动作分支仍由 `New-FakeEnvItems -AllMissing` 覆盖（动作 > 0）；断言仍是精确的
`data-verdict-next` 值与文案，未放宽为恒真。

## 干净 runner 模拟方法（本次踩到的坑）

- DEC-045 法（临时改 `deps.json` 的 oh-my-posh detect/verify target 为不存在）**不会**触发
  这条链接注入路径，因此不能单独用来复现本 bug。
- 本次用 `$env:USERPROFILE` 指向不存在目录（`Get-PreviewLinkState` 在调用期读取），
  不改任何 live 文件即可隐藏 `.bashrc` / `.bash_profile` / wezterm 链接检测。

## 验证（实际输出）

```text
$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 240, Failed: 0, Skipped: 0
PSScriptAnalyzer: clean

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check
OK: 页面与清单真源一致（295.1 KB · stable=9fb6e3fcc527）

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast
OK: 夜灯 40 组全部达标（最低 3.91:1）
OK: 晨光 40 组全部达标（最低 3.45:1）

# 干净 profile 模拟（USERPROFILE 指向不存在目录）跑 Preview.Tests.ps1
RESULT Passed=102 Failed=0 Skipped=0

# DEC-045 法（deps oh-my-posh target 改不存在，跑后按 SHA256 恢复、git diff 空）
Tests Passed: 240, Failed: 0, Skipped: 0
PSScriptAnalyzer: clean
```

修复前探针（同一 clean-profile 条件）：`Actions=[wezterm-links] count=1
data-verdict-next=actions`；修复后：`Actions=[] count=0 data-verdict-next=first-use`。

## 未验证

- GitHub Actions 未重跑，需推送后确认。
- 已逐条排查所有 `Get-PreviewSnapshot` 调用点，无第二处同类状态依赖；CI 侧 236 条非本条
  用例已通过。

## 下一步

1. Owner / 主会话推送本提交后，观察 run 转绿（预期 240 passed / 3 skipped）。
2. 若仍需更强的干净环境证据，可在 Windows Sandbox 中按 README 清单跑一次全流程。
