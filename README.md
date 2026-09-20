# TerminalConfig

终端配置统一保存目录 —— 仓库即唯一真源，按终端分目录：`PowerShell/`、`Bash/`（WezTerm 待收编）。

> 本仓库承接原 `PSScript` 项目。运行态（`Documents\PowerShell`、`~/.bashrc`）均为指向本仓库的软链接，**改仓库即改生效配置**。

## 目录结构

```
TerminalConfig/
├── PowerShell/                      # PowerShell 配置（真源）
│   ├── Microsoft.PowerShell_profile.ps1   # 主配置（入口）
│   ├── erge-tools.ps1                     # 工具函数（go/erge/sysmon/vram-watch 等，懒加载）
│   ├── erge-cyberpunk.omp.json            # 自定义 oh-my-posh 主题
│   ├── powershell.config.json
│   ├── themes/                            # 11 个备选/原味 oh-my-posh 主题
│   └── Modules/  Scripts/                 # 收编自 live 的模块与脚本
├── Bash/                            # Git Bash 配置（真源，模块化）
│   ├── .bashrc                            # 入口：非交互守卫 + 解析仓库根 + 加载 lib
│   └── lib/                               # 00-colors / 10-logo / 20-fortune /
│                                          # 30-welcome / 40-aliases / 50-zoxide / 60-prompt
├── tools/                           # 仓库工具（非终端配置）
│   ├── Deploy.ps1                         # 一键建立 live 软链接（junction + 符号链接）
│   └── New-ConfigPreview.ps1              # 生成 config-preview.html 总览页
├── docs/                            # 过程文档
│   ├── .ai/                               # 进度 / 决策 / 调试 / 契约变更 / 经验库
│   └── handoff/                           # 会话交接
├── .vscode/settings.json            # 集成终端字体（Nerd Font）
├── config-preview.html              # 生成产物（配置总览页）
└── AGENTS.md  CHANGELOG.md  README.md
```

## 部署方式

运行 `tools/Deploy.ps1` 建立 live 软链接（幂等，可重复执行）：

```powershell
pwsh -NoProfile -File tools\Deploy.ps1
```

它会：
- 把 `C:\Users\<u>\Documents\PowerShell` 建成指向 `PowerShell/` 的**目录 junction**（免提权）；
- 把 `C:\Users\<u>\.bashrc` 建成指向 `Bash/.bashrc` 的**文件符号链接**（提权不足时降级为 loader 文件）。

之后**只改本仓库**，运行态自动跟随。也可直接加载仓库配置：

```powershell
. D:\Workspace\Code\TerminalConfig\PowerShell\Microsoft.PowerShell_profile.ps1
```

## 依赖

- PowerShell 7+
- [oh-my-posh](https://ohmyposh.dev/)（主题渲染）
- [zoxide](https://github.com/ajeetdsouza/zoxide)（智能目录跳转）
- [PSFzf](https://github.com/kelleyma49/PSFzf)（模糊搜索，首次空闲懒加载）
- `bat`、`nvidia-smi`（可选，存在时自动增强）
