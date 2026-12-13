---
title: 修复 CI 干净 runner 的 P3 状态依赖断言（DEC-045）
type: handoff
project: TerminalConfig
updated: 2026-12-13
description: >
  CI run 49071001579 唯一失败用例改为结构不变量与三态合成覆盖；
  本机 226/226、模拟缺依赖 226/226、PSScriptAnalyzer clean，本地提交未推送。
---

# 交接：修复 CI 干净 runner 的 P3 状态依赖断言

## 背景

推送 `8d50d48` 后 GitHub Actions run 49071001579 失败：Pester 222 passed /
1 failed / 3 skipped，唯一失败为 `tools/env/tests/Preview.Tests.ps1:1076`：

```text
at $script:Html | Should -Match '没有需要你执行的修复动作。</p><p class="note">'
```

该文案只在「无必装修复动作」的 all-clear 分支渲染。干净 runner 缺依赖时
`Actions.Count > 0`，页面走动作卡分支，字面量不存在；本机恰好无必修动作才通过。
与 DEC-038 / BUG-004 同属本机环境假设。

## 改动

只改测试，未改页面行为、文案、模板与生成器。

| 位置 | 改动 |
| ---- | ---- |
| `Preview.Tests.ps1` | 用例改为「处理卡片不嵌套非法 p，all-clear 的正文与 note 并列」 |
| `Preview.Tests.ps1` | 新增 `Get-ActionsPanel`，从整页提取「需要你处理」面板 |
| `Preview.Tests.ps1` | 结构不变量：`<p …>` 闭合前不得再出现 `<p`，真实页面与合成快照都断言 |
| `Preview.Tests.ps1` | 合成三态：无动作 + 有可选（正文与 note 并列）、无动作 + 无可选（不补 note）、有动作（无全清文案、动作卡正文不嵌套） |
| `docs/.ai/*`、`CHANGELOG.md` | DEC-045、BUG-005、进度与更新日志 |

真实页面按当前健康状态进入 all-clear 或动作分支，两条分支都保留具体文案与结构断言，
没有放宽成「包含 class=note」这类恒真条件。

## 复现与验证

干净条件模拟：临时把 `tools/env/deps.json` 中 oh-my-posh 的 detect/verify
`target` 改为 `oh-my-posh-clean-runner-missing`，跑完整 Pester 后按原文件 SHA256
恢复；`git diff -- tools/env/deps.json` 为空。

```text
# 健康态
Tests Passed: 226, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean

# 模拟干净态（oh-my-posh 缺失）
Actions=1 ids=oh-my-posh
PanelBranch=actions NestedP=0
Tests Passed: 226, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0

# 健康态探针
Actions=0 OptionalMissing=1
PanelBranch=all-clear NestedP=0
```

门禁：

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check
OK: 页面与清单真源一致（282.8 KB · stable=41ef8644c11a）

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast
OK: 夜灯 40 组全部达标（最低 3.91:1）
OK: 晨光 40 组全部达标（最低 3.45:1）
```

## 未验证

- GitHub Actions 未重跑；需推送后确认 run 转绿。
- 模拟通过修改清单 target 触发缺依赖，不是完整卸载 oh-my-posh；但该入口与
  EnvCheck 实际使用的 `Get-Command` 检测路径一致，且真实页面已走动作分支断言。
- 页面行为、文案与生成器零改动，本次无视觉验收项。
