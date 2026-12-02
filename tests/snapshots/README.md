# 环境快照（等价性裁判）

终端配置重构前后的「行为等价」靠这份基线判定，不靠人工目测。

| 文件 | 内容 |
| ---- | ---- |
| `pwsh-bare.json` | 裸解释器状态（不加载 profile） |
| `pwsh-profile.json` | 加载仓库 profile 后的有效状态（含 Bash 段与启动耗时） |
| `diff-bare-vs-profile.txt` | 两者差集 = profile 实际贡献（随快照一同重新生成） |

采集与比对工具：`tools/Snapshot-Env.ps1`、`tools/snapshot-env.sh`、`tools/Compare-EnvSnapshot.ps1`。

## 采集命令

```powershell
# 基线（裸解释器）
pwsh -NoProfile -File tools/Snapshot-Env.ps1 -Bare -IncludeBash -SkipStartup

# 有效状态（含启动耗时，默认 20 轮；本机取 10 轮控制时长）
pwsh -NoProfile -File tools/Snapshot-Env.ps1 -IncludeBash -StartupRuns 10

# 重构后同法再采一份，然后比对（退出码 0=无差异，1=有差异）
pwsh -NoProfile -File tools/Compare-EnvSnapshot.ps1 `
    -Before tests/snapshots/pwsh-profile.json -After tests/snapshots/pwsh-after.json
```

验收口径：重构前提交「取消哪些分组」的声明，重构后的 diff 必须**恰好等于**这些分组对应的条目，多一条少一条都算没做对。

## 可复现性

实测：同一变体连续采集两次，`Compare-EnvSnapshot.ps1` 输出 `removed=0 added=0 changed=0`（忽略 `startup` 段）。

保证手段：不含采集时间戳；欢迎屏只记「是否渲染」与 Logo 文本行，不记随机卦象；不记实时 git status；机器路径 token 化为 `%USERPROFILE%` / `%REPO%` / `%LOCALAPPDATA%` / `%APPDATA%` / `%ProgramFiles%`；数组按 `key`/`name`/`command`/`index` 排序后再落盘。

`startup` 段是采样噪声，默认被比对忽略；要纳入时加 `-IncludeStartup`。

## 采集期垫片与盲区（必须连同结论一起引用）

采集进程的输出被重定向（无真实控制台），profile 里有两条语句会因此抛**终止错误**，会把后半段配置整体截断：

| 垫片 | 原因 | 影响 |
| ---- | ---- | ---- |
| `Set-PSReadLineOption` 失败时去掉 `-PredictionSource` 重试 | 重定向下 PSReadLine 拒绝启用预测 | `PredictionSource` 恒为 `None`，**真实窗口是 `HistoryAndPlugin`，未采集** |
| `Clear-Host` 置空 | 无控制台时 `RawUI.CursorPosition` 抛「句柄无效」 | 欢迎屏不清屏，其余照常；「是否渲染」用调用计数推断 |

两者都写在快照的 `capture.shim` 里，判定等价性时必须带上这个前提。

其余盲区：

- **WezTerm 未安装**（本机无 `wezterm`、无 `~/.config/wezterm`），`Wezterm/` 下的键位与外观没有进入基线。需要在装了 WezTerm 的机器上补采。
- **PSFzf 的懒加载不触发**：`Register-EngineEvent PowerShell.OnIdle` 在 `-Command`/`-File` 下不会等到空闲，`PSFzf` 模块与 `Ctrl+t` / `Ctrl+r` 不在快照里；快照只记到 `events.subscriber = PowerShell.OnIdle`。
- **真实按键手感**（Tab 菜单补全、`→` 接受预测、Ctrl+r 模糊历史）无法由快照代替，仍需开窗人工确认 —— 与既有验证纪律一致。
- 元素个数不同的同名字段会出现「对象 vs 数组」的形状噪声（例：裸解释器只有 1 个预测子系统）。等价判定用同一变体前后对比，不受影响。

## 基线（本机 2026-12-02，Administrator / i7-12700H + RTX 3060 Laptop）

启动耗时，10 轮独立子进程，wall-clock 毫秒：

| 场景 | min | p50 | p90 | max |
| ---- | --- | --- | --- | --- |
| `pwsh -NoProfile exit` | 215.9 | 221.8 | 234.5 | 234.5 |
| `pwsh -NoProfile` + 加载 profile | 1051.6 | 1064.1 | 1103.4 | 1103.4 |
| `bash --login -i -c exit` | 1200.0 | 1233.8 | 1245.2 | 1245.2 |

profile 本身约 **+842ms（p50）**，这是「分组按需加载」唯一有数的收益依据。后续任何重构都必须守住一条预算，例如 p50 不超过现状 +10ms。

状态计数（裸 → 加载 profile）：

| 维度 | 裸 | profile | 增量 |
| ---- | -- | ------- | ---- |
| PSReadLine 生效键位 | 72 | 73 | 5 个被改写（见下） |
| 全局函数 | 36 | 51 | +15 |
| 别名 | 140 | 142 | +`z`/`zi`，`cat`→`bat` |
| 已加载模块 | 3 | 5 | `CompletionPredictor`、`oh-my-posh-core` |
| 预测子系统 | 1 | 3 | `Completion`、`Zoxide` |
| Bash 键位 / 别名 / 补全 / 函数 / 选项 | — | 403 / 4 / 5 / 173 / 28 | 独立采集，不受 profile 影响 |

profile 改写的键位（这正是「快捷键分组」要处理的对象）：

| 键 | 裸解释器 | profile |
| --- | -------- | ------- |
| `Tab` | `TabCompleteNext` | `MenuComplete` |
| `Ctrl+d` | 未绑定 | `DeleteChar` |
| `Ctrl+w` | `BackwardKillWord` | `BackwardDeleteWord` |
| `UpArrow` | `PreviousHistory` | `HistorySearchBackward` |
| `DownArrow` | `NextHistory` | `HistorySearchForward` |

profile 新增的 15 个函数（可分组的最小单元）：

`go` `erge` `sysmon` `vram-watch` · `Get-CenteredIndent` `Get-MachineHardwareLabel` `Show-ErgeAiaLogo` `Write-ErgeLogoLine` `Show-WelcomeMessage` · `__zoxide_bin` `__zoxide_cd` `__zoxide_hook` `__zoxide_pwd` `__zoxide_z` `__zoxide_zi`（`Get-PoshStackCount` 来自 oh-my-posh init）

## 分组使用频次证据（不足以支撑剪枝）

方法：统计 `ConsoleHost_history.txt`（144 行）与 `~/.bash_history`（500 行）中命中各分组命令族的行数。

| 分组 | pwsh 命中 | bash 命中 | 判定 |
| ---- | -------- | -------- | ---- |
| UV 包管理 | 7 | 0 | 活跃 |
| UV 工具管理 | 1 | 0 | 活跃（弱） |
| OpenClaw 助手 | 0 | 0 | **未判定** |
| WSL2 子系统 | 0 | 0 | **未判定** |
| Ollama 本地模型 | 0 | 0 | **未判定** |
| 基础导航 | 23 | 0 | 活跃 |
| 文件操作 | 0 | 0 | **未判定** |
| 高频增强命令 | 0 | 0 | **未判定** |
| pnpm / npm | 21 | 0 | 活跃 |
| 系统/环境检查 | 13 | 10 | 活跃 |
| 监控工具 | 0 | 0 | **未判定** |

`erge` 4 次、`go` 0 次、`z`/`zi` 0 次。两份历史都是本机装环境期产生的，缺日常使用样本。

结论：**没有分组能被证据判死**，"未判定"不等于"该删"。因此默认全开，剪枝留到有真实使用样本之后；分组开关的真正价值不是省几条帮助文本，而是让新机按检测结果自动关掉装不上的组。

## Phase 1 之前必须拍板的三件事

1. **颜色变量契约**。`erge-tools.ps1` 依赖 profile 里 `$neonPink` 等 script scope 变量（文件第 3 行自述），拆进模块后模块作用域读不到，症状是「不报错、只是没颜色」。两条路：抽成调色板模块（`Get-ErgePalette`）+ 契约测试，或全部改为参数注入。前者改动小、后者耦合低。
2. **Bash 与 PowerShell 共用分组清单的取法**。读 JSON 需要 `jq`（本机实测**未安装**），要么把 `jq` 写进 `deps.json` 成为运行时依赖，要么在 `Deploy.ps1` 里把清单生成 `Bash/lib/00-groups.sh`（零运行时依赖，但多一个生成物、且与真源有一次生成滞后）。
3. **用户选择层放哪**。gitignore 的 `*.local.psd1`（可手改、可版本化）与生成只读 `effective.json`（防误改、但用户改不了）是两种产品取向；前者更符合"用户挑自己要的"，后者更符合"配置可复现"。

## 附带发现（不建议在 Phase 1 顺手修）

profile 目前不是失败软着陆的：一条环境相关的终止错误（重定向下的预测、无控制台的清屏）就会截断其后的全部配置。真实窗口里不触发，所以长期没暴露。分组化时建议把「单组失败不影响其余」写进加载器契约，而不是逐个语句加 try/catch。
