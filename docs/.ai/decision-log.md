---
title: Decision Log
type: decision-log
project: TerminalConfig
updated: 2026-11-30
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

## DEC-014: 专用 ZoxidePredictor 补齐 z / z+空格 的自动提示

- **日期**：2026-11-30
- **背景**：`CompletionPredictor` 对命令名 token 和空格后的空参数一律跳过（源码白名单只含 `cd`/`dir`/`git`/`foreach`/`where` 等），所以输入 `z` 或 `z ` 没有任何预测；用户旧机行为是 `z` 后自动出现 `AIVault`、Tab 切换 `Avalon`。本机 PSReadLine 历史里也没有 `z <目录>` 命令，历史预测同样为空。
- **决策**：新增 `PowerShell/Modules/ZoxidePredictor/`（C# 源码 + 编译 DLL，约 9KB），实现 `ICommandPredictor`：
  - 仅处理整行等于 `z` 或 `z <无空格前缀>`；`z a` 等带参场景仍交给 CompletionPredictor；
  - 候选来自 `zoxide query -l` 的内存缓存：构造时加载一次，之后每 2 秒按 `db.zo` 修改时间决定是否刷新；预测调用本身不启动进程，规避 PSReadLine 插件预测的时间限制；
  - `zoxide.exe` 定位顺序：会话 PATH → `%LOCALAPPDATA%\Microsoft\WinGet\Links` → WinGet Packages，避免旧 PATH 会话失效；
  - 非路径类查询按目录名末段过滤，含空格的路径加单引号；
  - profile 在交互式宿主内 `Add-Type -Path` 后注册，注册失败静默跳过，不影响 Tab 补全。
- **验证**：本地编译通过；`GetSuggestionsForLine` 实测 `z` → 3 条、`z a` → AIVault/Avalon、`z e` → ErgeMD、`z x` → 空；加载 profile 后子系统实现为 `Completion,Zoxide`；语法解析零错误。**未验证**：真实窗口的 inline 渲染、Tab 切换与响应延迟，待用户确认。
- **已知代价**：新增一个针对当前 PS 7.6/.NET 10 编译的二进制；低版本 PowerShell 可能加载失败（失败即跳过）。候选是 2 秒内快照，刚 `cd` 到的新目录最多延迟 2 秒出现。

## DEC-013: 开启预测性 IntelliSense（CompletionPredictor + HistoryAndPlugin）

- **日期**：2026-11-30
- **背景**：用户要求恢复旧机效果——输入 `z` 就自动出现候选提示，而不是按 Tab 才显示。当前 profile 只设了 `PredictionSource History`，新机 PSReadLine 历史里没有 `z` 命令，因此输入时没有提示；zoxide 目录候选本身也不会自动出现。
- **决策**：把 PowerShell 官方的 `CompletionPredictor` 0.1.1（`PowerShell/Modules/CompletionPredictor/0.1.1/`，psd1 + DLL，约 51KB）收入仓库，profile 在交互式宿主下显式按路径导入，并把 `PredictionSource` 改为 `HistoryAndPlugin`；Tab 仍是 `MenuComplete`，两种方式并存。预测视图保持默认 inline（灰色单行，按 → 接受）；需要列表时再改 `-PredictionViewStyle ListView`。
- **验证**：模块在 PS 7.6 / PSReadLine 2.4.5 下可导入；加载 profile 后 `Get-Module CompletionPredictor` 为 0.1.1；profile 语法解析零错误。**未验证**：真实交互窗口的预测渲染、→ 接受与关闭预测后的行为，待用户确认。
- **已知代价**：仓库新增一个官方签名的二进制 DLL；每次输入做预测时会调用补全器（含启动 `zoxide.exe`），毫秒级；模块缺失或被拦时自动退化为仅历史预测，不影响 Tab 补全。

## DEC-012: PowerShell 的 z / zi 采用自定义 TAB 补全（与 Bash 侧同口径）

- **日期**：2026-11-30
- **背景**：zoxide 0.10 的 `init powershell` 只生成 `z` / `zi` 与 prompt 钩子，不生成目录补全；用户要求 PowerShell 也有 Tab 补全。Bash 侧已在 `Bash/lib/50-zoxide.sh` 自写补全。
- **决策**：在 `PowerShell/Microsoft.PowerShell_profile.ps1` 的 zoxide 初始化之后注册 `Register-ArgumentCompleter`，对 `z`、`zi` 用 `zoxide query -l -- <当前词>` 取候选并返回 `CompletionResult`；含空格的路径用单引号包裹、内部单引号翻倍。
- **关键点**：命令级补全器的签名是 `param($wordToComplete, $commandAst, $cursorPosition)`（三参数，与 native 相同）；五参数签名只用于 `-ParameterName` 的参数补全。按五参数写会把整行命令当成待补全词，表现为 Tab 无候选。
- **验证**：加载 profile 后 `CompleteInput` 实测 `z AIV` / `zi AIV` 返回 `D:\Workspace\Code\AIVault`；末段含空格的目录返回 `'D:\Workspace\Code\_zoxide_test\probe space'`（探针已删除）。**未验证**：真实交互窗口的 Tab 手感、循环与菜单补全，待用户确认。
- **已知代价**：每次 Tab 启动一次 `zoxide.exe`（毫秒级）；匹配沿用 zoxide 的路径段语义（中段子串不一定命中）；仅覆盖 `z` / `zi`。

## DEC-011: 环境管理阶段 4：CI 加深（入口 dry-run + 脚本语法解析）

- **日期**：2026-11-30
- **背景**：阶段 3 的 CI 只覆盖检测模块与只读体检；`Invoke-EnvSetup` / `Bootstrap` 入口及其余自维护脚本没有回归保障，「`-WhatIf` 不执行安装」也只在本机全健康（无待办动作）时验证过，未覆盖真正有待办项的路径。用户选择继续做 CI 加深。
- **决策**：
  - CI 新增「入口 dry-run 冒烟」：在干净 runner 上运行 `Invoke-EnvSetup.ps1 -Yes -WhatIf`，断言退出码 `0`、进入并正常收尾 WhatIf 段、未新增 `setup-*.jsonl` 日志；若 runner 恰好全健康则接受「无需变更」早退。不执行 winget、不写宿主文件。
  - CI 新增「脚本语法解析」：对 `tools/**` 与 `PowerShell/` 根目录的 `.ps1` / `.psm1`（12 个自维护脚本）做 `Parser::ParseFile`；不覆盖 `PowerShell/Modules/` 的 vendored 模块，避免上游代码误伤。
  - `Invoke-EnvSetup.ps1` 调用 `Invoke-TerminalEnvPlan` 时显式转发 `-WhatIf:$WhatIfPreference`。实测偏好变量本身能穿透到模块（临时 WT 设置探针：`Changed=False`、`WhatIf=True`），显式转发是把 dry-run 保证写在调用点，不依赖隐式行为。
- **验证**：本地语法解析 12/12 通过；`Invoke-EnvSetup.ps1 -Yes -WhatIf` 在本机健康态退出 `0` 且未新增日志；Pester 36/36、PSScriptAnalyzer 零告警。CI 结果以 GitHub Actions 运行为准，用户确认前不宣称通过。**未验证**：干净 runner 上真正有待办项时的 WhatIf 分支、真实 winget 安装。
- **已知代价**：语法解析不覆盖 vendored 模块与 `.ps1` / `.psm1` 之外的文件；入口 dry-run 以退出码、输出标记与「无新日志」作为「未执行安装」的间接证据，未逐条拦截 winget 调用。

## DEC-010: 环境管理阶段 3：GitHub Actions CI + 干净环境验证口径

- **日期**：2026-11-30
- **背景**：阶段 1/2 的验证都在已配置好的本机完成，仓库尚无 CI；新机 / 新账户 / Windows Sandbox 这类干净环境的失败路径没有回归保障。用户确认进入阶段 3。
- **决策**：
  - 新增 `.github/workflows/ci.yml`，在 `windows-latest` 上运行 `tools/env/tests/Invoke-Tests.ps1 -Install -Lint`，并执行「干净运行冒烟」：调用只读的 `Invoke-EnvCheck.ps1 -Json`，断言 JSON 合法、清单项数与 `tools/env/deps.json` 一致、`exitCode` 与进程退出码一致、缺失但可自动安装的项不被判为 `Manual`，且未创建 live 链接。干净 runner 允许退出码 `1`；CI 不执行 winget 安装。
  - 不在 CI 里缓存 Pester / PSScriptAnalyzer：两个模块体积小，缓存键与 `%LOCALAPPDATA%` 路径都依赖 runner 细节，直接 `-Install` 更稳。
  - 真实安装、字体注册、管理员提权、交互勾选与 OneDrive 重定向无法在 CI 复现，落为 README 的「干净环境验证清单」，由用户在 Sandbox / 新机手工执行。
- **顺带修复**：`Test-Verification` 原先对检测已失败的项仍执行功能自检，把 `Missing` 覆盖成 `Misconfigured`，使干净机器上 oh-my-posh / zoxide 的计划退化为 `Manual`、Bootstrap 不会安装它们；改为仅当检测为 `Ok` 时才做功能自检，并补 1 项单测（共 36 项）。该缺陷由干净运行路径的推演暴露。
- **验证**：本地 Pester 36/36 通过、PSScriptAnalyzer 对两模块与三入口零告警；本机体检仍为 13/13 `Ok`、退出码 `0`。CI 结果以 GitHub Actions 首次运行为准，用户确认前不宣称已通过。**未验证**：真实 winget 安装、字体安装后的会话刷新、非管理员 admin 项、Windows Sandbox 实机全流程。
- **已知代价**：CI 只覆盖检测逻辑与只读冒烟，安装与宿主配置仍依赖手工清单；每次 CI 都从 PSGallery 下载 Pester / PSScriptAnalyzer（未做缓存）。

## DEC-009: 环境管理阶段 2：清单驱动的执行 / 修复与默认全选清单

- **日期**：2026-11-30
- **背景**：阶段 1（DEC-008）只能检测与出计划；`Bootstrap.ps1` 仍维护一份重复的依赖列表且只装 5 项，无法表达链接修复与 WT 配置，也不支持用户按项选择。用户要求「给清单让用户选择（默认全选），同意后开始安装」，并确认进入阶段 2。
- **决策**：新增 `tools/env/TerminalEnv.Apply.psm1` 承接执行：`Invoke-TerminalEnvAction` 按计划动作分发（Install/Upgrade/Repair/Configure/Skip/Manual）；winget 统一 `--exact --source winget --silent --disable-interactivity --accept-*`、900s 超时、失败重试 1 次，并回传退出码与输出尾部；`deploy` 类链接修复在批量执行中只运行一次 `Deploy.ps1`；WT 设置写入从 Bootstrap 抽为 `Set-TerminalWtConfig`（备份、含注释跳过、UTF-8 无 BOM，不覆盖用户自定义字体）；所有动作经 `ShouldProcess` 支持 `-WhatIf`；结果写入 `%LOCALAPPDATA%\TerminalConfig\logs\setup-<ts>.jsonl`。新增 `tools/Invoke-EnvSetup.ps1`：可选缺失项也纳入清单（默认全选），交互输入编号/区间切换、`a`/`n`/`q`，回车执行；支持 `-Yes`、`-Only`、`-WhatIf`；执行后复检并输出前/后对照；退出码 0/1/2/3。`Bootstrap.ps1` 改为非交互清单驱动入口，删除重复依赖表；非 pwsh 7 会话先装 pwsh 再自动以 pwsh 重跑。
- **验证**：Pester 35/35（新增 winget 参数、清单选择解析、WT 写入三种分支、Manual/WhatIf、Deploy 去重、JSONL 日志与命名）；PSScriptAnalyzer 对两个模块与 `Invoke-EnvCheck.ps1`、`Invoke-EnvSetup.ps1`、`Bootstrap.ps1` 零告警；本机 `Invoke-EnvCheck.ps1` 13/13 Ok、退出码 0；`Invoke-EnvSetup.ps1 -WhatIf` 与 `Bootstrap.ps1` 在健康机均为 no-op、退出码 0。**未验证**：真实 winget 安装/升级、卸载 bat 后 `-Yes` 重装、非管理员下 admin 项、干净 Windows Sandbox/VM 与 CI。
- **已知代价**：非管理员会话无法静默提权，admin 项只报「需人工」；字体安装后当前进程可能尚未刷新字体枚举，动作会附「可能需新开终端」提示；WT 默认字体若已被用户改成其他值不会覆盖，复检仍显示配置漂移，需人工决定；winget 对「无可用升级」等业务性非零退出码会按失败报告。

## DEC-008: 环境管理采用「声明式清单 + 只读检测/计划」分阶段落地

- **日期**：2026-11-30
- **背景**：用户要求把仓库变成「能检测、能安装、能修复」的自动化项目，并接受分阶段方案：先只读 detect + plan + verify，验证后再做 apply + repair。现有 `Bootstrap.ps1` 是线性脚本，无法表达「为什么缺、缺什么、准备做什么」，也不便于测试与后续 repair。
- **决策**：新增 `tools/env/deps.json` 作为唯一依赖清单（每项含一句话用途、必需/可选、scope、admin、wingetId、detect、verify、repair）；新增 `tools/env/TerminalEnv.psm1` 提供检测/计划/退出码；新增只读入口 `tools/Invoke-EnvCheck.ps1`（表格与 `-Json`）。状态统一为 Ok/Missing/Outdated/Misconfigured/OptionalMissing/Unknown，动作统一为 Install/Upgrade/Repair/Configure/Skip/Manual。退出码：0 健康、1 可自动修复的必装项、2 需人工、3 环境不支持。检测前按注册表刷新当前会话 PATH；阶段 1 不调用 winget、不写任何文件。开发依赖（Pester 5+、PSScriptAnalyzer）装到 `%LOCALAPPDATA%\TerminalConfig\devmodules`，避免经 junction 混入仓库。
- **验证**：本机实跑 13/13 项 Ok、退出码 0；故意用陈旧 PATH 启动可复现 zoxide/fzf/bat 被误判缺失，加入 PATH 刷新后恢复；Pester 20/20 通过（清单、占位符、计划映射、退出码、path/command/link/wtSettings 检测）；PSScriptAnalyzer 对模块与入口零告警。**未验证**：干净 Windows Sandbox/VM、非管理员且 OneDrive 重定向账户、CI。
- **已知代价**：检测中的 PSFzf 功能自检会启动子 pwsh（约 1-2 秒）；含注释的 WT `settings.json` 只能报 Misconfigured，不会自动改写；apply/repair 尚未实现，`Repair/Configure` 动作当前只给出计划。

## DEC-007: 配置去机器化：硬件启动探测 + Bootstrap 一键引导

- **日期**：2026-11-30
- **背景**：DEC-006 把本机硬件信息写进欢迎屏，换回旧机或换 Windows 账户都要改文件；README 也没有新机 / 新用户的一次性流程。仓库其余机器写死项：`erge-tools.ps1` 的硬件与驱动版本行、`Bash/lib/40-aliases.sh` 的 `C:\Users\GigaByte\.local\bin`、`Bash/.bashrc` 注释里的旧用户名。
- **决策**：欢迎屏硬件行改为启动时探测——PowerShell 读注册表 `CentralProcessor` 与显示适配器类键（独显优先、显存最大者），Git Bash 用 `/proc/cpuinfo` + `nvidia-smi`，缺失时回退 `reg.exe`；`go` 的硬件/驱动行同样改为实测（`Get-MachineHardwareLabel` + `nvidia-smi` 的 driver_version / CUDA Version）；PATH 改为 `$HOME/.local/bin`；新增 `tools/Bootstrap.ps1` 作为新机 / 新用户入口，串联依赖安装、字体检测、`Deploy.ps1` 与 WT 设置（`defaultProfile` → PowerShell 7、`defaults.font.face` → JetBrainsMono NF）；`Deploy.ps1` 与 `New-ConfigPreview.ps1` 的 Documents 路径改用 `[Environment]::GetFolderPath('MyDocuments')`，适配 OneDrive 重定向。
- **验证**：`Get-MachineHardwareLabel` 实测输出 `i7-12700H + RTX 3060 Laptop (6GB)`，Git Bash 欢迎屏一致；`Bootstrap.ps1` 幂等实跑退出码 0（依赖全跳过、链接已存在、WT 判定「已符合要求」）。**未验证**：换回旧机后的探测结果，以及另一个 Windows 账户首次运行 Bootstrap 时的 winget / 字体提权行为。
- **已知代价**：启动多两次注册表读取（PowerShell）与一次 `nvidia-smi`（Git Bash），量级几十毫秒；`Bootstrap.ps1` 对含注释的 WT `settings.json` 不做改写，只提示手动设置；WT 设置属宿主配置、不在仓库。

## DEC-006: 新机部署基线：WT 默认 PowerShell 7 + JetBrainsMono NF，补 fzf 依赖

- **日期**：2026-11-30
- **背景**：此前记录的机器为 GigaByte（AMD 9700X + RTX 5080）与 pwsh 7.7.0；本机为 Administrator（i7-12700H + RTX 3060 Laptop）、pwsh 7.6.10，属全新未配状态：四类 live 链接和全部运行时依赖缺失。WT 默认 profile 指向 Windows PowerShell 5.1，打开默认窗口读不到仓库 profile；PSFzf 2.7.12 导入时报 `Failed to find fzf binary in PATH`，而 README/AGENTS 依赖清单此前未列 fzf。
- **决策**：WT `settings.json` 只做两处最小补丁——`defaultProfile` 改为 PowerShell 7 的 GUID `{574e775e-4f2a-5b96-ac1e-a2962a402336}`，`profiles.defaults.font.face = JetBrainsMono NF`；补装 `junegunn.fzf` 并把 fzf 写入 AGENTS Toolchain 与 README 依赖；欢迎屏硬件行在 PowerShell profile 与 `Bash/lib/30-welcome.sh` 统一改成本机实测值。本次按用户选择只配 PowerShell + Git Bash，WezTerm 未纳入（Deploy.ps1 自动跳过，将来装 WezTerm 仍须先 clone upstream 基座）。
- **验证**：Deploy.ps1 退出码 0，三处链接类型实测 Junction / SymbolicLink；profile 加载仅 2 条重定向环境预期报错；PSFzf 2.7.12 可导入；Git Bash `PROMPT_COMMAND=(_omp_hook __zoxide_hook)`、`z` 函数与 TAB 补全注册正常。**未验证**：真实交互窗口的提示符观感、Ctrl+t/Ctrl+r 与 PSReadLine 预测，待用户开窗确认。
- **已知代价**：WT `settings.json` 属宿主配置、不在仓库，换机需重做这两处补丁；默认 profile 改为 pwsh7 后，Windows PowerShell 5.1 不再作为默认窗口加载（本仓库不提供 5.1 profile）。

## DEC-005: 去掉 WezTerm 启动即最大化，改用显式初始尺寸

- **日期**：2026-09-22
- **背景**：用户反馈 WezTerm 一打开就是最大化、字过小。字号 9.75 是 upstream 作者为小屏设的值；而最大化来自 `events/gui-startup.lua` 里 upstream 写死的 `window:gui_window():maximize()`——它使我在 DEC-004 之后补的 `initial_cols` / `initial_rows` 完全失效（`general.lua` 已设 120x34，但启动事件每次都把窗口拉满）
- **决策**：`fonts.lua` 字号统一为 12（并移除随之不再使用的 `utils.platform` 引用）；`general.lua` 设 `initial_cols = 120`、`initial_rows = 34`；`events/gui-startup.lua` 保留 `mux.spawn_window`（不处理该事件时 WezTerm 也会自建窗口，但保留基座结构以少改动）只删掉 `maximize()` 调用，最大化改由既有键位 `Alt+Ctrl+Enter`（`bindings.lua` 的 `SUPER_REV + Enter` 回调）手动触发。DEC-004 记录的本地定制文件因此由 6 个增至 7 个（新增 `events/gui-startup.lua`），upstream 原样收录降为 5 个
- **验证**：`wezterm show-keys` 加载无 Lua 报错；总览页清单卡的「初始窗口尺寸」格由「未设置」变为指向 `general.lua:13`、`general.lua:14`。**未验证**：新开窗口是否确实以 120x34 出现且横幅 Logo 不再错位——须由用户在 WezTerm 里重开窗口确认（`automatically_reload_config` 只即时改字号，尺寸仅对新窗口生效）
- **已知代价**：改动落在「upstream 原样」文件上，追更该文件时会冲突；这正是 DEC-004 里 junction 遮蔽代价的具体形态

## DEC-004: WezTerm 收编为「仓库存定制层目录 + 基座留 upstream clone」

- **日期**：2026-09-22
- **背景**：`~/.config/wezterm` 不是自有仓库，而是 `github.com/KevinSilvester/wezterm-config` 的**浅克隆**（仅 1 个提交，历史被截断），76M 中 `.git` 38M、`backdrops/` 19M；定制集中在 7 个文件（`config/` 5 个 + `events/right-status.lua` + `.luarc.json`，+159/-93 行）且动手前全部处于未提交状态。照搬 PowerShell/ 的全量入仓会把素材与第三方历史带进本仓库，照搬 `~/.bashrc` 的文件级符号链接则需提权，且 clone 侧 `git checkout`/追更会把链接覆盖回 upstream 版本，定制有静默丢失风险
- **决策**：只把定制层所在目录 `config/`、`events/` 的全量 lua（12 个文件、无素材）收入本仓库 `Wezterm/`，clone 内这两个目录改为指向仓库的**目录 junction**（免提权、与 PowerShell/ 同法，由 tools/Deploy.ps1 幂等建立）；入口 `wezterm.lua`、`utils/`、`colors/`、`backdrops/`、`.git/` 一律保留在 clone 不动，upstream 更新能力不丢。`.luarc.json` 属编辑器配置，不收编
- **验证**：`cmd //c dir /AL ~/.config/wezterm` 显示 `config`、`events` 均为 `<JUNCTION>` 指向 `D:\Workspace\Code\TerminalConfig\Wezterm\*`；`wezterm show-keys` 经链接仍打出 `ALT -→DecreaseFontSize`、`ALT =→IncreaseFontSize`（定制键位即来自仓库副本，原目录已移走），证明改仓库即生效；clone `git status` 干净（经 junction 读回的内容与 HEAD 一致）；迁移前定制已固化为该仓库本地提交 `274fe63`，原目录另有物理备份 `~/.config/wezterm-tree-backup-20260922/`。**GUI 实启**：本环境非交互，仅验到 CLI 侧配置加载，WezTerm 窗口可正常打开由用户 2026-09-22 实测确认。**仍未验证**：upstream 追更时 junction 的遮蔽行为
- **已知代价补充**：`config-preview.html` 的 WezTerm 键位表是「核对真实 `bindings.lua` 后手工填入」的静态内容，生成器不含运行时读取逻辑（README/DEC 均不声称自动同步）；改键位后需手动同步总览页，勿按「产物落后」判定
- **已知代价**：junction 会遮蔽 upstream 对 `config/`、`events/` 的更新，追更需手动 diff；且本仓库收的是「定制层所在目录」而非逐文件定制层，其中 6 个 lua 为 upstream 原样收录（共 12 个，定制 6 个）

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
