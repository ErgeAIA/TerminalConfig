---
title: 首屏首次使用路径与动作闭环（DEC-046）
type: handoff
project: TerminalConfig
updated: 2026-12-13
description: >
  实现设计审计 P0-1 与 P1-2/3/4/5：快照条两步首次使用、失败态面板、
  动作卡 why/入口、一键引导与复制全部命令；本机与干净 runner 模拟 Pester 234/234。
---

# 交接：首屏首次使用路径与动作闭环

## 背景

只读设计审计（`terminalconfig-preview-design-audit-2026-12-13.md`）判定页面
不能支撑零基础用户从零到可用：首屏是生成者的无条件「健康」，唯一「重新生成」
命令在无 pwsh 的新机不可执行；所有仓库脚本命令假设 CWD=仓库根目录；EnvCheck
失败/exit 3 时仍显示绿色「无需处理」；动作卡缺「为什么/影响」，PSFzf 的 Manual
卡没有命令；11 项修复要逐条复制。本单只做 P0-1 与 P1-2/3/4/5，不做 P2。

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `tools/preview/preview.template.html` | 快照条改为「生成者机器快照 + 首次使用（推荐）」两段，常显两步命令与 `Set-Location`；≤720px 单列、不折叠；verdict kicker 与数字标签加「生成时」限定；新增 guide-card / actions-bulk / actions-more / repo-prereq / failure 样式 |
| `tools/preview/TerminalPreview.psm1` | `Platform`/unsupported 判定；健康 verdict 限定；exit 1 区分自动/人工；动作卡 `Why` + 原因行；Manual 重新体检入口；一键引导 + 复制全部命令；失败面板；空健康明细原因；非 Windows 抑制 winget 安装动作；`{{REPO_SETLOCATION}}` |
| `tools/env/deps.json` | `psfzf` 增加 `repair: { "type": "deploy" }` |
| `tools/env/tests/Preview.Tests.ps1` | 更新快照条/窄屏/all-clear 结构断言；新增 DEC-046 八条用例，总数 **234** |
| `config-preview.html` | 重新生成（288.8 KB） |
| `DESIGN.md` / `CHANGELOG.md` / `docs/.ai/*` | DEC-046、组件与布局说明、进度与更新日志 |

## 行为

- 首屏：`powershell -NoProfile -File tools\Bootstrap.ps1` 是第一步，
  `pwsh -NoProfile -File tools\New-ConfigPreview.ps1` 是第二步；明确写
  「没有 pwsh 时，先用 powershell 跑 Bootstrap.ps1」。1440 与 390 首屏都可见。
- 健康态：`生成时快照 · 总体状态 / 生成时健康 / 生成者机器：全部就绪`，
  数字标签 `生成时正常`；不再输出无条件的「健康」。
- 动作面板：一键引导第一张卡 → 复制全部命令 → 默认折叠的「逐项处理」。
  Configure（WT 设置）卡从逐项列表移除，由一键引导覆盖。
- 动作卡：为什么（deps.json why[0]/summary）+ 原因（EnvCheck item.Detail）+
  命令 + 来源。PSFzf 缺失显示 Repair + `tools\Deploy.ps1`；Manual 固定给
  「重新体检」命令，不再有空命令卡。
- 失败态：EnvCheck 不可用、exit 3 或非 Windows 时，面板替换为失败面板，
  含错误、原因、`powershell`/`pwsh` 两条重跑体检命令、重新生成命令；
  不出现「无需处理」「没有需要你执行的修复动作」或 ✓。非 Windows/exit 3
  不输出 winget 安装动作。
- 仓库根前提：快照条、动作面板、重生成附录与工具章节统一说明，并提供
  可复制的 `Set-Location '<RepoRoot>'`；路径不同时替换。

## 验证（实际输出）

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1
OK: 已生成 ...\config-preview.html (288.8 KB)
  状态=生成时健康 · 体检退出码=0 · 待处理=0 · 对比度最低=夜灯 3.91:1 / 晨光 3.45:1

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check
OK: 页面与清单真源一致（288.8 KB · stable=451670f9cde0）

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast
OK: 夜灯 40 组全部达标（最低 3.91:1）
OK: 晨光 40 组全部达标（最低 3.45:1）

$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 234, Failed: 0, Skipped: 0
PSScriptAnalyzer: clean
```

干净 runner 模拟：临时把 `deps.json` 中 oh-my-posh 的 detect/verify target 改为
不存在，跑完整 Pester 后按原文件 SHA256 恢复；`git diff` 为空，**234/234**。

Playwright（系统 Chrome，1440×900 / 390×844）实拍当前页与
`Get-PreviewSnapshot -EnvCheckOverride` 合成的全新机器 / EnvCheck 失败 /
exit 3 三态：

- 全部 `scrollWidth == clientWidth`，控制台 0 错误。
- 首屏两步命令均可见：1440 第一步 top 333.9、第二步 393.0；
  390 第一步 554.9、第二步 680.6。
- 全新机器页一键引导标题 top 666.2、第一条命令 bottom 876.7；
  逐项 details 默认 `open=false`；10 张卡都有命令或入口；6 张 Install 卡
  都有 why 行；PSFzf 为 Repair + `tools\Deploy.ps1`。
- 失败/exit 3 面板无 all-clear、含重跑体检命令；状态区与工具区无
  `winget install`。
- 非仓库目录实测：直接跑 `tools\Invoke-EnvCheck.ps1` 退出码 64；
  先 `Set-Location '<RepoRoot>'` 再跑退出码 0。

截图（`docs/assets/preview/`）：

- `first-use-current-night-{1440,390}.jpg`
- `first-use-fresh-night-{1440,390}.jpg`
- `first-use-failed-night-{1440,390}.jpg`
- `first-use-unsupported-night-{1440,390}.jpg`
- `first-use-fresh-actions-1440.jpg`（展开逐项后的卡片）

## 未验证

- 干净 Windows Sandbox/VM 的 Bootstrap 全流程本机无法执行，未伪造；可复核步骤：
  在只有 Windows PowerShell 5.1 的环境按页面首屏两步执行，确认 Bootstrap 先装
  PowerShell 7、再装依赖/建链接/写 WT 设置，最后用第二步重新生成。
- 非 Windows 实机生成未执行；exit 3 页由合成状态验证。
- GitHub Actions 未推送、未重跑。
- 页面全文中 `winget install` 仍会出现在变更日志与速查帮助文本（历史/帮助内容，
  不是可执行动作）；状态区与工具区已清零。
