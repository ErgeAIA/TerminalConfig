---
title: 审计 P2 收尾（DEC-047）
type: handoff
project: TerminalConfig
updated: 2026-12-13
description: >
  实现设计审计 P2-6/7/8/9、winget 前置与 HEAD 提示；本机与干净 runner 模拟
  Pester 240/240，页面 295.1 KB，-Check 与 -Contrast 通过。
---

# 交接：审计 P2 收尾

## 背景

只读设计审计（`terminalconfig-preview-design-audit-2026-12-13.md`）的 P0 与 P1 已由
DEC-046 修复。本单只做剩余 P2 与「其他观察」两条：

- P2-6 390 首屏要有主行动
- P2-7 「非你的机器」不再绝对
- P2-8 动作卡去重
- P2-9 动作面板加「重新体检 / 重新生成本页」
- 其他观察 1：winget 前置
- 其他观察 2：页面可能落后于仓库（HEAD 提示）

不做 P2-5 的点击执行/本地服务/自定义协议；不改 `-Check` 稳定投影；不动信息架构与品牌色板。

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `tools/preview/preview.template.html` | 快照标识改为「生成时快照 · 数据来自生成者机器」+ 双覆盖说明；verdict 退出码后新增移动端 `.verdict-next`（桌面 `display:none`）；新增 `.next-action` / `.next-link` / `.winget-prereq` / `.actions-footer` 样式；`.action-cause` 改为 why 段内行内块 |
| `tools/preview/TerminalPreview.psm1` | 新增 `Get-PreviewWingetState`（本机命令检测，不联网）、`Format-PreviewWingetPrereqHtml`、`Format-PreviewVerdictNextHtml`、`Format-PreviewActionsFooterHtml`；`Get-PreviewSnapshot` 新增 `-WingetAvailableOverride`；动作卡删逐卡来源、原因并入 why、Manual 无命令说明并入原因；面板底部保留一次「来源：」并加重新体检/重新生成命令；页脚加 HEAD 提示；稳定投影不变 |
| `tools/env/tests/Preview.Tests.ps1` | 更新快照文案与 action-cause 结构断言；新增 DEC-047 六条用例；总数 **240** |
| `config-preview.html` | 重新生成（295.1 KB，stable `9fb6e3fcc527`） |
| `DESIGN.md` / `CHANGELOG.md` / `docs/.ai/*` / 本文件 | DEC-047、组件与布局说明、进度与更新日志 |

## 行为

- **P2-7 快照文案**：`生成时快照 · 数据来自生成者机器` +「这份数据在生成时采集，不检测
  打开者的终端；若你不是生成者，请以本机为准并重新生成。」删除「非你的机器」绝对断言。
  历史 CHANGELOG 条目仍保留旧措辞（只追加不删历史）。
- **P2-8 动作卡**：每卡四块——head（问题）/ why+cause（原因与影响）/ command / 查看工具说明；
  面板底部只有一条「来源：Invoke-EnvCheck.ps1 -Json → plan.Actions」。Manual 卡不再单列
  「无自动修复命令」note，该说明并入原因行。
- **P2-9 面板底部**：`powershell ... Invoke-EnvCheck.ps1`（重跑体检，powershell 回退）与
  `pwsh ... New-ConfigPreview.ps1`（重新生成），附仓库根 `Set-Location` 前提与「没有 pwsh
  时先用一键引导」。
- **winget 前置**：缺 winget 且平台为 Windows 时，动作面板顶部显示「应用安装程序」
  （App Installer）说明与 Microsoft Store 网页入口（`apps.microsoft.com/detail/9nblggh4nns1`，
  非 `ms-windows-store:` 深链）；有 winget / 非 Windows / exit 3 不显示。未加入 `deps.json`，
  不改变 21 项计数与退出码。
- **HEAD 提示**：页脚新增「本页生成于 `<sha>`；仓库可能已更新，重新生成以同步。」；
  HEAD 不进入稳定投影，`-Check` 语义不变。
- **P2-6 移动端下一步**：verdict 卡退出码之后新增 `.verdict-next`；有动作时主行动锚到
  `#actions-title`，健康态锚到 `#first-use`，失败态锚到失败面板；桌面隐藏。

## P2-6 的几何事实与待决

390×844 实测：

- 快照条 314.1–778.8，导航 778.8–827.3，verdict top **960.8**；
- 首屏可聚焦主行动是快照条第一步的 Bootstrap 复制按钮：top **553.5**、bottom **597.5**；
- verdict 内「下一步」主行动 top **1293.2**，仍在首屏下方。

原因：DEC-046 的两步首次使用条已占满首屏并把 verdict 推到 960.8。没有为把 verdict 拉进
首屏而压缩或折叠首次使用条，避免回退 DEC-046 的「两步始终可见」与挤压导航。审计 P2-6 的
验收「390×844 首屏存在可聚焦主行动，top < 844」由 Bootstrap 复制按钮满足；但「在 verdict
卡内」的那条入口不在首屏。两种可选布局留给 Owner：

1. **移动端把首次使用详情收进 `<details>`**：verdict 与下一步进入首屏；代价是首次使用的
   说明/第二步需要一次展开，回退 DEC-046 的部分决定。
2. **移动端把状态区移到快照条之前**：verdict 与下一步进入首屏；代价是归属声明落在结论
   之后，违反 DESIGN 的 Don't（来源必须在结论之前）。

## 验证（实际输出）

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1
OK: 已生成 ...\config-preview.html (295.1 KB)
  状态=生成时健康 · 体检退出码=0 · 待处理=0 · 对比度最低=夜灯 3.91:1 / 晨光 3.45:1

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check
OK: 页面与清单真源一致（295.1 KB · stable=9fb6e3fcc527）

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast
OK: 夜灯 40 组全部达标（最低 3.91:1）
OK: 晨光 40 组全部达标（最低 3.45:1）

$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 240, Failed: 0, Skipped: 0
PSScriptAnalyzer: clean
```

干净 runner 模拟：临时把 `deps.json` 的 oh-my-posh detect/verify target 改为不存在，跑完整
Pester 后按原字节恢复；`git diff` 为空，**240/240**。

Playwright（系统 Chrome，1440×900 / 390×844）实拍当前页与 `-EnvCheckOverride` 合成的
全新机器 / EnvCheck 失败 / exit 3 / 缺 winget 四态：

- 全部 `scrollWidth == clientWidth`，控制台 0 错误。
- 1440 当前页 verdict top 603.5，与改动前一致（桌面布局不变）。
- 390 首屏主行动 Bootstrap 复制按钮 top 553.5；verdict 下一步 top 1293.2。
- 全新态 10 张动作卡均为 4 块；动作面板「来源：」恰好 1 次。
- 缺 winget 态出现 `data-winget="missing"` 与 Microsoft Store 链接；有 winget 态不出现。
- 失败 / exit 3 无 all-clear、无 winget 提示。

截图（`docs/assets/preview/`）：

- `p2-current-night-{1440,390}.jpg`
- `p2-fresh-night-{1440,390}.jpg`
- `p2-failed-night-{1440,390}.jpg`
- `p2-unsupported-night-{1440,390}.jpg`
- `p2-winget-missing-night-{1440,390}.jpg`
- `p2-fresh-actions-night-1440.jpg`（展开逐项后的卡片）

## 未验证

- 干净 Windows Sandbox/VM 的 Bootstrap 全流程本机无法执行，未伪造。
- 非 Windows 实机生成未执行；exit 3 页由合成状态验证。
- GitHub Actions 未推送、未重跑。
- Owner 对 390「下一步」仍位于首屏下方的取舍与两种备选布局的确认。
- 页面全文中「非你的机器」仍会出现在历史 CHANGELOG 条目里（不是当前断言）。
