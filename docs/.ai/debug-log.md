---
title: Debug Log
type: debug-log
project: TerminalConfig
updated: 2026-12-13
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

## BUG-003: ll / la / lt 无参数调用无任何输出

- **日期**：2026-12-12
- **现象**：Phase 6B 收口后发现，`Invoke-ErgeLl` / `Invoke-ErgeLa` / `Invoke-ErgeLt` 不带参数调用时无任何输出；带 `.` 或路径参数时正常。Git Bash 侧不受影响（`eza` 直接读当前目录）。
- **根因**：`[string[]]$Path` 未绑定且无默认值时是 `$null`，而 PowerShell 中 `@($null).Count` 为 **1**（元素是 `$null`），因此 `if ($targets.Count -eq 0) { $targets = @('.') }` 不触发。eza 收到一个空参数后退出码 0 且不输出；回退分支 `Get-ChildItem -Path @($null)` 同样报错或返回空。
- **修复**：三个函数统一先过滤空值再判断：`$targets = @($Path | Where-Object { $null -ne $_ -and "$_" -ne '' })`，为空才用 `@('.')`；eza 与 `Get-ChildItem` 两条路径共用同一份 `$targets`。新增两项测试：有 eza 桩时断言目标参数为 `.`，无 eza 时断言 `ll/la/lt` 都列出当前目录的 `a.txt`。
- **验证限制**：自动化用 PATH 桩与临时目录，不依赖本机 eza；真实窗口的 eza 配色与字形仍由 Owner 手验。门禁：Pester 130/130、PSScriptAnalyzer clean、`Test-GroupManifest` 0 issue、`New-ProfileArtifact -Check` 一致、`Invoke-EnvCheck` 退出码仍 1。
- **教训**：`@($null)` 不是空数组，这是 PowerShell 的固定语义；凡把未绑定参数转成数组再判 `Count`，必须先过滤 `$null`/空字符串。单元素数组还有第二个坑：用 `if` 表达式赋值会被展开成标量，splat 给原生命令时逐字符传递——两个坑都已在同一函数内以显式数组赋值规避。

## BUG-002: 60-prompt.sh 删除早退后，关闭提示符组仍加载 oh-my-posh

- **日期**：2026-12-12
- **现象**：Phase 6A 引入 starship 分支时删掉了旧的 `[ "${_ERGE_GROUP_brand_prompt:-1}" = "1" ] || return 0` 早退，但新增的 `_erge_prompt_group` 变量从未参与判断。Git Bash 中 `_ERGE_GROUP_brand_prompt=0`、`_ERGE_GROUP_brand_prompt_starship=0` 后 source `Bash/lib/60-prompt.sh`，实测 `OMP_LOADED`、`PROMPT_COMMAND=[_omp_hook]`——`erge profile disable brand.prompt` 在 Bash 侧失效；两组都关时还会落到自绘提示符或 omp。
- **根因**：60-prompt.sh 的 omp 分支条件只判断 `command -v oh-my-posh`，最终 `else` 也只看 `_erge_use_starship`，没有把 `_erge_prompt_group` 纳入；同时缺少「两组都关」的提前返回。
- **修复**：文件头在读取两个分组开关后，若 `brand != 1` 且 `starship != 1` 立即 `return 0`（保留 shell 默认提示符）；omp 分支与自绘兜底分支都增加 `_erge_prompt_group = 1` 条件。语义矩阵与 PowerShell 产物一致：两组都关不接管；starship 可用优先；brand+omp 可用走 omp；brand+omp 缺失自绘；starship 开启但缺失且 brand 关闭时保持默认（不私自启用已关闭的 brand.prompt）。
- **验证限制**：新增 `tools/env/tests/PromptRuntime.Tests.ps1`，用 Git Bash 运行时 harness（shell 函数桩替代真实工具、隔离 PATH/HOME）覆盖 6 条语义；无 Git Bash 时 Skip。真实交互窗口的提示符观感仍由 Owner 手验。
- **教训**：重构分支时删除早退条件，必须把被删条件对应的状态变量接入所有出口；只靠「默认值看起来没变」的静态检查会漏掉运行时回归。对 shell 启动文件，单元测试要跑真实 shell 而不是只比对生成物文本。

## BUG-004: CI 干净 runner 上 3 个主题预览测试失败（当前主题被引擎状态绑死）

- **日期**：2026-12-13
- **现象**：CI run 48995132300 的「环境模块测试与干净运行冒烟」中 Pester 199 通过 / 3 失败 / 3 跳过，失败全在 `Preview.Tests.ps1`：`当前主题、主题文件与切换命令都从 groups.json 当前选择推导` 期望 `unicorn`；`页面主题区带主题文件标签…` 期望 `themeFileLbl` 是 `PowerShell/themes/<x>.omp.json`；`主题 pill 带真实文件路径…` 期望 `data-current="true"`。本机全绿，因为本机装了 oh-my-posh。
- **根因**：`Get-PreviewThemeSet` 只在 `brand.prompt.Status = loaded` 时读取清单里的 `poshTheme`；干净 runner 未装 oh-my-posh，计划器把该组判为 `skipped`，于是 `CurrentTheme` 回落成 `unknown`、`ConfigPath` 为空，页面写出 `—`，所有 pill 的 `data-current` 都是 `false`。测试又把「当前主题」直接等同于「提示符渲染成功」，属于环境依赖断言。CI 的 `-SkipPrompt` 只是放大问题，不是根因。
- **修复**：主题与文件改为从已解析清单推导——`brand.prompt` 为 `loaded` 或 `skipped` 时都读 `poshTheme`，设置 `CurrentTheme` / `ConfigPath` / `CurrentFile` / `CurrentCommand`；`Engine` 仅在 `loaded` 时为 `oh-my-posh`，`skipped` 时保持 `none` 并新增 `EngineMissing = true`、`ThemeConfigured = true`。页面在引擎缺失时显示「当前引擎：引擎缺失（未生效）」「当前主题：已配置：unicorn · 引擎缺失未生效」并附原因；主题 pill 改为按清单全量渲染（不再要求有可渲染 HTML），无预览时给出说明。`brand.prompt` 为 `disabled` 时仍保持 `unknown`，不把用户主动关闭的组说成当前主题。`erge profile theme` 未改。
- **验证限制**：本机有 oh-my-posh，无法真实卸载复现；用合成计划（`Status=skipped`）先把新断言跑红，再改产品代码转绿；另用 `Invoke-EnvCheck -Json` 的真实清单把 oh-my-posh 状态改为 `Missing`，经 `Get-PreviewSnapshot -EnvCheckOverride` 生成完整页面并截图。未在 GitHub Actions 上实跑。
- **教训**：页面展示的「当前值」应来自清单/选择层这类确定输入，而不是「本机工具是否装好」这类运行时结果；运行时只决定「是否生效」。测试断言同样要按清单推导，环境差异只用来切换生效状态分支，不能作为期望值的来源。

## BUG-005: CI 干净 runner 上「无需处理」结构断言失败（状态依赖）

- **日期**：2026-12-13
- **现象**：推送 `8d50d48` 后 CI run 49071001579 的「环境模块测试与干净运行冒烟」失败：Pester 222 passed / 1 failed / 3 skipped，唯一失败在 `Preview.Tests.ps1:1076`：`$script:Html | Should -Match '没有需要你执行的修复动作。</p><p class="note">'`。本机同版本 226/226。
- **根因**：该断言直接匹配 all-clear 分支的运行期文案。干净 runner 缺 oh-my-posh 等必装依赖，`Actions.Count > 0`，「需要你处理」面板渲染动作卡而不是全清提示，字面量自然不存在；本机恰好无必修动作，断言才成立。属于把「本机健康状态」写进测试期望，与 DEC-038 / BUG-004 同类。
- **修复**：只改测试。把断言改为结构不变量：`<p …>` 闭合前不得再出现 `<p`；并用 `New-FakeSnapshot` + `Format-PreviewHtml` 合成「无动作 + 有可选」「无动作 + 无可选」「有修复动作」三种输入，分别锁定 all-clear 的正文与 note 为并列兄弟、无 note 分支不补 note、动作卡分支不出现全清文案。真实页面按当前状态走对应分支断言，两种状态都成立。
- **验证限制**：本机无法真实卸载全部必装依赖重启 runner；用「临时修改 `deps.json` 的 oh-my-posh detect/verify target 为不存在 → 跑完整 Pester → 按原哈希恢复」模拟缺依赖，得到 226/226，且探针确认该态 `Actions=1`、走动作卡分支、非法 `<p>` 嵌套 0。GitHub Actions 未重跑。
- **教训**：测试期望只能来自确定输入或结构约束，不能来自「本机恰好健康」这类运行时状态。页面有多健康状态分支时，应显式合成每种分支输入并分别断言，而不是挑一个本机路径断言字面量。

## BUG-007: CI 干净 runner 上「本机版仍渲染真实路径」断言失败（依赖 live 链接/EnvCheck）

- **日期**：2026-12-13
- **现象**：CI run 49114124564 的 `Preview.Tests.ps1:1843` 用例「本机版仍渲染真实路径，供生成者自己排错」失败：断言 `$script:RepoRoot` 出现在本机版 HTML 中。本机 255/255，干净 runner 才失败。同类问题第三次（BUG-004 / 005 / 006 之后）。
- **根因**：本机模式并不会无条件把 `RepoRoot` 渲染进页面。它只通过两条运行时数据出现：`Get-PreviewLinkState` 的 `Target`（live 链接存在且指向仓库时）和 EnvCheck 明细的 `Detected`（本机体检报告链接目标）。干净 runner 上 live 链接缺失、EnvCheck 也报 missing，两者都为空，页面自然不含仓库路径；本机恰好部署了链接且 EnvCheck 正常，断言才通过。测试把「本机运行时状态」当成了「本机模式必然渲染」。
- **修复**：只改测试，不动生成器/模板。BeforeAll 显式构造五条「已就位」的合成链接（`Target` 指向 `$script:RepoRoot`，`Path` 位于 `$env:USERPROFILE`），复制快照后覆盖 `Links` 再渲染本机版 HTML；用例先自检 fixture（5 条 Target 都在仓库根下、5 条 Path 都含用户目录），再断言 HTML 含仓库路径与用户目录。分享版「0 命中」用例保持不变。另把同 Describe 的「脏标记」用例补上 `Git.Available=$true` / `Short='testsha'`，去掉对 runner 是否安装 git 的依赖。
- **验证限制**：无法在本地真实移除 live 链接；用探针复现干净态——快照 `Links=@()` 且清空所有 `EnvItem.Detected` 后，旧断言所需的本机版 HTML **不含** `RepoRoot`（复现 CI 根因）；套用合成链接 fixture 后 HTML 含 `RepoRoot` 与 `USERPROFILE`（修复生效）。本机全量 **255/255**、PSScriptAnalyzer clean；deps oh-my-posh 探测目标临时改不存在后恢复，全量 **254 passed / 0 failed / 1 skipped**；`-Check -Share` 一致（300.3 KB · stable `e3c5192bd25f`）、`-Contrast` 两主题各 40/40。GitHub Actions 未重跑。
- **教训**：本机模式≠必然渲染真实路径；路径能否出现取决于 live 链接与 EnvCheck 两项运行时输入。凡断言「本机版含 X」，必须显式构造会让 X 出现的输入，或直接断言数据字段；不能拿本机已部署状态当默认。

## BUG-006: CI 干净 runner 上「移动端下一步」判定断言失败（live 链接注入动作）

- **日期**：2026-12-13
- **现象**：推送 `9bd5077` 后 CI run 49080114598 的「环境模块测试与干净运行冒烟」失败：Pester 236 passed / 1 failed / 3 skipped。唯一失败在 `Preview.Tests.ps1:1419`：`$healthyVerdict | Should -Match 'class="verdict-next" data-verdict-next="first-use"'`。本机 240/240，干净 runner 才失败。
- **根因**：用例的「健康态」fixture 虽然用 `New-EnvOverride -ExitCode 0` 合成 EnvCheck，但 `Get-PreviewSnapshot` 还会按本机 live 链接状态追加动作——`wezterm-*` 链接缺失时 `Get-PreviewLinkState` 报 missing，快照在 `$actions` 尾部注入一条 `wezterm-links` Repair 动作（`TerminalPreview.psm1:1462-1473`，与 EnvCheck 无关）。本机部署了 WezTerm 链接（`~/.config/wezterm/{config,events}` 均指向仓库），动作数为 0，`Format-PreviewVerdictNextHtml` 走 `first-use` 分支；干净 runner 无此链接，动作数为 1，判定走 `actions` 分支，断言失败。与 BUG-004/005 同类：测试用本机运行时状态当期望值；同文件的 `EnvCheck 不可用`（`-notlike 'wezterm-*'`）与「只有 Install 动作」两处早已显式规避该注入，本用例漏了。
- **修复**：只改测试，不动模板/生成器/文案。健康态 fixture 在 `Get-PreviewSnapshot` 之后显式 `$healthy.Actions = @()`（与既有 `New-FakeSnapshot` 同法），锁定「无动作的健康态」分支；动作分支仍由 `New-FakeEnvItems -AllMissing` 覆盖（动作数 > 0，wezterm 注入不影响结论）。未放宽断言。
- **验证限制**：无法真实卸载 WezTerm 链接重启 runner；用 `$env:USERPROFILE` 指向不存在目录（`Get-PreviewLinkState` 在调用期读取 `$env:USERPROFILE`，不改任何 live 文件）模拟干净 profile：修复前探针实测 `data-verdict-next=actions`（复现失败），修复后 `Preview.Tests.ps1` 该模拟下 **102/102**；另按 DEC-045 法（临时把 `deps.json` 的 oh-my-posh detect/verify target 改为不存在，跑完按原 SHA256 恢复、`git diff` 为空）全量 **240/240**。GitHub Actions 未重跑。
- **教训**：`Get-PreviewSnapshot` 的 `-EnvCheckOverride` 只替换 EnvCheck 结果，不替换 live 链接检测；任何「期望零动作/健康态」的用例都必须显式清空或过滤 `wezterm-*` 注入，不能假设本机已部署 WezTerm。干净 runner 模拟若只改 deps 探测目标，不会触发这条链接注入路径，须单独隐藏链接或改用 USERPROFILE 隔离。
