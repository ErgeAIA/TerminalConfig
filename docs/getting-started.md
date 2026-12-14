---
title: 新用户上手指南
type: guide
project: TerminalConfig
updated: 2026-12-12
description: >
  从克隆到可用的完整路径：只读体检 → 安装与部署 → 新窗口验收 → 日常使用与排错。
  文中每条命令、参数、退出码与状态词均对应仓库代码；出处见文末核对表。
---

# 新用户上手指南

本仓库是 PowerShell、Git Bash、WezTerm 三端终端配置的**唯一真源**。
部署脚本会把系统里的生效位置做成指向本仓库的链接，之后只改仓库即可。

下面按真实顺序走一遍。命令都在**仓库根目录**执行；先进入仓库：

```powershell
cd D:\Workspace\Code\TerminalConfig
```

> 路径可以换，但**克隆后不要随意移动**：软链接与启动缓存都记录了这个路径。
> 真移动了也不丢配置，重新运行 `tools\Deploy.ps1` 即可重建链接（见第 2 步）。

---

## 第 0 步：前置准备

- Windows 10/11。
- 能联网（安装依赖需要 winget；Bootstrap 在 PowerShell 7 就绪后会确保 winget：已可用则跳过，缺失时按用户安装“应用安装程序”（App Installer）及其运行库，无需管理员。只有 App Installer 查询或安装失败时才需要按下面的失败处置手动处理）。
- 仓库克隆到固定目录：

```powershell
git clone https://github.com/ErgeAIA/TerminalConfig.git D:\Workspace\Code\TerminalConfig
```

没有 Git 时，先装 Git for Windows（同时得到 Git Bash）：

```powershell
winget install --id Git.Git --exact --source winget
```

**失败了怎么办**

- `winget` 不存在：Bootstrap 会自动按用户安装“应用安装程序”（App Installer）并刷新 PATH；若仍不可用，再在 Microsoft Store 安装“应用安装程序”，或从 GitHub 安装 `microsoft/winget-cli` 后重开终端。只缺 PowerShell 7 时也可直接下载官方 MSI。
- 下载中断（代理/网络）：重试同一条命令；`winget` 的失败不会留下半配置，重跑是安全的。

---

## 第 1 步：只读环境体检

先看“缺什么、准备做什么”，**这一步完全只读**：不安装、不改任何宿主文件。

```powershell
pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1
```

预期输出（表格列固定）：

```text
=== TerminalConfig 环境体检（只读） ===
机器：<主机名> / <用户名> · <系统版本>
PowerShell：<版本> · 管理员：<是|否> · 仓库：<仓库路径>

状态     依赖      用途      当前      动作
----     ----      ----      ----      ----
OK       ...       ...       ...       无
...

汇总：共 <N> 项（当前 14），健康 <n>，可选未装 <n>，必装待处理 <n>

计划：
  [安装|升级|修复|配置|跳过|需人工] <依赖名> — <动作说明>

退出码：0 · 全部健康
```

**状态词**（代码里的固定中文）：

| 状态 | 含义 |
| ---- | ---- |
| `OK` | 已满足 |
| `缺失` | 必装项未安装 |
| `版本低` | 已安装但低于最低版本 |
| `配置漂移` | 已安装，但配置不符合预期（例如 Windows Terminal 默认字体） |
| `可选未装` | 可选依赖未安装，不影响核心功能 |
| `未知` | 检测类型或检测过程无法判定 |

**动作词**：`无` / `安装` / `升级` / `修复` / `配置` / `跳过` / `需人工`。

**退出码**（以 `Get-TerminalEnvExitCode` 的实现为准）：

| 退出码 | 条件 |
| ------ | ---- |
| `0` | 所有必装项都是 `OK`（`可选未装` 不影响） |
| `1` | 有必装项不是 `OK`，且其中至少一项带 winget ID 或修复方式（可自动安装/修复） |
| `2` | 有必装项不是 `OK`，且这些项都没有自动处理路径（只能人工） |
| `3` | 当前不是 Windows |

> 体检退出 `1` 并不等于“坏了”，只表示还有必装项要处理；第 2 步会按计划执行。

需要机器可读结果时：

```powershell
pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1 -Json
```

输出的 JSON 固定包含四个键：`environment`、`items`、`plan`、`exitCode`；`items` 的条数与 `tools\env\deps.json` 的依赖数一致（当前 14 项），进程退出码与 JSON 里的 `exitCode` 相同。

**失败了怎么办**

- 提示 `pwsh` 不存在：先运行第 2 步的 `Bootstrap.ps1`（它能在 Windows PowerShell 里启动并安装 PowerShell 7），装好后再回来体检。
- 某些项是 `需人工`：按第 2 步的说明处理管理员项。
- 体检会做功能自检（启动 `oh-my-posh init`、`zoxide init`、导入 PSFzf），耗时几秒属正常；它仍然不写任何文件。

---

## 第 2 步：安装与部署

### 2.1 一键引导（推荐）

```powershell
pwsh -NoProfile -File tools\Bootstrap.ps1
```

它做四件事，且**幂等**（已满足的步骤自动跳过）：

1. 确保运行在 PowerShell 7：有 winget 时用 winget 安装；失败时回退官方 MSI；非管理员且 MSI 因权限失败时改用官方 ZIP 解压到 `%LOCALAPPDATA%\Microsoft\PowerShell\7` 并写入用户 PATH，不需要管理员；安装后自动以 `pwsh` 重跑。随后确保 winget（缺失时按用户安装 App Installer 及运行库，无需管理员）；
2. 按 `tools\env\deps.json` 检测 → 计划 → 执行（安装/升级依赖、重建链接、写入 Windows Terminal 设置）；
3. 复检；
4. 列出仍需人工处理的项（典型是需要管理员的字体与 Git Bash）。

全新机器连 PowerShell 7 都没有时，可以用系统自带的 Windows PowerShell 启动同一个脚本：

```powershell
powershell -NoProfile -File tools\Bootstrap.ps1
```

退出码与体检同一套（`0` 必装项就绪 / `1` 仍有可自动处理的必装项 / `2` 仍需人工 / `3` 环境不支持）；另外，若最终拿不到 `pwsh`，脚本会直接以 `2` 退出并提示手动安装。

### 2.2 按需安装 / 修复（交互式）

```powershell
pwsh -NoProfile -File tools\Invoke-EnvSetup.ps1            # 列清单，默认全选，回车执行
pwsh -NoProfile -File tools\Invoke-EnvSetup.ps1 -WhatIf    # 只预览将执行的动作
pwsh -NoProfile -File tools\Invoke-EnvSetup.ps1 -Yes       # 全选直接执行
pwsh -NoProfile -File tools\Invoke-EnvSetup.ps1 -Only fzf,bat -Yes
```

- 交互模式下：回车执行；输入编号或区间（如 `1,3-5`）切换勾选；`a` 全选、`n` 全不选、`q` 取消、`l` 重新列清单。
- `-Only` 接收的是 **`deps.json` 里的 id**，不是中文名。当前可用 id：
  `pwsh`、`oh-my-posh`、`zoxide`、`fzf`、`bat`、`nerd-font`、`git-bash`、`psfzf`、`profile-link`、`bashrc-link`、`bash-profile-link`、`wt-settings`、`nvidia-smi`、`jq`、`eza`、`ripgrep`、`fd`、`delta`、`bottom`、`nvitop`。
  未知 id 会被忽略并提示。
- `-WhatIf` 只打印动作，不调用 winget、不写设置、不写执行日志，退出码 `0`。

退出码：`0` 所选动作全部成功（或无需变更/取消/WhatIf）；`1` 有动作执行失败；`2` 执行后仍有必装项不是 `OK`；`3` 不是 Windows 或找不到 PowerShell 7。

### 2.3 建立生效链接

```powershell
pwsh -NoProfile -File tools\Deploy.ps1
```

它会先重新生成两侧产物（入库的 Bash 生成物 + `%LOCALAPPDATA%` 下的 PowerShell 启动产物），然后建立（幂等）：

| 生效位置 | 指向 | 类型 |
| -------- | ---- | ---- |
| `<文档目录>\PowerShell` | 仓库 `PowerShell/` | 目录 junction（免提权） |
| `%USERPROFILE%\.bashrc` | 仓库 `Bash\.bashrc` | 文件符号链接（失败时降级为 loader 文件） |
| `%USERPROFILE%\.bash_profile` | 仓库 `Bash\.bash_profile` | 文件符号链接（同上） |
| `%USERPROFILE%\.config\wezterm\{config,events}` | 仓库 `Wezterm\{config,events}` | 目录 junction |

- `<文档目录>` 由系统 API 取，被 OneDrive 重定向时会自动跟随。
- 没装 WezTerm（找不到 `~/.config/wezterm/wezterm.lua`）时会跳过 WezTerm 段，属正常。
- 对 `.bashrc`、`.bash_profile` 与 WezTerm 的 `config` / `events`：目标位置已存在真实文件/目录时，脚本会先带时间戳备份再建链。
- `Documents\PowerShell` 是例外：若它已存在且不是链接，脚本只警告、不覆盖，需你手动处理后重跑。

**失败了怎么办**

- `winget` 安装失败：看输出里的退出码与网络错误，重试；代理不稳时先换网络。
- 字体 / Git Bash 标为“需人工”：它们需要管理员权限。以管理员身份新开一个 PowerShell 7，重跑 `Invoke-EnvSetup.ps1`；或手动执行清单里给出的 `winget install --id <包 ID> --exact`。
- `.bashrc` 建链失败：脚本会写一个 loader 文件，内容仍指向仓库，功能不丢；想恢复真链接需开启管理员或 Windows 开发者模式后重跑 `Deploy.ps1`。

---

## 第 3 步：开新窗口验收（4 项快检）

部署完成后**新开** Windows Terminal（PowerShell 7）与 Git Bash 窗口；旧窗口不会自动重载配置。

### 3.1 提示符与字体图标

预期：出现提示符，品牌字与图标正常，没有方块/问号。

- 方块通常表示当前终端字体不含 Nerd Font 字形。确认已安装 `JetBrainsMono NF`（体检项 `JetBrainsMono NF` 应为 `OK`）。
- Windows Terminal：`Bootstrap.ps1` 会把默认字体写成 `JetBrainsMono NF`；若 `settings.json` 含注释无法解析，脚本会跳过并提示你手动设置。
- VS Code / CodeBuddy 等集成终端：字体设置与编辑器字体不互通，需要单独设 `terminal.integrated.fontFamily`（仓库根的 `.vscode/settings.json` 已给出一组可用值，但只对“以仓库为工作区”打开的窗口生效；全局使用请写进用户设置）。
- **可选“无字体依赖”的提示符**：默认引擎是 oh-my-posh + unicorn（图标依赖 Nerd Font）。装好 starship 后（`winget install --id Starship.Starship --exact`）可切到 `brand.prompt.starship`，它只用标准 ASCII 与常见 Unicode，不再依赖 Nerd Font：

  ```powershell
  erge profile enable brand.prompt.starship   # 切到 starship（自动关闭 brand.prompt）
  erge profile enable brand.prompt            # 切回 oh-my-posh + unicorn
  ```

  两个提示符组互斥；关闭当前唯一启用的成员会自动回退到默认组，提示符不会为空。新开窗口生效，PowerShell 与 Git Bash 两侧会同时重建产物。
- 仓库自带 11 套 oh-my-posh 主题（`PowerShell\themes\`）。当前提示符真源是 `tools\profile\groups.json` 的 `brand.prompt` 组，starship 配置在 `Shared\starship.toml`，Bash 侧经 `STARSHIP_CONFIG` 读取同一份 toml。换 oh-my-posh 主题：

  ```powershell
  erge profile theme                  # 列出 PowerShell/themes/*.omp.json，● 标出当前值
  erge profile theme jandedobbeleer   # 切到该主题，重建两侧产物；重启 shell 生效
  ```

  主题 id 就是 `PowerShell\themes\` 下的文件名（去掉 `.omp.json`）。切到当前主题不会改动文件；未知主题会报错并列出可选值。

### 3.2 `z` 智能跳转 + TAB 补全

```powershell
z <目录片段><Tab>
```

预期：补全出匹配的目录；回车后跳转。Git Bash 同样支持 `z` 与 TAB 补全。

- 首次使用 zoxide 时数据库可能是空的，`z` 没有候选属正常；先正常 `cd` 几个目录，或用 `zi` 交互选择。
- 补全不出：确认 `zoxide` 体检为 `OK`，且分组 `integration.zoxide` 处于 `[on ]`（见 3.4）。

### 3.3 `Ctrl+t` / `Ctrl+r` 模糊搜索

- `Ctrl+t`：模糊选文件并插入命令行。
- `Ctrl+r`：模糊搜索历史命令。

注意：这两项由 PSFzf 提供，**只配置在 PowerShell 侧**，Git Bash 没有对应绑定。
PSFzf 在窗口空闲时懒加载，第一次按键可能比之后稍慢。没反应时依次检查：`fzf` 体检为 `OK`、分组 `integration.psfzf` 与 `keybind.fzf-files` / `keybind.fzf-history` 为 `[on ]`。

### 3.4 `erge` 命令速查

```powershell
erge                 # 全部已启用分类的命令速查
erge pnpm            # 关键词过滤：匹配分类 id/标题与条目的命令/说明
erge list            # 只列已启用的分类（id + 标题 + 条目数）
erge profile list    # 分组开关状态表
```

预期：

- `erge` 先清屏并显示 Logo，再按分类列出命令；底部有固定提示行。
- `erge pnpm` 显示“关键词「pnpm」匹配 N 个分类”，并列出命中条目；未命中时会提示“没有匹配…”并列出可用分类。
- `erge list` 显示“命令分类（已启用 N 类）”。
- `erge profile list` 显示每组的 `[on ]` / `[off]` / `[--]` / `[ERR]` 状态、来源与操作提示。

**失败了怎么办**

- `erge` 不是命令：当前窗口没加载仓库 profile。确认体检里 `PowerShell 配置链接` 为 `OK`，然后新开窗口；临时验证可直接加载：

  ```powershell
  . D:\Workspace\Code\TerminalConfig\PowerShell\Microsoft.PowerShell_profile.ps1
  ```

- `erge` 能开但分类很少：可能有关闭的 help 组，用 `erge profile list` 查看并用 `enable` 打开。

### 3.5 可选增强：现代 CLI 工具（eza / ripgrep / fd / delta）

这四项都**不是必装**，未安装时配置零报错、行为保持原样。装上后自动接管对应命令：

| 工具 | 用途 | 安装命令 | 装与不装的差异 |
| ---- | ---- | -------- | -------------- |
| eza | 现代 `ls` | `winget install --id eza-community.eza --exact` | 装了：`ll` / `la` / `lt` 走 eza（彩色、git 状态、目录树）；没装：`ll` / `la` 仍是 `ls` 别名，`lt` 不存在 |
| ripgrep | 快速全文搜索 | `winget install --id BurntSushi.ripgrep.MSVC --exact` | 装了：`rg <词>` 递归搜索；没装：命令不存在（不影响配置加载） |
| fd | 快速文件查找 | `winget install --id sharkdp.fd --exact` | 装了：作为 fzf 默认来源，`fd <词>` 直接查；没装：fzf 仍可用，但用默认遍历 |
| delta | git diff 语法高亮 | `winget install --id dandavison.delta --exact` | 装了且自行配置后才生效；没装：`git diff` 保持原样 |

- `ll` / `la` / `lt` 由分组 `tools.modern-cli` 控制（`erge profile list` 可查看），默认开启；关闭后 PowerShell 与 Git Bash 两侧都不再接管。
- fd 只在你没有自定义 `FZF_DEFAULT_COMMAND` / `FZF_CTRL_T_COMMAND` 时写入默认值，已有自定义值会保留。
- delta 只提供参考配置，**仓库不会自动修改你的 `~/.gitconfig`**。需要时自行执行：

  ```powershell
  git config --global core.pager "delta"
  git config --global interactive.diffFilter "delta --color-only"
  git config --global delta.navigate true
  ```

- 体检里这四项显示为 `可选未装` 时不影响退出码；装上后变为 `OK`。

---

### 3.6 配置总览页：不打开终端也能判断状态

仓库根目录的 `config-preview.html` 是**情境仪表盘**，不是说明书：首屏回答“现在健康吗、哪里要处理”，下面依次是当前配置（提示符/分组/链接/缓存）、可搜索速查、最近变更和数据出处。

```powershell
# 重新生成（会跑只读体检、渲染提示符、测 5 轮 Git Bash 启动）
pwsh -NoProfile -File tools\New-ConfigPreview.ps1

# 只校验已提交页面是否与清单真源一致（CI 用；不跑体检）
pwsh -NoProfile -File tools\New-ConfigPreview.ps1 -Check

# 只看颜色对比度报告（WCAG AA）
pwsh -NoProfile -File tools\New-ConfigPreview.ps1 -Contrast
```

页面是生成时快照：改了配置或装了工具后重新生成。数据拿不到时页面写“未检测”，不会猜。设计依据见 `docs/design/config-preview-dashboard.md`。

## 第 4 步：日常怎么用、怎么改

### 4.1 开关功能分组

```powershell
erge profile list                 # 看状态（默认子命令）
erge profile disable 3            # 按行号关
erge profile disable 3-6,9        # 按行号区间关
erge profile disable help.ollama  # 按组 id 关（适合写进脚本）
erge profile enable 3             # 重新打开
erge profile theme                # 列出 oh-my-posh 主题并标出当前值
erge profile theme jandedobbeleer # 换 oh-my-posh 主题（重启 shell 生效）
erge profile doctor               # 某组没生效？查原因并给安装/关闭建议
erge profile diff                 # 只看当前生效了哪些组
```

- 选择器可以是行号、行号区间或组 id，可混用。
- 变更写入仓库根目录的 `profile.local.json`（该文件被 git 忽略，不入库）。
- PowerShell 侧会立即重建启动产物，但**新开终端才生效**；当前会话仍按启动时的计划运行。
- Bash 侧的分组由 `Bash\lib\05-groups.sh` 决定，改完选择后运行一次 `pwsh -NoProfile -File tools\Deploy.ps1` 同步。

### 4.2 改配置的正确路径

| 想改什么 | 改哪里 |
| -------- | ------ |
| 键位 / 别名 / 函数 / 品牌 / 欢迎屏 / 集成 / 帮助分类 | `tools\profile\groups.json`（18 个非 help 组）与 `tools\profile\help.json`（12 个 help 组） |
| 配色 | `PowerShell\Modules\TerminalConfig.Palette\`（Bash 的 `Bash\lib\00-colors.sh` 由它生成） |
| 某组实现 / `erge` 行为 | `PowerShell\Modules\TerminalConfig.Profile\` |
| PowerShell 入口 | `PowerShell\Microsoft.PowerShell_profile.ps1` |
| Git Bash 模块 | `Bash\.bashrc` 与 `Bash\lib\*.sh` |
| WezTerm 定制层 | `Wezterm\config\`、`Wezterm\events\`（基座在 upstream clone，不在本仓库） |

不要直接改 `Documents\PowerShell`、`~/.bashrc`、`~/.config/wezterm/{config,events}`：它们是指向仓库的链接，改它们等于改仓库，但会绕过真源约定。

`Bash\lib\00-colors.sh` 与 `Bash\lib\05-groups.sh` 是**生成物**，文件头已注明“请勿手改”。改选择或调色板后由 `Deploy.ps1` 重新生成。

### 4.3 缓存与刷新

缓存根：`%LOCALAPPDATA%\TerminalConfig\cache`（两侧共用）。

| 文件 | 用途 | 失效/刷新方式 |
| ---- | ---- | ------------- |
| `profile.generated.ps1` | PowerShell 启动静态产物（键位、别名、提示符/zoxide init、预测器、欢迎屏） | 输入文件 mtime/size 变化后，下次开窗自动重建；也可删掉后重开窗口 |
| `hardware.txt` | PowerShell 欢迎屏硬件标签 | 删掉后下次开窗重新探测 |
| `hardware-<主机名>.txt` | Git Bash 欢迎屏硬件标签 | 在 Bash 里执行 `_erge_refresh_hardware`，或删除文件 |
| `zoxide-init.bash` | Git Bash 的 zoxide init 输出缓存 | 删除后下次启动重建；zoxide 升级会自动失效 |
| `omp-init.bash` | Git Bash 的 oh-my-posh init 输出缓存 | 删除后下次启动重建；oh-my-posh 升级会自动失效 |
| `starship-init.bash` | Git Bash 的 starship init 输出缓存（仅启用 `brand.prompt.starship` 时） | 删除后下次启动重建；starship 升级或 `Shared/starship.toml` 变更会自动失效 |
| `profile.fallback-notice` | PowerShell 产物加载失败时的“只提示一次”标记 | 下次成功加载自动删除；也可手动删除 |

- 全部删掉等于“无缓存”：下一次启动会多花一次性重建时间，之后恢复。
- PowerShell 侧**没有单独的一键刷新命令**。需要主动重建时，删除 `profile.generated.ps1`，或手动运行：

  ```powershell
  pwsh -NoProfile -File tools\profile\New-ProfileArtifact.ps1 -Target PowerShell
  ```

- 执行日志（安装/修复）在 `%LOCALAPPDATA%\TerminalConfig\logs\setup-<时间戳>.jsonl`，不在缓存目录。

### 4.4 常见排错

**OneDrive 重定向导致文档目录异常**

仓库统一用系统 API 取“文档”目录（`[Environment]::GetFolderPath('MyDocuments')`），OneDrive 重定向后会自动跟随。核对当前值：

```powershell
[Environment]::GetFolderPath('MyDocuments')
```

若重定向刚变更，重跑 `tools\Deploy.ps1` 在新位置重建链接；旧位置的链接不会自动删除，可手动清理。

**普通用户遇到需要管理员权限的项**

`JetBrainsMono NF`（字体）与 `Git Bash` 是机器级安装，需要管理员。非管理员会话里，执行器会把这些项标为 `需人工` 并给出原因，不会静默失败。处理方式：以管理员身份新开 PowerShell 7 重跑 `Invoke-EnvSetup.ps1`，或按清单给出的 `winget install` 命令手动安装。安装字体后可能需要新开终端才会刷新字体枚举。

**VS Code / CodeBuddy 等集成终端字体方块**

这些宿主不读 Windows Terminal 的字体设置，需要单独配置：

```json
"terminal.integrated.fontFamily": "JetBrainsMono NF, JetBrainsMonoNL NF, Cascadia Code, Consolas, monospace"
```

仓库根的 `.vscode/settings.json` 已包含这组值（仅对以仓库为工作区的窗口生效）；其他项目请写进用户设置。改完重载窗口或新开集成终端。

---

## 完成标准

读完并完成上面 4 步后，你应该能独立做到：

1. 用 `Invoke-EnvCheck.ps1` 判断环境缺什么，并读懂退出码；
2. 用 `Bootstrap.ps1` 或 `Invoke-EnvSetup.ps1` 完成安装，用 `Deploy.ps1` 建立链接；
3. 在新窗口确认提示符、`z` + TAB、`Ctrl+t` / `Ctrl+r`（PowerShell）、`erge` 四类功能；
4. 用 `erge profile list|disable|enable|theme|doctor|diff` 开关功能或换主题，知道该改仓库哪个文件；
5. 知道缓存放在哪、怎么让某一份缓存失效重建，以及 OneDrive / 管理员 / 集成终端字体的处理方式；
6. 能打开 `config-preview.html` 在 10 秒内判断健康、待处理、当前配置与下一步命令。

---

## 事实核对表

| 文档条目 | 出处 |
| -------- | ---- |
| 三端真源与链接语义 | `README.md:3-5`、`tools/Deploy.ps1:1-8` |
| 克隆地址 | `git remote -v`（`https://github.com/ErgeAIA/TerminalConfig.git`） |
| 体检命令与只读承诺 | `tools/Invoke-EnvCheck.ps1:1-3` |
| 体检状态词 | `tools/Invoke-EnvCheck.ps1:24-31` |
| 体检动作词 | `tools/Invoke-EnvCheck.ps1:32-40` |
| 体检退出码映射 | `tools/env/TerminalEnv.psm1:368-377`、`tools/Invoke-EnvCheck.ps1:88-96` |
| 体检 JSON 四个键 | `tools/Invoke-EnvCheck.ps1:42-50` |
| 依赖项数（14）与 id | `tools/env/deps.json:4-250` |
| Bootstrap 四步与幂等 | `tools/Bootstrap.ps1:1-6`、`tools/Bootstrap.ps1:43-77` |
| Bootstrap 在 Windows PowerShell 下自举 pwsh | `tools/Bootstrap.ps1:26-37` |
| Bootstrap 拿不到 pwsh 时退出 2 | `tools/Bootstrap.ps1:29-33` |
| PowerShell 7 固定版本与 MSI/ZIP 回退 | `tools/env/PwshBootstrap.psm1:1-10` |
| EnvSetup 参数 | `tools/Invoke-EnvSetup.ps1:2-13` |
| EnvSetup 交互键（回车/编号/区间/a/n/q/l） | `tools/Invoke-EnvSetup.ps1:126-145` |
| `-Only` 用 id、未知 id 忽略 | `tools/Invoke-EnvSetup.ps1:77-84` |
| EnvSetup 退出码 | `tools/Invoke-EnvSetup.ps1:7`、`191-208` |
| 非 Windows / 无 pwsh 时退出 3 | `tools/Invoke-EnvSetup.ps1:17-38` |
| `-WhatIf` 不执行且退出 0 | `tools/Invoke-EnvSetup.ps1:122-124`、`169-173` |
| 四类链接与类型 | `tools/Deploy.ps1:26-113` |
| Deploy 先生成两侧产物 | `tools/Deploy.ps1:18-24`（生成器默认 `-Target All`） |
| WezTerm 未安装时跳过 | `tools/Deploy.ps1:91-95` |
| 真实目录先备份；Documents\PowerShell 非链接只警告 | `tools/Deploy.ps1:29-37`、`96-111` |
| 文档目录跟随 OneDrive | `tools/Deploy.ps1:27`、`tools/env/TerminalEnv.psm1:29` |
| 管理员项标为“需人工” | `tools/env/TerminalEnv.Apply.psm1:304-307`（安装）、`336-339`（升级） |
| 字体/Git Bash 为机器级且需管理员 | `tools/env/deps.json:109-134` |
| `erge` 子命令与关键词过滤 | `PowerShell/Modules/TerminalConfig.Profile/TerminalConfig.Profile.psm1:379-395`、`530-603` |
| `erge list` 输出 | `...TerminalConfig.Profile.psm1:571-579` |
| 未命中提示与可用分类 | `...TerminalConfig.Profile.psm1:581-591` |
| `erge profile` 子命令（list / disable / enable / theme / doctor / diff） | `...TerminalConfig.Profile.psm1:907-1129` |
| 改完新开终端生效、Bash 需 Deploy 同步 | `...TerminalConfig.Profile.psm1:820-827`、`857-864` |
| 选择器支持行号/区间/组 id | `...TerminalConfig.Profile.psm1:764-767`、`788-795` |
| 用户选择写入 `profile.local.json` 且不入库 | `...TerminalConfig.Profile.psm1:762`、`.gitignore:18` |
| 分组真源：19 组 + 13 组 | `tools/profile/groups.json`、`tools/profile/help.json`、`tools/profile/Test-GroupManifest.ps1` |
| 两份清单合并 | `PowerShell/Modules/TerminalConfig.Groups/TerminalConfig.Groups.psm1:26` |
| 生成物勿手改 | `Bash/lib/00-colors.sh:5-6`、`Bash/lib/05-groups.sh:5-6` |
| 缓存根与文件 | `PowerShell/Microsoft.PowerShell_profile.ps1:66-74`、`tools/profile/New-ProfileArtifact.ps1:22-25`、`392` |
| Bash 缓存目录与回退 | `Bash/lib/01-cache.sh:5-19` |
| `hardware-<主机名>.txt` 与 `_erge_refresh_hardware` | `Bash/lib/30-welcome.sh:6-13` |
| `zoxide-init.bash` / `omp-init.bash` / `starship-init.bash` | `Bash/lib/50-zoxide.sh`、`Bash/lib/60-prompt.sh` |
| 产物过期自动重建 / 手动生成命令 | `PowerShell/Microsoft.PowerShell_profile.ps1:87-96`、`tools/profile/New-ProfileArtifact.ps1:38-40` |
| 无 PowerShell 一键刷新命令 | 仓库无对应入口；主动重建只有删除缓存或 `New-ProfileArtifact.ps1 -Target PowerShell` |
| `Ctrl+t` / `Ctrl+r` 仅 PowerShell | `tools/profile/groups.json:87-129`（两组 `shells: ["pwsh"]`） |
| 提示符主题真源 | `tools/profile/groups.json` 的 `brand.prompt` / `brand.prompt.starship`；starship 配置 `Shared/starship.toml`；Bash 侧 `Bash/lib/60-prompt.sh` |
| 11 套主题 | `PowerShell/themes/` |
| 配置总览页用途与命令 | `config-preview.html`、`tools/New-ConfigPreview.ps1`、`docs/design/config-preview-dashboard.md` |
| 页面数据出处 | 页面「出处与附录 → 数据出处」；生成器 `tools/preview/TerminalPreview.psm1` |
| 页面 `-Check` 的比对范围 | 稳定投影 = `deps.json` + `groups.json` + `help.json`（含 items）+ 调色板 + 主题文件内容 + 模板；不含机器实况与 gitignore 的 `profile.local.json` |
| 集成终端字体 | `.vscode/settings.json:1-5` |
| 安装日志位置 | `tools/Invoke-EnvSetup.ps1:176`、`tools/env/TerminalEnv.Apply.psm1`（`setup-<ts>.jsonl`） |
