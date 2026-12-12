---
title: Debug Log
type: debug-log
project: TerminalConfig
updated: 2026-12-12
description: >
  反复调试的 bug 追加记录，优先级与实现事实对齐。只追加，不删除或改写历史。
  AI 在本文件新增或修改任何条目后，必须同步更新 frontmatter 的 updated 字段为当日日期（YYYY-MM-DD）。
---

# Debug Log

> 反复调试的 bug 记录。只追加，不删除历史。
> 格式：`## BUG-NNN: 标题` + 日期/现象/根因/修复/验证限制/教训。NNN 三位递增。
> 字段：`- **日期**：` / `- **现象**：` / `- **根因**：` / `- **修复**：` / `- **验证限制**：` / `- **教训**：`

***

## BUG-001: PowerShell 7 升级中断导致 pwsh.exe 丢失，终端无法启动

- **日期**：2026-11-18
- **现象**：Windows Terminal 打开默认 profile（`pwsh.exe -NoLogo`）立即报 `[出现错误 2147942402 (0x80070002)] 系统找不到指定的文件`，终端空白不可用。用户怀疑升级破坏了配置。
- **根因**：与仓库配置无关。winget 日志显示 13:37:44 先 `uninstall Microsoft.PowerShell 7.6.10.0`（成功），13:38:21 再 `install 7.7.0.0`（MSIX bundle）。AppX 部署 Stage 于 14:05:08 才完成（耗时 26.7 分钟），此后**没有任何 Register 事件**——即旧版已卸载、新版只进了暂存区未注册到当前用户，`C:\Program Files\PowerShell\7\` 整个目录消失。重跑 winget 复现失败：`0x80072EFE`（ERROR_INTERNET_CONNECTION_ABORTED），因系统代理 `127.0.0.1:7890` 出网偶发 SSL 中断（github.com 三次里一次失败），MSIX 部署期自行下载时掉线。
- **修复**：绕开部署期网络——用 `curl -L --retry 8 --retry-all-errors -C -` 经代理手动下载 `PowerShell-7.7.0.msixbundle`（369MB），SHA256 与 winget 清单 `e00c3498…40022` 逐字核对一致后，用 `Add-AppxPackage -Path <本地包>` 本地注册。结果：`Get-AppxPackage Microsoft.PowerShell` 状态 `Ok`，`pwsh.exe` 回到 `WindowsApps` 别名，`pwsh --version` = 7.7.0，winget 正常识别管理。
- **验证限制**：CLI 侧已验证 pwsh 可执行、profile 经 junction 正常加载（logo 渲染、oh-my-posh/zoxide/fzf 均可解析）。真实交互式终端窗口的 PSReadLine 预测与光标定位仍待用户开窗确认——管道环境会因无 VT 支持而报错，属预期非故障。`bat` 未安装（profile 有 `Get-Command` 保护，不报错），经查 winget 历史从未装过，与本次故障无关。
- **教训**：终端「配置无法加载」先分层——`0x80070002` 报的是 pwsh.exe 本体缺失，不是 profile 内容。winget 升级 MSIX 包若在 Stage 后中断，会留下「旧版已删、新版未注册」的空窗，比升级失败更隐蔽。代理环境下大体积 MSIX 部署建议手动下载+校验哈希+本地注册。

## BUG-002: 60-prompt.sh 删除早退后，关闭提示符组仍加载 oh-my-posh

- **日期**：2026-12-12
- **现象**：Phase 6A 引入 starship 分支时删掉了旧的 `[ "${_ERGE_GROUP_brand_prompt:-1}" = "1" ] || return 0` 早退，但新增的 `_erge_prompt_group` 变量从未参与判断。Git Bash 中 `_ERGE_GROUP_brand_prompt=0`、`_ERGE_GROUP_brand_prompt_starship=0` 后 source `Bash/lib/60-prompt.sh`，实测 `OMP_LOADED`、`PROMPT_COMMAND=[_omp_hook]`——`erge profile disable brand.prompt` 在 Bash 侧失效；两组都关时还会落到自绘提示符或 omp。
- **根因**：60-prompt.sh 的 omp 分支条件只判断 `command -v oh-my-posh`，最终 `else` 也只看 `_erge_use_starship`，没有把 `_erge_prompt_group` 纳入；同时缺少「两组都关」的提前返回。
- **修复**：文件头在读取两个分组开关后，若 `brand != 1` 且 `starship != 1` 立即 `return 0`（保留 shell 默认提示符）；omp 分支与自绘兜底分支都增加 `_erge_prompt_group = 1` 条件。语义矩阵与 PowerShell 产物一致：两组都关不接管；starship 可用优先；brand+omp 可用走 omp；brand+omp 缺失自绘；starship 开启但缺失且 brand 关闭时保持默认（不私自启用已关闭的 brand.prompt）。
- **验证限制**：新增 `tools/env/tests/PromptRuntime.Tests.ps1`，用 Git Bash 运行时 harness（shell 函数桩替代真实工具、隔离 PATH/HOME）覆盖 6 条语义；无 Git Bash 时 Skip。真实交互窗口的提示符观感仍由 Owner 手验。
- **教训**：重构分支时删除早退条件，必须把被删条件对应的状态变量接入所有出口；只靠「默认值看起来没变」的静态检查会漏掉运行时回归。对 shell 启动文件，单元测试要跑真实 shell 而不是只比对生成物文本。
