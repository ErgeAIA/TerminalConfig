---
title: Debug Log
type: debug-log
project: TerminalConfig
updated: 2026-11-18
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
