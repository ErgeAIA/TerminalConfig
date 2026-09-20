# 更新日志

本项目所有值得注意的变更都记录在此文件中，按日期倒序排列（不使用版本号）。

## 2026-09-20

### 新增
- 创建 TerminalConfig 仓库，确立为 PowerShell 终端配置的唯一真源
- 从 PSScript 收编 PowerShell 配置到 `Profile/`（`Microsoft.PowerShell_profile.ps1`、`erge-tools.ps1`、自定义 oh-my-posh 主题 `erge-cyberpunk.omp.json`、11 个备选主题 `themes/`）
- 生成协作契约 `AGENTS.md` 与 `docs/.ai/` 过程文档（项目进度、决策日志、调试日志、契约变更记录、初始化报告、经验库）
- 初始化 Git 仓库（默认分支 `main`）与 CodeGraph 索引
- 配置远程仓库 `origin` = `ErgeAIA/TerminalConfig`

### 变更
- oh-my-posh 主题路径改为基于 `$PSScriptRoot` 的相对引用，仓库即真源，不再依赖 `$PROFILE` 绝对路径

### 移除
- 删除 `archive/` 归档目录（旧 PSScript 资料，含会误导 AI 的旧 `AGENTS.md`/`CLAUDE.md`）
