---
title: 终端优化 Phase 2 收口：PowerShell 编译期静态产物
type: handoff
project: TerminalConfig
updated: 2026-12-11
description: >
  Phase 2 已落地并按停止条件收口：启动 1010.8→755.0ms，未进入 320–420ms 目标区间。
  本文件只写读不到的部分：产物结构、失败降级行为、实测数据、未达成原因与下一步选项。
---

# 交接：终端优化 Phase 2（PowerShell 静态产物）

决策摘要见 `docs/.ai/decision-log.md` 的 `DEC-020`，进度摘要见 `docs/.ai/project-progress.md` 的 2026-12-11 Phase 2 条目，勿复述。

## 本次改动的文件

- 新增 `tools/profile/Test-ProfileArtifactFresh.ps1`：指纹判断函数（profile 与单测共用）。
- 改 `tools/profile/New-ProfileArtifact.ps1`：新增 `-Target All|Bash|PowerShell`、`-CacheDir`、`-ManifestPath`、`-LocalPath`；新增 PowerShell 产物生成（指纹头 + 原子写 + 硬件标签缓存）。
- 改 `PowerShell/Microsoft.PowerShell_profile.ps1`：顶部新增快速路径，命中产物即 `return`；旧实现原样保留在下方作为回退。
- 改 `PowerShell/Modules/TerminalConfig.Profile/TerminalConfig.Profile.psm1`：新增 `Invoke-ProfileArtifactRegenerate`，`erge profile enable|disable` 后调用并打印 Bash 同步提示。
- 改 `tools/env/tests/Invoke-Tests.ps1`：Pester 列表加入 `ProfileArtifact.Tests.ps1`。
- 新增 `tools/env/tests/ProfileArtifact.Tests.ps1`：产物生成 4 项 + 指纹判断 5 项。
- 独立提交 `d361e86`（先于 Phase 2）：omp 主题 git segment 模板裁剪，见提交信息。

## 产物结构

`%LOCALAPPDATA%\TerminalConfig\cache\profile.generated.ps1`（UTF-8 无 BOM，不入库）：

```
# TerminalConfig profile artifact v1
# repo<TAB><repoRoot>
# file<TAB><path><TAB><ticks><TAB><size>     # 生成时缺失写 missing
...
# tool<TAB><name><TAB><version><TAB><path>   # 仅诊断，不参与新鲜度判断
# code
<按 stage 顺序的已启用组代码>
```

输入文件：`groups.json`、`profile.local.json`、生效 profile、生成器自身、新鲜度脚本、Palette / Groups / Profile 模块、主题、omp 的 init 脚本、CompletionPredictor psd1、ZoxidePredictor dll、`hardware.txt`、omp / zoxide 可执行文件。改动其中任何一个（mtime 或 size）都会让下次开窗重建。

## 失败降级行为（易踩坑）

- 产物缺失 / 指纹不匹配：profile 以子进程运行 `New-ProfileArtifact.ps1 -Target PowerShell`，重建成功后 dot-source；重建失败则走旧路径。
- 产物头部匹配但正文抛异常：**删除产物**（下次强制重建）、写 `profile.fallback-notice`（只提示一次）、走旧路径。下次开窗重建成功后删除该标记。
- 提示只出现一次，不会每次开窗刷警告；标记文件在 `cache\profile.fallback-notice`。
- 旧路径会 Import-Module，因此回退会话里 `Get-Module` 会重新出现 `TerminalConfig.Profile`，属预期。

## 实测数据（同机、同日、15 轮新旧交替）

命令统一为 `pwsh -NoProfile -NonInteractive -Command ". '<profile>'; [Environment]::Exit(0)"`，bare 为同一命令不加 profile。

- bare：p50 228.2ms
- 旧 profile：p50 **1010.8ms**（贡献 782.6ms）
- 新 profile：p50 **755.0ms**（贡献 526.8ms，-32.7%）
- 冷缓存（清空 `%LOCALAPPDATA%\TerminalConfig\cache`）：首轮 2149.9ms，15 轮 p50 860.5ms
- 冷启动新进程的成本分解（`Invoke-Expression` 分块计时，非精确但可定位）：keybindings（含 PSReadLine 导入）约 219ms、prompt(omp) 约 42–160ms（首次执行 init 脚本更慢）、predictor 约 150ms、zoxide 约 24ms、欢迎屏约 34–43ms。

**320–420ms 未达成**，剩余大头是 PSReadLine 导入、oh-my-posh init 脚本执行、ZoxidePredictor 构造（内部 `zoxide query -l`），三者都与现有行为绑定，按任务停止条件未继续硬凑。

## 下一步可选（需 Owner 拍板，未实施）

1. Predictor 改 OnIdle 注册：省约 130ms，但 `Snapshot-Env` 的预测子系统清单会变，需同步调整等价比对口径。
2. 重编译 `ZoxidePredictor`：构造函数改异步 / 预置缓存，省约 130ms，属 C# 侧改动。
3. 提示符不依赖 oh-my-posh 的 init 脚本（自带 prompt 实现）：省约 160ms，但主题与两端一致性风险最大。

## 恢复方式

删除 `%LOCALAPPDATA%\TerminalConfig\cache\profile.generated.ps1` 即回退到旧路径（下次开窗会自动重建）；要完全回退本次改动，`git revert` 对应提交即可，`profile.local.json` 未入库、未被本次提交改动。
