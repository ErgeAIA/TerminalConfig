---
title: 首屏首次使用改为终端会话式（原型 B）
type: handoff
project: TerminalConfig
updated: 2026-12-13
description: >
  快照通栏改为说明一行 + 通栏终端面板（三行命令、行尾注释、逐行复制与复制全部）；
  Pester 248/248，页面 297.3 KB，本地提交不推送。
---

# 交接：首屏首次使用终端会话式（DEC-052）

## 背景

Owner 在三个原型中选定 **B 终端会话**：说明压成一行，下面一个终端块，三行 `$` 命令 +
行尾注释 +「复制全部」。本作替换 DEC-046 的编号两步列表与 DEC-050 的 32/68 快照分栏。

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `tools/preview/preview.template.html` | `.snapshot-copy` 改为一行（flag + sub，可换行）；新增 `.term-panel`（`--code` 底、`--line` 边框、12px 圆角）、`.term-head/.term-title/.term-line/.term-prompt/.term-comment`；三行命令与逐行复制；「复制全部」`data-copy` 用 `&#10;` 连接三条命令、不含注释；删除 `@media (min-width:1024px)` 的 32/68 与旧 `.first-use-*`、`.step-*`、`.snapshot-cmd` |
| `tools/env/tests/Preview.Tests.ps1` | 重写通栏结构用例；新增「首屏终端会话块（DEC-052，合成快照）」两条（三行结构 + 每行 aria-label；复制全部三行顺序/无注释）；总数 246 → 248；`-Lint` 小字档计数 16 → 17（新增 `.term-prompt`） |
| `config-preview.html` | 重新生成（297.3 KB，stable `af2896bdff7d`） |
| `docs/assets/preview/` | 重拍展示该通栏的当前页/合成态图：`first-use-*`、`p2-*`、`review-p2-firstscreen-*`、`review-p3-*`、`dashboard-*`、`layout-snapshot-*`；README 夜灯/晨光 1440、390 与 `og-1200x630.jpg` |
| `DESIGN.md` / `CHANGELOG.md` / `docs/.ai/{decision-log,project-progress}.md` | 记录新组件口径、本轮变更与验证结果 |

## 终端面板结构

```html
<div class="first-use" id="first-use">
  <div class="term-panel">
    <div class="term-head">
      <span class="term-title">首次使用 · 在仓库根目录执行</span>
      <button class="copy" data-copy="Set-Location '…'&#10;powershell … Bootstrap.ps1&#10;pwsh … New-ConfigPreview.ps1">复制全部</button>
    </div>
    <div class="term-line"><span class="term-prompt">$</span><code>Set-Location '…'</code><button class="copy">复制</button></div>
    <div class="term-line"><span class="term-prompt">$</span><code>powershell … Bootstrap.ps1</code><span class="term-comment"># 无 pwsh 也可用</span><button class="copy">复制</button></div>
    <div class="term-line"><span class="term-prompt">$</span><code>pwsh … New-ConfigPreview.ps1</code><span class="term-comment"># 生成你的页面</span><button class="copy">复制</button></div>
  </div>
</div>
```

`$` 提示符为装饰性文本（`aria-hidden="true"`），每行复制按钮带
`aria-label="复制命令：<命令>"`；「复制全部」带 `aria-label="复制命令：全部三行，按顺序，不含注释"`。

## 实测数据

Playwright（Chrome headless，1440×900 / 1024×900 / 820×900 / 768×900 / 390×844，另测 320×844）：

```text
scrollWidth == clientWidth：390 390/390、320 320/320、768 768/768、820 820/820、1024 1024/1024、1440 1440/1440
面板宽（= 内容列宽）：1440 1132 / 1024 976 / 820 772 / 768 720 / 390 358 / 320 288
面板高：1440 189 / 1024 189 / 820 189 / 768 189 / 390 276.6 / 320 312.3
命令完整性：三档 code.scrollWidth == code.clientWidth 全部成立（无截断）
复制按钮高度：桌面 32px；≤720px 44px
说明行同排：820/1024/1440 成立；768/390/320 换行（内容列不足 733px 时的允许行为）
复制全部 aria-live：三行命令按顺序、无注释
控制台错误：0
```

## 门禁（实际输出）

```text
$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1
OK: 已生成 ...config-preview.html (297.3 KB)

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check
OK: 页面与清单真源一致（297.3 KB · stable=af2896bdff7d）

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast
OK: 夜灯 40 组全部达标（最低 3.91:1）
OK: 晨光 40 组全部达标（最低 3.45:1）

$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 248, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean
```

干净 runner 模拟（`deps.json` 的 oh-my-posh detect/verify target 改为不存在，跑完按
SHA256 恢复，`git diff` 为空）：**248/248**。

## 截图

- 首屏：README 夜灯 1440（文件名以 README 引用为准）、`theme-dawn-1440.jpg`、`theme-night-390.jpg`
- 通栏元素：`layout-snapshot-{night,dawn}-1440.jpg`、`layout-snapshot-night-{1024,820,768,390}.jpg`
- 当前页：`dashboard-{1440,820,390}.jpg` 与 `*-fold.jpg`、`review-p2-firstscreen-*`、`review-p3-*`、`p2-current-*`、`first-use-current-*`
- 合成态：`p2-{fresh,failed,unsupported,winget-missing}-night-{1440,390}.jpg`、`first-use-{fresh,failed,unsupported}-night-{1440,390}.jpg`
- `og-1200x630.jpg`（1200×630 视口截图）

历史 `snapshot-bar-*` / `snapshot-attribution-*` / `snapshot-separator-*` 是既往 DEC 的
记录，本轮不重拍。

## 未验证与后续

- Owner 对终端面板观感与移动端注释换行的验收。
- GitHub Actions 未重跑（本轮本地提交、不推送）；最近一次 CI run 仍是 `da1ddd0` 的
  [run 49082269378](https://github.com/ErgeAIA/TerminalConfig/actions/runs/49082269378)。
- >1600px 超宽屏与 125%/150% 缩放未复测。
- 页面仍为维护者机器快照，含生成者路径；外部用户需重新生成。
