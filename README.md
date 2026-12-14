# TerminalConfig

**把 Windows 终端一次性配好。** 这个仓库打包了 PowerShell、Git Bash 与 WezTerm 三套终端配置和常用工具；克隆后按下面三步执行，就能装好依赖、接上配置，并生成一页属于你机器的总览。

装完你会得到：统一的提示符与配色、`z` 目录跳转、模糊查找与历史搜索快捷键，以及一页随时可查的健康状态。

![TerminalConfig 配置情境仪表盘（夜灯主题）](docs/assets/preview/theme-night-1440.jpg)

## 新用户视角

### 3 步快速开始

不确定要不要装？第 1 步只读，看完再决定；页面首屏也按同样顺序给出这三步。

在仓库根目录执行（完整说明、预期输出与排错见 **[docs/getting-started.md](docs/getting-started.md)**）：

```powershell
# 1. 只读体检：看缺什么、准备做什么，不改系统
pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1

# 2. 安装/修复：装依赖 → 建链接 → 写 Windows Terminal 设置 → 自动复检（无 pwsh 也可用）
powershell -NoProfile -File tools\Bootstrap.ps1

# 3. 生成你的总览页并验收：看到本机健康与待处理项；新开终端后可用 erge 看速查
pwsh -NoProfile -File tools\New-ConfigPreview.ps1
```

- 体检退出码：`0` 必装项全部就绪、`1` 有必装项待处理且至少一项可自动安装/修复、`2` 仍有必装项只能人工处理、`3` 当前不是 Windows。
- 只有 Windows PowerShell 5.1 时，第 1 步把 `pwsh` 换成 `powershell`（同样只读）。
- 仓库里提交的 `config-preview.html` 是脱敏分享版（`-Share`）；自己生成默认是本机版，会显示你的真实路径。
- 需要逐项挑选、预览或只装某几项时，用 `tools\Invoke-EnvSetup.ps1`（支持 `-WhatIf` / `-Only <id>` / `-Yes`）。
- 只重建链接：`pwsh -NoProfile -File tools\Deploy.ps1`（幂等；会先重新生成两侧产物）。

### 核心功能速览

- **分组开关**：`erge profile list` 看当前开了哪些功能，`disable` / `enable` 按行号、区间或组 id 开关，`doctor` 解释某组为什么没生效，`diff` 只看生效项。选择写入 git 忽略的 `profile.local.json`；`enable` / `disable` 会同时重建 PowerShell 与 Bash 产物，新开终端生效（Bash 产物重建失败时按提示运行 `Deploy.ps1` 同步）。
- **命令速查**：`erge` 按分类列出常用命令；`erge <关键词>` 按分类/条目过滤（如 `erge pnpm`）；`erge list` 只列已启用的分类。
- **提示符引擎**：默认 oh-my-posh + unicorn 主题（`PowerShell/themes/unicorn.omp.json`，Git 分支、路径、时间等段由主题渲染，需要 Nerd Font `JetBrainsMono NF`）；可选 `brand.prompt.starship`（`Shared/starship.toml`，输出字形只用 ASCII / 常见 Unicode，无字体依赖，需安装 starship），两者互斥，用 `erge profile enable brand.prompt.starship` / `erge profile enable brand.prompt` 切换。
- **oh-my-posh 换主题**：`erge profile theme` 列出 `PowerShell/themes/*.omp.json` 并标出当前值，`erge profile theme <id>` 切换（只改 `groups.json` 的 `brand.prompt`，重建两侧产物，重启 shell 生效）；切到当前主题不产生 diff，未知主题会报错并列出可选值。
- **快捷键（PowerShell）**：Tab 菜单补全、上下键历史片段搜索、`Ctrl+w` 按词删除、`Ctrl+d` 删字符不退会话、`Ctrl+t` 模糊选文件、`Ctrl+r` 模糊搜历史。
- **智能跳转**：zoxide 的 `z` / `zi`，PowerShell 与 Git Bash 都有 TAB 补全。
- **脚本入口**：`Invoke-EnvCheck.ps1`（只读体检）、`Bootstrap.ps1`（一键引导）、`Invoke-EnvSetup.ps1`（交互安装/修复）、`Deploy.ps1`（建立生效链接）。

## 维护者视角

> 技术说明：本仓库承接原 `PSScript` 项目。PowerShell、Git Bash、WezTerm 定制层的真源都在这里；部署后，`Documents\PowerShell`、`~/.bashrc`、`~/.bash_profile`、`~/.config/wezterm/{config,events}` 都是指向本仓库的链接（目录 junction / 符号链接），改仓库即改生效配置。

### 目录结构

```
TerminalConfig/
├── PowerShell/                      # PowerShell 配置（真源）
│   ├── Microsoft.PowerShell_profile.ps1   # 入口（守卫 + 静态产物快速路径 + 加载器回退）
│   ├── erge-cyberpunk.omp.json            # 自定义备选主题（默认生效 themes/unicorn.omp.json）
│   ├── powershell.config.json
│   ├── themes/                            # 11 套 oh-my-posh 主题（默认生效 unicorn）
│   ├── Modules/
│   │   ├── TerminalConfig.Palette/        # 语义色名唯一色源（Bash 侧 00-colors.sh 由它生成）
│   │   ├── TerminalConfig.Groups/         # groups.json / help.json 校验 + 计划器 Get-ProfilePlan
│   │   ├── TerminalConfig.Profile/        # 加载器 Invoke-ProfilePlan + 各组实现 + erge profile
│   │   ├── CompletionPredictor/           # vendored 预测器（0.1.1）
│   │   ├── PSFzf/                         # vendored 模糊搜索模块（2.7.12）
│   │   └── ZoxidePredictor/               # 自建 z/空格 预测器
├── Bash/                            # Git Bash 配置（真源，模块化）
│   ├── .bash_profile                       # 登录 shell 入口（仅 source .bashrc）
│   ├── .bashrc                             # 入口：非交互守卫 + 解析仓库根 + 加载 lib
│   └── lib/                               # 00-colors（生成）/ 01-cache / 05-groups（生成）/
│                                          # 10-logo / 20-fortune / 30-welcome /
│                                          # 40-aliases / 50-zoxide / 60-prompt
├── Wezterm/                         # WezTerm 定制层（真源）
│   ├── config/                            # appearance/bindings/domains/fonts/general/init/launch
│   └── events/                            # left-status / right-status / tab-title / gui-startup / new-tab-button
│                                          # 基座（入口 wezterm.lua、utils/、colors/、backdrops/）留在 upstream clone
├── Shared/                          # 跨终端共享资源
│   └── starship.toml                      # 可选 starship 提示符配置（brand.prompt.starship）
├── tools/                           # 仓库工具（非终端配置）
│   ├── Bootstrap.ps1                      # 新机 / 新用户一键引导（清单驱动：依赖 + 链接 + WT 设置）
│   ├── Deploy.ps1                         # 一键建立 live 链接（junction + 符号链接）
│   ├── Invoke-EnvCheck.ps1                # 环境体检：检测 + 计划（只读）
│   ├── Invoke-EnvSetup.ps1                # 交互式安装 / 修复（默认全选）
│   ├── Measure-Startup.ps1                # Git Bash 启动耗时测量（只读）
│   ├── Snapshot-Env.ps1                   # 环境快照（采集端；Bash 侧为 snapshot-env.sh）
│   ├── Compare-EnvSnapshot.ps1            # 两份快照的逐条比对
│   ├── profile/                           # 分组真源：groups.json + help.json + 校验器 + 产物生成器
│   ├── env/                               # 声明式依赖清单、检测/执行模块与单测
│   ├── preview/                           # 总览页数据/渲染模块与 HTML 模板
│   └── New-ConfigPreview.ps1              # 生成 config-preview.html 情境仪表盘（-Check / -Contrast）
├── tests/snapshots/                 # 等价性快照基线
├── .github/workflows/ci.yml         # CI：环境模块单测 + 干净运行只读冒烟
├── docs/                            # 文档
│   ├── .ai/                               # 进度 / 决策 / 调试 / 契约变更 / 经验库
│   ├── design/                            # 设计文档（分组化 + 总览页仪表盘）
│   ├── getting-started.md                 # 新用户完整路径
│   └── handoff/                           # 会话交接
├── .vscode/settings.json            # 集成终端字体（Nerd Font）
├── config-preview.html              # 生成产物（配置总览页）
└── AGENTS.md  CHANGELOG.md  README.md
```

### 部署方式

运行 `tools/Deploy.ps1` 建立 live 链接（幂等，可重复执行；会先重新生成两侧产物）：

```powershell
pwsh -NoProfile -File tools\Deploy.ps1
```

它会：
- 把系统「文档」目录下的 `PowerShell`（通常 `C:\Users\<u>\Documents\PowerShell`，被 OneDrive 重定向时自动跟随）建成指向 `PowerShell/` 的**目录 junction**（免提权；已存在且非链接时只警告、不覆盖）；
- 把 `C:\Users\<u>\.bashrc` 建成指向 `Bash/.bashrc` 的**文件符号链接**（提权不足时降级为 loader 文件；已存在真实文件时先带时间戳备份）；
- 把 `C:\Users\<u>\.bash_profile` 建成指向 `Bash/.bash_profile` 的**文件符号链接**（登录 shell 入口，内容仅 source `.bashrc`；提权不足时降级为 loader 文件，真实文件同样先备份）；
- 把 `C:\Users\<u>\.config\wezterm\config` 与 `...\events` 建成指向 `Wezterm/config`、`Wezterm/events` 的**目录 junction**（遇真实目录会先带时间戳备份再建链；未安装 WezTerm 时跳过）。

WezTerm 只收编**定制层**：`config/`、`events/` 两个目录的真源在本仓库；入口 `wezterm.lua`、`utils/`、`colors/`、`backdrops/` 仍是 `~/.config/wezterm` 那个 upstream clone 的内容，追更 upstream 不影响本仓库（取舍见 `docs/.ai/decision-log.md` 的 DEC-004）。

### 新机 / 其他 Windows 用户

在目标账户下运行一次（幂等，可重复执行）：

```powershell
pwsh -NoProfile -File tools\Bootstrap.ps1
```

全新机器还没有 PowerShell 7 时，可以用系统自带的 Windows PowerShell 跑同一脚本；它会先确保 PowerShell 7（有 winget 时用 winget 安装；失败时回退官方 MSI；非管理员且 MSI 因权限失败时改用官方 ZIP 解压到用户目录并写入用户 PATH，全程不需要管理员），再确保 winget（缺失时按用户安装官方 App Installer 及其运行库，无需管理员），然后自动以 pwsh 7 重新执行，无需手动重跑：

```powershell
powershell -NoProfile -File tools\Bootstrap.ps1
```

`Bootstrap.ps1` 是**非交互**入口：按 `tools/env/deps.json` 检测并补齐必装依赖（PowerShell 7、oh-my-posh、zoxide、fzf、JetBrainsMono NF 等）、重建当前账户的 live 链接、把 Windows Terminal 默认 profile 改为 PowerShell 7 并在默认字体未设置时写入 `JetBrainsMono NF`（`settings.json` 含注释无法解析时跳过并提示手动设置；已自定义字体不覆盖），最后复检并列出仍需人工处理的项。需要逐项挑选时用下面的 `Invoke-EnvSetup.ps1`。

生效配置不含机器或用户专属信息：欢迎屏的硬件信息在启动时探测，换机 / 换用户不用改文件。

### 环境体检（只读）

```powershell
pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1
pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1 -Json
```

按 `tools/env/deps.json` 逐项检测（命令/版本、字体、模块、链接、Windows Terminal 设置），并做功能自检（oh-my-posh 渲染、zoxide init、PSFzf 导入），输出每项一句话用途与动作计划。**不安装、不修改任何宿主文件**。

退出码：`0` 必装项全部就绪（可选未装不影响）；`1` 有必装项未就绪，且至少一项带 winget ID 或修复方式；`2` 未就绪的必装项都没有自动处理路径，只能人工；`3` 当前不是 Windows。脚本会先按注册表刷新当前会话 PATH，避免旧 shell 误判「已装为缺失」。

### 交互式安装 / 修复

```powershell
pwsh -NoProfile -File tools\Invoke-EnvSetup.ps1            # 列出清单，默认全选，回车执行
pwsh -NoProfile -File tools\Invoke-EnvSetup.ps1 -Yes       # 不询问，直接执行全选
pwsh -NoProfile -File tools\Invoke-EnvSetup.ps1 -Only fzf,bat -Yes
pwsh -NoProfile -File tools\Invoke-EnvSetup.ps1 -WhatIf    # 只显示将执行的动作
```

清单中每项都有一句话用途，并标出「必装 / 可选」与「需管理员」。交互模式下输入编号（支持 `1,3-5`）切换勾选，`a` 全选、`n` 全不选、`q` 取消，回车按当前选择执行。执行后自动复检并给出「前 → 后」对照，日志写入 `%LOCALAPPDATA%\TerminalConfig\logs\setup-<时间戳>.jsonl`。

退出码：`0` 所选动作全部成功；`1` 有动作失败；`2` 仍有必装项需人工处理；`3` 环境不支持。非管理员会话下，标记「需管理员」的项（如 Git Bash、Nerd Font 的机器级安装）会给出提权提示，不会静默失败。

### 运行测试

```powershell
pwsh -NoProfile -File tools\env\tests\Invoke-Tests.ps1 -Lint
```

需要 Pester 5+ 与 PSScriptAnalyzer。首次可用 `-Install` 自动下载；开发依赖落在 `%LOCALAPPDATA%\TerminalConfig\devmodules`，不进入仓库。

清单与生成物门禁：

```powershell
pwsh -NoProfile -File tools\profile\Test-GroupManifest.ps1
pwsh -NoProfile -File tools\profile\New-ProfileArtifact.ps1 -Check
```

### 缓存与重建

启动缓存根：`%LOCALAPPDATA%\TerminalConfig\cache`（PowerShell 与 Git Bash 共用）。

- PowerShell：`profile.generated.ps1` 按输入文件的 mtime/size 自动失效，新开窗口自动重建；需要强制重建时删除该文件，或运行 `pwsh -NoProfile -File tools\profile\New-ProfileArtifact.ps1 -Target PowerShell`。PowerShell 侧没有单独的一键缓存刷新命令。
- Git Bash：`zoxide-init.bash` 在 zoxide 升级后自动失效；`omp-init.bash` / `starship-init.bash`（仅启用 starship 时）在对应工具或主题文件变更后自动失效；欢迎屏硬件缓存可用 `_erge_refresh_hardware` 清除。
- 安装 / 修复日志：`%LOCALAPPDATA%\TerminalConfig\logs\setup-<时间戳>.jsonl`（不在缓存目录）。

### 持续集成（CI）

[`.github/workflows/ci.yml`](.github/workflows/ci.yml) 在 GitHub Actions 的 `windows-latest` 上依次执行：

1. 运行 `tools/env/tests/Invoke-Tests.ps1 -Install -Lint`（Pester + PSScriptAnalyzer）；
2. 只读体检冒烟：调用 `Invoke-EnvCheck.ps1 -Json`，断言输出是合法 JSON、清单项齐全、`exitCode` 与进程退出码一致、可自动安装的项不被判为需人工，且未创建任何 live 链接。干净 runner 上退出码通常为 `1`；
3. 入口 dry-run 冒烟：运行 `Invoke-EnvSetup.ps1 -Yes -WhatIf`，断言退出码 `0`、WhatIf 段正常收尾且未写执行日志；
4. 分组清单校验与生成物比对：运行 `tools/profile/Test-GroupManifest.ps1` 与 `New-ProfileArtifact.ps1 -Check`，生成物与真源不一致即失败；
5. 脚本语法解析：对 `tools/**` 与 `PowerShell/` 根目录的 `.ps1` / `.psm1` 做 `ParseFile`（不含 vendored 的 `PowerShell/Modules/`）。

CI 全程**不执行 winget 安装、不修改宿主配置**。

### 干净环境验证清单（Windows Sandbox / 新机）

CI 只覆盖检测、单测、生成物比对与脚本语法解析，真实安装、字体注册、管理员提权与交互选择仍需在干净环境手工确认（设计取舍见 `docs/.ai/decision-log.md` 的 DEC-010）：

1. 在干净的 Windows Sandbox 或新 Windows 账户中克隆仓库，用系统自带 Windows PowerShell 运行 `powershell -NoProfile -File tools\Bootstrap.ps1`；
2. 确认它先安装 PowerShell 7、再自动以 pwsh 7 重跑；随后 `Invoke-EnvCheck.ps1` 的必装项全部为 `Ok`、退出码 `0`；
3. 新开 Windows Terminal（PowerShell 7）与 Git Bash：提示符、`z`、TAB 补全正常；PowerShell 侧再确认 `Ctrl+t` / `Ctrl+r`，并检查 Nerd Font 图标无方块；
4. 用普通（非管理员）账户跑 `Invoke-EnvSetup.ps1 -WhatIf`，确认「需管理员」项给出提示而不是静默失败；
5. 在「文档」目录被 OneDrive 重定向的账户上确认链接建在重定向后的路径。

之后**只改本仓库**，运行态自动跟随。也可在仓库根目录直接加载配置：

```powershell
. .\PowerShell\Microsoft.PowerShell_profile.ps1
```

## 依赖

完整清单与检测规则见 [`tools/env/deps.json`](tools/env/deps.json)（15 项）。

- PowerShell 7+（必装）
- Git Bash（随 Git for Windows，必装）
- Windows Terminal（宿主；`wt-settings` 是必装项，`Bootstrap.ps1` 会在已安装时写默认 profile 与字体）
- JetBrainsMono NF（必装；机器级安装需管理员，提示符图标依赖它）
- [oh-my-posh](https://ohmyposh.dev/)（默认提示符主题渲染）
- [starship](https://starship.rs/)（可选提示符引擎 `brand.prompt.starship`，不装不影响默认配置）
- [zoxide](https://github.com/ajeetdsouza/zoxide)（智能目录跳转）
- [PSFzf](https://github.com/kelleyma49/PSFzf)（仓库自带 2.7.12，首次空闲懒加载）
- [fzf](https://github.com/junegunn/fzf)（PSFzf 2.x 运行时依赖）
- [WezTerm](https://wezterm.org/)（可选；只收编定制层，基座保留 upstream clone）
- `bat`、`nvidia-smi`（可选，存在时自动增强）
- `jq`（可选；仅开发 / CI 校验分组清单，不在 Bash 启动路径上）

## 文档

- [新用户上手指南](docs/getting-started.md)：从克隆到验收的完整路径，含失败处置、缓存刷新与可选 starship 切换。
- [决策日志](docs/.ai/decision-log.md)：关键取舍（DEC-NNN）。
- [交接文档](docs/handoff/)：历次会话交接。
- [变更日志](CHANGELOG.md)：版本变更记录。

## 许可证

MIT © 2026 ErgeAIA · 详见 [LICENSE](LICENSE)
