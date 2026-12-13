---
title: 分享版隐藏脏标记与体积上限 320 KiB
type: handoff
project: TerminalConfig
updated: 2026-12-13
description: >
  -Share 页面不再显示工作区未提交状态；页面体积上限提高到 320 KiB；
  重新生成页面与截图，Pester 255/255，本地提交不推送。
---

# 交接：分享版隐藏脏标记与体积上限 320 KiB（DEC-056）

## 背景

Owner 在推送前要求两处收尾：分享版页面不显示生成者工作区的未提交状态；页面体积上限从 300 KB 提高到 320 KiB，为后续内容留余量。

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `tools/preview/TerminalPreview.psm1` | `Format-PreviewHtml` 的 `{{DIRTY}}` 与 `Format-PreviewFooterHtml` 在 `ShareMode` 下输出「分享版」；`tc-snapshot.git.dirty` 在分享版记为 `null`；`Test-PreviewPage` 上限改 `320KB`，文案改「超过 320 KB 上限」 |
| `tools/env/tests/Preview.Tests.ps1` | 页面大小用例改为 320 KB；新增「分享版隐藏工作区脏标记，本机版仍显示未提交数量」（强制 Dirty=3，校验可见文本与内嵌 JSON）；总数 254 → 255 |
| `.github/workflows/ci.yml` | 失败提示补「或超过 320 KB」 |
| `docs/design/config-preview-dashboard.md` / `DESIGN.md` | 性能行改 ≤320KB；Share mode 段写明 320 KiB 门禁与脏标记口径 |
| `config-preview.html` | `-Share` 重新生成（307,505 bytes · stable `e3c5192bd25f`） |
| `docs/assets/preview/*.jpg` | 重拍受 stamp 文案影响的当前页/合成态图 |

## 门禁（实际输出）

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Share
OK: 已生成 ...config-preview.html (300.3 KB · 分享版（已脱敏）)

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check -Share
OK: 页面与清单真源一致（300.3 KB · stable=e3c5192bd25f）

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast
OK: 夜灯 40 组全部达标（最低 3.91:1）
OK: 晨光 40 组全部达标（最低 3.45:1）

$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 255, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean
```

干净 runner 模拟（`deps.json` 的 oh-my-posh detect/verify target 改不存在，跑完按字节恢复、SHA256 一致）：**254 passed / 0 failed / 1 skipped**，跳过项为「提示符预览不含用户名@主机名（引擎可用时）」。

## 体积

```text
页面：307,505 bytes = 300.3 KiB（脚本报告 300.3 KB）
上限：320 KiB = 327,680 bytes
余量：20,175 bytes
分享版 grep：处未提交 0；· 分享版 3；"dirty":null 1
```

## 未验证与后续

- Owner 对 stamp「分享版」文案与截图的观感验收。
- GitHub Actions 未重跑（本轮本地提交、不推送）。
- `docs/release/v0.1.0-checklist.md` 的历史体积数字已把上限口径改为 320 KB，实际测量仍为当时的 297.3 KB；未重测发版清单。
