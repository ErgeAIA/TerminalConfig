---
title: 首屏三步重排与分享版脱敏
type: handoff
project: TerminalConfig
updated: 2026-12-13
description: >
  首屏「首次使用」改为只读检测 → 安装/修复 → 生成本页三步，去掉生成者路径；
  仓库提交页改用 -Share 脱敏分享版，CI 校验 -Check -Share；Pester 254/254。
---

# 交接：首屏三步重排与分享版脱敏（DEC-054 / DEC-055）

## 背景

Owner 指出三件事：README 开篇术语堆叠、首屏第一步应是只读检测而不是直接安装、首屏渲染了生成者磁盘路径。随后追加要求：仓库提交的 `config-preview.html` 不得含开发机身份信息。

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `tools/preview/preview.template.html` | 首屏标题「首次使用 · 三步走」；`cd <你的克隆目录>` 占位行（无复制）；三个 `.term-step`（命令 + 12px 预期结果）；「复制全部」三条实际命令 + 先 cd 提示；新增 `.term-head-actions/.term-hint/.term-cd/.term-step/.term-result/.repo-hint`，≤720px 结果行左对齐 12px |
| `tools/preview/TerminalPreview.psm1` | `Get-PreviewRepoRootCommand` 固定返回 `cd <你的克隆目录>`；动作面板/页脚去掉 `Set-Location` 与复制；`Format-PreviewBulkCopyHtml` 只复制实际命令；`Get-PreviewSnapshot/Get-PreviewStableProjection/Test-PreviewPage` 支持 `-Share`；新增身份值深拷贝替换与泄漏扫描；稳定投影新增 `shareMode`；修复空 EnvItems 的 AutomationNull 边界 |
| `tools/New-ConfigPreview.ps1` | 新增 `-Share`，生成与 `-Check` 透传；输出标注「分享版（已脱敏）」 |
| `.github/workflows/ci.yml` | 配置总览页门禁改为 `-Check -Share` |
| `tools/env/tests/Preview.Tests.ps1` | 首屏三步结构/顺序/占位行/复制全部用例重写；新增分享版 Describe 5 条；总数 248 → 254 |
| `config-preview.html` | 用 `-Share` 重新生成（307,185 bytes · stable `e3c5192bd25f`） |
| `README.md` / `DESIGN.md` / `CHANGELOG.md` / `docs/release/v0.1.0.md` | 开篇改写、三步口径、分享模式与维护规则、发版措辞同步 |
| `docs/assets/preview/*.jpg` | 用分享版页面与合成态重拍 README 首屏、og、dashboard、first-use、p2、review、layout-snapshot 等 |

## 分享模式口径

```text
仓库绝对路径        → <repo>
C:\Users\<用户名>   → C:\Users\<user>
用户名              → <user>
主机名              → <host>
```

替换在数据层完成，覆盖可见文本、`tc-stable`、`tc-snapshot` 与提示符预览。默认不带 `-Share` 仍生成含真实路径的本机版。

## 门禁（实际输出）

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Share
OK: 已生成 ...config-preview.html (300 KB · 分享版（已脱敏）)
  状态=生成时健康 · 体检退出码=0 · 待处理=0 · 对比度最低=夜灯 3.91:1 / 晨光 3.45:1

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check -Share
OK: 页面与清单真源一致（300 KB · stable=e3c5192bd25f）

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast
OK: 夜灯 40 组全部达标（最低 3.91:1）
OK: 晨光 40 组全部达标（最低 3.45:1）

$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 254, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean
```

PS 5.1 实测：`powershell -NoProfile -File tools\Invoke-EnvCheck.ps1` 可运行，输出 21 项检测（本机 exit 1，有必装项待处理），因此步骤 1 保留 `pwsh` 并在注释给出 5.1 回退。

分享版身份值 grep（对本机真实值）：

```text
C:\Users\GigaByte               0
D:\Workspace\Code\TerminalConfig 0
MELI55A                         0
GigaByte                        0
用户名@主机名                    0
<repo> / <user> / <host>        18 / 11 / 3
```

## 布局实测（Playwright，分享版页面）

```text
scrollWidth == clientWidth：1440/1024/820/768/390/320 全部成立
面板宽（=内容列宽）：1440 1132 / 1024 976 / 820 772 / 768 720 / 390 358 / 320 288
面板高：1440/1024 284.5 / 820 284.5 / 768 302.5 / 390 501.8 / 320 535.8
1024 面板底边 548.3px，三步在 900 高首屏内完整可见
三条命令 code.scrollWidth == code.clientWidth 全部成立
复制全部 aria-live：三条实际命令按顺序、无占位符与注释
控制台错误：0
```

## 未验证与后续

- Owner 对三步文案、预期结果行与移动端表现的验收。
- GitHub Actions 未重跑（本轮本地提交、不推送）；干净 runner 的分享版 `-Check -Share` 只由本地模拟覆盖。
- >1600px 超宽屏与 125%/150% 缩放未复测。
- 页面仅剩 15 bytes 余量（307,185 / 307,200），后续新增 CHANGELOG 条目需同时压缩或调整体积门禁。
