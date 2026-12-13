---
title: 无上下文设计评审 P1 + P2 九项修复（DEC-043）
type: handoff
project: TerminalConfig
updated: 2026-12-13
description: >
  item 50 评审的 P1 与 P2 全部修复：速查行只闪 .qcopy；焦点环内收、
  44px 触控、accent 选中态、复制名称、元数据字号、head 元信息、中性必装 pill、
  卡片收尾、手机来源区折叠；Pester 214/214，本地提交未推送。
---

# 交接：无上下文设计评审 P1 + P2 修复

## 背景

`config-preview.html` 经一次无上下文设计评审（item 50，报告在评论附件），结论
needs work、无 P0，列 P1 1 项、P2 9 项、P3 若干。本轮只修 P1 与 P2，P3 未动；
评审实测的 copy-lint 0 FAIL、perf 0 FAIL、正文对比度 ≥4.8:1 均未退化。

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `preview.template.html` | P1：`flash()` 对 `.qrow` 只改行内 `.qcopy`，原文本存 `target._old`，1.3 s 还原；复制与 live region 不变 |
| `preview.template.html` | 焦点环：tool/appendix summary、`.qrow`、`.jump a` 改 `outline-offset:-4px`；其他控件保留 +3px |
| `preview.template.html` | ≤720px：主题切换/复制/筛选/pill/返回当前/速查行 44px；≤430px 眉标链接 `padding-block:12px;margin-block:-12px`（实测 44.6px） |
| `preview.template.html` | `.filter.active` 改 accent；`.qrow:hover` 改 8% accent；`--info` 只留给 `.pill-info` |
| `preview.template.html` | 元数据：qmeta/group-row code/link code/runtime path/contrast-head/footer code 11.5px；swatch rgb/wezrow code 11px；qtitle 13px |
| `preview.template.html` | head：description、OG（1200×630 image）、twitter:card、data-URI favicon、两组 theme-color |
| `preview.template.html` | 新增 `.pill-neutral`；tool 摘要「必装」由 amber 改中性 |
| `preview.template.html` | `.status-grid/.config-grid/.changes-grid` 加 `align-items:start` |
| `preview.template.html` | ≤720px：stamp 折叠为 `.stamp-details`（44px summary「生成 HH:mm · HEAD …」）；snapshot 命令收进 `.snapshot-more`（「重新生成」44px）；`.snapshot-inner` 双列 grid，整条 58px；移动端压缩 hero/section/verdict 间距 |
| `preview.template.html` | JS：`setThemeCommand()` 同步 `#themeCmdCopy` 的 aria-label；`syncCompactDetails()` 在断点变化时展开/折叠两个 details |
| `TerminalPreview.psm1` | 所有生成侧 `.copy` 补 `aria-label="复制命令：<命令>"`；21 个 tool 速查行补 `工具：<名称>，点击复制安装命令`；必装 class 改 `pill-neutral`；新增 `{{GENERATED_CLOCK}}`、`{{THEME_COLOR_DARK/LIGHT}}` |
| `Preview.Tests.ps1` | 新增 P1 回归 1 条 + P2 结构 6 条；品牌小字档选择器 13→15；总数 207→214 |
| `DESIGN.md` | Layout / Elevation / Status pills / Command rows / Search+filter / Tool blocks / Generation stamp / Snapshot attribution / Head metadata / Do 同步 |
| `config-preview.html` | 重新生成（278.2 KB，stable `a8bf2790ed5f`） |
| `docs/assets/preview/` | 新截图 11 张 + `og-1200x630.jpg` |

## 关键实测

P1（1440 夜灯，点击首行）：

```text
before: outerHTML=369, height=40, children=4 (qtag/qtitle/qmeta/qcopy), qcopy=复制
during: outerHTML=370, height=40, children=4, qcopy=已复制, live=已复制：Ctrl+d, clipboard=Ctrl+d
after : outerHTML=369, height=40, children=4, qcopy=复制
```

期间 +1 字符仅来自「已复制」比「复制」多一个字；无属性/类名写回，结构不变。

焦点环：

```text
.tool-block>summary      focus-visible  outline 2px  offset -4px
.appendix-block>summary  focus-visible  outline 2px  offset -4px
#quickList .qrow         focus-visible  outline 2px  offset -4px
.jump a                  focus-visible  outline 2px  offset -4px
```

390×844 首屏（夜灯）：stamp summary 44px，snapshot-more summary 44px，flag 可见；
numbers top 674 / bottom 809；exit-line top 817 / bottom 841；`scrollWidth==clientWidth=390`。

390 点按高度：`.theme-btn` 44、`.copy` 44、`.filter` 44、`.theme-pill` 44、
`.theme-reset` 44、`.qrow` 44、`.eyebrow a` 44.6（桌面不变）。

复制名称：124 个 `.copy` 全部有 `aria-label="复制命令：…"`；空 `data-copy` 0；
可聚焦名称恰为「复制」的重复项 0；21 个 tool 行全部带 `工具：…`。

断点：1440 / 1024 / 820 / 768 / 390 / 320 均 `scrollWidth==clientWidth`，控制台 0 错误。

## 门禁原始输出

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1
OK: 已生成 D:\Workspace\Code\TerminalConfig\config-preview.html (278.2 KB)
  状态=健康 · 体检退出码=0 · 待处理=0 · 对比度最低=夜灯 3.91:1 / 晨光 3.45:1

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check
OK: 页面与清单真源一致（278.2 KB · stable=a8bf2790ed5f）

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast
OK: 夜灯 40 组全部达标（最低 3.91:1）
OK: 晨光 40 组全部达标（最低 3.45:1）

$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 214, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean
```

## 截图

- 首屏：`review-p2-firstscreen-night-1440.jpg`、`review-p2-firstscreen-dawn-1440.jpg`、`review-p2-firstscreen-night-390.jpg`
- 焦点：`review-p2-focus-tool-night-1440.jpg`、`review-p2-focus-appendix-night-1440.jpg`、`review-p2-focus-qrow-night-1440.jpg`、`review-p2-focus-nav-night-1440.jpg`
- 筛选：`review-p2-filter-dark-1440.jpg`、`review-p2-filter-light-1440.jpg`
- 必装 pill：`review-p2-pill-dark-1440.jpg`、`review-p2-pill-light-1440.jpg`
- OG：`og-1200x630.jpg`（1200×630，首屏快照）

## 停止条件与取舍

- 页面 278.2 KB < 300 KB；对比度门禁未退化；`-Check` 稳定。
- P2-9 首选「flag 留在 verdict 之前 + 仅移动端压缩间距」，没有把快照条移到 verdict 之后：
  来源声明必须先于结论，否则首屏数字会被误读。代价是 390×844 下退出码距底边仅 3px，
  不同字体回退可能重新挤出首屏；若 Owner 更在意留白，可回退移动端间距压缩并接受
  「退出码在首屏下边缘」，或改选「快照条移到 verdict 之后」。
- P2-6 og:image 指向 `https://raw.githubusercontent.com/ErgeAIA/TerminalConfig/main/docs/assets/preview/og-1200x630.jpg`；
  本轮不推送，所以首次推送前该 URL 不可达，推送后即生效。

## 未处理

- P3 清单（导航偏 4px、p 嵌套、aria-current、断字等）未动。
- Owner 对移动端密度、中性必装 pill、两个新折叠入口的观感验收未做。
- 本地提交，不推送；GitHub Actions 未运行。
