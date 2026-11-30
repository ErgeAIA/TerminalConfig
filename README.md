# TerminalConfig

终端配置统一保存目录 —— 仓库即唯一真源，按终端分目录：`PowerShell/`、`Bash/`、`Wezterm/`。

> 本仓库承接原 `PSScript` 项目。运行态（`Documents\PowerShell`、`~/.bashrc`、`~/.config/wezterm/{config,events}`）均为指向本仓库的软链接，**改仓库即改生效配置**。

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
│   ├── .bash_profile                       # 登录 shell 入口（仅 source .bashrc）
│   ├── .bashrc                             # 入口：非交互守卫 + 解析仓库根 + 加载 lib
│   └── lib/                               # 00-colors / 10-logo / 20-fortune /
│                                          # 30-welcome / 40-aliases / 50-zoxide / 60-prompt
├── Wezterm/                         # WezTerm 定制层（真源）
│   ├── config/                            # appearance/bindings/domains/fonts/general/init/launch
│   └── events/                            # left-status / right-status / tab-title / gui-startup / new-tab-button
│                                          # 基座（入口 wezterm.lua、utils/、colors/、backdrops/）留在 upstream clone
├── tools/                           # 仓库工具（非终端配置）
│   ├── Bootstrap.ps1                      # 新机 / 新用户一键引导（依赖 + 链接 + WT 设置）
│   ├── Deploy.ps1                         # 一键建立 live 软链接（junction + 符号链接）
│   ├── Invoke-EnvCheck.ps1                # 环境体检：检测 + 计划（只读）
│   ├── env/                               # 声明式依赖清单、检测模块与单测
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
- 把系统「文档」目录下的 `PowerShell`（通常 `C:\Users\<u>\Documents\PowerShell`，被 OneDrive 重定向时自动跟随）建成指向 `PowerShell/` 的**目录 junction**（免提权）；
- 把 `C:\Users\<u>\.bashrc` 建成指向 `Bash/.bashrc` 的**文件符号链接**（提权不足时降级为 loader 文件）；
- 把 `C:\Users\<u>\.bash_profile` 建成指向 `Bash/.bash_profile` 的**文件符号链接**（登录 shell 入口，内容仅 source `.bashrc`；提权不足时降级为 loader 文件）；
- 把 `C:\Users\<u>\.config\wezterm\config` 与 `...\events` 建成指向 `Wezterm/config`、`Wezterm/events` 的**目录 junction**（遇真实目录会先带时间戳备份再建链）。

WezTerm 只收编**定制层**：`config/`、`events/` 两个目录的真源在本仓库；入口 `wezterm.lua`、`utils/`、`colors/`、`backdrops/` 仍是 `~/.config/wezterm` 那个 upstream clone 的内容，追更 upstream 不影响本仓库（取舍见 `docs/.ai/decision-log.md` 的 DEC-004）。

### 新机 / 其他 Windows 用户

在目标账户下运行一次（幂等，可重复执行）：

```powershell
pwsh -NoProfile -File tools\Bootstrap.ps1
```

全新机器还没有 PowerShell 7 时，先用系统自带的 Windows PowerShell 跑同一脚本，它会先装 pwsh 再提示重跑：

```powershell
powershell -NoProfile -File tools\Bootstrap.ps1
```

`Bootstrap.ps1` 会补齐依赖（PowerShell 7、oh-my-posh、zoxide、bat、fzf、JetBrainsMono NF）、调用 `Deploy.ps1` 为**当前 Windows 账户**建链接，并尽力自动把 Windows Terminal 的默认 profile 改为 PowerShell 7、默认字体改为 `JetBrainsMono NF`（`settings.json` 含注释无法解析时跳过并提示手动设置）。字体安装与部分 winget 包可能需要管理员权限。每个 Windows 账户各运行一次即可。

仓库内不含机器或用户专属信息：欢迎屏的硬件信息在启动时探测，换机 / 换用户不用改文件。

### 环境体检（只读，阶段 1）

```powershell
pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1
pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1 -Json
```

按 `tools/env/deps.json` 逐项检测（命令/版本、字体、模块、链接、Windows Terminal 设置），并做功能自检（oh-my-posh 渲染、zoxide init、PSFzf 导入），输出每项一句话用途与动作计划。**不安装、不修改任何宿主文件**。

退出码：`0` 全部健康；`1` 有可自动修复的必装项；`2` 有项目需人工处理；`3` 环境不支持。脚本会先按注册表刷新当前会话 PATH，避免旧 shell 误判「已装为缺失」。

### 运行测试

```powershell
pwsh -NoProfile -File tools\env\tests\Invoke-Tests.ps1 -Lint
```

需要 Pester 5+ 与 PSScriptAnalyzer。首次可用 `-Install` 自动下载；开发依赖落在 `%LOCALAPPDATA%\TerminalConfig\devmodules`，不进入仓库。

之后**只改本仓库**，运行态自动跟随。也可直接加载仓库配置：

```powershell
. D:\Workspace\Code\TerminalConfig\PowerShell\Microsoft.PowerShell_profile.ps1
```

## 依赖

- PowerShell 7+
- Git Bash（随 Git for Windows）
- [WezTerm](https://wezterm.org/)（定制层收编，基座保留 upstream clone）
- [oh-my-posh](https://ohmyposh.dev/)（主题渲染）
- [zoxide](https://github.com/ajeetdsouza/zoxide)（智能目录跳转）
- [PSFzf](https://github.com/kelleyma49/PSFzf)（模糊搜索，首次空闲懒加载）
- [fzf](https://github.com/junegunn/fzf)（PSFzf 2.x 运行时依赖）
- `bat`、`nvidia-smi`（可选，存在时自动增强）
