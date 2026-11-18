---
title: terminal 域经验索引
type: experience-domain
project: TerminalConfig
updated: 2026-10-03
description: >
  终端配置域的可复用经验清单：真源部署形态与跨 shell 渲染两组。
  AI 在本文件新增或修改任何条目后，必须同步更新 frontmatter 的 updated 字段为当日日期（YYYY-MM-DD）。
---

# terminal

| # | 条目 | 分章 |
|---|---|---|
| 🔴 R1 | 配置真源在仓库，运行态一律做成链接 | [single-source-links.md](./single-source-links.md) |
| 🔴 R2 | 声称「部署已生效」前核验链接类型与指向 | [single-source-links.md](./single-source-links.md) |
| 🟡 T4 | 配置目录改名后，历史目录名兼容层要限期删除 | [single-source-links.md](./single-source-links.md) |
| 🟡 T1 | 终端列数按 `stty size` → `tput cols` → `$COLUMNS` → 常量兜底 | [cross-shell-rendering.md](./cross-shell-rendering.md) |
| 🟡 T2 | 交互式专属的启动逻辑，入口第一行就用 `[ -t 1 ]` 守门 | [cross-shell-rendering.md](./cross-shell-rendering.md) |
| 🟡 T3 | 入库产物不得嵌入生成时刻的可变状态 | [cross-shell-rendering.md](./cross-shell-rendering.md) |
| 🟡 T5 | Windows 上 `bash` 可能解析到 WSL，调试前先定位真实 shell | [cross-shell-rendering.md](./cross-shell-rendering.md) |
| 🟡 T6 | 上游 shell-init 生成脚本在 MSYS 下不可盲信，须实测 | [cross-shell-rendering.md](./cross-shell-rendering.md) |
| 🟢 G1 | 欢迎屏 Logo 宽度 36 字符，窄于此降级为单行标识 | [cross-shell-rendering.md](./cross-shell-rendering.md) |
