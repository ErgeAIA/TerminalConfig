---
title: Decision Log
type: decision-log
project: TerminalConfig
updated: 2026-12-14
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

## DEC-062: v0.1.2 发版准备（只开 PR，不合并/不打 tag/不发 Release）

- **日期**：2026-12-14
- **背景**：`v0.1.1` tag = `292e962`，其后 `main` 累计 3 个提交：DEC-059（缺 pwsh 自动装 PowerShell 7）、DEC-060（缺 winget 自动装 App Installer）、DEC-061（依赖版本下限 / PATH `REG_EXPAND_SZ` / GUID 临时名 + SHA-256 / 文档顺序更正）。按 v0.1.1 的发版范式准备 v0.1.2，发版动作由 Owner 批准后由主会话执行。
- **决策**：
  - 分支 `release/v0.1.2`，基线 `1d403a1`；`VERSION` 0.1.1 → 0.1.2，作为唯一版本源。
  - `CHANGELOG.md` 在 2026-12-14 下新增 `### 0.1.2` 小节，按「新增 / 变更 / 修复」记录 3 个 DEC 的用户可见变化；历史条目不改写、不重排。
  - 新建 `docs/release/v0.1.2.md`（以 v0.1.1 为骨架，只写 v0.1.1 之后的用户可见变化与沿用/新增的已知限制）与 `docs/release/v0.1.2-checklist.md`（逐项预检、门禁原始输出、截图审计、发版动作）。
  - `config-preview.html` 用 `-Share` 重新生成，页首徽标 `v0.1.2`；15 张当前展示截图（hero 5 / dashboard 6 / theme 3 / og 1）按既有尺寸与 JPEG 质量用 Playwright + 本机 Chrome 重拍，历史 DEC 证据图不重拍。
  - 本 PR 只动版本、CHANGELOG、发布材料、生成物与截图；不改 `tools/**` 代码、不改 `deps.json`、不合并、不打 tag、不建 Release、不直接 push main。
- **验证**：`VERSION` = `0.1.2`、页面徽标 `GitHub v0.1.2`；`-Check -Share` `OK: 页面与清单真源一致（302.5 KB · stable=0f31f482f2c4）`；页面 309,715 字节 ≤ 327,680；`-Contrast` 夜灯/晨光各 40/40（最低 3.91:1 / 3.45:1）；Pester **335 passed / 0 failed / 0 skipped** + PSScriptAnalyzer clean；`Test-GroupManifest` groups=20 helpGroups=14 total=34；`New-ProfileArtifact -Check` 一致；15 张截图控制台错误 0。PR [#5](https://github.com/ErgeAIA/TerminalConfig/pull/5) CI run 49220706080 success（干净 runner 331 passed / 0 failed / 4 skipped，PSScriptAnalyzer clean，`-Check -Share` stable 一致 303.4 KB）。
- **未验证**：PR CI 最终结果；干净 Windows Sandbox 真实安装（因继承宿主失效代理，winget 源索引下载未验证）；代理受限环境；arm64 实机；非 Windows 实机。合并 / tag / Release 未执行。

## DEC-061: Bootstrap 加固：依赖版本下限、PATH 原类型回写、哈希校验与临时名

- **日期**：2026-12-14
- **背景**：Bootstrap 只读代码评审结论 Needs changes：0 Critical / 4 Important / 9 Minor。本轮修 4 个 Important（I1 依赖只比包名、I2 文档与实现顺序矛盾、I3 PATH 整串回写破坏 `REG_EXPAND_SZ`、I4 固定临时名且无哈希校验）与 4 个指定 Minor（M1 `MsiSwitches` 死属性、M2 winget 别名等待过短、M3 `Get-Command` 未限定 Application、M7 下载异常残留半截文件），为 v0.1.2 扫清阻断；不改第 0 / 0.5 步顺序、不改 `VERSION`、不动 `tools/preview/**` 与 `deps.json` 项。
- **决策**：
  - **I1 依赖版本下限**：新增 `BootstrapCommon.psm1` 之外的模块内常量 `$script:DependencyMinimumVersions`（VCLibs 14.0.33519.0、VCLibs.UWPDesktop 14.0.33728.0、WindowsAppRuntime 8000.616.304.0）；`Get-WingetBootstrapDependencyState` 用 `Get-AppxPackage -Name` 返回的最高 `Version` 与下限比较，低于下限视为需安装，`Detail` 写明「已装 x，低于要求 y」；`Test-WingetBootstrapDependency` 保留为布尔包装。发布方若提供 `DesktopAppInstaller_Dependencies.json`，`Invoke-WingetBootstrapEnsure` 会在依赖分支尝试下载并由 `ConvertFrom-WingetBootstrapDependencyManifest` 解析（支持 `dependencies` 数组、根数组与包名→版本映射），解析成功时覆盖内置下限；下载或解析失败只提示并按内置下限继续，不算失败。
  - **I2 文档顺序**：不改代码顺序（先保 pwsh 7、再保 winget 是已发布行为）。README、`docs/getting-started.md`（两处）改成真实顺序，并写明无管理员时 MSI 权限失败会回退官方 ZIP + 用户 PATH；CHANGELOG 不改历史条目，另加当日「修复」条更正措辞。
  - **I3 PATH 写回**：新增 `BootstrapCommon.psm1` 的 `Join-BootstrapPathText`（纯函数）与 `Get/Set-BootstrapUserPathValue`（注册表薄封装）。读取用 `RegistryKey.GetValue(..., DoNotExpandEnvironmentNames)`，保留 `%VAR%` 原文；原值为 `REG_EXPAND_SZ` 时按 `REG_EXPAND_SZ` 写回，否则 `REG_SZ`；已包含目标目录时不写；追加保留原顺序与空段（不做 `Where-Object { $_ }` 重排）；合并后超过 32767 字符时跳过写入并 `Write-Warning`。`Add-PwshBootstrapUserPath` 与 `Add-WingetBootstrapWindowsAppsPath` 的持久用户 PATH 部分都委托给该公共函数。
  - **I4 临时名与哈希**：新增 `Get-BootstrapTempFilePath`（`bootstrap-<GUID><后缀>`），PowerShell MSI/ZIP、winget bundle/依赖 zip/解压目录、摘要与清单临时文件全部改用唯一名。下载后校验 SHA-256：winget 两个资产分别与发布方 64 字节摘要文件比对；PowerShell MSI/ZIP 与 `hashes.sha256` 中对应文件名行比对（`Read-BootstrapTextFile` 支持 UTF-16 BOM）。摘要文件下载失败打警告继续并记录「未校验」；哈希不匹配立即抛错中止该安装，临时文件在 `finally` 中清理；`Save-*Download` 在下载异常时也删除半截文件。
  - **Minor**：M1 删除 `MsiSwitches`，新增纯函数 `Get-PwshBootstrapMsiArgumentList` 并由 `Install-PwshBootstrapMsi` 使用；M2 winget 别名等待改为默认 30 秒 / 2 秒间隔（`Get-WingetBootstrapAliasWaitSetting` 可读），失败文案区分「App Installer 已注册但别名未生效」；M3 全部 `Get-Command` 加 `-CommandType Application`；M7 见 I4 的下载异常清理。
  - 测试只用 mock / 临时目录 / HKCU 临时测试键：不联网、不调用 winget、`Add-AppxPackage` 或 `msiexec`；真实资产名固定为 `x64/Microsoft.VCLibs.140.00_14.0.33519.0_x64.appx`、`x64/Microsoft.VCLibs.140.00.UWPDesktop_14.0.33728.0_x64.appx`、`x64/Microsoft.WindowsAppRuntime.1.8_8000.616.304.0_x64.appx` 用于钉住文件名模式。新增 `BootstrapCommon.Tests.ps1`，并更新 `Bootstrap.Tests.ps1`、`WingetBootstrap.Tests.ps1` 与 `Invoke-Tests.ps1` 的测试 / lint 清单。
- **验证**：全量 `Invoke-Tests.ps1 -Lint` **335 passed / 0 failed / 0 skipped** + PSScriptAnalyzer clean；`New-ConfigPreview.ps1 -Check -Share` 一致（301.4 KB · stable `a9fb19fb8587`）；用真实发布摘要文件探测解析：winget bundle `b2e5161a…627a3c`、依赖 zip `30201a7a…b500a0`、PowerShell x64 MSI `630c66f5…9bdb87`、x64 ZIP `6be9b24d…a463a`，均与 `curl` 原文一致。
- **未验证**：Windows Sandbox / 干净机器上的真实安装全流程（`Add-AppxPackage`、`msiexec`、真实大文件哈希耗时未实跑）；arm64 实机；发布方 `DesktopAppInstaller_Dependencies.json` 实际是否存在与 schema（当前按可选、失败回退处理）；CI 需推送后确认。

## DEC-060: Bootstrap 缺 winget 时按用户安装 App Installer

- **日期**：2026-12-14
- **背景**：Windows Sandbox 实测（2026-12-14，PS 5.1、无 winget、无 pwsh）在 DEC-059 后已能装好 PowerShell 7，但随后 oh-my-posh、zoxide、fzf、Nerd Font、Git Bash 等 20 项全部以 `winget 退出码 127：未找到 winget` 失败（证据：`bootstrap.log`，item 65）。Owner 选定「缺 winget 时自动安装 App Installer」。
- **决策**：
  - 新增模块 `tools/env/WingetBootstrap.psm1`（`Invoke-WingetBootstrapEnsure`），在 `tools/Bootstrap.ps1` 的 PowerShell 7 就绪之后、`Get-TerminalEnvState` 之前调用；模块化以便 Pester mock 覆盖，脚本仍保持薄入口。
  - 版本固定为 **winget-cli v1.30.320**（2026-12-14 查询 GitHub Releases 的最新稳定版，与本机 `winget --version` 一致），运行时只访问固定 GitHub release 资产 URL，不调用 GitHub API、不需鉴权：
    - `Microsoft.DesktopAppInstaller_8wekyb3d8bbwe.msixbundle`
    - `DesktopAppInstaller_Dependencies.zip`（VCLibs 14.00、VCLibs 14.00.UWPDesktop、Windows App Runtime 1.8 的按架构 appx）
  - 分支：① `winget` 可用 → 零下载、零安装，输出版本；② App Installer 已注册但别名不在 PATH → 只刷新 PATH（会话 + 持久用户 PATH 的 `%LOCALAPPDATA%\Microsoft\WindowsApps`）并复检，不重新安装；③ 完全缺失 → 下载 bundle，`Add-AppxPackage` 按用户注册（无需管理员、不弹 UAC）。
  - 依赖只在 bundle 返回 `0x80073CF3`（依赖/冲突校验失败）时才下载依赖 zip，按 VCLibs → VCLibs.UWPDesktop → Windows App Runtime 顺序补齐；`Get-AppxPackage` 已存在的框架跳过，bundle 安装成功后重试一次。已知错误区分处理：`0x80073CFB`（已安装）与 `0x80073D06`（更高版本已安装）视为成功；`0x80073D02`（包占用）等待 2s 重试一次；`0x80073CF3` 走依赖分支；其余错误保留 HRESULT 与消息。依赖安装失败时不重试 bundle。
  - 下载跟随重定向（`MaximumRedirection 10`），并在落盘后校验扩展名（`.msixbundle` / `.zip`）与最小体积（bundle ≥100 MiB、依赖 zip ≥80 MiB）；下载超时 120s、`winget --version` 30s、`winget source update` 180s；设置 TLS 1.2。安装成功后执行一次 `winget source update --disable-interactivity`（**不带** `--accept-source-agreements`：该参数属于 install/upgrade，`source update` 会报「无法识别参数名称」，沙盒复测已复现）；若 update 非零，先 `winget source reset --force --disable-interactivity` 再 update 一次。该步骤非致命（现有 `TerminalEnv.Apply.psm1` 仍带 `--accept-source-agreements --accept-package-agreements`）。
  - 失败路径：输出一行进度与可复制的一行手动命令（下载 bundle + 依赖 zip、解压后按 `Add-AppxPackage` 安装），然后**继续**原有检测/执行计划，不改变原有退出码语义与已能成功的 Deploy 分支；幂等：winget 可用时第 0.5 步零动作。
  - 测试：新增 `tools/env/tests/WingetBootstrap.Tests.ps1` 25 条 mock 用例（URL/版本、架构映射、依赖选择与顺序、下载校验、HRESULT 解析、已安装/占用/依赖错误、PATH 刷新、已有 winget、已有 App Installer、依赖安装失败、安装失败手动命令、source update/reset 参数与回退、脚本接线），不联网、不调用 winget、不执行 `Add-AppxPackage`。`Invoke-Tests.ps1` 加入该测试与模块 lint 目标。
  - README 与 `docs/getting-started.md` 的 winget 前置说明同步为「Bootstrap 会先确保 winget，缺失时按用户安装 App Installer 及依赖」。
- **验证**：`Invoke-Tests.ps1 -Lint` **294 passed / 0 failed / 0 skipped**（原 269 + 新增 25）+ PSScriptAnalyzer clean；`New-ConfigPreview.ps1 -Check -Share` 一致（301.4 KB · stable `a9fb19fb8587`）、`-Contrast` 夜灯/晨光各 40/40（最低 3.91:1 / 3.45:1）、`Test-GroupManifest` `groups=20 helpGroups=14 total=34`、`New-ProfileArtifact -Check` 一致；页面 308,607 bytes ≤ 327,680。对 v1.30.320 的 bundle 与依赖 zip URL 做 HEAD/Range 检查：bundle 219,133,260 bytes、依赖 zip 97,803,581 bytes，均可达；依赖 zip 中央目录确认包含 x64/arm64/x86 的 VCLibs 与 WindowsAppRuntime.1.8。PR [#3](https://github.com/ErgeAIA/TerminalConfig/pull/3) 修复提交 `5111aaf` 的 CI run 49212686496 success：290 passed / 0 failed / 4 skipped（干净 runner 跳过 live 链接与提示符引擎用例），PSScriptAnalyzer clean。
- **未验证**：Windows Sandbox 中真实缺 winget 环境的安装全流程（`Add-AppxPackage` 未在本机执行，按任务由协调员复测）；arm64 实机；Owner 对进度与手动命令文案的验收。

## DEC-059: Bootstrap 缺 winget 时自动下载 MSI 安装 PowerShell 7

- **日期**：2026-12-14
- **背景**：Windows Sandbox 实测（2026-12-14，PS 5.1.26100、无 winget、无 pwsh）中 `powershell -NoProfile -File tools\Bootstrap.ps1` 4 秒后以退出码 2 结束，EnvCheck 与页面生成均被跳过；原第 0 步只在 winget 存在时尝试安装 pwsh。Owner 选定：缺 winget 时下载官方 MSI 自动安装 PowerShell 7，再以 pwsh 自动重跑。
- **决策**：
  - 第 0 步逻辑抽到新模块 `tools/env/PwshBootstrap.psm1`（`Invoke-PwshBootstrapEnsure7`），`Bootstrap.ps1` 只负责导入模块、打印进度、失败时给一行手动命令并 `exit 2`。模块化是为了让分支可用 Pester mock 覆盖，脚本本身保持薄入口。
  - 版本固定为 **7.6.11**（LTS，2026-12-08 发布），来源 `https://github.com/PowerShell/PowerShell/releases/tag/v7.6.11` 与 `https://learn.microsoft.com/powershell/scripting/install/powershell-support-lifecycle`；运行时只访问固定下载 URL，不调用 GitHub API，避免鉴权与限流。架构按 `PROCESSOR_ARCHITECTURE` 选择：`ARM64` → arm64，其余 → x64。
  - 分支顺序：① 已有 pwsh → 直接跳过；② 有 winget → 保持原命令与行为（`winget install --id Microsoft.PowerShell ...`）；③ winget 安装后仍无 pwsh，或本来没有 winget → 下载官方 MSI，`msiexec /i <msi> /qn /norestart ADD_PATH=1` 静默安装；④ 非提升会话且 MSI 返回 1603/1625/1620 → 免管理员回退：下载官方 ZIP 解压到 `%LOCALAPPDATA%\Microsoft\PowerShell\7` 并写入用户 PATH，不弹 UAC。每步一行进度；安装后刷新会话 PATH 再探测 pwsh。
  - 失败路径统一返回手动一行命令（`iwr <msi> -OutFile ...; Start-Process msiexec ... -Wait`）并退出 2；下载超时 120s、安装器超时 900s，超时即结束进程，不挂起。幂等：pwsh 可用时第 0 步不产生任何动作。
  - 测试只用 mock：URL/架构/MSI 参数构造、已有 pwsh、缺 winget、winget 成功/失败、ZIP 回退、权限码与提升会话边界、全部失败的手动命令；不联网、不调用 winget 或 msiexec。README 与 `docs/getting-started.md` 的 winget 前置说明同步为「仅缺 PowerShell 7 时不需要 winget」。
- **验证**：`Invoke-Tests.ps1 -Lint` **269 passed / 0 failed / 0 skipped**（原 255 + 新增 14）+ PSScriptAnalyzer clean；`New-ConfigPreview.ps1 -Check -Share` 一致（301.4 KB · stable `a9fb19fb8587`）、`-Contrast` 夜灯/晨光各 40/40（最低 3.91:1 / 3.45:1）、`Test-GroupManifest` `groups=20 helpGroups=14 total=34`、`New-ProfileArtifact -Check` 一致；页面 308,607 bytes ≤ 327,680。Windows PowerShell 5.1 实测可导入模块并构造 x64 URL/手动命令；对 v7.6.11 的 win-x64/arm64 MSI 与 ZIP 资源 URL 做 HEAD 检查均可达（200）。
- **未验证**：Windows Sandbox 全流程真实安装（MSI 与 ZIP 回退均未在真实缺 winget 环境执行，按任务由协调员复核后复测）；Owner 对进度输出与手动命令文案的验收。

## DEC-058: v0.1.1 收口：主检出重生成分享版页面并重拍当前截图

- **日期**：2026-12-13
- **背景**：DEC-057 在隔离 worktree 完成初版后，复核发现两处问题：① worktree 的 live 链接指向主检出 `D:\Workspace\Code\TerminalConfig`，`-Share` 只替换当前检出根与用户目录，页面把主检出绝对路径原样写入，主检出 `-Check -Share` 直接失败；② DEC-057 记录的截图只在旧图上更新版本字符串，stamp 与 HEAD 仍是旧值。PR #1 已存在（HEAD `00e4343`），本轮不新建分支/PR，在项目工作区接管收口。
- **决策**：
  - 在项目工作区 `D:\Workspace\Code\TerminalConfig` checkout `release/v0.1.1`，用 `-Share` 重新生成 `config-preview.html`；主检出 live 链接健康，页面回到「生成时健康 · 退出码 0 · 待处理 0」。
  - 按既有 Playwright recipe 从该页面重拍 15 张当前展示截图（hero 5、dashboard 6、theme 3、og 1），尺寸/质量保持原值；历史 DEC 证据图保留原状，避免改写既往决策现场。
  - 发布说明与预检清单的验证数字改为本轮主检出实测；DEC-057 的 worktree 数字保留为历史，不回写。
- **验证**：`-Check -Share` `OK: 页面与清单真源一致（300.4 KB · stable=a9fb19fb8587）`；页面 307,627 bytes ≤ 327,680；`-Contrast` 夜灯/晨光各 40/40（最低 3.91:1 / 3.45:1）；Pester **255 passed / 0 failed / 0 skipped** + PSScriptAnalyzer clean；`Test-GroupManifest` `groups=20 helpGroups=14 total=34`；`New-ProfileArtifact -Check` 一致；分享版页面真实身份值 grep 0 命中（`D:\Workspace\Code\TerminalConfig`、`C:\Users\GigaByte`、`MELI55A`、`GigaByte`）。PR CI 最近一次成功 run 49127792648（HEAD `00e4343`）：251 passed / 0 failed / 4 skipped，PSScriptAnalyzer clean，`-Check -Share` stable 一致。
- **未验证**：Owner 观感验收；本轮新提交推送后的 PR checks 由协调员/后续确认；合并、tag、Release 未执行。

## DEC-057: v0.1.1 发版准备：版本号、分享版页面与截图同步

- **日期**：2026-12-13
- **背景**：`v0.1.0` tag 指向 `fbbec23`，其后 `main` 累计 3 个提交：`19a6f8a`（DEC-054 / DEC-055）、`0c6aeaf`（DEC-056）、`19cbc9b`（BUG-007）。Owner 要求在隔离 worktree 中完成 v0.1.1 的 PR 准备，不合并、不打 tag、不建 Release。
- **决策**：
  - `VERSION` 由 `0.1.0` 改为 `0.1.1`，作为唯一版本源；`config-preview.html` 用 `-Share` 重新生成，页面显示 `v0.1.1`。
  - `CHANGELOG.md` 在 2026-12-13「修复」段补 BUG-007 条目；不改写、不重排既有历史条目。
  - 新建 `docs/release/v0.1.1.md` 与 `docs/release/v0.1.1-checklist.md`，只覆盖 tag 后 3 个提交；已知限制沿用 v0.1.0，未新增 Sandbox / 非 Windows 已验证声明。
  - 截图审计：112 张中约 55 张含页首版本徽标。重拍 15 张面向当前展示的截图（`hero-*` 5、`dashboard-*` 6、`theme-*` 3、`og-1200x630` 1），尺寸与 JPEG 质量保持原值；历史 DEC 证据图保留原状，避免用新版本回写既往决策现场。隔离 worktree 的 live 链接指向主检出，直接重生成会把链接漂移写进截图，故重拍取自最后一次健康分享版快照并仅更新版本字符串。
  - `config-preview.html` 仍由生成器在 worktree 中生成，页面如实记录 3 条 live 链接漂移与 1 条 WezTerm 动作；合并后从主检出重新生成即可回到健康态。
- **验证**：`-Check -Share` 一致（304.5 KB · stable `a9fb19fb8587`）；`-Contrast` 夜灯/晨光各 40/40（最低 3.91:1 / 3.45:1）；`Test-GroupManifest` 无 issue；`New-ProfileArtifact -Check` 一致；页面 311,840 bytes（304.5 KiB）≤ 327,680 bytes（320 KiB）。Pester 在 worktree 为 253 passed / 2 failed（两条 live junction 用例要求链接指向当前检出，属 worktree 环境差异；主检出基线 255/255，干净 runner 按守卫跳过），PSScriptAnalyzer clean。PR CI（干净 runner）[run 49127535461](https://github.com/ErgeAIA/TerminalConfig/actions/runs/49127535461) success：251 passed / 0 failed / 4 skipped，PSScriptAnalyzer clean。
- **未验证**：Owner 对分享版页面与截图的观感验收；干净 Windows Sandbox、非 Windows 实机沿用 v0.1.0 的未验证项。

## DEC-056: 分享版隐藏工作区脏标记，页面体积上限 300 KB → 320 KiB

- **日期**：2026-12-13
- **背景**：Owner 在推送前要求两处收尾：① `-Share` 生成的页面不应显示「生成时 N 处未提交」这类基于生成者工作区状态的提示；② 页面体积上限从 300 KB 提高到 320 KiB，为后续内容留出余量。
- **决策**：
  - 分享版脏标记：`Format-PreviewHtml` 的 `{{DIRTY}}` 与 `Format-PreviewFooterHtml` 在 `ShareMode` 下统一输出中性「分享版」，不再渲染工作区是否干净或未提交数量；`ConvertTo-PreviewSnapshotJson` 的 `git.dirty` 在分享版记为 `null`。默认本机模式保持原逻辑（`生成时 N 处未提交` / `生成时干净`）。
  - 体积上限：`Test-PreviewPage` 由 `$size -gt 300KB` 改为 `$size -gt 320KB`，失败文案改为「超过 320 KB 上限」；测试用例改为「页面大小不超过 320 KB」与 `Should -BeLessOrEqual (320KB)`；CI 错误提示补「或超过 320 KB」；`docs/design/config-preview-dashboard.md` 性能行改为 ≤320KB；`DESIGN.md` 的 Share mode 段写明 320 KiB 门禁。
  - 分享版 `config-preview.html` 重新生成；受 stamp 文案影响的截图（README 首屏、hero、dashboard、first-use、p2、review、layout-snapshot、layout-status、og 等）重拍。
- **验证**：分享版页面 307,505 bytes（300.3 KB），上限 327,680 bytes（320 KiB），余量 20,175 bytes；`-Check -Share` 一致（stable `e3c5192bd25f`）；`-Contrast` 夜灯/晨光各 40/40（最低 3.91:1 / 3.45:1）；Pester **255/255** + PSScriptAnalyzer clean；干净 runner 模拟（deps oh-my-posh target 改不存在，按字节恢复）**254 passed / 0 failed / 1 skipped**（缺引擎时提示符用例按预期跳过）。分享版页面 grep：`处未提交` 0 命中、`· 分享版` 3 处、`"dirty":null` 1 处；本机版测试仍断言 `生成时 3 处未提交` 与 `生成时工作区 3 处未提交`。
- **未验证**：Owner 观感验收；GitHub Actions 未重跑（本地提交不推送）。

## DEC-055: 仓库内页面改为 `-Share` 脱敏分享版

- **日期**：2026-12-13
- **背景**：Owner 要求仓库提交的 `config-preview.html` 不得含开发机身份信息（Windows 用户名、主机名、`C:\Users\<用户名>\...`、仓库本机绝对路径、提示符里的 `用户名@主机名`）；状态数字、工具清单、主题名等非身份信息保留。
- **决策**：
  - `Get-PreviewSnapshot` 新增 `-Share`，在数据层渲染前深拷贝并替换：仓库绝对路径（含正/反斜杠两种写法）→ `<repo>`、`$env:USERPROFILE` → `C:\Users\<user>`、用户名 → `<user>`、主机名 → `<host>`；可见文本、`tc-stable` 与 `tc-snapshot` 内嵌 JSON、提示符预览走同一遍替换。深拷贝保留字典/数组形状，单元素数组用逗号防止被管道展开。
  - 稳定投影新增 `shareMode` 布尔字段（schemaVersion 仍为 5），`Get-PreviewStableProjection` / `Test-PreviewPage` / `New-ConfigPreview.ps1` 均支持 `-Share`；`-Check -Share` 校验提交进仓库的分享版，普通 `-Check` 校验本机版，两版不会互相判一致。
  - 默认（不带 `-Share`）行为不变，生成者本机版仍显示真实路径；CI 的配置总览页门禁改为 `-Check -Share`。
  - 维护规则写入 `DESIGN.md`：提交前必须用 `-Share` 重新生成页面与截图。
  - 顺带修复空 EnvCheck 清单的边界：`$envItems` 外层补 `@()`，避免 `if` 分支产生 AutomationNull、经深拷贝变成 `$null` 后 `@($null)` 计数为 1，让失败态误走健康明细。
- **验证**：分享版 `config-preview.html` 307,185 bytes（300 KB 上限内），`-Check -Share` 一致（stable `e3c5192bd25f`）；对本机真实值 grep：`C:\Users\GigaByte`、`D:\Workspace\Code\TerminalConfig`、`MELI55A`、`GigaByte`、`用户名@主机名` 均 0 命中，占位符 `<repo>`/`<user>`/`<host>` 分别 18/11/3 处；本机版仍含真实仓库路径与用户目录。Pester 254/254（新增 5 条分享版用例：ShareMode、页面与内嵌 JSON 无身份值、本机版保留真实值、`-Check -Share` 语义、提示符预览），PSScriptAnalyzer clean；`-Contrast` 夜灯/晨光各 40/40（最低 3.91:1 / 3.45:1）。截图改用分享版页面与合成态重拍。
- **未验证**：GitHub Actions 未重跑（本轮本地提交不推送）；干净 runner 上的分享版 `-Check -Share` 只由本地模拟覆盖。

## DEC-054: 首屏「首次使用」重排为三步，去掉生成者磁盘路径

- **日期**：2026-12-13
- **背景**：Owner 指出首屏顺序不对——陌生人拿到项目应先只读检测自己机器，再决定装不装；原首屏直接给 Bootstrap，且渲染生成者真实克隆路径 `Set-Location 'D:\...'`，对其他用户无意义。README 开篇术语（真源/运行态/junction）堆叠，陌生人看不懂。
- **决策**：
  - 首屏终端面板标题改为「首次使用 · 三步走」，顺序固定：① `pwsh -NoProfile -File tools\Invoke-EnvCheck.ps1`（只读，不改系统；注释注明只有 5.1 时用 `powershell`）→ ② `powershell -NoProfile -File tools\Bootstrap.ps1`（无 pwsh 也可用）→ ③ `pwsh -NoProfile -File tools\New-ConfigPreview.ps1`（生成本页/验收）。每步一行命令 + 下一行 12px `--text-muted` 预期结果；保留 `$` 提示符、`--code` 底与行内复制。
  - 去掉 `{{REPO_SETLOCATION}}` 真实路径：模板与动作面板统一改为 `cd <你的克隆目录>` 占位，附「把 <你的克隆目录> 换成你 clone 的位置（仓库根目录）」小字，占位行不提供复制；「复制全部」只复制三条实际命令，并提示先 cd。`Get-PreviewRepoRootCommand` 固定返回占位，动作面板/页脚的 `Set-Location` 一并替换。
  - README 开篇改为两句陌生人能懂的话（这是什么、装完得到什么），真源/链接/junction 说明移到「维护者视角」；「3 步快速开始」与页面统一为检测 → 安装 → 验收，第 2 步改 `powershell`，第 3 步改 `New-ConfigPreview.ps1` 并提示 `erge` 速查。
  - `docs/release/v0.1.0.md` 同步三步与「首屏顺序以只读检测开始」；历史 Release 正文未改。
- **验证**：PS 5.1 实测 `powershell -NoProfile -File tools\Invoke-EnvCheck.ps1` 可运行，输出 21 项检测（本机 exit 1，有必装项待处理），故步骤 1 保留 `pwsh` 并在注释给出 5.1 回退；页面 307,185 bytes（≤300 KB），`-Check -Share` 一致（stable `e3c5192bd25f`），`-Contrast` 夜灯/晨光各 40/40；Pester 254/254 + PSScriptAnalyzer clean。Playwright 1440/1024/820/768/390（另 320）：`scrollWidth == clientWidth`，面板宽等于内容列宽（1132/976/772/720/358），1024 面板高 284.5px、三步完整可见，三条命令 `code.scrollWidth == code.clientWidth`，复制全部按序为三条命令、无占位符/注释，控制台 0 错误。截图重拍 README 夜灯/晨光、`og-1200x630.jpg`、`dashboard-*`、`first-use-*`、`p2-*`、`review-p2-firstscreen-*`、`review-p3-*`、`layout-snapshot-*`。
- **未验证**：Owner 观感验收；GitHub Actions 未重跑；>1600px 与 125%/150% 缩放未复测。

## DEC-053: 导航分隔线收进内容列

- **日期**：2026-12-13
- **背景**：Owner 指出顶部 Tab（导航）下方的 1px 分隔线左右通屏，与 1180 内容列不一致；同一轮要求快照区边框与其它卡片保持一致、去掉多余的 1/2/3 线框（1/2/3 卡片属于原型 A，最终采用的 B 已是单块终端面板）。
- **决策**：把 `border-bottom` 从全宽 `.jump` 移到 `.jump-inner`（max-width 1180、padding 0 24px），与 DEC-042 的快照条处理一致；导航背景仍通宽、吸顶行为不变。
- **验证**：页面重新生成 297.3 KB、`-Check` 一致（stable `78c7092aace5`）、`-Contrast` 夜灯/晨光各 40/40、Pester 248/248。分隔线左右止点与内容列一致（1440 下 130–1310），≤720 仍随内容列内边距收缩，无横向溢出。

## DEC-052: 首屏「首次使用」改为终端会话式（原型 B）

- **日期**：2026-12-13
- **背景**：DEC-046 引入的首次使用两步列表与 DEC-050 的 32/68 快照分栏，在 1440/1024 下把说明挤在左栏、命令拆成编号步骤。Owner 在三个原型中选定 **B 终端会话**：说明压成一行，下面一个终端块，三行 `$` 命令 + 行尾注释 +「复制全部」。
- **决策**：
  - **说明行**：`.snapshot-flag` + `.snapshot-sub` 从左侧窄栏改为 `.snapshot-copy` 一行（flex，可换行），不再占 32% 栏；下方内容列内只保留终端面板。
  - **终端面板**：`.term-panel` 满内容列宽，`--code` 底、`--line` 边框、12px 圆角；头部为「首次使用 · 在仓库根目录执行」+ 右侧「复制全部」；三行结构固定为 `$` 提示符（`--brand-text`）+ 等宽命令 + 行尾注释（`--dim`）+ 行内复制按钮。
  - **复制**：逐行按钮的 `data-copy` 为单条命令；「复制全部」的 `data-copy` 用 `&#10;` 连接三条命令，按 `Set-Location` → Bootstrap → 重新生成的顺序、不含注释；沿用现有 `[data-copy]` JS，无需新增脚本逻辑。
  - **响应式**：删除 `@media (min-width:1024px)` 的 32/68 grid；≥1024px 面板满内容列宽；≤720px 每行改为 grid（prompt / command / copy 首行，注释第二行），复制按钮随全局 `.copy` 规则达到 44px，390 无横向溢出。
  - **清理**：移除不再使用的 `.first-use-head`、`.first-use-title`、`.first-use-repo`、`.first-use-steps`、`.first-use-step`、`.step-label`、`.step-desc`、`.snapshot-cmd`；`.repo-prereq` 仍被动作引导与失败面板使用，保留。
  - **测试**：重写通栏结构用例并新增「首屏终端会话块（DEC-052，合成快照）」两条用例；合成快照用 `Get-PreviewSnapshot -EnvCheckOverride` + `-WingetAvailableOverride`，并过滤 `wezterm-*` 注入动作。
- **取舍依据**：不保留 32/68 分栏，是因为本轮目标明确要求说明不占左栏、面板满内容列宽；终端面板在 1024 下宽 976px，三条命令与注释均完整显示，比右栏约 650px 更稳。移动端选择「注释移到命令下一行」而不是隐藏注释，因为任务要求保留行尾注释的信息量；代价是 390 下每条命令行高增至 61–78px，但无横向溢出。
- **验证**：
  - `New-ConfigPreview.ps1` 生成 **297.3 KB**；`-Check` 一致（stable `af2896bdff7d`）；`-Contrast` 夜灯/晨光各 **40/40**（最低 3.91:1 / 3.45:1），终端三种前景 `text / card`、`text-muted / card`、`brand-text / card` 均 ≥4.5:1。
  - Pester 本机 **248/248** + PSScriptAnalyzer clean；干净 runner 模拟（`deps.json` 的 oh-my-posh detect/verify target 改不存在，跑完按 SHA256 恢复、`git diff` 为空）**248/248**；状态分支守卫保持 3 条，总数由 246 增至 248。
  - Playwright 实测 1440/1024/820/768/390（另含 320）：页面 `scrollWidth == clientWidth`；面板宽 1132/976/772/720/358，等于各档内容列宽；面板高 189/189/189/189/276.6（320 为 312.3）；三条命令 `code.scrollWidth == code.clientWidth` 全部成立；复制按钮桌面 32px、≤720px 44px；「复制全部」的 aria-live 文本为三行命令、顺序正确且无注释；控制台 0 错误。
  - 截图：README 夜灯/晨光 1440、390，`og-1200x630.jpg`，`first-use-*`、`p2-*`、`review-p2-firstscreen-*`、`review-p3-*`、`dashboard-*`、`layout-snapshot-*` 中展示该通栏的当前页/合成态图。
  - 未验证：Owner 观感验收；GitHub Actions 未重跑（本轮不推送）；>1600px 与 125%/150% 缩放未复测。

## DEC-051: 发版两项待决按 A 落地：README 两步最短路径指引 + 清理 vendored 个人路径

- **日期**：2026-12-13
- **背景**：v0.1.0 发版预检（`docs/release/v0.1.0-checklist.md`）留下两项待决：README「3 步快速开始」（只读体检 → Bootstrap → 验收）与页面首屏「首次使用」（Bootstrap → 重新生成总览页）的次序/范围不一致；`PowerShell/Modules/PSFzf/2.7.12/PSGetModuleInfo.xml` 的 `InstalledLocation` 含维护者本机用户名与路径，`config-preview.html` 含生成者本机路径与 `用户名@主机名`。Owner 对两项均选择方案 A。
- **决策**：
  - **README（方案 A）**：保持「只读体检 → Bootstrap → 新窗口验收」三步不变，在「3 步快速开始」标题下、第一段命令前新增一句：「只想尽快生成自己的配置总览页时，页面首屏给了两步最短路径：先 `powershell -NoProfile -File tools\Bootstrap.ps1`，再 `pwsh -NoProfile -File tools\New-ConfigPreview.ps1`。」`docs/getting-started.md` 与页面首屏未改。
  - **vendored 元数据（方案 A）**：删除 `PSGetModuleInfo.xml` 的 `InstalledLocation` 节点，未采用替换为 `%USERPROFILE%\...` 的写法。该节点只是 PowerShellGet 的安装位置展示元数据，模块发现依赖 PSModulePath 与 `.psd1`；删除后 XML 仍是合法 CLIXML（9 个同级字段，无 `InstalledLocation`）。
  - **页面**：`config-preview.html` 保留「生成者机器快照」定位，不在生成阶段做路径脱敏；在 `docs/release/v0.1.0.md` 的「已知限制与边界」声明页面含生成者本机路径与 `用户名@主机名`，外部用户应重新生成自己的页面。
  - **忽略规则**：仓库根 `.gitignore` 新增 `.screenshots/`（此前仅靠本机全局忽略规则）。
  - **文档同步**：`docs/release/v0.1.0-checklist.md` 第 3 节标记「按 A 处理」、第 4 节 LICENSE 标记「MIT 已加入」并更新 `.screenshots/` 状态、第 5 节标记「已清理 vendored 路径；页面保留并在发版说明声明」；结论摘要与第 0 节清单同步。
- **取舍依据**：README 选 A 而非改写三步，是因为体检/Bootstrap/验收覆盖「从零到可用」，页面两步覆盖「尽快拿到自己的总览页」，两者目标不同；把体检降级会改变新用户上手路径，并需同步改 `docs/getting-started.md`。vendored 元数据选删除而非替换通用值，是因为 `%USERPROFILE%` 不是 PowerShellGet 可解析的真实路径，保留伪路径会让按该字段定位的脚本困惑；删除后模块发现与导入已实测正常。页面不做脱敏，是因为页面本身就是「生成时快照」，脱敏属于生成行为变更，超出本轮范围。
- **验证**：`Get-Module -ListAvailable PSFzf` 返回 2.7.12（ModuleBase 仍为 live junction 路径）；`Import-Module PSFzf` 成功，`(Get-Module PSFzf).Version` = 2.7.12；`[xml]` 解析 `PSGetModuleInfo.xml` 成功且无 `InstalledLocation`。`New-ConfigPreview.ps1 -Check` 一致（296.7 KB · stable `2cb14c03f7d0`，与改动前相同）；`Invoke-Tests.ps1 -Lint` Pester **246/246**、PSScriptAnalyzer clean。
- **未验证**：GitHub Actions 未重跑；未打 tag、未建 Release、未推送。发版说明与预检的验证记录仍为 DEC-050 之前的 243/295.1 KB（页面已在 DEC-050 更新为 296.7 KB），本轮未刷新，发版前需决定是否同步。

## DEC-050: 布局整改：01 与 05 改单列、快照通栏固定 32/68、全页分栏按判据审查

- **日期**：2026-12-13
- **背景**：Owner 提供 1440 截图指出三处分栏失衡：01 状态区左侧 verdict 卡（640.5×281.9）与右侧动作面板（473.5×957.7）并排，动作面板远高于 verdict，左卡下方被拉出大片空白；快照通栏左栏只有三行说明，右侧首次使用命令区在部分宽度下显得局促；05 变更区右侧「最近提交」卡（300×186.1）与左侧变更日志（814×1526.3）并排，右栏内容量远小于左栏。要求按「两栏高度差 ≤ 较短栏 30% 且无截断才保留分栏」的判据整改，不统一全改单列。
- **决策**：
  - **01 状态区**：`.status-grid` 由 `1.15fr .85fr` 改为 `1fr`；verdict 卡在上、动作面板在下，两卡均占满内容列宽。verdict 内四格数字保持 `repeat(4,1fr)` 等分满宽，不留孤立空列；≤720px 的 2×2 数字与折叠逻辑不变。动作面板内部顺序不变：首次使用两步 → 一键引导 → 动作卡/无需处理 → 重新体检/重新生成 → 来源。
  - **快照通栏**：新增 `@media (min-width:1024px)`，`.snapshot-inner` 由 flex 改 `grid`，列宽 `minmax(0,32fr) minmax(0,68fr)`，左栏约 32%、右栏约 68%；1024–720px 仍走原 flex 换行，≤720px 仍单列。选择 32/68 而非 30/70：1024 内容列 952px 时右侧 647.4px，可完整容纳最长命令 `pwsh -NoProfile -File tools\New-ConfigPreview.ps1`（代码区 368px）与复制按钮；左侧 304.6px 仍能让三行说明正常换行。未触发「1024 命令显示不全改上下排列」的回退。
  - **05 变更区**：`.changes-grid` 改为 `1fr`；DOM 顺序调整为「最近提交」独立卡片在上，变更日志卡片在下，二者均满内容列宽；不新增内容，日志条目与顺序不变，`#changes` 锚点与导航行为不变。
  - **全页分栏审查**（判据：两栏高度差 ≤ 较短栏 30% 且无截断才保留）：01 高度差 675.8px、05 高度差 1340.2px → 改单列；02 的 groups / links 在 1440 为 756.3 / 598.5（差 26.4%），1024 为 776.3 / 598.5（差 29.7%），均 ≤30% 且无截断 → 保留两栏；hero 身份栏 / 生成信息栏 173.7 / 164.8（差 5.4%）→ 保留；03 工具、04 速查、06 附录本身为单列；02 的 prompt 与 runtime 为通栏，不涉及分栏。未为了统一而改其它区块。
- **取舍依据**：01 没有保留两栏再压缩动作面板——动作面板是问题清单，压缩会牺牲可读性；改满宽后动作面板高度从 957.7 降到 777.2（1440），状态区总高 1077.1，较改前 957.7 仅增 119.4px，仍远低于「约 2 屏」停止线，也未出现 verdict 与动作面板之间的断层。05 没有把提交卡留在右栏——其内容量只够 143px 高，右侧 300px 固定栏会持续制造空白。快照通栏没有选 30/70：左侧 30% 在 1024 只剩 285.6px，三行说明会退化成四行，增加通栏高度；32/68 在命令完整与说明可读之间更均衡。02 的 groups / links 差距未超 30%，且两者都有独立滚动容器，按判据保留分栏而非顺手改单列。
- **验证**：`New-ConfigPreview.ps1` 生成 **296.7 KB**；`-Check` 一致（stable `2cb14c03f7d0`）；`-Contrast` 夜灯/晨光各 40/40（最低 3.91:1 / 3.45:1）；`Invoke-Tests.ps1 -Lint` Pester **246/246**、PSScriptAnalyzer clean。Playwright 实测（1440/1024/820/768/390）：所有宽度 `scrollWidth == clientWidth`；01 两卡宽度 = 内容列宽（1440 1132、1024 976、820/768 772/720、390 358）；快照两条命令代码区 `clientWidth == scrollWidth`（1440 353/368，1024 353/368，390 285）；通栏高度 1440 203.6、1024 236.2，与改前相同（高度增幅 0）；状态区高度 1440 1077.1（改前 957.7，+119.4）。页面总高 1440 8549（改前 8417，+132，其中 05 因本轮新增 4 条 CHANGELOG 条目由 1447.3 增至 1539.8）。截图见 `docs/assets/preview/layout-{snapshot,status,changes}-{night,dawn}-{1440,1024,820,768,390}.jpg`。
- **未验证**：GitHub Actions 未重跑；未在真实 1440 以上超宽屏（>1600）与缩放 125%/150% 下复测；合成状态整页由本地 fixture 生成，不覆盖干净 runner 的视觉差异。

## DEC-049: 测试纪律：运行态 Pester 用例只用合成快照，并新增状态分支守卫组

- **日期**：2026-12-13
- **背景**：DEC-045（BUG-005）与 DEC-047（BUG-006）两次 CI 红同源——用例把「本机健康态」写进断言，干净 runner 缺依赖或缺 live 链接时分支出走，被断言的文案/结构不存在。Owner 批准把这条纪律固化进 AGENTS.md，并在 Preview 测试里加守卫组，防止状态分支改动悄悄回退。
- **决策**：
  - AGENTS.md 新增 `## Testing & Gates`：任何涉及运行状态的 Pester 用例必须用合成快照 fixture（`Get-PreviewSnapshot -EnvCheckOverride` 或显式构造的状态），禁止直接断言本机实时生成物；写明 `-EnvCheckOverride` 仍会按 live 链接注入 `wezterm-*` 动作，期望「零动作 / 健康态」时须清空或过滤；新增/修改用例必须能在干净 runner（缺依赖、无引擎、非 Windows、无 live 链接）通过；反面案例 DEC-045、DEC-047（BUG-005 / BUG-006）。
  - `tools/env/tests/Preview.Tests.ps1` 新增 `状态分支守卫（测试纪律：只用合成状态）` Describe 共 3 条：① 全新机器（必装全缺失）——首屏快照条含 Bootstrap + pwsh 两步、每张动作卡有非空命令或明确入口、无 all-clear、verdict 指向 actions；② EnvCheck 失败——`data-env-state="unknown"`、无「无需处理」、给出 powershell + pwsh 重跑入口、Verdict「未检测」；③ exit 3——`data-env-state="unsupported"`、声明「仅支持 Windows 10/11」、无 `winget install` / 无 winget 前置 / 无 all-clear、给出重跑入口、Verdict「环境不支持」。
  - 守卫 fixture 只喂合成 EnvCheck：固定 `-WingetAvailableOverride $true` 并过滤 `wezterm-*` 注入动作，不读本机 EnvCheck、live 链接或 winget 存在性；用例总数 240 → 243。
- **取舍依据**：守卫组独立成 Describe 并自带 fixture，而不是塞进 DEC-046 组，目的是让「测试纪律」这条约束自洽、状态分支改动时单独变红，且不依赖其他 Describe 的 helper 作用域。过滤 `wezterm-*` 而非断言其存在，是因为守卫验证的是三种 EnvCheck 状态分支，live 链接属于另一维度。未把守卫做成「读取真实页面再分支断言」，因为那正是要禁止的做法。
- **验证**：本机 `Invoke-Tests.ps1 -Lint` → **243/243** + PSScriptAnalyzer clean；干净 runner 模拟（临时把 `deps.json` 的 oh-my-posh detect/verify target 改为不存在，跑后按原 SHA256 恢复、`git diff` 为空）→ **243/243**；`New-ConfigPreview.ps1 -Check` 一致（295.1 KB，stable `9fb6e3fcc527`）、`-Contrast` 夜灯/晨光各 40/40（最低 3.91:1 / 3.45:1）。
- **未验证**：GitHub Actions 未重跑（推送后确认）。

## DEC-048: 修复 P2 批次引入的 CI 红：verdict-next 健康态断言改为合成「无动作」快照

- **日期**：2026-12-13
- **背景**：推送 `9bd5077`（DEC-047）后 CI run 49080114598 失败，Pester 236 passed / 1 failed / 3 skipped。唯一失败为 `Preview.Tests.ps1:1419` 的 `verdict 内有移动端「下一步」主行动，桌面隐藏`：健康态断言 `data-verdict-next="first-use"`。本机 240/240，干净 runner 挂。与 DEC-045 / BUG-004 同类：用例把本机运行时状态当期望值。
- **决策**：只改测试，不动 `preview.template.html`、`TerminalPreview.psm1` 与任何文案。根因是 `Get-PreviewSnapshot` 在 EnvCheckOverride 之外仍按本机 live 链接状态注入 `wezterm-links` 修复动作（`TerminalPreview.psm1:1462-1473`）：本机 WezTerm 链接就位→动作数 0→`first-use`；干净 runner 缺链接→动作数 1→`actions`。修法：健康态 fixture 在 `Get-PreviewSnapshot` 后显式 `$healthy.Actions = @()`（沿用 `New-FakeSnapshot` 的清空手法），把「无动作的健康态」变成确定性输入；动作分支继续由 `New-FakeEnvItems -AllMissing`（动作 > 0）覆盖。断言仍锁定具体 `data-verdict-next` 值与文案，未放宽为恒真。
- **取舍依据**：不选「让模板在健康态也输出 first-use 入口」——模板各分支本就输出 `.verdict-next`，只是 `data-verdict-next` 随动作数切换，产品行为正确（缺 WezTerm 链接确实是「需要处理」）；问题在测试假设，不在模板。不选「过滤 wezterm-*」而直接清空 Actions，是因为本用例要验证的正是「Actions 为空」的渲染分支，清空最贴近意图（同文件 `EnvCheck 不可用` 处用过滤，是因为那里要保留环境动作语义，语境不同）。不改 `Get-PreviewSnapshot` 加 `-LinkStateOverride`：避免为单条测试扩大产品接口，测试内清空动作已足够且与既有 idiom 一致。
- **验证**：本机 `Invoke-Tests.ps1 -Lint` → Pester **240/240**、PSScriptAnalyzer clean；`New-ConfigPreview.ps1 -Check` 一致（295.1 KB，stable `9fb6e3fcc527`，与改动前同，因未动页面/生成器）、`-Contrast` 夜灯/晨光各 40/40（最低 3.91:1 / 3.45:1）。干净条件模拟：① `$env:USERPROFILE` 指向不存在目录（不改 live 文件）跑 `Preview.Tests.ps1` → **102/102**，探针在同一条件下修复前 `data-verdict-next=actions`、修复后 `first-use`；② DEC-045 法把 oh-my-posh detect/verify target 改为不存在，全量 `Invoke-Tests.ps1 -Lint` → **240/240** + PSScriptAnalyzer clean，跑后按原 SHA256 恢复、`git diff` 空。
- **未验证**：真实 GitHub Actions 重跑（需推送后确认）；同类「依赖本机状态」用例已全量排查——CI 侧 236 条非本条用例已通过，且逐条核对所有 `Get-PreviewSnapshot` 调用点（`fzf` 按 id 取、`EnvCheck 不可用` 过滤 wezterm-*、其余走 AllMissing 动作分支），无第二处同类失败。

## DEC-047: 审计 P2 收尾：移动端下一步、快照文案、动作卡去重、winget 前置与 HEAD 提示

- **日期**：2026-12-13
- **背景**：只读设计审计（`terminalconfig-preview-design-audit-2026-12-13.md`）的 P2-6/7/8/9 与「其他观察」两条（winget 未建模、页面可能落后于仓库）在 DEC-046 后仍未处理。P0 与 P1 已由 DEC-046 修复；本次不改 `-Check` 稳定投影、不做 P2-5 点击执行、保持单文件离线与零运行时网络请求。
- **决策**：
  - **P2-6**：verdict 卡退出码之后新增移动端「下一步」块（`.verdict-next`，≤720px 显示、桌面 `display:none`）。有动作时主行动为「查看需要你处理（N 项）」锚到 `#actions-title`，健康态主行动为「按页首两步在本机生成」锚到 `#first-use`，失败态锚到失败面板；另给「或按页首两步在本机生成」次链接。390×844 实测该块 top **1293.2**，仍在首屏下方：DEC-046 的两步首次使用条（314–779）已占满首屏并把 verdict 推到 960.8；首屏主行动由快照条第一步的 Bootstrap 复制按钮承担（top **553.5 < 844**，可聚焦）。没有为把 verdict 拉进首屏而压缩或折叠首次使用条，避免回退 DEC-046 与挤压导航。两种可选布局留给 Owner：①移动端把首次使用详情收进 `<details>`（verdict 进首屏，主命令需一次展开）；②移动端把状态区移到快照条之前（verdict 进首屏，但归属声明落在结论之后，违反 DESIGN 的 Don't）。
  - **P2-7**：快照条文案改为「生成时快照 · 数据来自生成者机器」+「这份数据在生成时采集，不检测打开者的终端；若你不是生成者，请以本机为准并重新生成。」删除「非你的机器」绝对断言；历史 CHANGELOG 条目仍保留旧措辞（只追加不删历史），Pester 只校验快照条本身。
  - **P2-8**：动作卡删除逐卡「来源：」；原因行并入 why 同一段（`.action-cause` 作为行内块），每卡固定 4 块（head / why+cause / command / 工具说明）；面板底部只保留一条「来源：Invoke-EnvCheck.ps1 -Json → plan.Actions」；Manual 卡的「无自动修复命令」并入原因行，不再单列 note。
  - **P2-9**：动作面板底部新增 `.actions-footer`：`powershell -NoProfile -File tools\Invoke-EnvCheck.ps1`（重跑体检，powershell 回退）与 `pwsh -NoProfile -File tools\New-ConfigPreview.ps1`（重新生成），附仓库根 `Set-Location` 前提与「没有 pwsh 时先用一键引导」说明；健康态与有动作态都渲染。
  - **其他观察 1（winget 前置）**：新增 `Get-PreviewWingetState`（只查 `Get-Command winget`，不调用 winget、不联网）与 `Format-PreviewWingetPrereqHtml`。缺 winget 且平台为 Windows 时，动作面板顶部显示「应用安装程序」（App Installer）说明与 Microsoft Store 网页入口（`https://apps.microsoft.com/detail/9nblggh4nns1`，非 `ms-windows-store:` 深链）；有 winget / 非 Windows / exit 3 不显示。未把 winget 加入 `deps.json`，避免改变 21 项计数与退出码语义。`Get-PreviewSnapshot` 新增 `-WingetAvailableOverride` 供测试与合成页使用。
  - **其他观察 2（HEAD 提示）**：页脚新增「本页生成于 `<sha>`；仓库可能已更新，重新生成以同步。」；HEAD 只作文案提示，不进入稳定投影（schemaVersion 仍 5），`-Check` 语义不变。
- **取舍依据**：P2-6 没有选「折叠首次使用条」或「移动端把状态区提到快照条之前」——前者回退 DEC-046 的「两步始终可见」并让主命令多一次展开，后者让归属声明落在结论之后，违反 DESIGN 的 Don't；本次只加 verdict 内入口，首屏主行动继续由 DEC-046 的 Bootstrap 复制按钮承担，并把两个布局选项交给 Owner。P2-8 把 why 与 cause 合并为一段，是因为「为什么」与「检测结论」同属原因，分成两段会把卡片推到 5 块；命令仍只在 `.cmd` 渲染一次。winget 走页面级检测而不是 deps.json，是因为后者会改变必装项计数、`plan.Actions` 与退出码，超出「前置提示」的范围；页面检测只读命令是否存在，干净 runner 稳定。HEAD 放页脚而不是 stamp，是为了非侵入且不在桌面首屏增加信息；不纳入稳定投影，避免每次提交都要求重生成。
- **验证**：`New-ConfigPreview.ps1` 生成 **295.1 KB**；`-Check` 一致（stable `9fb6e3fcc527`）；`-Contrast` 夜灯/晨光各 40/40（最低 3.91:1 / 3.45:1）；`Invoke-Tests.ps1 -Lint` Pester **240/240**、PSScriptAnalyzer clean；干净 runner 模拟（临时把 `deps.json` 的 oh-my-posh detect/verify target 改为不存在，按原字节恢复，`git diff` 为空）同样 **240/240**。Playwright（系统 Chrome）在 1440×900 与 390×844 实拍当前页与 `-EnvCheckOverride` 合成的全新机器 / EnvCheck 失败 / exit 3 / 缺 winget 四态：全部 `scrollWidth == clientWidth`、控制台 0 错误；桌面 1440 verdict top 603.5 与改动前一致；390 首屏可聚焦主行动为 Bootstrap 复制按钮（top 553.5、bottom 597.5），verdict 下一步 top 1293.2；全新态 10 张动作卡均为 4 块、面板「来源：」恰好 1 次；缺 winget 态出现 `data-winget="missing"` 与 Microsoft Store 链接，有 winget 态不出现；失败 / exit 3 无 all-clear、无 winget 提示。截图：`docs/assets/preview/p2-current-night-{1440,390}.jpg`、`p2-fresh-night-{1440,390}.jpg`、`p2-failed-night-{1440,390}.jpg`、`p2-unsupported-night-{1440,390}.jpg`、`p2-winget-missing-night-{1440,390}.jpg`、`p2-fresh-actions-night-1440.jpg`。
- **未验证**：干净 Windows Sandbox/VM 的 Bootstrap 全流程、非 Windows 实机、GitHub Actions 重跑；Owner 对 390「下一步」仍位于首屏下方的取舍与两种备选布局的确认；页面全文中「非你的机器」仍会出现在历史 CHANGELOG 条目里（不是当前断言）。

## DEC-046: 首屏首次使用路径与动作闭环（审计 P0-1 + P1-2/3/4/5）

- **日期**：2026-12-13
- **背景**：只读设计审计（`terminalconfig-preview-design-audit-2026-12-13.md`）判定页面不能支撑零基础用户从零到可用：首屏展示生成者的无条件「健康」，唯一「重新生成」命令在没有 pwsh 的新机不可执行；所有仓库脚本命令假设 CWD=仓库根目录；EnvCheck 失败/exit 3 时仍渲染绿色「无需处理」；动作卡缺「为什么/影响」，PSFzf 的 Manual 卡没有命令；11 项修复要逐条复制，唯一能一次修完的 Bootstrap 被藏在 WT 设置卡里。
- **决策**：
  - P0-1 / P1-5：快照条改为「生成者机器快照 + 首次使用（推荐）」两段，右侧始终可见两步命令——第一步 `powershell -NoProfile -File tools\Bootstrap.ps1`（无 pwsh 可用，先装 PowerShell 7 再装依赖、建链接、写 WT 设置、复检），第二步 `pwsh -NoProfile -File tools\New-ConfigPreview.ps1`；明确写「没有 pwsh 时，先用 powershell 跑 Bootstrap.ps1」。两步不再收进移动端 `<details>`。健康态 verdict 改为「生成时快照 · 总体状态 / 生成时健康 / 生成者机器：全部就绪」，数字标签改「生成时正常」，不再输出无条件的「健康」。
  - P1-5：快照条、动作面板与重生成附录统一「前提：在仓库根目录打开终端」并给出可复制的 `Set-Location '<RepoRoot>'`（路径不同时替换）；工具章节补同一前提说明。
  - P1-2：`Env.Available = false`、exit 3 或非 Windows 时，动作面板改渲染独立失败面板（错误、原因、`powershell`/`pwsh` 两条重跑体检命令、重新生成命令），禁止 all-clear；非 Windows/exit 3 不输出 winget 安装动作，健康明细为空时写明「未返回任何检测项」及原因。
  - P1-3：动作卡新增「为什么」（`deps.json` `why[0]`/`summary`）与原因行（EnvCheck `item.Detail`，不再重复命令）；`deps.json` 的 `psfzf` 增加 `repair: { type: "deploy" }`，缺失时显示 Repair + `tools\Deploy.ps1`；Manual 卡固定给「重新体检」可执行入口；exit 1 的 verdict 区分「N 项可自动修复 · M 项需人工」。
  - P1-4：动作面板顶部固定「一键引导（推荐）」卡（Bootstrap → 重新生成）与「复制全部命令」（按执行顺序、每条前带 `#` 注释）；逐项命令收进默认折叠的「逐项处理」；Windows Terminal 的 Configure 卡从逐项列表移除，由一键引导覆盖，避免重复。
  - 不做 P2（390 首屏行动、文案「非你的机器」改写、来源去重、winget 建模等）；保持单文件离线、无运行时网络请求。
- **取舍依据**：把首次使用放进快照条而不是 verdict 卡，是因为它位于 hero 与导航之间，1440 与 390 首屏都能直接看到 Bootstrap；390 verdict 仍在首屏以下属于 P2-6 非目标。Bootstrap 卡与 WT 设置卡无法在不重复的前提下共存，按任务允许的选项从逐项列表移除 Configure，而不是再写一张同命令卡。失败态选择「替换面板」而不是在 all-clear 上加提示，因为「不知道」与「没问题」必须用不同结构表达。psfzf 的修复选择 `deploy` 而不是新增命令，因为模块由仓库自带、缺的是链接与 fzf 依赖，Deploy 是既有幂等入口。
- **验证**：`New-ConfigPreview.ps1` 生成 288.8 KB；`-Check` 一致（stable `451670f9cde0`）；`-Contrast` 夜灯/晨光各 40/40（最低 3.91:1 / 3.45:1）；`Invoke-Tests.ps1 -Lint` Pester **234/234**、PSScriptAnalyzer clean；干净 runner 模拟（临时改 oh-my-posh target，按 SHA256 恢复，`git diff` 为空）同样 **234/234**。Playwright（系统 Chrome）在 1440×900 与 390×844 实拍当前页与 `-EnvCheckOverride` 合成的全新机器 / EnvCheck 失败 / exit 3 三态：全部 `scrollWidth == clientWidth`、控制台 0 错误；首屏 Bootstrap 与 pwsh 命令均可见（1440 第一步 top 333.9 / 第二步 393.0；390 第一步 554.9 / 第二步 680.6）；全新机器页一键引导标题 top 666.2、第一条命令 bottom 876.7，逐项 details 默认 `open=false`，10 张卡都有命令或入口，6 张 Install 卡都有 why 行，PSFzf 为 Repair + Deploy；失败/exit 3 面板无 all-clear、含重跑体检命令，状态区与工具区无 `winget install`。非仓库目录实测：直接跑 `tools\Invoke-EnvCheck.ps1` 退出码 64，先 `Set-Location '<RepoRoot>'` 再跑退出码 0。
- **未验证**：干净 Windows Sandbox/VM 的 Bootstrap 全流程（本机无法执行，不伪造）；非 Windows 实机生成；GitHub Actions 未推送未重跑。页面全文中 `winget install` 仍会出现在变更日志与速查帮助文本（历史/帮助内容，不是可执行动作），状态区与工具区已清零。

## DEC-045: P3 断言改为结构不变量，修复干净 runner 上的状态依赖失败

- **日期**：2026-12-13
- **背景**：推送 `8d50d48` 后 CI run 49071001579 失败：Pester 222 passed / 1 failed / 3 skipped，唯一失败为 `Preview.Tests.ps1` 的「无需处理卡片改为并列 p，不再嵌套」。该断言直接匹配 `没有需要你执行的修复动作。</p><p class="note">`，只在「本机无必装修复动作」分支渲染；干净 runner 缺依赖时 `Actions.Count > 0`，页面走动作卡分支，文案不存在。属 DEC-038 / BUG-004 同类的本机环境假设。
- **决策**：只改测试，不改页面行为、文案、模板与生成器。断言拆成两层：① 结构不变量——`<p …>` 闭合前不得再出现 `<p`（真实页面与合成快照都断言）；② 分支覆盖——用既有 `New-FakeSnapshot` + `Format-PreviewHtml` 合成三种输入：无动作 + 有可选（正文与 `<p class="note">` 必须为并列兄弟）、无动作 + 无可选（只输出正文，不补 note）、有修复动作（不出现全清文案，动作卡正文不嵌套）。真实页面按当前状态走 all-clear 或动作分支，两条都断言。断言仍锁定具体文案与结构，未放宽为「包含 class=note」这类恒真条件。
- **验证**：本机健康态 `Invoke-Tests.ps1 -Lint` → Pester **226/226**、PSScriptAnalyzer clean；`-Check` 一致（282.8 KB，stable `41ef8644c11a`）、`-Contrast` 夜灯/晨光各 40/40（最低 3.91:1 / 3.45:1）。干净条件模拟：临时把 `deps.json` 中 oh-my-posh 的 detect/verify target 改为不存在（运行后按原文件 SHA256 恢复，`git diff` 为空），`Invoke-Tests.ps1` → **226/226**；探针显示该态 `Actions=1`、面板走 actions 分支、全文非法 `<p>` 嵌套 0；健康态 `Actions=0`、走 all-clear、嵌套 0。生成器未输出非法嵌套，故未改模板。GitHub Actions 未重跑，待推送后确认。
- **取舍依据**：没有选择「把文案匹配改成可选」或「跳过该用例」——前者失去回归价值，后者掩盖问题。合成三种输入既覆盖 all-clear（含/不含 note）与动作卡两分支，也不依赖本机健康状态；结构不变量是 HTML 合法性的本质约束，对两种状态都成立，同时保留 P3-3 修复的回归锁定。
- **未验证**：真实 GitHub Actions 重跑；Owner 对测试命名与覆盖面的确认。

## DEC-044: 无上下文评审 P3 十二项收尾 + README 首屏图

- **日期**：2026-12-13
- **背景**：item 50 的 P1/P2 已由 DEC-043 修复并在 `b58ab35` 上线；评审遗留 P3 清单 12 项（导航左缘、折叠文案、非法 `<p>`、hover/按压态、嵌套滚动、`aria-current`、眉标折行、快照断字、移动导航入口、搜索框边界、`.flash` 死代码、「判决」措辞）。同轮 Owner 要求为 README 补一张当前界面首屏图，并重拍 `docs/assets/preview/` 下过期的夜灯/晨光首屏图。
- **决策**：
  1. **导航左缘**：`.jump-inner` 内边距 20px → 24px（桌面），≤720px 16px，与 `.hero`/`main` 内容列同边；导航背景仍通宽。
  2. **折叠文案**：健康必装项 summary 改为 `健康必装项 N 项` + `.when-closed（已折叠）`/`.when-open（已展开）`，由 `.health-ok[open]` 切换显示，不再写死。
  3. **非法嵌套**：`Format-PreviewActionsHtml` 的 all-clear 分支把 `<p>…</p>` 与可选说明 `<p class="note">` 改为并列兄弟节点。
  4. **hover / 按压**：`.tool-block>summary`、`.appendix-block>summary` 加 4% text 混合背景与 150ms 过渡；`.copy/.theme-btn/.theme-pill/.filter/.qrow` 加 `:active{transform:translateY(1px)}`；`prefers-reduced-motion` 由既有全局规则与显式 `.flash` 规则共同关闭。
  5. **嵌套滚动**：≤720px 去掉 `#quickList` 与 `.group-list` 的 `max-height`，`#quickList` 的 `overscroll-behavior` 改 `auto`；桌面保留窗口，并在 `#quickList` 顶部加吸顶 `.quick-more`（`{{QUICK_COUNT}} 条 · 滚动查看`）。
  6. **aria-current**：滚动观察器切换 `.active` 时同步 `aria-current="location"`，其余导航项移除该属性。
  7. **眉标折行**：≤720px `.eyebrow` 改 `align-items:flex-start` 并加 `vertical-align:top`，`.dot` 加 `margin-top:2px`；`vertical-align` 用于抵消 inline-flex 基线变化（否则 390 首屏会被抬高 6px、退出码挤出 844）。
  8. **快照断字**：`.snapshot-inner` 加 `flex-wrap:wrap`，`.snapshot-copy` 设 `flex:1 1 280px`；768/820 命令块落到第二行，文案保持单行，不再出现「机/器」单字断行。
  9. **移动导航入口**：≤720px（导航有溢出时）保持单行导航，右缘加渐隐 + 44px 箭头按钮（`#jumpMore`，绝对定位不增加导航高度），点击滚动 `#jumpNav`，到末端自动隐藏；05/06 可一次点击到达。
  10. **搜索框边界**：生成侧新增 `--control-line` 令牌，由正文色与 `--border` 混合（夜灯 30% → `#706960`，晨光 44% → `#89857F`），仅 `.search-wrap` 使用；对 `bg`/`bg-surface` 实测 3.44/3.18 与 3.29/3.09，`-Contrast` 组数保持 40/40。
  11. **`.flash` 死代码**：补 `prompt-flash` 200ms 外环淡出动画，`selectTheme()` 的既有 class 调用保留；`prefers-reduced-motion` 下 `animation:none`。
  12. **措辞**：「先看判决与需要执行的动作」→「先看结论与需要执行的动作」。
  - README：在简介 blockquote 之后新增且仅新增一行夜灯首屏图，alt 为「TerminalConfig 配置情境仪表盘（夜灯主题）」；重拍 `theme-night-1440.jpg`、`theme-dawn-1440.jpg`（1440×900、JPG q80、约 107/106 KB），并留 `theme-night-390.jpg` 备用，不插入 README。
- **验证**：`New-ConfigPreview -Check` 一致（282.8 KB，stable `41ef8644c11a`）；`-Contrast` 夜灯 40/40（最低 3.91:1）、晨光 40/40（最低 3.45:1）；Pester **226/226**（新增 P3 12 条，原 214 未删减；品牌小字档选择器 15→16）；PSScriptAnalyzer clean。Playwright（系统 Chrome headless）：1440/1024/820/768/390/320 全部 `scrollWidth==clientWidth`、控制台 0 错误；1440 内容左缘 hero/main/nav 均为 x=154；768 快照文案 18 字单行；390 导航箭头点击后 `#changes/#appendix` 进入视口且按钮隐藏，`aria-current` 仅一项；搜索框边界两主题四组 ≥3.09；hover 背景变化、`:active` `matrix(...,1)`、`.flash` 动画名 `prompt-flash` 0.2s；390×844 退出码底 841.2 仍在首屏；晨光 390 同口径（18 字单行、退出码 841.2、箭头可见、无横向溢出）。
- **取舍依据**：第 9 项不换两行导航——390 首屏只剩约 3px 预算，换行会立即把退出码挤出 844；渐隐+箭头不增加高度，代价是多一个按钮和滚动状态 JS。第 8 项接受 768/820 快照条从 56px 增至 102px（两行），换取文案永不断字；这是任务给出的「≤1000px 堆叠」选项。第 10 项不把新组合塞进 `-Contrast`，保持门禁 40 组口径，改由单测 + Playwright 单独断言。
- **已知代价**：390 导航右缘会遮住 04 的尾字，需要箭头/横向滚动才能看到 05/06；320 快照说明末行 2 字（非单字）；健康 summary 的 DOM 同时含「已折叠」「已展开」两个 span，`display:none` 决定可见与可访问名，纯文本复制会带出两者。
- **未验证**：Owner 对渐隐箭头、工具摘要 hover 与 P3 整体观感的验收；README 图片在 GitHub 网页渲染路径上的实际效果（本轮只验证本地相对路径与文件存在）；GitHub Actions 未运行。

## DEC-043: 无上下文设计评审 P1 + P2 九项修复（速查行结构、触控与元信息）

- **日期**：2026-12-13
- **背景**：`config-preview.html` 经无上下文设计评审，结论 needs work、无 P0，列出 P1 1 项、P2 9 项、P3 若干。本单只修 P1 与全部 P2，P3 不碰；评审实测的 copy-lint 0 FAIL、perf 0 FAIL、正文对比度 ≥4.8:1 不得退化。
- **决策**：
  - **P1 速查行结构**：`flash()` 先判断目标是否为 `.qrow`，是则只取行内 `.qcopy`，原文本存于 `target._old` 属性（不再写 `data-old`/`copied` 到行按钮），1.3 s 后还原；复制写入与 live region 播报不变。
  - **P2-1 焦点环**：`.tool-block>summary`、`.appendix-block>summary`、`.qrow`、`.jump a` 的 `:focus-visible` 改 `outline-offset:-4px`；其他控件保留外扩 3px。
  - **P2-2 触控目标**：≤720px 给 `.theme-btn/.copy/.filter/.theme-pill/.theme-reset/.qrow/.snapshot-cmd .copy` 设 `min-height:44px`；≤430px 眉标链接 `display:inline-block;padding-block:12px;margin-block:-12px`，点按高 44.6px 而不抬高行高。
  - **P2-3 选中态**：`.filter.active` 改 `--accent`/`--accent-foreground`；`.qrow:hover` 改 8% accent 混合；`--info` 只留给 `.pill-info` 等语义信息状态。
  - **P2-4 复制名称**：所有生成侧 `.copy` 加 `aria-label="复制命令：<命令>"`（含主题切换命令、工具用法、文件地图、动作卡、链接修复、附录重生成）；`#themeCmdCopy` 在 `setThemeCommand()` 同步 aria-label；21 个 `data-type="tool"` 速查行补 `工具：<名称>，点击复制安装命令`。
  - **P2-5 元数据字号**：`.qmeta`/`.group-row code`/`.link-* code`/`.runtime-card .path`/`.contrast-head`/footer code → 11.5px；`.swatch .rgb`/`.wezrow code` → 11px；`.qtitle` → 13px。
  - **P2-6 head 元信息**：模板新增 `description`、Open Graph（title/description/type/image 1200×630）、`twitter:card=summary_large_image`、内联 data-URI SVG favicon、夜灯/晨光两组 `theme-color`；theme-color 由主题 token 计算，og:image 指向 `docs/assets/preview/og-1200x630.jpg` 的 GitHub raw 地址（本轮新拍该图，首次推送前 URL 尚不可达）。
  - **P2-7 必装标记**：新增中性 `.pill-neutral`（`--panel2` 底 + `--line` 边 + `--dim` 字），工具摘要的「必装」由 `pill-warn` 改 `pill-neutral`；绿色只给「已装」，琥珀只给未装/需升级/配置漂移等可操作状态。
  - **P2-8 等高卡片**：`.status-grid`、`.config-grid`、`.changes-grid` 加 `align-items:start`，卡片随内容收尾。
  - **P2-9 手机首屏**：≤720px 生成信息折叠为 `.stamp-details`（summary `生成 HH:mm · HEAD <sha>`，44px，完整 `dl` 可展开）；快照命令收进 `.snapshot-more`（summary「重新生成」44px），flag + 说明仍在左侧可见；`.snapshot-inner` 改双列 grid，整条 58px。为让 390×844 首屏同时看到 verdict 数字与退出码，仅移动端压缩 hero/section/verdict 间距（hero 20/12、section 20、section-head 12、verdict 16/18、numbers 14、exit-line 8）。
  - 测试：新增 P1 回归 1 条（断言 flash 目标 `.qcopy`、禁止整行 `textContent` 覆写）与 P2 结构 6 条；品牌小字档用例由 13 增至 15 个选择器（新增两个折叠箭头），用例总数 207 → 214，无删减或弱化。
  - 文档：`DESIGN.md` 的 Layout / Elevation / Status pills / Command rows / Search+filter / Tool blocks / Snapshot attribution / Head metadata / Do 同步。
- **取舍依据**：P1 的根因是把复合按钮当成单文本按钮，修复点是缩小 flash 作用域而不是重建 DOM，这样复制反馈仍即时且行高、子节点、搜索属性全程不变。P2-2 只在窄屏抬升触控目标，桌面视觉零变化；P2-3 让「选中」与「当前主题」共用 accent 语义，避免筛选看起来像信息状态。P2-9 选择「flag 继续在 verdict 之前可见 + 移动端压缩间距」而不是「把快照条移到 verdict 之后」：来源声明必须在结论之前，否则首屏数字会被误读；间距压缩只作用于 ≤720px，可逆且不改文案/IA。
- **验证**：`New-ConfigPreview` 生成 278.2 KB → `-Check` 一致（stable `a8bf2790ed5f`）→ `-Contrast` 夜灯 40/40（最低 3.91:1）、晨光 40/40（最低 3.45:1）；Pester **214/214**、PSScriptAnalyzer clean。Playwright（Chrome channel）：1440/1024/820/768/390/320 全部 `scrollWidth==clientWidth`、控制台 0 错误；P1 首行点击 `outerHTML` 369 → 370（仅 `.qcopy` 文案 +1 字）→ 369，`height` 40/40/40，子节点 4/4/4（qtag/qtitle/qmeta/qcopy），live 播报与剪贴板 `Ctrl+d` 均触发；聚焦 4 类目标均 `:focus-visible` 且 `outline-offset:-4px`；390 控制高度 `.theme-btn`/`.copy`/`.filter`/`.theme-pill`/`.theme-reset`/`.qrow` 全为 44px，眉标链接 44.6px；390×844 首屏 `flag` 可见、数字底 809px、退出码底 841px，均在 844 内；复制按钮 124 个全部有 aria-label、空 data-copy 0、可聚焦名称恰为「复制」的重复项 0、21 个工具行全部带 `工具：` 名称；卡片 `align-items:start` 三处生效。
- **截图**：`review-p2-firstscreen-{night,dawn}-1440.jpg`、`review-p2-firstscreen-night-390.jpg`、`review-p2-focus-{tool,appendix,qrow,nav}-night-1440.jpg`、`review-p2-filter-{dark,light}-1440.jpg`、`review-p2-pill-{dark,light}-1440.jpg`、`og-1200x630.jpg`。
- **已知代价**：≤720px 的间距压缩让首屏更紧，退出码距底边仅 3px（不同字体回退可能重新挤出首屏）；og:image 的 raw URL 要等首次推送后才可达；21 个工具行的 `aria-label` 让页面增加约 16 KB（262.5 → 278.2 KB，仍低于 300 KB）。**未验证**：Owner 对移动端密度、中性必装 pill、两个 new 折叠入口的观感验收；GitHub Actions 未运行。

## DEC-042: 快照通栏分隔线与浅底收进内容列（不再整宽）

- **日期**：2026-12-13
- **背景**：Owner 截图指出（item 52）DEC-040 的快照状态带其上/下 1px 分隔线与浅底横跨整个视口宽度，而页面内容列是 1180 居中，两侧露出长线，观感差。
- **决策**：把边框与浅底收进内容列。`.snapshot-bar` 改为透明整宽占位容器（`border:0;background:transparent`）；`.snapshot-inner`（max-width 1180、padding 24px，即页面内容列）承担 `border-top` + `border-bottom` 1px `--line` 与 `--bg-surface` 浅底。同时去掉 `.jump` 的通宽 `border-top`，让快照条内容宽的下边线成为与导航共用的唯一一条分隔线，避免两条线叠加。文案、复制按钮与快照标识本身不变；桌面单行与 ≤720px 换行逻辑不变。
- **验证**：`New-ConfigPreview -Check` 一致（262.5 KB，stable `b00a6243e2a6`）、`-Contrast` 夜灯/晨光各 40/40（最低 3.91:1 / 3.45:1）、Pester **207/207**、PSScriptAnalyzer clean。Playwright：1440 快照条 x=130..1310 与 hero、`.jump-inner` 内框同边（0px 误差），上下边线仅within 内容列；1024 与 390 `scrollWidth==clientWidth` 无横向溢出，390 命令 code 折两行；吸顶后导航仍在 top:0。截图 `docs/assets/preview/snapshot-separator-{night,dawn}-1440.jpg`、`snapshot-separator-night-1024.jpg`、`snapshot-separator-night-390.jpg`。**已知代价**：导航失去自身通宽上边框，吸顶时顶部边缘无独立分隔线（底部线仍在）；此为 item 52「与导航共用一条」选项，若 Owner 更倾向「只留上边线」（保留导航通宽线、仅快照条上边线收窄）可回退。**未验证**：Owner 验收。

## DEC-041: GitHub 徽章移入眉标行，与版本、Star 邀请合为一个链接

- **日期**：2026-12-13
- **背景**：Owner 反馈（item 51）：DEC-037 的徽章虽已去胶囊，但仍占 hero 最后一行、与主题切换同排，入口不够醒目；要求把 GitHub 徽章移到顶部眉标行，并在同一入口加「Star 一下」。
- **决策**：
  - 眉标改为单行：`● B站·宝藏二哥AIA · TERMINALCONFIG · [GitHub 图标] GitHub vX.Y.Z · Star 一下`。品牌圆点保留；「B站·宝藏二哥AIA」仍链 B 站空间并沿用眉标链接样式（默认无下划线，hover / focus-visible 下划线）。
  - 「GitHub vX.Y.Z · Star 一下」整体是一个 `<a class="gh-link">`，指向 `https://github.com/ErgeAIA/TerminalConfig`，`target="_blank"`、`rel="noopener noreferrer"`，`aria-label="在 GitHub 打开 ErgeAIA/TerminalConfig 并 Star"`；图标为 14px 内联 SVG（`width="14" height="14"`、`aria-hidden`、`fill="currentColor"`），`vertical-align:middle` 与文字垂直居中。
  - 分隔符沿用 `·`，`Star 一下` 前的 `·` 保留；版本号仍由生成期注入的 `{{VERSION}}`（来自仓库根 `VERSION`）渲染，不硬编码。
  - 默认无下划线；hover / focus-visible 由既有 `.eyebrow a:hover` 规则给整段加下划线；焦点环复用全局 `:focus-visible`。链接继承 `--brand-text`，不新增颜色令牌。
  - `.hero-controls` 只保留夜灯/晨光切换（左流向）；删除 `.hero-meta`、`.gh-badge`、`.gh-version` 及其 ≤720px / ≤430px 规则，源码与产物中不再有旧类名。
  - 换行：`.eyebrow-gh` 与 `.gh-link` 均 `white-space:nowrap`，`GitHub vX.Y.Z · Star 一下` 作为一组不拆散；组前保留一个普通空格作为断行点，≤720px 可自然换行，390px 整组落到第二行、无横向溢出。
  - 测试：原「GitHub 徽章」与「徽章紧跟主题切换」两条用例改为断言眉标行——仓库 href、安全属性、14px SVG、`Star 一下`、版本与 Star 同组、组不拆散、hover 下划线规则、hero-controls 仅含 theme-switch、旧类名零残留；`VERSION` 单源用例改断言眉标内 `GitHub vX.Y.Z · Star 一下`。用例总数仍为 207，无删减或弱化。
  - 文档：`DESIGN.md` 组件表由 `github-badge` / `version-label` 改为 `eyebrow-repo-link`，Layout 与 Components 段改写；`PRODUCT.md` 能力与品牌承诺同步。
- **取舍依据**：把仓库入口提升到眉标，让首屏第一行就承担「身份 + 仓库 + Star」；不另外造按钮或胶囊，避免与 verdict 争夺注意力。版本和 Star 邀请放进同一个链接，点击任意位置都进入仓库，语义与键盘操作都更简单。`nowrap` 只包住这一组而不是整条眉标，既保证组内不拆散，也允许窄屏把组整体换行，避免 390px 溢出。
- **验证**：`New-ConfigPreview -Check` 一致（262.2 KB，stable `58e4df19295f`）；`-Contrast` 夜灯 40/40（最低 3.91:1）、晨光 40/40（最低 3.45:1）；Pester **207/207**、PSScriptAnalyzer clean；Playwright（Chrome channel）1440/1162/1024/820/721/720 眉标单行（高 20.6px），1162 眉标右缘 533.5 与 stamp 左缘 706 无重叠，390px 眉标高 41.3px、GitHub 组整体落到第二行且 link 仅 1 个行盒，各档 `scrollWidth==clientWidth`、控制台 0 错误；hover 与 focus-visible 实测 `text-decoration-line: underline`、focus 环 `solid 2px rgb(217,92,30)`；图标与文字中心差 1.1px。
- **截图**：`docs/assets/preview/eyebrow-gh-night-1440.jpg`、`eyebrow-gh-dawn-1440.jpg`、`eyebrow-gh-night-390.jpg`、`eyebrow-gh-hover-night-1440.jpg`、`eyebrow-gh-focus-night-1440.jpg`。
- **未验证**：Owner 对眉标观感与 Star 文案的验收；本地提交、不推送，GitHub Actions 未运行。

## DEC-040: 快照标识改为 hero 与导航之间的通栏状态带

- **日期**：2026-12-13
- **背景**：Owner 反馈（item 49）DEC-039 的快照标识块放在 hero 右栏太丑，要求移到导航 Tab 上方、通栏显示。
- **决策**：
  - 位置：从 `.hero-side` 移除 `.snapshot-note`（含说明与命令）；在 `</header>` 与 `<nav class="jump">` 之间新增 `<aside class="snapshot-bar" aria-label="生成者机器快照">`，页面只保留一处标识。
  - 通栏：`.snapshot-bar` 用 `--bg-surface` 浅底 + 1px `--line` 上边框，占满视口宽度；`.snapshot-inner` 以 `max-width:1180px` 与页面内容列对齐，左右 24px；下方分隔线复用导航自身的上边框，避免双线。
  - 桌面单行：左侧 13px/700 `--brand-text`「生成者机器快照 · 非你的机器」+ 12.5px `--text-muted`「数据来自生成者的机器，不检测你的终端」；右侧「在你的机器上运行，生成属于你的这页」+ 命令盒（`--code` 底、1px 边框），内含 `<code>` 与原生 `.copy` 按钮（32px 高、`aria-label`、复用 `[data-copy]`）。条高实测 55px。
  - 响应式：≤720px `.snapshot-inner` 转单列，提示语一行、命令盒 `width:100%` 落到下一行；`code` 保持 `pre-wrap` + `overflow-wrap:anywhere`，390px 无横向溢出。
  - 视觉与可访问性：不使用大色块或新颜色令牌，只用既有浅底/边框；文字组合取自已审计的 `brand-text / bg-surface`、`text-muted / bg-surface`、`text / card`，两套主题均 ≥4.5:1；标识为可见文本，焦点环沿用全局 `:focus-visible`。
  - 测试：改写既有 1 条快照用例，断言通栏位于 header 与 jump 之间、hero 右栏不再含 `snapshot`、全页仅 1 个 `.snapshot-flag`、命令/复制按钮/可见文本，以及样式与三组对比度；用例总数仍为 207。
  - 文档：`DESIGN.md` 的 frontmatter 组件、Layout、Components 与 Don't 同步为「导航前状态带」。
- **取舍依据**：通栏放在导航之前，把「这页是谁生成的」提升为页面级状态带，不再占用 hero 右栏与 stamp 的视觉层级；浅底 + 细边框保证不抢 verdict 注意力，也不改变首屏阅读顺序。移除右栏块后 hero 变矮，新增通栏后 verdict 反而上移（1440 526.1→455.9，390 779.7→776.7），未触发停止条件。
- **验证**：`New-ConfigPreview -Check` 一致（262.5 KB，stable `641fa65044c6`）；`-Contrast` 夜灯 40/40（最低 3.91:1）、晨光 40/40（最低 3.45:1）；Pester **207/207**、PSScriptAnalyzer clean；Playwright（Chrome channel）1440 两主题实测通栏 1440×55、内容列 x=130/w=1180、位于 nav 上方、命令盒与 code 无横向溢出、复制按钮 45×32 / BUTTON / tabIndex=0 / aria-label 完整、复制写入 copy-live；390 通栏内命令盒 358px、code 285/285 无溢出、页面 390/390、控制台 0 错误。
- **截图**：`docs/assets/preview/snapshot-bar-night-1440.jpg`、`snapshot-bar-dawn-1440.jpg`、`snapshot-bar-night-390.jpg`。
- **未验证**：Owner 对通栏观感与位置的验收；本地提交、不推送，GitHub Actions 未运行。

## DEC-039: 首屏标注「生成者机器快照」，并提供可复制的重生成命令

- **日期**：2026-12-13
- **背景**：仓库后续开源，陌生人打开提交的 `config-preview.html` 时看到的是生成者机器的状态、分组、链接与启动数据，但页面此前只在 02 区块导语与页脚用小字写「本机生成时快照」，首屏容易被误认为打开者自己的机器。Owner 已拍板在首屏加可见标识与生成命令。
- **决策**：
  - 位置：hero 右栏信息组（`.hero-side`）的第一块 `.snapshot-note`，位于 `.stamp`（生成 / HEAD / 数据 / 页面主题 / 对比度）之前；左边框与 stamp 左边框对齐，`.stamp` 增加 `width:100%` 让两者左右边缘一致。
  - 文案：13px 粗体 `--brand-text`「生成者机器快照 · 非你的机器」，12px `--text-muted`「数据来自生成者的机器，不检测你的终端」；标识是可见文本，不依赖颜色或图标。
  - 命令：紧跟标准 `.cmd` 行与原生 `.copy` 按钮，命令为 `pwsh -NoProfile -File tools\New-ConfigPreview.ps1`，上方说明「在你的机器上运行，生成属于你的这页」；复制复用全局 `[data-copy]` 委托，按钮带 `aria-label`，键盘可达；复制只写剪贴板，不执行命令。
  - 样式：2px `--warn` 左边框作为非文字提示（两套主题 4.99:1 / 4.81:1），不新增颜色令牌；13px / 12px 均在 4.5:1 小字档内。≤1000px 随 hero 折叠为单列，≤720px 保持正常信息流；命令代码复用 `overflow-wrap:anywhere`，390px 无横向溢出。
  - 测试：`Preview.Tests.ps1` 新增 1 条用例，断言两行标识文案、命令、`data-copy`、`aria-label`、可见文本（无 `aria-hidden`）、位于 stamp 之前，以及两套主题下所用令牌 ≥4.5:1；品牌小字档选择器计数由 12 调整为 13（新增 `.snapshot-flag`），阈值未改、既有断言未删减。
  - 文档：`DESIGN.md` 组件表新增 `snapshot-note`，Layout 与 Components 段写明右栏首块与命令行；`CHANGELOG.md` 增加 2026-12-13 新增条目。
- **取舍依据**：放在右栏信息组而不是标题旁，是为了让左栏保持「定位 → 判决」的视线，标识与 stamp 同属「这页是怎么来的」；用小徽标块而不是塞进 verdict，避免与健康判决争夺注意力。命令直接复用既有命令行与复制机制，不新增第二套交互；不执行命令、不发网络请求。
- **验证**：`New-ConfigPreview -Check` 一致（261.3 KB，stable 见交接）；`-Contrast` 夜灯 40/40（最低 3.91:1）、晨光 40/40（最低 3.45:1）；Pester **207/207**、PSScriptAnalyzer clean；Playwright（Chrome channel）1440/390 实测标识 13px、首屏可见、`.snapshot-note` 与 `.stamp` 左边框同为 x=822.5、命令区 `scrollWidth==clientWidth`、复制按钮聚焦后复制成功并写入 aria-live、无控制台错误。
- **截图**：`docs/assets/preview/snapshot-attribution-night-1440.jpg`、`snapshot-attribution-dawn-1440.jpg`、`snapshot-attribution-night-390.jpg`。
- **未验证**：Owner 对标识位置与观感的验收；本地提交、不推送，GitHub Actions 未运行。

## DEC-038: 当前主题从清单推导，引擎缺失只降级「是否生效」

- **日期**：2026-12-13
- **背景**：CI 干净 runner 未装 oh-my-posh，`brand.prompt` 被判为 `skipped`，`Get-PreviewThemeSet` 因此把当前主题写成 `unknown`、主题文件写成 `—`，导致 3 个主题预览测试只在装有 oh-my-posh 的本机通过（BUG-004）。页面把「用户选了什么主题」与「本机引擎是否装好」混成了一个状态。
- **决策**：
  - `brand.prompt` 状态为 `loaded` 或 `skipped` 时，一律从 `groups.json` 的 `poshTheme` 解析 `CurrentTheme` / `ConfigPath` / `CurrentFile` / `CurrentCommand`；`skipped` 只影响生效状态。
  - 新增 `EngineMissing` 与 `ThemeConfigured`：`skipped` 时 `Engine=none`、`EngineMissing=true`、`ThemeConfigured=true`；页面显示「引擎缺失（未生效）」与「已配置：<主题> · 引擎缺失未生效」，并给出缺失原因。
  - `brand.prompt` 为 `disabled`（用户主动关闭）时保持 `CurrentTheme=unknown`、`ThemeConfigured=false`，不把关闭的组当作当前主题；这是与 `skipped` 的语义边界。
  - 主题 pill 改为按 `PowerShell/themes/*.omp.json` 清单全量渲染，不再要求该主题有可渲染 HTML；引擎缺失时仍显示文件路径、切换命令与 `data-current`，只省略截图预览并说明原因。
  - 测试改为环境无关：合成 `Status=skipped` 计划覆盖引擎缺失分支，新增回归用例断言页面标签、文件路径、切换命令、`data-current`、预览态与「返回当前」结构；既有断言未删除或跳过。`erge profile theme` 命令逻辑未改。
- **验证**：`New-ConfigPreview -Check` 一致（264.7 KB，stable `0a0cec653193`）；`-Contrast` 夜灯 40/40（最低 3.91:1）、晨光 40/40（最低 3.45:1）；Pester **206/206**、PSScriptAnalyzer clean；用 `EnvCheckOverride` 把 oh-my-posh 置为 `Missing` 生成完整页面，Playwright（Chrome channel）实测主题区显示「引擎缺失（未生效）」「已配置：unicorn · 引擎缺失未生效」「PowerShell/themes/unicorn.omp.json」，当前 pill 1 个，控制台 0 错误。未在 GitHub Actions 实跑。
- **截图**：`docs/assets/preview/theme-engine-missing-night-1440.jpg`。

## DEC-037: GitHub 徽章改为紧跟主题切换的文本链接（去胶囊）

- **日期**：2026-12-13
- **背景**：Owner 反馈（item 45）：徽章靠左栏最右，视觉上落在页面中间，不好看；要求移到夜灯/晨光切换按钮之后，并去掉胶囊样式以示区别。
- **决策**：
  - 位置：`.hero-controls` 由 `justify-content:space-between` 改为 `justify-content:flex-start`、`gap:22px`；`.hero-meta`（徽章 + 版本）紧跟主题切换之后，组内 `gap:8px`；三者在同一行垂直居中，不再靠右对齐。
  - 样式：`.gh-badge` 去掉 `border`、`background`、`border-radius:999px` 与左右 `padding`，改为低调文本链接——16px 内联 SVG GitHub 标记 + 12.5px `--text-muted` 文案；`min-height:32px`（≤720px 40px）保留点击面积；hover / focus-visible 文字与图标转 `--brand-text`、下划线用 `--brand`；focus-visible 仍复用全局 `:focus-visible` 焦点环。
  - 版本号 `.gh-version` 不变：`--text-dim`、12px，紧随徽章之后。链接地址与 aria-label 不变；未改主题切换按钮、VERSION 逻辑与其它区域。
  - 测试同步：`Preview.Tests.ps1` 两条既有用例改为断言 `flex-start`、`gap:22px`、`.gh-badge{min-height:40px}`，并在徽章用例内新增负向断言「`.gh-badge` 规则不含 `border:` / `background:` / `border-radius:`」。
- **取舍依据**：不用透明边框伪装点击区（停止条件明令禁止）；改用 `min-height` 保证 ≥32/40px 命中高度，宽度由图标 + 文案自然提供。hover/focus 采用 `--brand-text`（小字品牌档 4.5:1）而非 `--brand`（大字档 3:1），保证 12.5px 文案可读；下划线颜色取 `--brand` 作点缀，并让该规则在「品牌两档」选择器审计里归为 mixed，不改变既有 12 项小字档计数。
- **验证**：`New-ConfigPreview -Check` 一致（264.7 KB，stable `0a0cec653193`，≤300 KB）；`-Contrast` 夜灯 40/40（最低 3.91:1）、晨光 40/40（最低 3.45:1）；Pester **205/205**（改写 2 条既有用例 + 新增 3 条负向断言，未删减用例）、PSScriptAnalyzer clean；Playwright（Chrome channel）1440/390 实测：切换→徽章间距 22px、徽章与切换垂直中心差 0、徽章高 32px（390 为 40px）、`border:0px none`、`background:rgba(0,0,0,0)`、`border-radius:0px`、`justify-content:flex-start`、`scrollWidth==clientWidth`、无控制台错误。
- **截图**：`docs/assets/preview/badge-inline-night-1440.jpg`、`badge-inline-dawn-1440.jpg`、`badge-inline-night-390.jpg`。

## DEC-036: 主题预览联动「主题文件」，新增 erge profile theme

- **日期**：2026-12-12
- **背景**：Owner 截图指出「当前配置」里点击主题 pill 后提示符预览变了，但「主题文件」始终是 `PowerShell/themes/unicorn.omp.json`，也不告诉用户怎么真正切换，预览没有意义。仓库已有 11 套 `PowerShell/themes/*.omp.json`，但此前只能手改 `groups.json`，没有命令面。
- **决策**：
  - 页面主题列表的唯一真源是 `PowerShell/themes/*.omp.json`（生成时 `Get-ChildItem` 枚举），不再硬编码；每个 pill 带 `data-file`（`PowerShell/themes/<id>.omp.json`）与 `data-command`（`erge profile theme <id>`）。仓库根的历史文件 `erge-cyberpunk.omp.json` 不进入 pill 列表——它不在 `themes/<id>.omp.json` 约定内，命令无法选中；稳定投影仍覆盖它的内容。
  - 当前与预览分离：当前主题仍由 `groups.json` 的 `brand.prompt` → `poshTheme.theme` 推导；点击 pill 只更新「主题文件」标签、`预览：<id>` 状态、`返回当前` 按钮与切换命令，**不再改写**「当前主题」标签（旧实现会把 `curThemeLbl` 改成所选主题）。`返回当前` 恢复文件路径、命令与当前提示符。
  - 主题区新增一条可复制的切换命令行（`id=themeCmdText` / `themeCmdCopy`，复用全局 `data-copy`）；「怎么换」补 `erge profile theme` 与 `erge profile theme <id>` 两条说明。
  - 新命令 `erge profile theme [<id>]`（`Show-ErgeProfile` 的子命令）：无参列出 `PowerShell/themes/*.omp.json` 并标出当前值；带 `<id>` 时校验文件存在，把 `groups.json` 中 `brand.prompt` 的 `poshTheme` item 的 `theme` 改为 `themes/<id>.omp.json`；写回保留 BOM、换行风格、缩进与末尾换行，`ConvertTo-Json -Depth 6` 往返后除目标行外逐字一致；切到当前主题直接返回、不写文件；未知主题报错并列出可选值，不写文件；改完按 `enable` / `disable` 的现有模式重建 PowerShell 与 Bash 产物，输出「已切换，重启 shell 生效」。
  - 主题列表/读取/写回逻辑放在 `TerminalConfig.Groups`（`Get-ProfileThemeCatalog` / `Get-ProfilePoshTheme` / `Set-ProfilePoshTheme`），命令 UI 留在 `Show-ErgeProfile`，不改 CLI 入口。
- **取舍依据**：写回没有采用「整文件重排」的自由格式，而是先验证 `ConvertTo-Json` 往返稳定性：实测原文件与往返结果仅差末尾换行（补回后完全一致），因此可安全使用结构化写回，并由测试锁定「除目标行外零差异」。主题列表只认 `themes/` 目录，是为了让页面上的每个 pill 都能对应一条真正可执行的 `erge profile theme <id>`；保留根目录历史主题但不展示，避免给出无效命令。当前值不由点击改写，是为了让「当前」始终是配置事实，预览只是预览。
- **验证**：`New-ConfigPreview -Check` 一致（264.8 KB，stable `85d6d3a1e712`，≤300 KB）；`-Contrast` 夜灯 40/40（最低 3.91:1）、晨光 40/40（最低 3.45:1）；Pester **205/205**（新增 `Theme.Tests.ps1` 8 项 + `Preview.Tests.ps1` 5 项；原有用例未弱化，仅品牌小字档选择器计数随新增 `.theme-preview-state strong` / `.theme-reset:hover` 由 10 调整为 12）、PSScriptAnalyzer clean；Playwright 1440×900 实测：点击 `jandedobbeleer` 后文件变 `PowerShell/themes/jandedobbeleer.omp.json`、命令变 `erge profile theme jandedobbeleer`、预览态显示「预览：jandedobbeleer」、当前主题仍为 `unicorn`；点「返回当前」后文件/命令/预览态恢复，`scrollWidth == clientWidth`，无控制台错误。
- **截图**：`docs/assets/preview/theme-switch-jandedobbeleer-night-1440.jpg`（点击后）、`theme-switch-reset-night-1440.jpg`（返回当前后）、`theme-switch-current-night-1440.jpg`（初始态）。
- **未验证**：Owner 对主题区预览联动与命令文案的验收；真实运行 `erge profile theme <id>` 后新开 shell 的提示符观感（本机未切换默认主题，写回逻辑在临时副本上验证）；GitHub Actions 未推送。

## DEC-035: GitHub 徽章与主题切换同排，版本号以仓库根 VERSION 为单源

- **日期**：2026-12-12
- **背景**：DEC-034 把 GitHub 徽章放在 hero 右栏顶部；Owner 要求改为左栏底部、与主题切换同一行：切换靠左，徽章 + 版本号靠右、垂直居中。仓库此前没有 tag / release / VERSION 文件，需要先确定版本起点与展示来源；`CHANGELOG.md` 按日期归档、没有版本字段，不作为版本源。
- **决策**：
  - 版本起点：仓库根新增 `VERSION`，内容 `0.1.0`（SemVer；0.x 表示开源前页面结构与接口仍可能调整，首次正式发布再打 `v1.0.0` tag）。`CHANGELOG.md` 保持按日期归档（`## 2026-12-12`），不新增版本字段，也不作为版本源。
  - 单源注入：生成器新增 `Get-PreviewVersion`，只读 `VERSION` 并校验 `^\d+\.\d+\.\d+$`；缺失或格式非法时拒绝生成。快照与页面渲染使用同一值，页面显示 `v0.1.0`（`v` 前缀由渲染层添加，`VERSION` 本身不带前缀）。
  - 稳定投影：`schemaVersion` 4 → 5，新增 `version` 字段；`-Check` 重算投影，改 `VERSION` 后未重新生成页面会因 stable 哈希不一致而失败。`Test-PreviewPage` 新增可选 `-VersionPath`，仅用于测试注入，不改变默认行为。
  - 位置：删除右栏顶部徽章；`.hero-main` 内新增 `.hero-controls` 行，主题切换靠左、`.hero-meta`（徽章 + 版本号）靠右，`align-items:center` 垂直居中，行上边距 14px。桌面（>720px）两端分别贴左栏左右边缘，不退入右栏 provenance 面板。≤430px 允许换行（`flex-wrap:wrap`，间距 10px），徽章与版本号始终成组；32px 两档高度与 focus 环沿用 DEC-034，≤720px 徽章高 40px。
  - 版本样式：纯文本 `<span class="gh-version">`，12px、`--text-dim`、`font-variant-numeric: tabular-nums`；不链接（等有 release 再链到 releases 页）。徽章链接、`target="_blank"`、`rel="noopener noreferrer"`、`aria-label` 均不变。
  - 文档：`DESIGN.md` 组件表新增 `version-label`，Layout 与 Components 段改写；`PRODUCT.md` 能力、约束与证据同步。
- **取舍依据**：主题切换与仓库入口同处左栏最后一行，左、右分段对齐，视觉上不再出现「按钮靠左、徽章单独靠右下一行」的错位；徽章与版本号作为一个 flex 组，版本号始终紧随徽章右侧。≤430px 仅允许换行而不拆散徽章与版本号，避免窄屏挤压。
- **验证**：`New-ConfigPreview -Check` 一致（261 KB，stable `54cc8f70e336`，≤300 KB）；`-Contrast` 夜灯 40/40（最低 3.91:1）、晨光 40/40（最低 3.45:1）；Pester **192/192**（原 189 项未弱化，新增 3 项：VERSION 单源与格式、徽章/版本同排落位、VERSION 变化触发 `-Check` 失败）、PSScriptAnalyzer clean；Playwright 1440/1162/1024/820/721/720/430/390 八档 `scrollWidth == clientWidth`、无控制台错误；1440 实测 theme-switch、徽章、版本号三者垂直中心同为 y=190.7，`.hero-meta` 右边缘 = `.hero-main` 右边缘 = 687.6，controls 与导语底边 14px 间距、无重叠，`.stamp` 仍在右栏；390 两者同排（间距 101px），≤430 换行规则保留。
- **截图**：`docs/assets/preview/version-badge-night-1440.jpg`、`version-badge-dawn-1440.jpg`（hero 全宽）、`version-badge-night-390.jpg`。
- **未验证**：Owner 对同排摆法与版本号观感的验收；按要求本地提交、不推送，GitHub Actions 未运行。

## DEC-034: 配置总览页 hero 增加 GitHub 仓库徽章

- **日期**：2026-12-12
- **背景**：仓库 `https://github.com/ErgeAIA/TerminalConfig` 后续开源，Owner 要求在生成的配置总览页加一个 GitHub 徽章，放到合适位置，且不引入任何外部资源。
- **决策**：
  - 位置：桌面（>720px）放在 hero 右栏顶部，与 stamp 右边缘对齐（实测 rightDelta=0），位于「生成 / HEAD / 数据 / 页面主题 / 对比度」之上；徽章底边到 stamp 顶边 22.5px，不进入左栏标题与 verdict 的视线。hero 在 ≤1000px 折叠为单列后仍保持右对齐；≤720px 起改为左对齐，跟随信息流落在主题切换按钮下方、stamp 之上（390px 实测徽章 y=241、高 40px、首屏可见）。
  - 形态：新增 `.hero-side` 列容器包住徽章与 `.stamp`；徽章为 `<a class="gh-badge">` + 16px 内联 SVG GitHub 标记（`fill="currentColor"`、`aria-hidden`）+ 文字「GitHub」。高度 32px（≤720px 40px），全圆角，`1px solid var(--border)`、`background:var(--card)`、`color:var(--text-muted)`；hover 边框转 `--brand`、文字转 `--brand-text`，默认与 hover 均无下划线；focus 复用全局 `:focus-visible` 焦点环（实测 solid 2px `rgb(217,92,30)`、offset 3px）。
  - 链接：`https://github.com/ErgeAIA/TerminalConfig`，`target="_blank"`、`rel="noopener noreferrer"`、`aria-label="在 GitHub 打开 ErgeAIA/TerminalConfig"`。
  - 离线：只用 `<a href>` 出站导航，不引入 shields.io 或任何图片/脚本；现有「剥离 `<a>` 开标签后再扫资源外链」的规则原样沿用，未放宽。
  - 测试：Pester 新增「GitHub 徽章：安全外链、内联 SVG、无外链图片或脚本」，断言 href / target / rel / aria-label / SVG / 无 `<img>` / 无外链 script / 无 shields.io，并从模板断言 32px 与 40px 两档最小高度。
  - `DESIGN.md`：frontmatter 组件表新增 `github-badge`，Components 段补徽章说明。
- **取舍依据**：徽章放右栏顶部而不是左栏标题旁，是为了让 hero 左侧保持「定位 → 判断」的视线，徽章只作为仓库入口；≤720px 改为左对齐，是因为窄屏单列里继续右对齐会让徽章与主题切换按钮分居两端、脱离信息流；721–1000px 虽已折叠为单列，但仍保留右对齐以贴合「桌面右栏」的位置约定。
- **验证**：`New-ConfigPreview -Check` 一致（260.6 KB，stable `0d275163643b`，≤300 KB）；`-Contrast` 夜灯 40/40（最低 3.91:1）、晨光 40/40（最低 3.45:1）；Pester **189/189**、PSScriptAnalyzer clean；Playwright 1440/1162/1024/820/721/720/390 七档 `scrollWidth == clientWidth`、无控制台错误、徽章与左栏身份区无重叠，1440/1162/1024/820/721 的 stamp 右差为 0、720/390 徽章高 40px；截图 `docs/assets/preview/gh-badge-night-1440.jpg`、`gh-badge-dawn-1440.jpg`、`gh-badge-night-390.jpg`、`gh-badge-hover-night-1440.jpg`、`gh-badge-focus-night-1440.jpg`。
- **未验证**：Owner 对徽章位置与观感的验收；GitHub Actions 未推送。

## DEC-033: 工具章节常用命令扩充到 3–5 条，来源留档不进页面

- **日期**：2026-12-12
- **背景**：Owner 要求用调研结果（`tools-research.md`，21 项工具、99 条命令，每条含中文用途与官方来源）扩充配置总览页「工具」章节的常用命令。原 `usage` 每项只有 2 条，覆盖不了日常操作；但页面不应变成命令大全，也不展示调研来源。
- **决策**：
  - 只改 `tools/env/deps.json` 现有 21 项的 `usage[]`，不新增工具、不改 `required` / `scope` / `detect` / `verify` / `repair`；每项 3–5 条，保留原有好命令、去重、补日常高频项；每条仍是 `command` + 一行 `desc`，schema 不变。
  - 平台差异写进 `desc`：PowerShell 与 Git Bash 的差异（如 `bash` 在 PowerShell 可能指向 WSL、`cygpath` 仅 Git Bash、PSFzf 仅 PowerShell）；`jq` 的清单路径统一用 `/`，同时适用于两壳；TUI（btm / nvitop）注明需交互式终端；`nvitop -m` 注明省略模式名时用 `auto`（本机 `--help` 复核）。
  - 去掉低价值或不适用的条目：`nvitop --help`（改为 `-m` / `-m full` / `-1`）、`fzf --height`、`delta --help`、`rg -i` 等；调研里 `jq '.[] | select(...)'` 对 `deps.json` 对象结构不成立，改为 `.dependencies[] | select(.required == true) | .id`。
  - 调研来源不显示在页面上；「工具 → 来源 URL」留在本记录，便于审计：
    - PowerShell 7 → https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_pwsh
    - oh-my-posh → https://ohmyposh.dev/docs/commands/print ；https://ohmyposh.dev/skills/ohmyposh/configuration.md
    - starship → https://starship.rs/guide/ ；https://starship.rs/faq/
    - zoxide → https://github.com/ajeetdsouza/zoxide#readme ；https://man.archlinux.org/man/zoxide.1.en
    - fzf → https://github.com/junegunn/fzf#usage ；https://man.archlinux.org/man/fzf.1.en
    - bat → https://github.com/sharkdp/bat#how-to-use ；https://man.archlinux.org/man/bat.1.en
    - JetBrainsMono NF → https://nerdfonts.com/font-downloads ；https://learn.microsoft.com/en-us/windows/package-manager/winget/list ；https://ohmyposh.dev/docs/installation/fonts
    - Git Bash → https://gitforwindows.org/ ；https://www.gnu.org/software/bash/manual/bash.html ；https://cygwin.com/cygwin-ug-net/cygpath.html
    - PSFzf → https://github.com/kelleyma49/PSFzf#readme ；https://github.com/kelleyma49/PSFzf/blob/master/docs/Set-PsFzfOption.md
    - PowerShell 配置链接 → 仓库 `tools/Deploy.ps1` ；https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/get-item ；https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_profiles
    - Git Bash .bashrc / .bash_profile 链接 → 仓库 `tools/Deploy.ps1` ；https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/get-item ；https://www.gnu.org/software/bash/manual/bash.html
    - Windows Terminal 设置 → https://learn.microsoft.com/en-us/windows/terminal/command-line-arguments ；仓库 `tools/Invoke-EnvSetup.ps1`
    - nvidia-smi → https://docs.nvidia.com/deploy/nvidia-smi/index.html
    - eza → https://eza.rocks/ ；https://github.com/eza-community/eza#readme
    - ripgrep → https://github.com/BurntSushi/ripgrep#readme ；https://github.com/BurntSushi/ripgrep/blob/master/GUIDE.md
    - fd → https://github.com/sharkdp/fd#readme ；https://man.archlinux.org/man/fd.1.en
    - delta → https://github.com/dandavison/delta#readme ；https://dandavison.github.io/delta/usage.html
    - bottom → https://github.com/ClementTsang/bottom#readme ；https://github.com/ClementTsang/bottom/blob/main/docs/content/configuration/command-line-options.md
    - nvitop → https://github.com/XuehaiPan/nvitop#readme ；https://nvitop.readthedocs.io/en/latest/
    - jq → https://jqlang.github.io/jq/manual/ ；https://github.com/jqlang/jq#readme
  - `Preview.Tests.ps1` 的 usage 条数断言由 2–4 条改为 3–5 条（下限收紧、上限放宽到 5，不是弱化）；仍逐条断言 `command` / `desc` 非空。
  - 页面重新生成；`guideHash` 随文案变化，`-Check` 必须重跑；页面仍单文件、零外部请求，体积 258.8 KB（≤300 KB）。
- **取舍依据**：3–5 条而非把 99 条全搬，是因为工具章节的定位是「知道它是什么、日常怎么用」，完整参数仍交给 `--help` / 官方文档；保留原有仓库特定命令（`Invoke-EnvCheck`、`Deploy`、`Invoke-EnvSetup -Only wt-settings`）优先于通用示例，避免页面与仓库实际工作流脱节。
- **验证**：`node` 解析 `deps.json` 21 项、合计 82 条命令、每项 3–5 条且命令无重复；`New-ConfigPreview -Check` 一致（258.8 KB，stable `d029da8d6661`）；`-Contrast` 夜灯 40/40（最低 3.91:1）、晨光 40/40（最低 3.45:1）；Pester **188/188**、PSScriptAnalyzer clean；Playwright 1440×900 夜灯/晨光各展开 ripgrep / bat / nvidia-smi（各 4 条命令）：`scrollWidth == clientWidth`（1440/1440，工具区 1132/1132），82 条命令行无横向溢出，无控制台错误；截图 `docs/assets/preview/tools-usage-{night,dawn}-1440.jpg`。
- **未验证**：Owner 对命令取舍与 3–5 条密度的验收；GitHub Actions 未推送。

## DEC-032: 激活导航文字单独一档，眉标署名改为 B 站链接

- **日期**：2026-12-12
- **背景**：Owner 反馈激活 tab 的文字颜色「没变过来」，可以再浅一档；同时要求左上角眉标由 `ERGEAIA · TERMINALCONFIG` 改为 `B站·宝藏二哥AIA · TERMINALCONFIG`，其中中文名是指向 B 站空间的链接。
- **决策**：
  - `tools/preview/erge-theme.json` 每套主题新增 `navActiveText`：夜灯 `#FFC6A0`（`#FFB380` 与白 25% 混合，比小字品牌档浅一档）、晨光 `#B04610`（比 `accent-secondary` 更醒目的品牌橙档）。模板新增语义令牌 `--nav-active-text`，仅用于 `.jump a.active` 的 13px 文字；2px 激活下划线仍用 `--brand`，字号、间距、下划线粗细均未改。
  - `-Contrast` 新增 `nav-active-text` 对 bg / bg-surface / bg-surface-2 / card 四种表面的断言（每套主题由 36 组增至 40 组），门槛 4.5:1。因 sticky 导航滚动时会浮在面板与卡片之上，故对四种表面都断言。
  - Pester 新增一条用例锁定该档；品牌分档选择器扫描把 `--nav-active-text` 归入小字档，使 `.jump a.active` 仍按「文字小字档 + 下划线大字档」的混合规则校验。
  - 眉标改为 `B站·宝藏二哥AIA · TERMINALCONFIG`；中文名链接到 `https://space.bilibili.com/67221461`，`target="_blank"` + `rel="noopener noreferrer"`，继承眉标色、默认无下划线、hover / focus-visible 出现下划线，焦点复用全局 `:focus-visible` 焦点环，不新增外链图标；链接 `letter-spacing:normal`，不跟随眉标 2px 字距，`·` 分隔保留。
  - 离线守卫由「任意 `src`/`href` 外链」细化为「资源型外链」：扫描前先把 `<a ...>` 开标签剥成 `<a>`，允许出站导航链接，仍拦截 `<link>` / `<script>` / `<img>` / `<iframe>` 等外部资源；`Test-PreviewPage` 与 Pester 用例同步。
  - `DESIGN.md`（调色板、Colors、Token Table、Do's）、`PRODUCT.md`（眉标文案与令牌）、`docs/design/config-preview-dashboard.md`（令牌清单、品牌档说明、组数）同步。
- **取舍依据**：夜灯取「原小字档混白 25%」而不是一步拉到近白，既满足「浅一档」又保留暖橙可读性；晨光不选更浅的橙，因为浅色纸面上「更浅」会掉对比，Owner 的诉求是「变过来、更醒目」，故改用同一品牌橙家族里更深、更饱和且对 bg 仍达 5.05:1 的 `#B04610`。
- **验证**：Pester **188/188**、PSScriptAnalyzer clean；`New-ConfigPreview -Check` 一致（250.1 KB，stable `895cba53a7ea`）；`-Contrast` 夜灯 40/40（最低 3.91:1）、晨光 40/40（最低 3.45:1），其中 nav-active-text 夜灯 9.85–12.28:1、晨光 4.61–5.63:1；Playwright 实测计算样式——夜灯激活文字 `rgb(255,198,160)`、晨光 `rgb(176,70,16)`，两套下划线分别为 `rgb(242,87,15)` / `rgb(184,74,20)`（未变），眉标链接 `letter-spacing: normal`、焦点落点为该链接。
- **未验证**：Owner 对「浅一档」观感与眉标文案的验收；GitHub Actions 未推送；文档截图中的 `.active` 由脚本在页首手动置位（页面滚动观察器只在滚动后激活 tab）。

## DEC-031: 配置总览页体积上限从 250 KB 提高到 300 KB

- **日期**：2026-12-12
- **背景**：Owner 2026-12-12 拍板：配置总览页体积上限从 250 KB 提高到 300 KB。工具章节是 Owner 要求的必需内容，而页面当前约 249.3 KB，距旧上限只剩约 0.7 KB，后续任何内容改动都会触发 `-Check` 失败。页面仍是单文件、零外部请求，需要保留一个明确的体积预算作为防膨胀守卫，故不取消上限，只把预算从 250 KB 抬到 300 KB。
- **决策**：
  - `tools/preview/TerminalPreview.psm1` 的 `Test-PreviewPage` 体积校验由 `$size -gt 250KB` 改为 `$size -gt 300KB`，失败文案同步为「超过 300 KB 上限」。
  - `tools/env/tests/Preview.Tests.ps1` 的「页面大小不超过 250 KB」用例与 `Should -BeLessOrEqual 250KB` 断言改为 300 KB / `300KB`。
  - `docs/design/config-preview-dashboard.md` 性能行「页面 ≤250KB」改为「页面 ≤300KB」。
  - 50 KB 下限不变；不压缩或删减页面内容；不改生成逻辑。
- **取舍依据**：工具章节是 Owner 要求的必需内容而非可裁剪项；页面仍是单文件、零外部请求，300 KB 仍足以把它控制在单文件可接受范围内，因此保留 300 KB 作为防膨胀守卫，能在后续改动时及早报警，胜过取消上限。
- **验证**：`pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check` 通过（249.3 KB，stable `55d07aeb9beb`）；Pester **186/186** 通过（页面大小用例已按 300 KB）；PSScriptAnalyzer clean；`grep -rn "250KB\|250 KB"` 在强制与现行文档位置已无残留，剩余命中均为历史追加记录与带日期快照（DEC-028、旧进度条目、旧 CHANGELOG 条目、phase7 handoff），按「只追加不删历史」与「快照不改写」保留。

## DEC-030: 首屏导语按内容放宽行长，文本块启用 text-wrap: pretty

- **日期**：2026-12-12
- **背景**：Owner 截图指出首屏导语「不打开终端，10 秒判断：现在健康吗、哪些要处理、配置是什么、下一步做什么。」在 1440 宽下提前换行，「么。」单独落到第二行。根因是 `.lede{max-width:58ch}`——等宽字体下 58ch ≈ 505px，而该句自然宽 534px，于是被切成两行。审计同类说明文字另发现三处孤行：速查区块导语末行只剩「↑↓」（实为「↑↓ 移动。」）、状态区说明在 1162 宽下末行「细。」、生成时间说明在 390 宽下末行「个」。
- **决策**：
  - 导语 `max-width` 由 `58ch` 放宽为 `min(100%, 66em)`：66em ≈ 957px ≈ 66 个中文字符，是舒适行长上限；该句自然宽 534px（约 37 个中文字符），远未触到上限，因此不需要 `white-space: nowrap` 或硬编码宽度，也不需要改字号与布局。
  - 导语、区块导语（`.section-head p`）、说明文字（`.note`）与页脚段落统一加 `text-wrap: pretty`：浏览器不支持时按普通换行自然回退，不影响可读性。
  - 验收口径：1440 / 1280 整句一行；1162 / 1024 允许两行但末行不得只剩 1–2 字；390 允许三行，末行不得为单字。实测 1440/1280/1162/1024 均为一行，390 为两行、末行 13 字；说明文字与页脚末行最短 3 字。
- **取舍依据**：用 `66em` 而不是继续用 `ch`，是因为本仓库正文是等宽 + 中文混排，`ch`（0.6em）不是中文行长的自然单位，`em` 才对应「一个汉字宽」；同时 66em 远大于该句所需 534px，属于上限而非硬编码宽度。`text-wrap: pretty` 而非 `balance`：`balance` 会把每一行强行拉匀，反而拉长短行且只对 ≤6 行生效，`pretty` 只在末行过短时回溯调整。
- **验证**：Playwright 实测 1440/1280/1162/1024 导语 `lines=1`、390 `lines=2`（末行「配置是什么、下一步做什么。」13 字），五档 `scrollWidth == clientWidth`；逐元素扫描 1440/1162/390 的区块导语、说明文字与页脚，末行最短 3 字（1162 状态区说明「明细。」、390 调色板说明「取色。」），无 1–2 字孤行；门禁：Pester **185/185**、PSScriptAnalyzer clean、`New-ConfigPreview -Check` 一致、`-Contrast` 夜灯/晨光各 36/36。
- **未验证**：Owner 对导语换行位置的验收；Firefox 尚不支持 `text-wrap: pretty` 时的回退观感（该环境下仍是自然换行，无孤行保证）；GitHub Actions 未推送。

## DEC-029: 页面品牌色分两档：大字/装饰用主色，小字用达标品牌文字色

- **日期**：2026-12-12
- **背景**：Owner 截图指出页面标题强调词「情境仪表盘」不是品牌主色，同类强调文字也读不出品牌色。核查后确认：模板里所有强调文字与装饰都引用同一个 `var(--brand)`，而该变量自 DEC-027 起被映射到 `accent-secondary`（夜灯 `#FFB380` / 晨光 `#8C3A12`），44px 的标题因此显示为浅桃色。但「全部改成主色」与「对比度断言达标」存在物理冲突：晨光主色 `#FF6A2B` 对 bg 仅 **2.56:1**（bg-surface 2.41 / bg-surface-2 2.34 / card 2.86），低于大字/非文字的 3:1 门槛；夜灯主色 `#F2570F` 达标（bg 5.45 / bg-surface 5.04 / bg-surface-2 4.37 / card 4.78）。已就此向 Owner 提交 A/B/C 三个候选，Owner 2026-12-12 拍板选 A。
- **决策**：
  - 品牌色显式分两档，映射写进 `tools/preview/erge-theme.json`（每套主题新增 `brandLarge` / `brandText`），不在代码里写死 hex：
    - 大字/装饰档 `--brand`：夜灯 `#F2570F`（主色）、晨光 `#B84A14`（`accent-deep`，Owner 拍板；主色 `#FF6A2B` 在晨光达不到 3:1）。
    - 小字档 `--brand-text`：两套主题均为 `accent-secondary`（夜灯 `#FFB380` 8.55–10.66:1、晨光 `#8C3A12` 6.30–7.69:1，门槛 4.5:1）。
  - 模板按字号分档：`--brand` 用于 44px 标题强调词、eyebrow 圆点、顶栏渐变、激活导航 2px 下划线（非文字/装饰，门槛 3:1）；`--brand-text` 用于 eyebrow 文本、激活导航文字、`subhead`、主题名、details 箭头、分组标题、速查标签、变更日期、列表符号、移动端序号（均为 <18.66px 粗体或 <24px，门槛 4.5:1）。「可选未装（不影响核心）」是 15px 小标题，按规则归小字档。
  - `-Contrast` 在原 28 组基础上新增两档各 4 组断言（大字档对四种表面 ≥3:1、小字档对四种表面 ≥4.5:1），共 36 组/主题；门槛数值未改。Pester 新增一条用例锁定分档：两档达标 + 模板选择器归属（大字档 3 条规则、小字档 10 条规则、激活导航为文字走小字档/下划线走大字档的混合规则）。
  - 页面附录色板新增 `brand` / `brand-text` 两个色块，便于核对两档取值。
- **取舍依据**：小字档不跟随主色，是因为夜灯主色在 bg-surface-2 上只有 4.37:1、晨光主色在纸面上只有 2.34–2.86:1，为「更像品牌色」降低对比度不可接受；大字档在晨光退到 `accent-deep`，是因为它仍属同一品牌橙家族且对四种表面 4.27–5.21:1，与「读不出品牌色」的原始诉求一致。
- **验证**：Pester **185/185**、PSScriptAnalyzer clean；`New-ConfigPreview -Check` 一致（stable `3bc3b530b645`）；`-Contrast` 夜灯 36/36（最低 3.91:1）、晨光 36/36（最低 3.45:1）；页面 **248.5 KB**；Playwright 1440×900 实测计算样式——夜灯标题强调词 `rgb(242,87,15)`、晨光 `rgb(184,74,20)`，eyebrow 与「可选未装（不影响核心）」分别为 `rgb(255,179,128)` / `rgb(140,58,18)`；390/820/1440 三档 `scrollWidth == clientWidth`、无控制台错误、无 U+FFFD。
- **未验证**：Owner 对晨光标题改为深橙 `#B84A14` 的视觉验收；GitHub Actions 未推送。

## DEC-028: 配置总览页新增「工具」章节，工具说明由 deps.json 驱动

- **日期**：2026-12-12
- **背景**：Owner 反馈这套终端配置包含哪些工具、每项是干什么的、常用操作是什么，页面里没有地方讲清楚；用户不知道需要什么，也不敢安装。现有页面只有健康状态、分组、速查与附录，没有按工具组织的说明。
- **决策**：
  - `tools/env/deps.json` 的 21 项全部新增 `summary`（一句话定位）、`why`（2 条使用场景）、`usage`（2 条真实命令，含 `command` / `desc`）、`install`（winget / uv / 仓库 Deploy / 驱动自带）。命令只取仓库现有用法或工具官方命令；`nvidia-smi` 无独立 winget 包，写明随驱动安装。
  - 页面新增独立 `#tools` 章节，位于 `#config` 之后、`#quick` 之前；导航与编号顺延为 01–06。每个工具一个原生 `<details>`，默认折叠，summary 用 `h3` 工具名 + 必装/可选 pill + 状态 pill；正文为定位、用途列表、命令行与安装命令。
  - 工具状态按 `id` 从 EnvCheck 的 `items[]` 取，页面只做状态到中文标签的展示映射，不重新检测或判定；块内链接回 01 健康明细。
  - 速查新增 `tool` 分类：工具名与 `purpose` / `summary` 可搜索、可筛选；命令复制复用现有 `[data-copy]` 与失败提示，不新增第二套交互。
  - 稳定投影的 deps 行新增 `guideHash`（`summary` / `why` / `usage` / `install` 的规范化 JSON 哈希），改任一文案都会让 `-Check` 失败；不把全文塞进 `tc-stable`，避免页面膨胀。
  - 页面「调色板与对比度」附录从 56 行逐组表改为两套主题各一行摘要；逐组明细仍由 `-Contrast` 与 CI 输出。这是为了在新增工具章节后仍满足既有 250 KB 页面上限。
- **取舍依据**：工具说明放 deps.json 而不是页面硬编码，保证「页面落后于真源」会被 `-Check` 抓住；工具块默认折叠，21 个工具不会把页面拉成数屏长文；状态只展示不判定，避免与「需要你处理」形成第二套口径；附录对比度摘要化是 250 KB 预算下的最小让步，完整报告仍在 `-Contrast`。
- **验证**：Pester **184/184**、PSScriptAnalyzer clean；`New-ConfigPreview -Check` 一致（stable `8b8b4468273c`）；`-Contrast` 夜灯 28/28（最低 3.91:1）、晨光 28/28（最低 3.45:1）；页面 **247.7 KB**；Playwright 1440×900 工具章节折叠/展开、两套主题、390px 均 `scrollWidth == clientWidth`、无控制台错误；搜索 `ripgrep` 命中 1 条工具，工具筛选 21 条，复制写入 `已复制：winget install --id Microsoft.PowerShell --exact`，键盘 Enter 可展开；标题层级 `section h2 工具` → `h3 工具名`。
- **未验证**：Owner 对 21 条工具文案准确性、章节视觉与默认折叠体感的验收；GitHub Actions 未推送。

## DEC-027: 配置总览页 chrome 改用 ThemeVault erge 夜灯/晨光

- **日期**：2026-12-12
- **背景**：Owner 要求生成的 `config-preview.html` 页面 chrome 使用品牌主题——夜灯（默认，深色）与晨光（浅色），并提供显式切换；终端本体侧的 `TerminalConfig.Palette` 与 DEC-015 不动。页面原先把 10 个 Palette 语义色按黑底混合推导，只有一套深色外观。
- **决策**：
  - 新增 `tools/preview/erge-theme.json`：ThemeVault `themes/erge/{dark,light}/palette.md` 的本地令牌快照，`default=dark`。不运行时读取 ThemeVault 仓库，保证干净 CI runner 可复现；`-Check` 的稳定投影 schemaVersion 升到 4，新增 `pageTheme` 文件哈希。
  - 页面语义令牌固定为 bg / bg-surface / bg-surface-2 / card / text / text-muted / text-dim / border / hairline / accent / accent-hover / accent-foreground / accent-text / focus / ok / warn / danger / info / pill-text；模板保留旧变量名作为别名，新规则优先用语义名。
  - 夜灯状态色按主题 `*-on-dark` 公式派生（ok 80% / warn 82% / danger 78% / info 74% 与白色混合），晨光使用基础状态色；填充胶囊统一用 `pill-text`（夜灯 `#171614`、晨光 `#FAF1E9`），避免 ThemeVault 记录过的晨光浅底绿/红徽标 1.4:1 问题。晨光小字强调使用 `accent-secondary` `#8C3A12`，原始 accent `#FF6A2B` 仅用于填充。
  - 夜灯为默认，hero 新增两个原生 button（夜灯/晨光），`aria-pressed` 同步，`localStorage['tc-preview-theme']` 记忆；首次访问固定夜灯，不跟随 `prefers-color-scheme`。切换只改 `html[data-theme]`，不刷新。
  - `-Contrast` 扩展为两套主题逐组输出，并分别输出最低值；`-Check`、`tc-snapshot` 与测试覆盖双主题令牌、默认主题、切换持久化与两套对比度。终端侧 `TerminalConfig.Palette`、`groups.json`、`deps.json` 与终端产物均未改。
- **取舍依据**：把 ThemeVault 色值快照进仓库而不是运行时跨仓库读取，避免 CI 与陌生用户机器缺 ThemeVault 时门禁失真；页面与终端分别取源是 Owner 明确决定，二者同属 ErgeAIA 品牌族但互不覆盖。晨光不使用原始 accent 作小字，是因为 `#FF6A2B` 对纸面仅 2.41:1，ThemeVault 的 `accent-text` 规则要求对表面 ≥4.5:1；夜灯不使用基础 ok/warn 作小字，是因为它们在 panel2 上仅约 4.0:1，而 `*-on-dark` 是主题自带的深底适配规则。
- **验证**：Pester **177/177**、PSScriptAnalyzer clean；`New-ConfigPreview -Check` 一致；`-Contrast` 夜灯 28/28（最低 3.91:1，焦点环）、晨光 28/28（最低 3.45:1，焦点环），正文小字均 ≥4.5:1；页面 228.2 KB；Playwright 1440×900 两套首屏 `scrollWidth == clientWidth`、无控制台错误、无 U+FFFD；切换后刷新仍保持晨光，再点夜灯恢复默认。
- **未验证**：Owner 对两套主题的视觉验收；GitHub Actions 复跑（未推送）。

## DEC-026: 配置总览页复审修复：CI 阻断、-Check 覆盖与边界收紧

- **日期**：2026-12-12
- **背景**：096a66c 的独立复审为 Needs changes（1 Critical / 4 Important / 10 Minor），CI run 48964726509 因 `PropertyNotFoundException WingetId` 变红（125 passed / 24 failed）。要求只本地提交，不推送。
- **决策**：
  - **C1**：把 action 构造抽成纯函数 `ConvertTo-PreviewActionList`；不再访问 `$action.WingetId`，而是按 `Id` 从 `$envItems` 回查 `WingetId`，失败时从 `Detail` 的 `winget ... --id X` 兜底。新增三个回归用例（无属性、有 items、无命令）与一个快照级 CI 模拟用例。
  - **I1**：`Get-PreviewGit` 逐条检查 `$LASTEXITCODE` 与 HEAD/Short 非空；失败统一 `Available=false / Short=未检测`；页脚与 stamp 不再显示「干净」。
  - **I2**：稳定投影升级为 schemaVersion 3，纳入每组 `items` 的规范化 JSON、每个主题文件内容哈希、模板文件哈希；`-Check` 能发现 items/主题/模板漂移。`profile.local.json` 仍不纳入（干净 CI 无此文件），页面在 stamp、分组区、页脚标注「本机生成时快照」，设计文档写明边界。
  - **I3**：页面不再用「现在实际跑的是什么」口吻；分组区注明 `profile.local.json` 不入库、其他机器可能不同。
  - **I4**：主题单测期望由 `Plan` 状态推导；新增不依赖本机 oh-my-posh 的 `Get-PreviewThemeSet` 纯逻辑用例（loaded / skipped 两分支）。
  - **M1**：对比度只保留模板实际使用的 22 组（含 text/code、brand/bg、danger/panel2、pill bg/brand 等），删除未使用的 accent/highlight；`-Contrast` 输出选择器、前景、背景、比值、门槛、结果。
  - **M2/M3**：内嵌 JSON 统一经 `ConvertTo-PreviewJsonForHtml` 把 `</` 转成 `<\/`；`Test-PreviewPage` 解析 `tc-snapshot` 并校验 env/plan/contrast，五个锚点逐一检查。
  - **M4**：健康项、分组项、可选工具的 id/标题/详情统一 HTML 编码；新增 `<script>` 标题与特殊 id 的转义测试。
  - **M5**：恢复 WezTerm 全量键位附录（折叠 details），复用已有 `.wez-table` 样式，消除死 CSS。
  - **M6**：WezTerm 解析器跳过 `--` 注释行；支持 `-Path` 便于测试；新增注释、跨行字段、缺失 action 三个断言。
  - **M7**：Bash 别名状态按 `eza` 检测与 `tools.modern-cli` 状态计算；WezTerm 键位状态按 live 链接计算，不再硬编码 loaded。
  - **M8**：新增 EnvCheck 不可用、git 不可用、空分组、超长指纹（405 行）、产物 missing/stale/fresh、HTML 特殊字符、JSON 注入等边界测试。
  - **M9**：Git Bash 路径优先读 `deps.json` 的 `git-bash.detect.target`，其次 `Get-Command bash`，不再写死 `C:\Program Files`。
  - **M10**：启动产物指纹读取不再 `-TotalCount 400`，读到 `# code` 为止；405 行用例覆盖。
- **验证**：Pester **171/171**、PSScriptAnalyzer clean；`Test-GroupManifest` 0 issue；`New-ProfileArtifact -Check` 一致；`New-ConfigPreview -Check` 一致（stable `842ef012da95`）；`-Contrast` 22/22 达标（最低 3.56:1）；页面 209.4 KB；390/820/1440 无横向滚动、无控制台错误、无字体方块。
- **已知代价**：`-Check` 现在对模板/主题内容敏感，改这些文件后必须重生成页面；不覆盖机器实况与 `profile.local.json` 选择层。
- **未验证**：GitHub Actions 复跑结果（本地等价分支已测）；Owner 对修复后页面的视觉验收。

## DEC-025: 配置总览页从文件清单重构为情境仪表盘

- **日期**：2026-12-12
- **背景**：旧 `config-preview.html` 把仓库文件清单铺成网页，无法回答 Owner 在不打开终端时最关心的状态问题。任务单要求按第一性原理先定 8 个固定问题，再按问题重建信息架构；不允许“数据存在所以展示”。
- **决策**：
  - 固定问题（按频率）：Q1 健康/待处理与退出码；Q2 分组 on/off/skip/ERR 与提示符引擎；Q3 五处 live 链接；Q4 提示符/主题与切换；Q5 键位/别名/命令可搜可复制；Q6 最近变更要点；Q7 改什么改哪个文件；Q8 启动缓存新鲜度与启动耗时。
  - 信息架构固定为 5 段：`#status`（判决 + 需要你处理 + 健康明细）→ `#config`（提示符/分组/链接/缓存）→ `#quick`（一次搜索）→ `#changes` → `#appendix`（文件地图、数据出处、调色板/对比度、重新生成）。首屏必须同时出现判决、动作与四项计数。
  - 生成器拆为三层：`tools/New-ConfigPreview.ps1` 只做入口与参数；`tools/preview/TerminalPreview.psm1` 负责取数与渲染；`tools/preview/preview.template.html` 负责结构与 CSS/JS。旧生成器的 OMP ANSI 转换、调色板读取等能力迁入模块，不丢功能。
  - 所有页面数据在生成期计算：EnvCheck `-Json`、`deps.json`、`groups.json` + `help.json` + `profile.local.json` 经 `Get-ProfilePlan`、5 个 live 链接 `Get-Item`、`profile.generated.ps1` 指纹、`Measure-Startup.ps1`、`CHANGELOG.md`、`git`。拿不到就写“未检测”，不写成事实。
  - 颜色 100% 取自调色板模块；背景/面板/边框/`dim` 由 `text` 与黑色/背景混合推导；`muted` 原值只用于大字/装饰。`-Contrast` 计算并输出 21 组实际使用的组合，全部 ≥ AA（小字 4.5:1，大字/装饰 3:1）。
  - 删除不回答固定问题的旧卡片：工具链、Git Bash 原文/模块表、WezTerm 部署卡、终端尺寸字体对比、Modules/Scripts、`powershell.config.json`、Windows Terminal 通用键位；WezTerm 键位与配色降为附录/速查。
  - `-Check` 采用“稳定投影”语义：只比对 `deps.json` + `groups.json` + `help.json` + 调色板 + 主题清单的规范化 JSON 哈希，不比对机器实况与 gitignore 的 `profile.local.json`，因此干净 CI runner 也能通过；环境变化靠页面生成时间提示重新生成，而不是让 CI 假失败。
  - 新增 `Preview.Tests.ps1`（数据一致、结构/离线/大小、`-Check` 正反例、对比度、速查覆盖）；CI 增加 `-Check` 与 `-Contrast` 步骤。
- **取舍依据**：状态判断优先于文件清单；同一事实只出现一处；搜索结果用固定高度滚动区承载，避免把页面拉成 15k px 的文档站；`-Check` 只守仓库真源，避免跨机器环境差异导致门禁失真；页面主题预览保留终端主题自身的 ANSI 色（这是被预览对象的真实颜色），页面 chrome 仍严格用调色板。
- **验证**：Pester **149/149**、PSScriptAnalyzer clean；`-Contrast` 21/21 达标（最低 3.56:1，为 muted 大字项）；页面 **200 KB**、零外部请求；Playwright 390/820/1440 三档无横向滚动、无控制台错误、无字体方块，筛选交互 64–92 ms（含 Playwright 等待）；无上下文评审 bot 只读页面回答 8 题 **8/8 可答**（约 300 秒），指出的计数重叠、主题文件歧义、启动口径与 `--mono` 缺失均已修复并复核通过。
- **已知代价**：页面是生成时快照，环境变化后需重跑生成器；全量生成约 13 秒（体检 + 11 套主题渲染 + 5 轮启动测量），可用 `-SkipStartup -SkipPrompt` 快速重生成；`-Check` 不覆盖机器实况漂移。
- **未验证**：Owner 对 10 秒判断体感与视觉取舍的最终验收；GitHub Actions 新步骤的实际运行结果。

## DEC-024: 可选现代 CLI 工具链（eza / ripgrep / fd / delta）与监控升级（bottom / nvitop）

- **日期**：2026-12-12
- **背景**：Phase 6B+6C。Owner 要求以「可选依赖 + 平滑降级」接入现代 CLI 与监控工具：未装零报错、不改变默认行为，且授权在本机用 winget 用户级 / uv 工具级安装实测。
- **决策**：
  - `tools/env/deps.json` 新增 6 项：eza（`eza-community.eza`）、ripgrep（`BurntSushi.ripgrep.MSVC`）、fd（`sharkdp.fd`）、delta（`dandavison.delta`）、bottom（`Clement.bottom`）、nvitop（无 wingetId，purpose 写 `uv tool install nvitop`）。全部 `required:false`、`scope:user`、`admin:false`，`detect` 统一为 `command --version`；既有项不动。
  - `tools/profile/groups.json` 新增 `tools.modern-cli`：kind `function`、shells pwsh+bash、load `lazy`、default `true`、requires `[]`，items 为 `ll`/`la`/`lt`（module/export 均为 `TerminalConfig.Profile`）。PowerShell 走函数 stub，Bash 走生成的 `_ERGE_GROUP_tools_modern_cli` 开关。
  - `TerminalConfig.Profile`：新增 `Invoke-ErgeLl/La/Lt` 与分派。有 eza 时分别执行 `--long --all --git --group-directories-first --color=auto`、`--all ...`、`--tree --level=2 ...`；无 eza 时 ll/la 回退 `Get-ChildItem -Force`，lt 回退 `-Recurse -Depth 1`，均不报错。
  - 新增 `Bash/lib/45-tools.sh`：组开启且有 eza 时覆盖 40-aliases.sh 的 ll/la 并定义 lt；无 eza 时保持原静态别名、lt 不定义。fd 可用时用 `${FZF_DEFAULT_COMMAND:-fd --type f --hidden --follow --exclude .git}` 形式导出两个变量，保留用户自定义值；启动路径只用内建 `command -v`。
  - `New-ProfileArtifact.ps1`：PowerShell 产物新增 fd → fzf 段，带运行时 `Get-Command fd` 守卫（生成后卸载 fd 也不残留指向空命令的值）；fd exe 存在时进入指纹。
  - `help.json` 新增 `help.cli`（rg 高频用法、fd、ll/la/lt、delta 参考配置，注明不自动写 `~/.gitconfig`）；`help.monitor` 补 `sysmon`、`vram-watch`、bottom/nvitop 安装命令。组计数 19+13=32 → 20+14=34。
  - 监控：新增纯函数 `Resolve-ErgeMonitorBackend -Kind sysmon|vram-watch -Available`，有 btm/nvitop 时选之，否则 `legacy`。`Invoke-ErgeSysmon` / `Invoke-ErgeVramWatch` 按选择执行 `btm --basic` / `nvitop`，回退分支在顶部打印安装命令；非交互或输入/输出重定向时只提示并返回，不启动 TUI。
  - 测试：新增 `Tools.Tests.ps1`（deps、分组、eza 函数 PATH 桩、监控纯函数）与 `ToolsRuntime.Tests.ps1`（Git Bash 临时 PATH 桩：有/无 eza、组开关、fd 变量、用户自定义值保留），并加入 `Invoke-Tests.ps1`。
- **取舍依据**：全部能力挂在「可选依赖 + 组开关」上，默认行为只在工具存在时改变；Bash 侧用 `command -v` 内建判断避免启动常驻 fork；fd 采用运行时守卫而非纯生成期判断，使安装/卸载都不需要重建产物；监控偏好抽纯函数，测试不启动 TUI；delta 只给文档参考，仓库不写用户 gitconfig；`func.sysmon` / `func.vram-watch` 的 `requires:["nvidia-smi"]` 保持不变，避免改变既有可用性语义。
- **验证**：`Test-GroupManifest` 0 issue（20 + 14 = 34）；`New-ProfileArtifact -Check` 一致；Pester **128/128**、PSScriptAnalyzer clean；Bash 启动 p50 **669.6ms**（基线 670.9ms）。安装后 `Invoke-EnvCheck` 21 项、健康 19、可选未装 1（jq）、退出码仍 1；`Invoke-EnvSetup -WhatIf` 列出新项且退出 0。实测版本 eza 0.23.5 / ripgrep 16.0.0（原有）/ fd 10.5.2 / delta 0.23.0 / bottom 0.15.0 / nvitop 1.7.2；PowerShell 产物与 Git Bash 两侧 ll/la/lt 均走 eza，FZF 两变量均为 fd 命令；`Get-Command btm/nvitop` 命中且纯函数分别选 btm/nvitop；非交互 sysmon/vram-watch 打印提示后返回。实测中发现 `if` 表达式把单元素数组展开成标量、导致路径逐字符传给 eza，已改为显式数组赋值并补回归断言。
- **已知代价**：bottom 安装到 `%LOCALAPPDATA%\Apps\bottom\bin`，已安装的旧终端会话需新开窗口才看得到 btm；nvitop 由 uv 管理，升级走 `uv tool upgrade nvitop`；fd 的 FZF 变量只在未自定义时写入。
- **未验证**：btm / nvitop 的真实 TUI 观感、按键与刷新率由 Owner 手验；delta 的实际 diff 配色需用户自行配置后观察。

## DEC-023: 双提示符引擎：oh-my-posh（默认）与 starship（可选）互斥并存

- **日期**：2026-12-12
- **背景**：Phase 6A。Owner 确认把终端优化拆成两轮串行、先做 6A：保留 `brand.prompt`（oh-my-posh + unicorn）为默认，新增可选 `brand.prompt.starship`，要求纯 ASCII/常见 Unicode、无字体依赖、`command_timeout = 500`，并允许在本机安装 starship 实测（仅 starship，其它工具留 6B）。
- **决策**：
  - `tools/env/deps.json` 新增 `starship`：`required:false`、`scope:user`、`admin:false`、`wingetId:"Starship.Starship"`，`detect` 用 `starship --version`（`(\d+\.\d+\.\d+)`）。
  - `tools/profile/groups.json`：`brand.prompt` 增加 `exclusiveGroup:"prompt"`；新增 `brand.prompt.starship`（kind prompt、shells pwsh+bash、load eager、default false、requires starship、同互斥组、item `starshipTheme` → `Shared/starship.toml`）。`help.json` 新增 `help.prompt`（3 条切换命令），组计数变为 groups=19 / helpGroups=13 / total=32。
  - `Shared/starship.toml`：两行紧凑提示符；`command_timeout=500`；目录截断（`truncation_length=3` + `…/`）、Git 分支/状态、`cmd_duration`（`min_time=500`）、python/node（未检测到时不显示）；字形只用 ASCII + `…` `❯` `❮` `»`，无 Nerd Font 私用区码点。
  - `TerminalConfig.Groups`：`ItemTypes` 增加 `starshipTheme` 并校验 `config` 必填；校验 `exclusiveGroup` 为非空字符串，且同一组恰好一个 `default:true`（0 个或多个都报 conflict）；新增纯函数 `Resolve-ProfileSelectionChange` 计算互斥切换与回退，enable/disable 只调用一次 `New-ProfileLocalSelection`。
  - `TerminalConfig.Profile`：加载器新增 `starshipTheme` stage（运行时兜底写 `STARSHIP_CONFIG` 并 `starship init powershell`，单条 try/catch 隔离）；`erge profile enable|disable` 开启某成员时自动关闭同互斥组其它成员，关闭最后一个成员时回退默认成员，并同时重建 PowerShell 产物与 Bash 产物（`-Target Bash`），提示新开窗口。
  - `New-ProfileArtifact.ps1`：starship 组启用时内嵌 `starship init powershell --print-full-init`（生成期设 `STARSHIP_CONFIG`），产物运行时导出 `STARSHIP_CONFIG`；starship.exe 与 `Shared/starship.toml` 进入指纹。新增 `-BashOutputDir`（测试用，默认仓库 `Bash/lib`）。
  - `Bash/lib/60-prompt.sh` 重构为三段：starship 组开启且可用 → starship（init 输出缓存 `starship-init.bash`，键为 exe mtime + toml mtime，损坏/过期重算）；否则 `brand.prompt` 开启 → 原 omp 路径；否则自绘提示符。
- **取舍依据**：互斥逻辑放在纯函数而非计划器，保证 `erge profile` 与单测共用同一份规则，且不改变既有 `Get-ProfilePlan` 的 requires/disabled 语义；Bash 侧缓存 `--print-full-init` 完整输出，避免每次开窗 fork `starship init`，但 init 尾部自带的 `starship time` 与续行提示符仍会各 fork 一次（短命子进程，非常驻）；默认组不启用 starship，开窗路径无新增分支成本。starship 缺失时计划器沿用既有 `skipped`，不会让整份计划报错。
- **验证**：`Test-GroupManifest` 0 issue（19 + 13 = 32 组）；Pester 103/103、PSScriptAnalyzer clean；`New-ProfileArtifact -Check` 恢复原状后一致；`Invoke-EnvCheck` 15 项、退出码 1，与基线同因（WT 漂移 + jq 可选未装）；Bash 启动 p50 基线重测 700.7ms、改动后 678.8/727.0/699.5ms（同量级噪声）；启用 starship 后 PS 产物含 `STARSHIP_CONFIG`/`New-Module starship`/exe+toml 指纹且无 omp init，05-groups 为 `brand_prompt_starship=1` + `brand_prompt=0`，`erge profile list` 两行 `[off]/[on ]` 正确；`starship prompt` 实测输出含路径截断、`git:feature/test`、`~?`、`py v3.15.3`、`node v24.22.1`、`1s` 耗时，码点检查 PUA=0；disable 唯一成员回退 `brand.prompt`，产物恢复 omp init。
- **未验证**：真实交互窗口中的字体方块、换行与配色由 Owner 手验；「starship 真实缺失」仅由单测覆盖（`requires` 未满足 → skipped），未在本机卸载实测；Bash starship 分支的启动耗时未单独测量（默认组不启用，不触发该路径）。

## DEC-022: 删除 6 个零引用第三方模块（Terminal-Icons / PowerToys.Configure / NerdFonts / DynamicParams / Fonts / Admin）

- **日期**：2026-12-12
- **背景**：`PowerShell/Modules/` 收编自 live 的 6 个第三方模块（`Terminal-Icons` 0.11.0、`Microsoft.PowerToys.Configure` 0.101.2362.0、`NerdFonts` 1.1.1/1.1.2、`DynamicParams` 1.2.4、`Fonts` 1.1.0/1.1.27、`Admin` 1.1.0/1.1.6/1.1.13）长期随仓库分发，但实际配置未使用。部署后 `Documents\PowerShell` 是仓库 `PowerShell/` 的 junction，`Modules/` 在 PSModulePath 上，模块可凭导出命令名自动加载，因此不能只查 `Import-Module`；Owner 已逐项确认删除，并要求删除前按导出面复验。
- **决策**：
  - 整目录删除上述 6 个模块（全部版本子目录），共 38 个跟踪文件、工作区实测 1.22 MB；保留 `PSFzf`、`CompletionPredictor`、`ZoxidePredictor`、`TerminalConfig.Palette`、`TerminalConfig.Groups`、`TerminalConfig.Profile`。
  - 复验口径而非只查 import：按各 psd1 的导出函数/别名（`Get-Font*`、`Install-Font*`、`Test-Admin*`、`IsAdmin*`、`New-DynamicParam*`、`*TerminalIcons*`、`Get-/Install-NerdFont*` 等）加模块名，全仓 grep（配置、工具、文档、CI、README、AGENTS、CHANGELOG，排除模块自身目录）。
  - `Fonts` 的 psm1 声明 `#Requires -Modules Admin` / `Admin, DynamicParams`，故三者必须整组删除；本决策全部删除，依赖自洽。
  - 删除后用现有生成器重建 `config-preview.html`；不改任何 `.ps1` / `.psm1` / `.psd1`、清单、配置、README 正文或 `deps.json`。
- **取舍依据**：0 真实引用（仅 `wezterm.nerdfonts` 与 `TerminalEnv.psm1` 的 `IsAdmin` 哈希键两类已知误报）说明删除不改变运行时行为；这些模块不参与开窗热路径（profile 不导入它们），删除不影响启动耗时；git 历史保留删除前内容，可随时恢复；`Fonts → Admin/DynamicParams` 的 `#Requires` 使部分删除会留下悬挂依赖，整组删除是唯一自洽方案。
- **验证**：删除前/后两轮全仓 grep 均 0 真实引用（只剩两类已知误报）；`Test-GroupManifest` 0 issue（18 + 12 = 30 组）；`New-ProfileArtifact -Check` 一致；Pester 88/88、PSScriptAnalyzer clean；`Invoke-EnvCheck` 删除前后退出码同为 1（WT 设置漂移 + jq 可选未装）；`config-preview.html` 重生成退出 0 且不含已删模块名；`Get-Module -ListAvailable` 对 6 个模块为 0、`PSFzf` 仍为 2.7.12，加载 profile 后 `erge` / `erge list` 正常。
- **未验证**：真实交互窗口的提示符、按键与预测器观感，由 Owner 手验。

## DEC-021: help 组拆到 help.json，erge 支持关键词过滤与分类浏览

- **日期**：2026-12-12
- **背景**：`erge` 帮助虽已由 manifest 渲染，但 11 个 help 组、75 条条目仍挤在 `groups.json`，改帮助要翻整份加载清单；同时 `Show-ErgeHelp` 声明为 `param()`，而 `Invoke-ErgeFunction` 已按 `@rest` 转发，`erge pnpm` 实测直接报「找不到接受自变量 'pnpm' 的位置参数」——关键词过滤从未实现，且现状是报错而非忽略参数。
- **决策**：
  - 新增 `tools/profile/help.json`：整组移出 11 个 help 组，再新增 `help.update`（pnpm/uv/winget/oh-my-posh/git/pwsh EnvCheck 共 7 条），共 12 组；`groups.json` 剩 18 个非 help 组。字段结构保持不变，`profile.local.json` 的启停控制与 `requires` 语义不变。
  - `TerminalConfig.Groups` 新增 `Get-ProfileManifest`：按顺序合并两份 groups 数组，供加载器、生成器、erge 共用；`Test-GroupManifest` 增加可选 `-HelpPath`，逐文件校验 schema，组 id 跨文件唯一，命令级校验仍走同一套规则。
  - `help.update` 是跨分类聚合入口，与 `help.pnpm` 有意重复 `pnpm self-update`；校验器对该组豁免「帮助命令重复」，其余组在同一文件内仍严格查重（跨文件不查重）。
  - `Show-ErgeHelp` 改为接受位置关键词与 `-List`：匹配分组 id/title 与条目 command/desc，不区分大小写，多关键词取 OR；`erge list` 列出已启用分类（id + 标题 + 条目数）；无参输出底部固定提示行。`erge profile ...` 仍由 `Invoke-ErgeFunction` 优先路由，关键词恰好为 profile 时按分组管理走。
  - PowerShell 启动产物指纹加入 help.json，但 help 组不进入产物正文；`New-ConfigPreview.ps1` 继续只读 groups.json（它只渲染键位/别名/函数/主题，help 组本就不参与）。
- **取舍依据**：拆文件的收益是「改帮助不动加载清单」与更好的可读性；代价是多一次文件读取与合并，但只在 `erge`/doctor 路径发生，开窗静态产物路径不读 JSON，启动成本不受影响。命令重复检查按文件作用域而非全局，是为了允许聚合入口复用条目，同时保留「同一分类集内切分错误」的防线。`help.update` 不放 requires——它是纯文本索引，缺工具时仍应能显示升级命令。
- **验证**：`Test-GroupManifest` 0 issue（groups=18 / helpGroups=12 / total=30）；Pester 88/88（新增 11 项：跨文件 id 重复、help.update 豁免、过滤命中/仅 desc/大小写无关/未命中/list/单组输出，以及两个清单文件的严格 JSON 解析）；PSScriptAnalyzer clean；`New-ProfileArtifact -Check` 一致；`erge pnpm`/`update`/`显存`/`zzz`/`list` 与 `erge profile list` 实测符合预期；关闭三组 help 后 erge 与 erge list 均不显示；`Measure-Startup` p50 587.5ms、profile p50 718.1ms、`Get-Module TerminalConfig.*` 为空。
- **已知取舍（Owner 已确认）**：`erge pnpm` 会同时命中 help.update 中的 `pnpm self-update`（desc/命令命中规则内），保留该行为；任务单写「help.json 11 组」为拆分前存量，新增 help.update 后按 12 组验收。
- **复核修正**：拆分时 `groups.json` 末尾残留逗号，`ConvertFrom-Json` 容忍但 node/python 判为非法 JSON。已最小删除，并加 `System.Text.Json.JsonDocument` 严格解析门禁覆盖两份清单。
- **未验证**：真实交互窗口中的配色、折行与提示行观感，待用户开窗确认。

## DEC-020: PowerShell 启动改为编译期静态产物（指纹判断 + 旧路径回退）

- **日期**：2026-12-11
- **背景**：Phase 1 后每次开窗仍要 `Import-Module TerminalConfig.Profile`（约 57ms）、解析 23KB `groups.json` 并跑计划器（约 100ms）、执行 pending 代码与欢迎屏探测。同机 15 轮新旧交替实测：旧 profile p50 **1010.8ms**（bare 228.2ms），profile 贡献约 782ms。
- **决策**：
  - `tools/profile/New-ProfileArtifact.ps1` 增加 `-Target All|Bash|PowerShell` 与 `-CacheDir` / `-ManifestPath` / `-LocalPath`。PowerShell 产物写 `%LOCALAPPDATA%\TerminalConfig\cache\profile.generated.ps1`（不入库），临时文件 + `Move-Item -Force` 原子落盘。
  - 产物只含已启用组，顺序与加载器 stage 一致：键位 → 别名 → oh-my-posh 提示符 → zoxide / 预测器 / PSFzf → 函数 stub → 欢迎屏。函数组生成轻量 stub，首次调用才 `Import-Module -Global`。
  - oh-my-posh 与 zoxide 的 init 输出在**生成期**捕获并内嵌（omp 的 `POSH_SESSION_ID` 改为运行时 `[guid]::NewGuid()`）；开窗不再 spawn 这两个进程。工具升级通过指纹中的 exe / init 脚本 mtime+size 自动失效，不在开窗时执行 `--version`。
  - 指纹头 = 仓库路径 + 每个输入文件的 mtime(Ticks)+size（生成时缺失写 `missing`）+ 工具版本（仅诊断）。profile 只读到 `# code` 终止行为止，逐条 `Get-Item` 比对；判断逻辑独立成 `tools/profile/Test-ProfileArtifactFresh.ps1`，profile 与单测共用同一份。
  - 硬件标签生成期探测一次，写同目录 `hardware.txt`（与 Bash 侧同机制），产物运行时只读缓存。
  - 失败降级：缺失 / 过期 → 子进程重建后重试；加载抛异常 → 删除产物（下次强制重建）+ 写 `profile.fallback-notice` 只提示一次 + 落回旧路径。**旧实现原样保留**，本阶段不删。
  - `erge profile enable|disable` 只写 `profile.local.json` 并重建 `%LOCALAPPDATA%` 产物，另给一行「Bash 侧运行 `pwsh -NoProfile -File tools\Deploy.ps1` 同步」提示；不改仓库文件。
- **取舍依据**：内嵌 init 输出而非每次 spawn——omp spawn 约 113ms、zoxide 约 27ms，属纯重复成本，生成期捕获即可；失效判断用文件 mtime（`Get-Item`，零子进程）而不是版本探测，满足「开窗路径禁止探测工具版本」。保留旧路径——本阶段要求零回归且可回退，删除与否留待验收后决定。欢迎屏渲染代码在生成器里复制了一份——静态路径不能 Import-Module，模块仍作为回退实现，两处输出由 `Snapshot-Env` 的 `ui.logoLines` / `welcomeRendered` 与真机观察对齐。
- **验证**：同机 15 轮新旧交替：旧 p50 1010.8ms → 新 p50 **755.0ms**（-25.3%），profile 贡献 782.6 → 526.8ms（-32.7%）；冷缓存首轮 2149.9ms（一次性重建），15 轮 p50 860.5ms。`Snapshot-Env` 比对仅 4 条差异（`TerminalConfig.Groups` / `TerminalConfig.Profile` 两个模块的 name+version），键位 / 别名 / 全局函数 / 预测子系统 / OnIdle 订阅 / UI 全一致。`Get-Module` 不再出现 `TerminalConfig.*`。删产物、写坏产物、加载抛异常三种情况均可自愈或回退。Pester 77/77（新增 9 项）、PSScriptAnalyzer clean、`New-ProfileArtifact -Check` 一致，Bash 侧 `Measure-Startup` p50 729–735ms 无回归。
- **未达目标与已知代价**：本阶段 320–420ms 未达成。剩余成本均与行为绑定：PSReadLine 导入约 168ms（键位与预测的前提）、oh-my-posh init 脚本执行约 160ms（提示符前提）、ZoxidePredictor 构造 `zoxide query -l` 约 132ms（预测器前提）、zoxide init 约 20ms、CompletionPredictor 约 15ms、欢迎屏约 35ms。按停止条件停下报告，未用「推迟预测器 / 推迟提示符」等方式硬凑。冷启动首轮多付约 1.4s 重建；新机首次开窗同样一次性生成。
- **未验证**：真实交互窗口的首次开窗观感、Ctrl+t / Ctrl+r 首次按键、预测候选渲染（非交互环境无法复现），待用户开窗确认。

## DEC-019: Bash 启动加速：共享缓存层 + hook 级 PWD 缓存 + init 输出缓存

- **日期**：2026-12-11
- **背景**：Phase 1（用户批准的 6 阶段优化计划）只做 Git Bash 侧。同机同法复测基线：`bash --login -i` p50 = 1515.2ms；模块分解 30-welcome 568–664ms（`nvidia-smi`/`awk`/`sed`/`reg` 十余个子进程）、60-prompt 187–224ms（每次启动跑 `oh-my-posh init`）、50-zoxide 117–169ms；每次回车 `__zoxide_hook` 调一次 `cygpath`，实测约 64ms。另确认 zoxide 0.11.0 的 init 已自行修复 0.10.0 的 MSYS 引号 bug；oh-my-posh 33.4.2 的 init 用数组追加 `_omp_hook`，**不会覆盖** `__zoxide_hook`。
- **决策**：
  - 新增 `Bash/lib/01-cache.sh`：缓存根 `%LOCALAPPDATA%\TerminalConfig\cache`（与 Phase 2 PowerShell 侧共用约定），懒解析、整个 shell 最多一次 `cygpath`，失败回退 `$HOME/.cache/terminalconfig`；写入用临时文件 + `mv` 原子落盘。
  - 30-welcome 硬件行按主机名缓存 `hardware-<COMPUTERNAME>.txt`，命中时 0 子进程，新增 `_erge_refresh_hardware` 清缓存；20-fortune 用 `printf -v '%(%Y.%m.%d)T' -1`；10-logo 改为 `$COLUMNS` 优先 + `shopt -s checkwinsize`，仅空/0 时降级 `stty size`，并用 `read` 内建解析。
  - 50-zoxide / 60-prompt 补上分组守卫，变量名与生成器一致（`_ERGE_GROUP_integration_zoxide` / `_ERGE_GROUP_brand_prompt`）。
  - zoxide / oh-my-posh 的 init 输出按「exe 路径 + exe mtime + 缓存格式版本」缓存；omp 的 `POSH_SESSION_ID` 在缓存里存占位符，每个 shell 用 `$RANDOM` 生成新 ID；缓存缺失、损坏、过期逐级回退到原 `eval "$(...)"` 写法，并有「hook 未定义则重跑 init」兜底。
  - 重写 `__zoxide_hook`：上游用 `pwd_tmp="$(__zoxide_pwd)"`，命令替换在子 shell 里执行，函数内写的缓存无法跨调用保留；改为在当前 shell 直接比较 `$PWD`，未变时 0 外部进程，真正 `cd` 后才调一次 `cygpath`。
- **取舍依据**：缓存放 `%LOCALAPPDATA%` 而不是仓库——不入库、不污染 git，且能与 PowerShell 侧共用同一根；omp 会话 ID 每 shell 重新生成而不是全局复用——复用会让多个 shell 写同一个 session cache，`prompt_count` 与缓存状态互相污染；只改 `__zoxide_pwd` 不足以消除回车 fork——必须把缓存变量留在父 shell（故重写 hook），这是本次唯一与上游实现分叉的点，逻辑逐行对齐上游。
- **验证**：warm p50 1515.2 → 711.1ms（-53.1%）；缓存为空时首轮 1732.5ms（一次性探测 + 写缓存）；30-welcome ~120ms、60-prompt ~80ms、20-fortune 去掉 `date`；回车 zoxide hook 64ms → 约 0.12ms（首次 `cd` 后）；`z` 跳转 / `zi` 函数 / TAB 补全 / hook 记录 / omp 提示符 / 硬件行均实测正常；故意写坏两个 init 缓存可自动回退并自愈；临时 disable `integration.zoxide` + `brand.prompt` 后 `z` 与 omp 均消失，恢复 `profile.local.json` 后 `git status` 干净；Pester 68/68、PSScriptAnalyzer clean。
- **已知代价**：首次启动需生成缓存（约 +200ms，一次性）；硬件标签缓存无 TTL，换 CPU/GPU 后需执行 `_erge_refresh_hardware`；zoxide / oh-my-posh 升级后首次启动会重写缓存；启动期 `clear` 仍是外部进程（本次未改）；仓库原有的 `__zoxide_pwd` 覆盖已不再是修上游 bug 所必需，保留仅为缓存层，是否删除待用户拍板。
- **未验证**：真实交互窗口的提示符观感、回车体感与 omp segment 渲染（非交互环境无法复现），待用户验证。

## DEC-018: 分组化落地为三模块 + 生成产物，接受启动 +129ms 的已知代价

- **日期**：2026-12-02
- **背景**：Phase 2a–2e 一次性落地。设计文档写于实现之前，其中「失败隔离」只写了 try/catch，没写作用域，导致实现期连续踩坑（详见下方「实现期教训」）。另：启动 p50 从 813ms 升到 942ms（同机同法 15 轮），超出设计中「不劣于基线 +10ms」的自定预算。
- **决策**：
  - 代码落点 `PowerShell/Modules/` 三模块：`TerminalConfig.Palette`（色源）、`TerminalConfig.Groups`（清单校验 + 纯函数计划器）、`TerminalConfig.Profile`（加载器与实现）。`Microsoft.PowerShell_profile.ps1` 瘦身为薄转发层，`erge-tools.ps1` 删除。
  - Bash 侧 `00-colors.sh`、`05-groups.sh` 由 `tools/profile/New-ProfileArtifact.ps1` 生成，Deploy 时重生成，CI 比对防漂移（DEC-016）。
  - 分组清单 29 组（6 键位 / 1 别名 / 4 函数 / 2 品牌 / 2 欢迎屏 / 3 集成 / 11 帮助），75 条帮助条目，`erge` 帮助文本改由清单渲染。
  - **启动 +129ms 作为已知代价接受**，不阻塞本次交付；后续单开「启动优化」任务用 profiler 逐行定位。
- **验证**：Pester 51/51；PSScriptAnalyzer clean；`Test-GroupManifest` 0 issue；`New-ProfileArtifact -Check` 生成物与真源一致；快照比对与基线差异 = 5 条函数改名 + 3 条新增模块 + jq 探测项，无行为项差异；`erge profile` 的 list/disable/enable/doctor/diff 实测可用（含未知 id、缺依赖给 winget 命令）；Bash 侧 `_erge_logo` 在组关闭时输出为空、开启时正常。
- **未验证**：真实交互窗口的按键手感与预测渲染（快照恒为 `None`，环境限制）；Bash 登录窗口的实际观感；WezTerm 侧未纳入（本机未安装）。
- **已知代价**：启动 +129ms（分解：pending 11ms、计划 4.3ms、模块导入 11ms，其余约 100ms 在加载器路径本身，未进一步定位）；组名与函数名变化（`Show-ErgeAiaLogo`→`Write-ErgeLogo` 等 5 处），用户若在别处引用旧名需改。

### 实现期教训（写入设计文档第 6 节，避免复发）

PowerShell 模块里做「全局生效」有三条硬约束，任一违反都是**不报错、只是不生效**：

1. 模块内 `function global:x` 会绑在模块会话状态上，用户会话看不到；
2. `Import-Module` 不加 `-Global`，只有加载器自己能看见该模块；
3. 唯一可靠做法是把代码**作为字符串带回 profile（全局作用域）再执行**，而不是在模块里挂全局函数转调。

另有两条环境陷阱：`Set-PSReadLineOption -EditMode` 会把已设键位重置为默认；`Set-StrictMode` 会传染进 dot-source 的脚本，把 profile 自身写法判成错误。

## DEC-017: 用户选择层 = gitignore 的 `profile.local.json`（纯数据）+ `erge profile` 命令

- **日期**：2026-12-02
- **背景**：分组化后「我要哪几组」需要一个持久化位置。候选三选：gitignore 的 `*.local.psd1`（PowerShell 原生）、生成只读 `effective.json`、纯数据 `profile.local.json`。
- **决策**：选 `profile.local.json`，gitignore，纯数据，由 `erge profile` 子命令增删并做 `requires` 冲突体检。
- **取舍依据**：`.psd1` 被架构性排除——它是代码，bash 读它必须启 `pwsh`（本机实测 p50 221.8ms/次，占 bash 启动 1233.8ms 的 18%），且 gitignored 的可执行文件构成执行面。`effective.json`（只读产出）与用户选择合成一个文件后，无法区分「我选了但工具没装」与「我没选」，不可解释；拆成「意图（profile.local.json）+ 运行期解析（结果）」才可诊断。条件逻辑不进用户层，进 manifest 的 `requires`，由解析器读 `tools/env/deps.json` 的检测结果自动判定，用户不写 if。
- **验证**：Phase 1 交付设计，Phase 2 落地后用 `tests/snapshots` 验证「禁用某组 → diff 恰好等于该组条目」。**未验证**：手改 JSON 出错时的提示质量。
- **已知代价**：用户不能写任意 PowerShell 逻辑；少一次「顺手改一下」的自由。

## DEC-016: Bash 与 PowerShell 共用分组清单采用「Deploy 时生成 `Bash/lib/00-groups.sh`」，jq 仅作开发/CI 依赖

- **日期**：2026-12-02
- **背景**：分组清单必须两侧共用一份真源。bash 读 JSON 只有三条路：调 `jq`、调 `pwsh`（实测 p50 221.8ms/次，不可接受）、自写 sed/awk 解析（脆弱）。
- **决策**：`tools/Deploy.ps1` 由 `groups.json` + `profile.local.json` 生成 `Bash/lib/00-groups.sh`，bash 运行时零外部依赖；`jq` 装为开发/CI 工具（winget `jqlang.jq`，实测可搜到 1.8.2），在 `deps.json` 中以 `scope: dev`、`required: false` 登记，不进 `Bootstrap.ps1` 必装清单。生成物漂移由两道闸消除：每次 Deploy 重新生成；CI 重新生成后与已提交文件比对，不一致即失败。
- **取舍依据**：运行时现读（jq）的唯一优势是零滞后，但代价是把依赖放在 bash 冷启动路径上——新机上 `.bashrc` 先于任何安装执行，缺 jq 时分组会静默不加载，属最坏失败形态（不报错、只是少东西）。生成物方案的唯一弱点是漂移，而漂移可用两道闸消掉；冷启动安全无法用闸补救。
- **验证**：Phase 2 落地后验证「改 groups.json → Deploy → bash 分组生效」与「CI 检测生成物过期」。**未验证**：非 pwsh 环境（无 Deploy）下手改 groups.json 的行为。
- **已知代价**：多一个生成物与一次生成滞后；生成物需入库（否则新机 bash 无分组）。

## DEC-015: 配色抽成调色板模块，作为 PowerShell 与 Bash 两侧唯一色源

- **日期**：2026-12-02
- **背景**：`erge-tools.ps1` 第 3 行自述依赖 profile 的 `$neonPink` 等 script scope 变量，拆进模块后模块作用域读不到，症状是「不报错、只是没颜色」；Bash 侧 `Bash/lib/00-colors.sh` 另有一套同名色值，两侧各自演化会让品牌主题分裂。
- **决策**：新增调色板模块（`Get-ErgePalette` 返回语义名 → ANSI 码的数据对象），语义名取 `brand`/`accent`/`warn`/`ok`/`muted` 一类；`groups.json` 与帮助文本只写语义名，不写色值；Bash 侧 `00-colors.sh` 改为 Deploy 时由同一调色板生成（与 DEC-016 同一生成机制，不另建生成器）。
- **取舍依据**：抽模块 vs 全部改参数注入——抽模块改动面小、可测试、可扩展配色板（用户明确要这个扩展性）；参数注入耦合最低但每个函数都要加参数、且 bash 侧无法共享。色值单源 vs 两侧各自维护——单源才能保证「品牌主题」这一个概念只有一处定义。
- **验证**：契约测试断言「每个语义名都有值且 ANSI 格式合法」；等价性用 `tests/snapshots` 的 `ui.logoLines` 与首屏文本不变判定。**未验证**：配色板扩展到亮色主题时的取值策略。
- **已知代价**：`erge-tools.ps1` 内所有 `Write-Host ($neonPink + ...)` 需逐处改为取值调用；生成 `00-colors.sh` 使 Bash 侧颜色不再可直接手改（须改调色板后重新 Deploy）。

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
