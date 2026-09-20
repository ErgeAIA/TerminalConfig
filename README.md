# TerminalConfig

终端配置（PowerShell）统一保存目录 —— 仓库即唯一真源。

> 本仓库承接原 `PSScript` 项目，仅收编 PowerShell 相关配置；其余过期/不再维护的资料已归档至 `archive/`。

## 目录结构

```
TerminalConfig/
├── Profile/                         # 当前生效的 PowerShell 配置（真源）
│   ├── Microsoft.PowerShell_profile.ps1   # 主配置文件
│   ├── erge-tools.ps1                     # 工具函数（go/erge/sysmon/vram-watch 等，按需加载）
│   ├── erge-cyberpunk.omp.json           # 自定义 oh-my-posh 主题（与 profile 同目录）
│   └── themes/                           # 11 个备选/原味 oh-my-posh 主题备份
├── archive/                         # 从 PSScript 归档的旧资料（保留可回查，不再维护）
│   ├── Microsoft.PowerShell_profile.copy.ps1  # 重构前的旧版完整配置
│   ├── color.txt                           # 旧版颜色配置（已被 Color Palette OKLCH 方案取代）
│   ├── DevDoc/                             # PowerShell 官方文档与学习资料
│   ├── docs/                               # 旧的最佳实践文档
│   ├── temp/                               # 临时文件
│   ├── start-llama-server.ps1             # 本地 LLM 启动脚本
│   └── README.md / UPDATE_LOG.md / AGENTS.md / CLAUDE.md  # 旧项目说明文档
└── README.md
```

## 部署方式

`Profile/` 下的三个核心文件通过 `$PSScriptRoot` 互相引用（主题与 erge-tools 都和 profile 同目录），因此**整目录复制**即可生效：

```powershell
# 1. 复制核心三件套到 PowerShell 配置目录（覆盖即可）
$target = Split-Path $PROFILE -Parent   # 通常为 ~\Documents\PowerShell
Copy-Item Profile\Microsoft.PowerShell_profile.ps1, Profile\erge-tools.ps1, Profile\erge-cyberpunk.omp.json -Destination $target -Force

# 2. 备选主题按需复制到 $target\themes\
```

或者直接在现有 `$PROFILE` 里 dot-source 本仓库（此时三个文件仍需保持同目录）：

```powershell
. D:\Workspace\Code\TerminalConfig\Profile\Microsoft.PowerShell_profile.ps1
```

## 依赖

- PowerShell 7+
- [oh-my-posh](https://ohmyposh.dev/)（主题渲染）
- [zoxide](https://github.com/ajeetdsouza/zoxide)（智能目录跳转）
- [PSFzf](https://github.com/kelleyma49/PSFzf)（模糊搜索，首次空闲懒加载）
- `bat`、`nvidia-smi`（可选，存在时自动增强）
