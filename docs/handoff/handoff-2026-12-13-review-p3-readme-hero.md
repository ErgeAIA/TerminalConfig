---
title: 无上下文评审 P3 十二项收尾 + README 首屏图（DEC-044）
type: handoff
project: TerminalConfig
updated: 2026-12-13
description: >
  item 50 遗留的 P3 全部处理：导航对齐、折叠文案、非法 p、hover/按压、嵌套滚动、
  aria-current、眉标折行、快照断字、移动导航入口、搜索框边界、.flash、措辞；
  README 新增夜灯首屏图并重拍旧图；Pester 226/226，本地提交未推送。
---

# 交接：P3 十二项收尾 + README 首屏图

## 背景

`config-preview.html` 的 P1/P2 已由 DEC-043 修复并在 `b58ab35` 上线；本轮处理
item 50 评审遗留的 P3 清单 12 项，同时按 Owner 要求给 README 补一张当前界面首屏图、
重拍 `docs/assets/preview/` 下过期的夜灯/晨光首屏图。未动 IA、文案语义（仅第 12 项
「判决」→「结论」）、品牌色板与 h1/h2 字重。

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `preview.template.html` | P3-1 `.jump-inner` 24px / ≤720px 16px，与内容列同边 |
| `preview.template.html` | P3-2 `.when-closed` / `.when-open` 随 `.health-ok[open]` 切换 |
| `TerminalPreview.psm1` | P3-3 all-clear 的 `<p>…</p>` 与 `<p class="note">` 改为兄弟节点 |
| `preview.template.html` | P3-4 折叠行 4% text 背景 hover + 150ms；五类控件 `:active` 下移 1px |
| `preview.template.html` | P3-5 ≤720px 解除 `#quickList`/`.group-list` `max-height`，桌面加吸顶 `.quick-more` |
| `preview.template.html` | P3-6 观察器同步 `aria-current="location"` 并清理其余项 |
| `preview.template.html` | P3-7 ≤720px 眉标 `align-items:flex-start` + `vertical-align:top`，圆点 `margin-top:2px` |
| `preview.template.html` | P3-8 `.snapshot-inner` `flex-wrap:wrap`，`.snapshot-copy` `flex:1 1 280px` |
| `preview.template.html` | P3-9 ≤720px 导航有溢出时右缘渐隐 + 44px `#jumpMore` 箭头，末端自隐 |
| `TerminalPreview.psm1` | P3-10 新增 `--control-line`（夜灯 `#706960` / 晨光 `#89857F`），仅 `.search-wrap` 使用 |
| `preview.template.html` | P3-11 `prompt-flash` 200ms 外环动画，reduced-motion 关闭 |
| `preview.template.html` | P3-12 「先看判决…」→「先看结论…」 |
| `Preview.Tests.ps1` | 新增 P3 12 条；品牌小字档选择器 15→16；总数 214→226 |
| `README.md` | 简介 blockquote 后新增一行夜灯首屏图（alt 完整） |
| `docs/assets/preview/` | 重拍 `theme-night-1440.jpg`、`theme-dawn-1440.jpg`；新增 `theme-night-390.jpg`、`review-p3-night-{1024,820,768,320}.jpg` |
| `DESIGN.md` / `CHANGELOG.md` / `docs/.ai/*` | 令牌、Layout、Components、Do/Don't、DEC-044、进度同步 |

## 关键实测

内容左缘（1440 夜灯，`rect.left + paddingLeft`）：

```text
hero 154  main 154  nav 154
```

768 快照文案（Range 逐字分行）：`[{chars:18}]`，单行；320 为 16+2（无单字）。

390×844：导航箭头点击后 `scrollLeft 0 → 220 (=max)`，`#changes/#appendix`
完全进入视口、箭头隐藏；`aria-current` 仅 `#config` 一项；退出码底 841.2。

搜索框边界实测：

```text
夜灯 rgb(112,105,96)  vs panel 3.18  vs bg 3.44
晨光 rgb(137,133,127) vs panel 3.09  vs bg 3.29
```

交互：工具摘要 hover 背景由透明变为 `color(srgb .158 .134 .113)`；
`.copy:active` transform `matrix(1,0,0,1,0,1)`；主题 pill 点击后
`#promptBox` 动画名 `prompt-flash`、时长 `0.2s`。

## 门禁原始输出

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1
OK: 已生成 D:\Workspace\Code\TerminalConfig\config-preview.html (282.8 KB)
  状态=健康 · 体检退出码=0 · 待处理=0 · 对比度最低=夜灯 3.91:1 / 晨光 3.45:1

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check
OK: 页面与清单真源一致（282.8 KB · stable=41ef8644c11a）

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast
OK: 夜灯 40 组全部达标（最低 3.91:1）
OK: 晨光 40 组全部达标（最低 3.45:1）

$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 226, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean
```

Playwright（系统 Chrome headless）：1440 / 1024 / 820 / 768 / 390 / 320 全部
`scrollWidth == clientWidth`，控制台 0 错误。

## 截图

- README 首屏：`docs/assets/preview/theme-night-1440.jpg`（1440×900，105 KB）
- 晨光首屏：`docs/assets/preview/theme-dawn-1440.jpg`（1440×900，103 KB）
- 备用：`docs/assets/preview/theme-night-390.jpg`
- 宽度实测：`review-p3-night-1024.jpg`、`-820`、`-768`、`-320`；晨光 390 实测 `review-p3-dawn-390.jpg`

图中可见新眉标（GitHub v0.1.0 · Star 一下）与新快照条，无旧徽章/旧快照块。

## 停止条件与取舍

- 第 9 项没有换两行导航：390×844 只剩约 3px 预算，换行会立即把退出码挤出首屏；
  改走「右缘渐隐 + 箭头」，导航高度保持 48.4px。代价是 04 尾字会被右缘遮住。
- 第 8 项接受了 768/820 快照条从 56px 增至 102px（命令落到第二行），
  换取文案永不出现单字断行；这是任务给出的「≤1000px 堆叠」选项。
- 第 10 项不把新组合加入 `-Contrast`，保持 40/40 口径，改由单测与 Playwright
  单独断言 ≥3:1。
- 页面 282.8 KB < 300 KB；对比度未退化；`-Check` 稳定。

## 未处理 / 未验证

- Owner 对渐隐箭头、工具摘要 hover 与 P3 整体观感的验收未做。
- README 图片只验证了本地相对路径与文件存在；GitHub 网页渲染路径未实测。
- 健康 summary 的 DOM 同时含「已折叠」「已展开」两个 span，视觉与可访问名由
  `display:none` 决定，纯文本复制会带出两者。
- 本地提交，不推送；GitHub Actions 未运行。
