---
title: Project Progress
type: project-progress
project: TerminalConfig
updated: 2026-12-02
description: >
  项目开发进度实时记录：阶段、分支、代码状态、最近进展。每次会话更新。
  AI 在本文件新增进展或修改当前状态后，必须同步更新 frontmatter 的 updated 字段为当日日期（YYYY-MM-DD）。
---

# Project Progress

> 记录当前任务状态、分支和最近进展。每次会话更新。
> 新进展插在「当前状态」之后、旧「最后更新」之前。

---

## 当前状态

- **当前分支**：main（跟踪 origin/main）
- **阶段**：配置分组化 Phase 0（环境快照与等价比对基线）已完成，等待用户确认后进入 Phase 1 设计；分组化的目标与判据见 `tests/snapshots/README.md`
- **代码**：PowerShell/ 含生效主配置 + erge-tools.ps1 懒加载工具函数 + erge-cyberpunk.omp.json 自定义主题 + themes/ 11 套备选（当前生效 unicorn）+ 收编自 live 的 Modules/（含 vendored CompletionPredictor 0.1.1 与自建 ZoxidePredictor）、Scripts/、powershell.config.json；Bash/ 为 `.bashrc` 入口 + lib/ 七个模块（00-colors…60-prompt）；Wezterm/ 为 config/ + events/ 定制层（基座在 upstream clone）；tools/ 含 Deploy.ps1、Bootstrap.ps1、New-ConfigPreview.ps1、Invoke-EnvCheck.ps1、Invoke-EnvSetup.ps1 与 env/（deps.json + 两个模块 + 单测）；`.github/workflows/ci.yml` 为 CI
- **工具链**：PowerShell 7+ / oh-my-posh / zoxide / PSFzf + fzf / bat / nvidia-smi（均运行时依赖，未锁定版本）
- **最后更新**：2026-12-02 配置分组化 Phase 0：环境快照与等价比对装置
  - 新增 `tools/Snapshot-Env.ps1`（采集有效状态 → 键序固定 JSON）、`tools/snapshot-env.sh`（Git Bash 侧采集器，输出 TSV 由前者组装）、`tools/Compare-EnvSnapshot.ps1`（压平点路径比对，默认忽略 `startup` 采样段，退出码 0/1/2）
  - 基线落 `tests/snapshots/`：`pwsh-bare.json`、`pwsh-profile.json`、`diff-bare-vs-profile.txt` 与 `README.md`（判据、盲区、基线数字、使用频次、三处待拍板）
  - 实测：同变体连续两次采集 `removed=0 added=0 changed=0`，可复现性成立；profile 贡献 = 5 个键位改写（Tab/Ctrl+d/Ctrl+w/UpArrow/DownArrow）、+15 个函数、+2 个别名（z/zi，cat→bat）、模块 3→5、预测子系统 1→3、`PowerShell.OnIdle` 订阅（PSFzf 懒加载）
  - 启动耗时（10 轮独立子进程，p50）：裸 pwsh 259.7ms、加载 profile 1169.3ms（+910ms）、`bash --login -i` 1311.1ms
  - 采集期垫片（已写入快照 `capture.shim`）：`Set-PSReadLineOption` 失败时去掉 `-PredictionSource` 重试、`Clear-Host` 置空——否则管道宿主下 profile 会在预测/清屏处终止，后半段配置整体截断
  - 发现：profile 不是失败软着陆的，一条环境相关终止错误即截断其后全部配置；本次以垫片绕过，未改生效配置
  - 使用频次（`ConsoleHost_history.txt` 144 行 + `~/.bash_history` 500 行）：UV 7/1、导航 23、pnpm-npm 21、系统检查 13(+10)，其余 6 组 0 命中；样本属装环境期，判为「未判定」而非该死，故默认全开、剪枝留待真实样本
  - 未验证：真实窗口的 `PredictionSource=HistoryAndPlugin` 与按键手感（快照恒为 `None`，已标注）；WezTerm 侧未纳入基线（本机未安装 wezterm、无 `~/.config/wezterm`）；PSFzf 的 `Ctrl+t`/`Ctrl+r` 未采集（OnIdle 在非交互宿主不触发）
- **最后更新**：2026-11-30 专用 ZoxidePredictor：z / z+空格 自动出候选（DEC-014）
  - 新增 `PowerShell/Modules/ZoxidePredictor/`（C# 源码 + DLL），实现 `ICommandPredictor`；预测调用只读内存缓存，2 秒定时按 `db.zo` 修改时间刷新，`zoxide.exe` 按 PATH → WinGet Links → Packages 定位
  - profile 交互式宿主内加载并注册，与 CompletionPredictor 并存；后者负责 `z a` 等带参场景，前者补齐 `z` / `z ` 
  - 实测：`z` → AIVault/ErgeMD/Avalon，`z a` → AIVault/Avalon，`z e` → ErgeMD，`z x` → 空；加载 profile 后子系统实现 `Completion,Zoxide`；语法零错误
  - 未验证：真实窗口的灰色候选渲染、Tab 切换与响应延迟；等待用户验证
- **最后更新**：2026-11-30 输入即提示：CompletionPredictor + HistoryAndPlugin（DEC-013）
  - 仓库内置 PowerShell 官方 `CompletionPredictor` 0.1.1（psd1 + DLL，约 51KB）；profile 交互式宿主下显式按路径导入，`PredictionSource` 由 `History` 改为 `HistoryAndPlugin`
  - 效果：输入 `z ` / `zi ` 时自动出现候选灰色提示（按 → 接受），Tab 的 MenuComplete 保留；预测合并历史与命令补全
  - 实测：PS 7.6 / PSReadLine 2.4.5 导入成功；加载 profile 后模块版本 0.1.1；语法解析零错误
  - 未验证：真实窗口的预测渲染与 → 接受、是否需要 ListView；等待用户验证
- **最后更新**：2026-11-30 PowerShell 侧 z / zi 增加 TAB 补全（DEC-012）
  - `Microsoft.PowerShell_profile.ps1` 在 zoxide 初始化后注册 `Register-ArgumentCompleter`，按当前词从共享目录库补全；含空格路径自动加单引号，与 Bash 侧同口径
  - 修正补全器签名：命令级为 `$wordToComplete, $commandAst, $cursorPosition` 三参数，五参数仅用于参数补全
  - 实测：`z AIV` / `zi AIV` 返回 `D:\Workspace\Code\AIVault`；末段含空格目录返回带引号路径（探针已清理）；数据库当前 3 条（AIVault / ErgeMD / Avalon），目录记录钩子已在工作
  - 未验证：真实交互窗口的 Tab 手感、循环与菜单补全；等待用户验证
- **最后更新**：2026-11-30 环境管理阶段 4：CI 加深（DEC-011）
  - CI 新增入口 dry-run 冒烟：`Invoke-EnvSetup.ps1 -Yes -WhatIf` 断言退出码 0、WhatIf 段正常收尾、未新增 `setup-*.jsonl` 日志；不执行 winget
  - CI 新增脚本语法解析：覆盖 `tools/**` 与 `PowerShell/` 根目录 12 个自维护脚本，不含 vendored `PowerShell/Modules/`
  - `Invoke-EnvSetup.ps1` 向 `Invoke-TerminalEnvPlan` 显式转发 `-WhatIf`，dry-run 保证不再依赖偏好变量穿透
  - 实测：本地语法解析 12/12、入口 dry-run 退出 0 且零日志、Pester 36/36、PSScriptAnalyzer 零告警
  - 未验证：干净 runner 上真正有待办项时的 WhatIf 分支；等待用户查看 CI 结果
- **最后更新**：2026-11-30 环境管理阶段 3：CI 与干净环境验证（DEC-010）
  - 新增 `.github/workflows/ci.yml`：`windows-latest` 上运行 Pester + PSScriptAnalyzer，并做只读冒烟——`Invoke-EnvCheck.ps1 -Json` 输出必须是合法 JSON、项数与清单一致、`exitCode` 与进程退出码自洽、可自动安装项不判为人工、未创建 live 链接；不执行 winget 安装
  - 修复干净环境才会暴露的计划缺陷：`Test-Verification` 对检测已失败的项不再执行功能自检，避免 `Missing` 被覆盖成 `Misconfigured` 而使 oh-my-posh / zoxide 在计划里退化为 `Manual`；补 1 项单测（36 项）
  - README 新增「持续集成（CI）」与「干净环境验证清单（Windows Sandbox / 新机）」，后者覆盖 Bootstrap 提权、字体、交互与 OneDrive 重定向
  - 实测：本地 Pester 36/36、PSScriptAnalyzer 零告警、本机体检 13/13 `Ok` 且退出码 0
  - CI 首跑：单测通过；只读冒烟断言全部走完（干净 runner 退出码 1，9 项必装待处理），但步骤继承了子进程的 `$LASTEXITCODE=1` 被标红，已在冒烟末尾显式 `exit 0`，待复跑确认
  - 未验证：真实 winget 安装、字体安装后的会话刷新、非管理员 admin 项、Windows Sandbox 新机全流程
  - 用户验证：2026-11-30 确认 GitHub Actions 全绿（单测、PSScriptAnalyzer 与只读冒烟均通过）
- **最后更新**：2026-11-30 环境管理阶段 2：清单驱动的执行 / 修复（DEC-009）
  - 新增 `tools/env/TerminalEnv.Apply.psm1`：动作分发（Install/Upgrade/Repair/Configure/Skip/Manual）、winget 静默安装与升级（超时 + 重试 + 输出捕获）、`deploy` 链接修复去重、WT 设置写入、JSONL 日志、`ShouldProcess`/`-WhatIf`
  - 新增 `tools/Invoke-EnvSetup.ps1`：检测后列出清单（含可选项，默认全选），支持编号/区间切换与 `a`/`n`/`q`，`-Yes`/`-Only`/`-WhatIf`；执行后复检并输出前/后对照；退出码 0/1/2/3
  - `tools/Bootstrap.ps1` 改为非交互清单驱动入口：删除重复依赖列表，缺 pwsh 7 时先装并自动以 pwsh 重跑，复检后输出需人工项
  - 单测扩到 35 项（新增 winget 参数、选择解析、WT 三种写入分支、Manual/WhatIf、Deploy 去重、日志），PSScriptAnalyzer 对两个模块与三个入口零告警
  - 实测：本机 13/13 Ok、退出码 0；`Invoke-EnvSetup.ps1 -WhatIf` 与 `Bootstrap.ps1` 在健康机均 no-op、退出码 0
  - 未验证：真实 winget 安装/升级、卸载可选 bat 后重装、非管理员 admin 项、干净 Windows Sandbox/VM 与 CI
  - 用户验证：2026-11-30 确认交互清单的列出、勾选与执行无问题，同意提交推送
- **最后更新**：2026-11-30 环境管理阶段 1：声明式清单 + 只读检测/计划（DEC-008）
  - 新增 `tools/env/deps.json`：13 项依赖/配置，每项含一句话用途、必需/可选、scope、admin、wingetId、detect、verify、repair
  - 新增 `tools/env/TerminalEnv.psm1`：命令/版本、字体、模块、链接、WT 设置检测；`ConvertTo-TerminalEnvPlan` 动作映射（Install/Upgrade/Repair/Configure/Skip/Manual）；退出码 0/1/2/3
  - 新增只读入口 `tools/Invoke-EnvCheck.ps1`（表格 + `-Json`），检测前按注册表刷新会话 PATH，不安装、不写宿主文件
  - 新增 `tools/env/tests/`：Pester 单测 20 项 + `Invoke-Tests.ps1`（`-Install` / `-Lint`）；开发依赖落在 `%LOCALAPPDATA%\TerminalConfig\devmodules`，已把误装进 `PowerShell/Modules` 的 Pester/PSScriptAnalyzer 移出，仓库无污染
  - 实测：本机 13/13 Ok、退出码 0；陈旧 PATH 场景能复现误判并在刷新后恢复；Pester 20/20；PSScriptAnalyzer 零告警
  - 未验证：干净 Windows Sandbox/VM、非管理员且 OneDrive 重定向账户、CI；apply/repair 未实现
  - 用户验证：2026-11-30 确认体检输出、用途说明与退出码符合预期，同意进入阶段 2（执行/修复）
- **最后更新**：2026-11-30 配置去机器化 + 新增一键引导（DEC-007）
  - 动机：用户指出新机是临时设备、之后要换回，硬件信息写进仓库会逼着每次改文件，且其他 Windows 用户复用同一仓库时同样失效
  - 欢迎屏硬件行改为启动时探测：PowerShell `Get-MachineHardwareLabel`（注册表 CPU + 显示适配器类键，独显优先/显存最大者）；Git Bash `_erge_hardware`（`/proc/cpuinfo` + `nvidia-smi`，缺失回退 `reg.exe`）
  - 其余写死项清理：`erge-tools.ps1` 的 `go` 硬件/驱动行改实测（`nvidia-smi` driver_version / CUDA Version，本机实测 591.86 / CUDA 13.1）；`Bash/lib/40-aliases.sh` 的 bsk 路径改 `$HOME/.local/bin`；`Bash/.bashrc` 注释去掉旧用户名；`tools/New-ConfigPreview.ps1` 的 WezTerm 运行态路径改 `%USERPROFILE%`（产物未重生成）
  - 新增 `tools/Bootstrap.ps1`：新机 / 新账户一键引导（pwsh 7 检查 → oh-my-posh/zoxide/bat/fzf/Nerd Font 按需安装 → `Deploy.ps1` → WT `defaultProfile` 改 PowerShell 7、`defaults.font.face` 改 JetBrainsMono NF）；含注释的 `settings.json` 跳过改写并提示；文件存 UTF-8 BOM，保证无 pwsh 时用 Windows PowerShell 5.1 也能跑
  - `Deploy.ps1` 与 `New-ConfigPreview.ps1` 的文档目录由 `%USERPROFILE%\Documents` 改为 `[Environment]::GetFolderPath('MyDocuments')`，适配 OneDrive 重定向的其他用户
  - 验证：硬件标签实测 `i7-12700H + RTX 3060 Laptop (6GB)`，两终端一致；`Bootstrap.ps1` 幂等实跑退出码 0（依赖全跳过、链接已存在、WT 判定已符合）；探测函数改用 `-ErrorAction Ignore`，不再往 `$Error` 塞注册表访问噪音
  - 未验证：换回旧机后的探测结果；另一 Windows 账户首次运行 Bootstrap 的 winget / 字体提权行为
- **最后更新**：2026-11-30 新机（Administrator / i7-12700H + RTX 3060 Laptop）按仓库基线完整部署
  - 环境实测：Win11 专业版；pwsh 7.6.10（MSIX LTS）；Git 2.56.1 + Git Bash；Windows Terminal 1.25.3131.0；winget 1.29.380；nvidia-smi 存在。原为全新配置：四类 live 链接与 oh-my-posh/zoxide/bat/Nerd Font/fzf 全部缺失
  - 安装（用户选型：只配 PowerShell + Git Bash；winget 自动装）：oh-my-posh 33.4.1、zoxide 0.10.0、bat 0.26.1、JetBrainsMono NF 3.3.0、fzf（PSFzf 2.x 运行必需，原依赖清单遗漏）。oh-my-posh 首装 installer 下载 `0x80072efd` 中断，重试成功
  - `tools/Deploy.ps1` 实跑退出码 0：`Documents\PowerShell` = Junction → 仓库 `PowerShell/`；`~/.bashrc`、`~/.bash_profile` = SymbolicLink → `Bash/`（管理员会话下未降级为 loader）；WezTerm 段按需跳过
  - WT `settings.json` 最小两处补丁（决策见 DEC-006）：`defaultProfile` 由 Windows PowerShell 5.1 改为 PowerShell 7；`profiles.defaults.font.face = JetBrainsMono NF`
  - PowerShell profile 与 `Bash/lib/30-welcome.sh` 的欢迎屏硬件行统一改为 `i7-12700H + RTX 3060 Laptop (6GB)`
  - 验证：profile 经 junction 加载，仅 2 条重定向环境预期报错（无 VT 预测、CursorPosition 句柄无效）；`cat`→`bat`；PSFzf 2.7.12 经 junction 导入成功；Git Bash 登录 shell logo/黄历正常，`PROMPT_COMMAND=(_omp_hook __zoxide_hook)`、`z` 为函数、zoxide/oh-my-posh 可解析
  - 未验证：真实交互窗口的提示符渲染、Ctrl+t/Ctrl+r、PSReadLine 预测与光标定位，待用户开窗确认；提交记录见 git 历史
- **最后更新**：2026-11-18 推送约定改为「本地 review 无误即直接推送」（用户拍板）
  - 由「本地 commit 并经 review 后直接 push」明确为「不需每次停下等用户授权」；例外才暂停：review 未通过、存在未决项、涉及历史改写或强推
  - 契约同步：AGENTS.md Conventions 推送行，留痕 `docs/.ai/agents-changelog.md`
- **最后更新**：2026-11-18 终端无法启动排查（BUG-001，仓库配置零改动）
  - 现象：WT 默认 profile `pwsh.exe -NoLogo` 报 `0x80070002 系统找不到指定的文件`，终端空白
  - 根因：非配置问题。今日 13:37 winget 卸载 7.6.10 后，13:38 装 7.7.0 的 MSIX 在 Stage 完成后（14:05，耗时 26.7 分钟）**未执行 Register**，形成「旧版已删、新版未注册」空窗；重跑 winget 复现 `0x80072EFE`，系代理 `127.0.0.1:7890` 出网偶发 SSL 中断
  - 处置：手动 curl 下载 msixbundle（369MB）→ SHA256 与 winget 清单逐字核对 → `Add-AppxPackage` 本地注册。pwsh 7.7.0 恢复，包状态 `Ok`，winget 正常识别
  - 实测：三处链接全完好（`Documents\PowerShell` junction → 仓库、`~/.bashrc` 与 `~/.bash_profile` 符号链接 → Bash/、`~/.config/wezterm/{config,events}` → Wezterm/）；pwsh 启动后 logo、unicorn 提示符（git 分支/路径/时间）、oh-my-posh/zoxide/fzf 均正常
  - 未验证：真实交互式窗口的 PSReadLine 预测与光标定位待用户开窗确认；`bat` 未安装（profile 有 `Get-Command` 保护），经查 winget 历史从未装过，与本次故障无关
- **最后更新**：2026-11-18 补装 bat 0.26.1（可选依赖，补齐 README/AGENTS 已声明的工具链）
  - 背景：BUG-001 排查时发现 `bat` 从未安装，profile:53-55 的 `cat`→`bat` 别名长期未生效（有 `Get-Command` 保护故不报错）
  - 处置：`winget install --id sharkdp.bat --exact` 安装 0.26.1（portable zip，含 VCRedist 依赖）。首次因代理 `127.0.0.1:7890` 断连报 `0x80072efd`，重试一次成功；复跑 `winget install` 返回「找不到可用的升级」= 幂等确认
  - 实测：`bat --version` = 0.26.1 (979ba22)，路径 `%LOCALAPPDATA%\Microsoft\WinGet\Links\bat.exe`，`winget list` 正常识别；pwsh 内 `Get-Alias cat` → `bat`；`bat --plain --color=never` 读 `powershell.config.json` 退出码 0
  - 契约同步：AGENTS.md Toolchain 的 bat 行由「未锁定」改为「0.26.1（`bat --version` 实测）」，留痕 `docs/.ai/agents-changelog.md`
- **最后更新**：2026-10-03 Git Bash 侧 zoxide TAB 补全（用户选型：自写 DB 补全）
  - 调研：官方 `zoxide init bash` 不生成补全；上游 `contrib/completions/zoxide.bash`（v0.10.0，MIT）只补 `zoxide` 命令本身、对 `z` 别名无 DB 补全（均实测）
  - 决策（用户拍板）：不引入第三方补全文件，自写 10 行 `_zoxide_complete_z`（`zoxide query -l` 按前缀 + 行读取防空格分词），`complete -F` 注册到 `z`/`zi`
  - 落点：`Bash/lib/50-zoxide.sh:13-24`
  - 验证：`bash --login -i` 全链路——`complete -p z/zi` 注册成功、`z Ter<TAB>` → `D:\Workspace\Code\TerminalConfig`、空前缀 Top N 命中 24 条、exit 0
- **最后更新**：2026-10-03 收编 Git Bash 登录 shell 入口 `.bash_profile`（R1 缺口修复）
  - 背景：调研 zoxide 时发现 `~/.bash_profile`（112B，内容仅 source ~/.bashrc）是仓库外游离普通文件，Deploy.ps1 不管理——Git Bash 以 login shell 启动先读它，换机部署缺它时登录 shell 加载行为会漂移
  - 处置：逐字节复制 live 文件为仓库真源 `Bash/.bash_profile`（`diff` 一致）；`tools/Deploy.ps1` 新增 2b 段（符号链接 + 原文件带时间戳备份 + loader 降级，与 .bashrc 同模式）；实跑退出码 0——live 原文件备份 `~/.bash_profile.bak-20261003-135537`，`~/.bash_profile` 现为符号链接 → 仓库
  - 同步：README 目录树与部署说明、AGENTS.md Commands 部署行（留痕 `docs/.ai/agents-changelog.md`）、CHANGELOG 2026-10-03
  - 验证：`ls -la` 链接类型 + 指向核验通过（R2）；`bash --login -i` 管道喂命令冒烟通过——welcome/logo 渲染、`z` 函数、PROMPT_COMMAND=[`__zoxide_hook`,`_omp_hook`]、`__zoxide_pwd` 返回真实路径、zoxide query 命中共享库
- **最后更新**：2026-10-03 zoxide × Git Bash 兼容性调研（实测验证，零改码）
  - 背景：用户计划优化终端，先调研「zoxide 是否支持 Git Bash」。仓库 `Bash/lib/50-zoxide.sh` 早已配置 zoxide，本次对运行态做实测确认
  - 结论：zoxide 0.10.0（WinGet 安装）官方支持 bash，Git Bash 下可用；但 `zoxide init bash` 生成的 `__zoxide_pwd` 有 MSYS 引号 bug——`\command cygpath -w "\builtin pwd -L"` 把 `\builtin pwd -L` 当字面量传给 cygpath，实测返回垃圾路径 `D:\builtin pwd -L`；`Bash/lib/50-zoxide.sh:9-11` 的覆盖修复必要且有效（实测返回真实路径）
  - 链路验证：PROMPT_COMMAND = `[__zoxide_hook, _omp_hook]`（oh-my-posh init 追加而非覆盖）；强制 `-o history` 后端到端 record/query/`z` 跳转全部正常；DB 与 PowerShell 共享 `%LOCALAPPDATA%\zoxide\db.zo`（native Windows 二进制，`~/.local/share/zoxide` 是 MSYS 视角的假象）
  - 环境注意：PowerShell 里 `bash` 解析到 WSL（`C:\Windows\system32\bash.exe`），Git Bash 实测须用 `C:\Program Files\Git\bin\bash.exe`（坑已落经验 T5）
  - 经验落 `docs/.ai/experience/terminal/cross-shell-rendering.md` T5/T6
  - 验证状态：非交互环境，真实交互式 Git Bash 窗口冒烟（logo 居中、welcome、每次 cd 的 hook 记录）仍待用户开窗口确认
- **最后更新**：2026-09-24 CodeBuddy 集成终端 Nerd Font tofu 修复（宿主设置层，仓库配置零改动）
  - 现象：CodeBuddy 集成终端里 unicorn 主题时间段（`PowerShell/themes/unicorn.omp.json:81`）的时钟图标渲染为 tofu（用户截图框注）
  - 根因：`%APPDATA%\CodeBuddy CN\User\settings.json` 只设了 `terminal.integrated.fontSize` 而无 `terminal.integrated.fontFamily`，集成终端回落到无 Nerd 字形的系统默认字体；`editor.fontFamily` 链与集成终端互不相通——此即先前「字体还是不对」的原因
  - 处置：宿主设置补 `"terminal.integrated.fontFamily": "'JetBrainsMono NF', 'MesloLGS NF', monospace"`（最小单行补丁，可随时回退）；family 名经字体注册表 + InstalledFontCollection 双重枚举核实（本机为 Nerd Fonts v3 命名，无 `JetBrainsMono Nerd Font`）
  - 经验落 `docs/.ai/experience/terminal/cross-shell-rendering.md` G2
  - 验证状态：**未验证**——须由用户在 CodeBuddy 里重载/新开集成终端确认时钟图标正常
- **最后更新**：2026-09-22 WezTerm 收编为第三终端真源（DEC-004）
  - 迁移前保护：`~/.config/wezterm` 是 `KevinSilvester/wezterm-config` 的浅克隆，7 个定制文件当时未提交 → 先固化为该仓库本地提交 `274fe63`（不推送）
  - 仓库新增 `Wezterm/config/`、`Wezterm/events/` 共 12 个 lua（与源逐字节 `diff -r` 一致）；基座与 76M 素材、`.git` 全部留在 clone 未动
  - `tools/Deploy.ps1` 加第 3 段：`~/.config/wezterm/{config,events}` 目录 junction 幂等建立，遇真实目录先备份再建链；实跑退出码 0
  - 验证：`dir /AL` 两处均为 `<JUNCTION>` 指向本仓库；`wezterm show-keys` 经链接仍读出 `ALT -/=` 的定制字号键位（原目录已移走，读到的只能是仓库副本）；clone `git status` 干净
  - 原目录物理备份移至 clone 之外：`~/.config/wezterm-tree-backup-20260922/`，以免污染该仓库状态
  - 契约同步：`AGENTS.md` Toolchain 增 WezTerm 行（版本 `wezterm --version` 实测）、Commands 部署行、Conventions 真源范围扩至三终端、References 增 `见 Wezterm/`；留痕见 `docs/.ai/agents-changelog.md`
  - 验证状态：CLI 侧由本次会话实测；WezTerm 窗口可正常打开由用户 2026-09-22 确认。仍未验证的是 upstream 追更时 junction 的遮蔽行为
  - 补总览页缺口：生成器原只探测 PowerShell junction 与 Bash 符号链接，现新增 WezTerm 卡（逐目录链接状态 + 收录数 + `wezterm --version`），并更正 DEC-004 的收录口径为「12 个 lua，定制 6 / upstream 原样 6」（先前把 `.luarc.json` 计入了定制数）
  - 再加「终端配置清单」卡：三终端逐行对比尺寸/字体/内边距/提示符/横幅/配色/真源。WezTerm 值由解析 `fonts.lua`、`appearance.lua` 得到，尺寸项是全树检索 `initial_*` 键的有无结果；PowerShell 与 Git Bash 的字体与尺寸改为读 WT `settings.json` 实况，未设即写「未设」不猜宿主默认值
  - 按用户反馈调 WezTerm 可读性：字号 9.75→12（`Wezterm/config/fonts.lua`，顺带删掉不再使用的 `utils.platform` 引用），新增 `initial_cols = 120` / `initial_rows = 34`（`Wezterm/config/general.lua`）；`wezterm show-keys` 加载无报错，清单卡已回显新值。Logo 错位是否为宿主上报宽度偏大所致，待用户在 WezTerm 内取一次实际列数再定
  - 定位到「打开就最大化」的真因：`events/gui-startup.lua` 里 upstream 写死的 `maximize()` 会盖掉 `initial_*`，已删该调用、最大化留给 `Alt+Ctrl+Enter`；本地定制文件由 6 增至 7（DEC-005）。清单卡的定制文件计数改为由数组长度算出，不再手写数字
- **最后更新**：2026-09-22 文档漂移校正会话（vibe-sync + handoff + 首次 distill）
  - 以 git 客观源核对并覆盖本文件可变区：首提交早已完成（累计 6 提交、与 origin/main 同步），目录已由 Profile/ 改名 PowerShell/，「待首提交」条目作废
  - 更正 2026-09-20 条目的一处虚报：`CHANGELOG.en.md` 从未进入 git 历史，实际只维护中文 `CHANGELOG.md`（`.changelog-manager.json` 的 `primaryLang` 为 zh）；经用户拍板确认只维护中文，不补建英文版
  - 实测核验运行态真源链接：`Documents\PowerShell` 为 JUNCTION → 仓库 `PowerShell/`；`~/.bashrc` 为符号链接 → 仓库 `Bash/.bashrc`；二者均指向本仓库，「项目即唯一真源」成立
  - 核验 `config-preview.html` 是否落后：跑 `tools/New-ConfigPreview.ps1` 重跑，14 增 14 删全部为生成时间戳与内嵌的实时 git status 段，源码信息零变化 → 判定产物未落后，已 `git restore` 撤销重跑以免提交噪声 diff
  - 落首份交接文档 `docs/handoff/handoff-2026-09-22.md`（此前该目录仅有 `.gitkeep`）
  - 首次经验蒸馏：建 `docs/.ai/experience/` 总索引与 changelog 台账，新增 terminal 域条目 🔴R1 🔴R2 🟡T1 🟡T2 🟡T3 🟡T4 🟢G1
  - `docs/.ai/debug-log.md` 本轮未追加：无「反复调试才定位根因」的阻塞级 bug，本轮发现均为核对类结论
- **最后更新**：2026-09-20 完成 vibe-init 初始化，建立协作契约与过程文档
  - 从 PSScript 收编 PowerShell 配置到 TerminalConfig/Profile，旧资料归档到 archive/
  - 生成 AGENTS.md（半程合成）与 docs/.ai/ 过程文档
  - git init 建立仓库；codegraph init 建立索引（暂无已跟踪文件，待首提交后填充）
  - 建立 CHANGELOG.md / CHANGELOG.en.md（Keep a Changelog 双语）记录项目变更
  - 评估后删除 `archive/` 归档目录（旧资料含会误导 AI 的旧 AGENTS.md/CLAUDE.md）；原始 PSScript 目录仍保留作备份
  - 配置 git remote origin = https://github.com/ErgeAIA/TerminalConfig.git（更新流程：本地 commit 经 review 后直接 push）
  - 部署改为目录 junction 软连接：把 live 系统 profile 目录链接到项目 Profile/，项目成唯一权威源；收编 live 独有 Modules/、Scripts/、powershell.config.json 入项目；live 现运行项目 unicorn 主题（回滚备份存项目根 `.live_backup_*`）
- **下一步**：Phase 0 已交基线，等用户对 `tests/snapshots/README.md` 末尾三处拍板（颜色变量契约 / Bash 与 PowerShell 共用清单的取法（jq 未安装 vs 生成 `lib/00-groups.sh`）/ 用户选择层放哪），确认后进 Phase 1 出 manifest schema 与加载器设计，仍不改生效配置
- **本阶段禁止**：直接改动 `$PROFILE` 指向的副本、`~/.bashrc` 副本或 `~/.config/wezterm/{config,events}` 而不经 PowerShell/、Bash/、Wezterm/ 真源（它们现为指向本仓库的链接，改之即改项目）；不动 WezTerm 基座（clone 内 `wezterm.lua`、`utils/`、`colors/`、`backdrops/`、`.git/`），改基座须先与用户确认
