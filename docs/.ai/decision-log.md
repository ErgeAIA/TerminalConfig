---
title: Decision Log
type: decision-log
project: TerminalConfig
updated: 2026-09-20
priority: higher-than-prd
description: >
  开发过程决策日志，优先级高于 PRD；冲突时以本文件最新条目为准并回写 PRD/ADR。
  只追加，不删除或改写历史。AI 在本文件新增或修改任何条目后，必须同步更新 frontmatter 的 updated 字段为当日日期（YYYY-MM-DD）。
---

# Decision Log

> 偏离 PRD 或做出重要技术选择时在此追加记录。只追加，不删除或改写历史。
> **优先级高于 PRD**：冲突时以本文件最新决策为准，并回写 PRD/ADR。
> 格式：`## DEC-NNN: 标题`，新条目置顶，NNN 三位递增。
> 字段：`- **日期**：` / `- **背景**：` / `- **决策**：` / `- **验证**：`

## DEC-003: 部署方式改为目录 junction 软连接，项目为唯一权威源

- **日期**：2026-09-20
- **背景**：live 系统 profile 目录（`C:\Users\GigaByte\Documents\PowerShell`）含项目缺失的本地专属内容（Modules/、Scripts/、powershell.config.json），且此前与项目三件套分叉（live=unicorn+绝对路径，项目=erge-cyberpunk+$PSScriptRoot 相对）；复制式部署会双源漂移
- **决策**：先把 live 独有文件收编进项目 Profile/，再清空 live 目录、用目录 junction 把 live 链接回项目 Profile/，使项目成为唯一权威源、运行期经 junction 读取；项目 profile 主题改为 unicorn+$PSScriptRoot 相对引用（live 现运行 unicorn）
- **验证**：live 已是 Junction→D:\Workspace\Code\TerminalConfig\Profile；经链接读取 profile/erge-tools/erge-cyberpunk.omp.json/Modules/Scripts/powershell.config.json 全部命中；新开 pwsh profile 正常加载、oh-my-posh 横幅渲染（相对引用经 junction 命中）

## DEC-001: TerminalConfig 作为终端配置唯一真源

- **日期**：2026-09-20
- **背景**：原 PSScript 项目混杂活跃配置与过期资料，缺乏统一收口，维护困难
- **决策**：以 TerminalConfig 为 PowerShell 终端配置唯一真源；Profile/ 存放当前生效配置，PSScript 旧资料归档到 archive/；主题经 $PSScriptRoot 引用，仓库即真源
- **验证**：Profile/ 含当前生效三件套 + erge-cyberpunk.omp.json + themes/ 备选；archive/ 含 PSScript 旧 README/UPDATE_LOG/AGENTS/color.txt/DevDoc/docs/temp/start-llama-server.ps1

## DEC-002: 删除 archive/ 归档目录

- **日期**：2026-09-20
- **背景**：archive/ 存放从 PSScript 复制来的旧资料，其中旧 AGENTS.md/CLAUDE.md 会误导 AI；其内容与当前 TerminalConfig 无持续关联
- **决策**：删除 archive/；原始 PSScript 目录保留作备份，不依赖 archive/ 作为配置真源
- **验证**：archive/ 已移除；AGENTS.md References 同步移除「见 archive/」；DEC-001 验证项仅作历史记录
