---
title: 配置分组化设计（Phase 1）
type: design
project: TerminalConfig
updated: 2026-12-12
status: Phase 2a–2e 已落地（DEC-018），本文含实现期修正
description: >
  把快捷键、别名/函数、品牌字、欢迎屏、erge 帮助、集成能力从「写死在入口文件」变成
  「可声明、可选择、可校验、可跨机器重现」的契约。本文件只出设计，不改生效配置。
---

# 配置分组化设计

Phase 0 的基线见 `tests/snapshots/README.md`。本文所有数字都来自那份基线，不重述。

## 1. 目标与验收口径

**目标**：用户能声明"我要哪几组"，配置按声明合成；装不上的组自动跳过而不是报错；`erge` 帮助由清单生成，不再维护 170 行字面量。

**验收口径**（Phase 2 完成时逐条判定）：

1. 取消一组 → `Compare-EnvSnapshot.ps1` 的 diff **恰好等于**该组条目，多一条少一条都算没做对。
2. 缺依赖的组 → 状态为 `skipped`，`erge profile doctor` 给出原因、影响与安装入口，不静默消失。
3. 启动 p50 不劣于基线 +10ms（基线 1064.1ms，预算 1074ms）；懒加载组的收益单独测量并报告，不预先承诺。
4. `erge` 帮助的每个条目都能在 manifest 里找到来源；manifest 里的每个 `help` 条目都能在 `erge` 输出里出现。
5. 两侧色值只有一处定义（调色板），`00-colors.sh` 与 PowerShell 输出一致。

## 2. 四条正交轴

分组不是一个词，是四个独立维度。混在一起就会出现"关掉快捷键把品牌字也关了"这类问题。

| 轴 | 取值 | 归属 |
| --- | --- | --- |
| 能力 | `kind`：keybinding / alias / function / help / brand / prompt / integration | manifest 声明 |
| 依赖 | `requires`：`deps.json` 的 id 列表 | manifest 声明，运行期由检测层判定 |
| 呈现 | 语义色名（`brand`/`accent`/…），不写色值 | 调色板模块解析 |
| 时机 | `load`：eager / lazy / onidle | manifest 声明，加载器执行 |

关键推论：**用户只选能力，其余三轴自动派生**。依赖由检测决定开关，颜色由调色板决定，时机由 `load` 决定。用户不需要为同一件事配置三次。

## 3. manifest schema

落点 `tools/profile/groups.json`（真源，入库）。

```jsonc
{
  "schemaVersion": 1,
  "groups": [
    {
      "id": "keybind.history-search",        // 唯一，点分命名：<域>.<能力>
      "title": "上下键按历史片段搜索",        // 用户可见名
      "kind": "keybinding",
      "shells": ["pwsh"],                    // pwsh | bash | wezterm
      "load": "eager",
      "default": true,
      "requires": [],                        // deps.json 的 id
      "items": [                             // 该组的实际内容，type 决定加载器如何应用
        { "type": "psreadline", "chord": "UpArrow",   "function": "HistorySearchBackward" },
        { "type": "psreadline", "chord": "DownArrow", "function": "HistorySearchForward" }
      ],
      "help": []                             // 可选，erge 帮助条目
    }
  ]
}
```

字段约束（由校验器强制，Phase 2 落地为 `tools/profile/Test-GroupManifest.ps1`）：

| 规则 | 理由 |
| --- | --- |
| `id` 全局唯一且匹配 `^[a-z][a-z0-9]*(\.[a-z][a-z0-9-]*)+$` | 命令面按 id 操作，拼写错误必须能查出来 |
| `kind` 属于枚举 | 加载器按 kind 分派，未知 kind 是设计错误不是运行期情况 |
| `requires` 每项必须在 `deps.json` 存在 | 否则"自动跳过"永远不触发，静默变成"永远加载失败" |
| 同 `shells` 内 `psreadline.chord` 不得被两组同时占用 | 冲突否则后加载者静默胜出，用户看到的是"我开了但没生效" |
| `help[].command` 不得重复 | 帮助里出现两条同命令，说明分组切分错了 |
| `default: false` 的组必须至少有一个 `requires` 或明确说明为何默认关 | 防止随手关掉用户没要的东西 |

`items[].type` 枚举与对应加载动作：

| type | 载荷 | 加载动作 |
| --- | --- | --- |
| `psreadline` | `chord` + `function` | `Set-PSReadLineKeyHandler` |
| `alias` | `name` + `definition` | `Set-Alias -Scope Global` |
| `function` | `name` + `module` + `export` | 从模块导出并注入全局 |
| `poshTheme` | `theme` | `oh-my-posh init pwsh --config`；`erge profile theme <id>` 从 `PowerShell/themes/*.omp.json` 选择 |
| `zoxide` | — | `zoxide init powershell` + 补全器 + 预测器注册 |
| `psfzf` | `chords` | `Import-Module PSFzf` + `Set-PsFzfOption`（onidle） |
| `logo` | `art` | 渲染像素字 |
| `welcome` | `sections` | 清屏 + 黄历 + 硬件行 |
| `help` | `command` + `desc` + `color` | 由 `erge` 聚合渲染 |
| `bashAlias` / `bashComplete` | 同 alias | 写入生成的 `Bash/lib/00-groups.sh` |

## 4. 分组清单草案（现有配置的映射）

现有配置能切出 22 组，全部映射如下。`requires` 一列即"自动开关"的依据。

### 快捷键（kind=keybinding，shells=pwsh）

| id | 内容 | requires | default |
| --- | --- | --- | --- |
| `keybind.menu-complete` | `Tab` → `MenuComplete` | — | true |
| `keybind.history-search` | `Up/DownArrow` → `HistorySearchBackward/Forward` | — | true |
| `keybind.word-delete` | `Ctrl+w` → `BackwardDeleteWord` | — | true |
| `keybind.delete-char` | `Ctrl+d` → `DeleteChar` | — | true |
| `keybind.fzf-files` | `Ctrl+t` → PSFzf 选文件 | `fzf`, `psfzf` | true |
| `keybind.fzf-history` | `Ctrl+r` → PSFzf 搜历史 | `fzf`, `psfzf` | true |

### 别名与函数（kind=alias / function，shells=pwsh）

| id | 内容 | requires | default |
| --- | --- | --- | --- |
| `alias.cat-bat` | `cat` → `bat` | `bat` | true |
| `func.env-init` | `go`（环境自检动画） | — | true |
| `func.help` | `erge`（帮助渲染，内容来自 manifest） | — | true |
| `func.sysmon` | `sysmon` | `nvidia-smi` | false |
| `func.vram-watch` | `vram-watch` | `nvidia-smi` | false |

`sysmon` / `vram-watch` 默认关的理由：本机 `nvidia-smi` 是可选依赖（`deps.json` 里 `required: false`），无 N 卡机器上这两组必然不可用；默认关 + `requires` 双保险，让无卡用户不必自己发现"这命令报错"。

### 品牌与欢迎屏（kind=brand / welcome）

| id | 内容 | requires | default |
| --- | --- | --- | --- |
| `brand.logo` | 5 行像素字 + 居中缩进 + 语义色 | — | true |
| `brand.prompt` | oh-my-posh unicorn 主题（含 `ErgeAIA` 文字） | `oh-my-posh` | true |
| `welcome.fortune` | 清屏 + 随机卦象 + 宜忌 | — | true |
| `welcome.hardware` | 硬件行（注册表 CPU + 显存最大独显） | — | true |

注意 `brand.prompt` 与 `brand.logo` 是两处独立显示"ErgeAIA"：前者在 `themes/*.omp.json` 的 `template` 里，后者在像素字里。改品牌名必须同时改两处，故设为两个组而不是一个——否则用户关掉像素字会把提示符里的品牌名一起关掉。

`brand.prompt` 的 `poshTheme.theme` 只接受 `themes/<id>.omp.json`。`<id>` 的可用值来自 `PowerShell/themes/*.omp.json` 的真实文件，不维护第二份列表。`erge profile theme` 无参时列出主题并标出当前值；带 `<id>` 时只改这一项（保留 BOM、换行风格与缩进，除目标行外逐字不变），切到当前主题不写文件；改完会重建 PowerShell 与 Bash 两侧启动产物，重启 shell 生效。

### 集成（kind=integration）

| id | 内容 | requires | load |
| --- | --- | --- | --- |
| `integration.zoxide` | `zoxide init` + `z`/`zi` 补全 | `zoxide` | eager |
| `integration.predictor` | CompletionPredictor + ZoxidePredictor | `zoxide` | eager |
| `integration.psfzf` | `Import-Module PSFzf` | `fzf`, `psfzf` | onidle |

### erge 帮助（kind=help，11 组）

`help.uv` `help.uv-tools` `help.openclaw` `help.wsl` `help.ollama` `help.nav` `help.files` `help.enhanced` `help.pnpm` `help.syscheck` `help.monitor`

现有 170 行 here-string 改为由这些组的 `help[]` 聚合渲染，颜色走语义名。这一步把"11 个分组写死在文本里"变成"分组就是真源"。

## 5. 加载器接口与顺序

落点 `PowerShell/Modules/TerminalConfig.Profile/`，导出：

```powershell
# 纯函数：manifest + 用户选择 + 检测结果 → 有序加载计划（不产生副作用）
Get-ProfilePlan [-Manifest <path>] [-Local <path>] [-EnvState <hashtable>]

# 执行计划：逐组应用，失败隔离，记录状态与耗时
Invoke-ProfilePlan -Plan <object> [-Stage <string>]

# 单组应用（供测试与 doctor 使用）
Invoke-ProfileGroup -Group <object>

# 状态读取：id → { status, reason, ms }
Get-ProfileStatus
```

`Get-ProfilePlan` 是纯函数，这是可测试性的关键：不 dot-source 任何东西就能断言"禁用 ollama 后计划里没有它"。

**加载顺序**由 `kind` 决定，不靠 manifest 里的书写顺序：

| 序 | stage | 理由 |
| --- | --- | --- |
| 0 | palette | 其后一切渲染都依赖它 |
| 1 | keybinding | PSReadLine 键位必须在提示符接管前就位 |
| 2 | alias | 早于函数，函数体内可能用到别名 |
| 3 | prompt | oh-my-posh 接管提示符，须在欢迎屏之前 |
| 4 | integration | zoxide/补全/预测器注册 |
| 5 | function | 懒加载 stub 注入（定义不执行） |
| 6 | brand | Logo 渲染 |
| 7 | welcome | 清屏 + 欢迎屏，必须最后（会清屏） |
| 8 | help | 纯数据，无副作用 |
| 9 | onidle | `Register-EngineEvent PowerShell.OnIdle`，最后注册 |

`welcome` 必须倒数第二是因为它 `Clear-Host`；任何在其后渲染的内容都会被抹掉。这条顺序约束写进设计而不是靠注释提醒，是因为 Phase 0 已经证实：一旦顺序错，症状是"东西不见了"而不是报错。

## 6. 失败隔离契约

Phase 0 实测：profile 现在**不是**失败软着陆的——`Set-PSReadLineOption` 或 `Clear-Host` 抛一条终止错误，其后全部配置被截断（快照 `capture.shim` 记录了这两处）。

契约：**单组失败不影响其余组**。

```powershell
foreach ($group in $plan.Groups) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        Invoke-ProfileGroup -Group $group
        $status[$group.id] = @{ status = 'loaded'; reason = ''; ms = $sw.ElapsedMilliseconds }
    }
    catch {
        $status[$group.id] = @{ status = 'failed'; reason = $_.Exception.Message; ms = $sw.ElapsedMilliseconds }
    }
    finally { $sw.Stop() }
}
```

**作用域契约（Phase 2 实现期补，教训见 DEC-018）**

加载器在模块作用域里运行，而以下三件事必须发生在**全局作用域**，否则症状是「不报错、只是不生效」：

| 项 | 在模块里做的后果 | 正确做法 |
| --- | --- | --- |
| `function global:x` | 仍绑在模块会话状态，用户敲不到 | 把函数定义写成**字符串**带回 profile 执行 |
| `Import-Module`（预测器插件） | 只有加载器自己可见，PSReadLine 找不到 | `Import-Module -Global` |
| `Set-PSReadLineKeyHandler` / `oh-my-posh init` / `zoxide init` | 只影响模块会话 | 同样投递为字符串，由 profile 一次 `Invoke-Expression` |

因此加载器不直接产生跨作用域副作用，而是产出两样东西：模块内的**渲染类**操作（Logo/欢迎屏，走模块函数即可）与 `Get-ProfilePendingCode` 返回的**待执行代码字符串**（键位/别名/提示符/zoxide/预测器）。profile 负责后者的一次性执行。这是刻意设计，不是临时补丁。

另两条实测陷阱：`Set-PSReadLineOption -EditMode` 会把已设键位重置为默认（不要带它）；`Set-StrictMode` 会传染进 dot-source 的 profile，把其自身写法判成错误（加载器需临时关掉再恢复）。

`skipped` 与 `failed` 必须区分：`skipped` 是预期内的（缺依赖），`failed` 是缺陷。`erge profile doctor` 对前者给安装入口，对后者给错误原文与复现命令。

## 7. 调色板接口（DEC-015）

落点 `PowerShell/Modules/TerminalConfig.Palette/`：

```powershell
Get-ErgePalette [-Format Ansi|Plain]   # 返回 [ordered]@{ brand = "`e[38;2;193;137;252m"; ... }
New-ErgeBashColors                     # 生成 Bash/lib/00-colors.sh 的内容
```

语义名到现有 10 色的映射（机械可迁移，不重新设计配色）：

| 语义名 | 现变量 | 色值 |
| --- | --- | --- |
| `brand` | `$electricPurple` | `193;137;252` |
| `accent` | `$neonPink` | `251;108;160` |
| `info` | `$neonCyan` | `0;188;197` |
| `link` | `$cyberBlue` | `59;156;246` |
| `ok` | `$neonGreen` | `17;188;109` |
| `warn` | `$fluorescentOrange` | `230;152;37` |
| `danger` | `$laserRed` | `233;110;80` |
| `highlight` | `$neonYellow` | `183;184;64` |
| `text` | `$neonWhite` | `219;215;205` |
| `muted` | `$gray` | `102;105;111` |

旧变量名在迁移期保留为别名（`$neonPink = $palette.accent` 之类），让未迁移的函数继续可用；Phase 2 结束后删除别名，靠快照 `ui.logoLines` 与首屏文本判定等价。

`groups.json` 与帮助文本只写语义名。`00-colors.sh` 由 Deploy 生成（DEC-016 同一生成机制），生成物入库。

## 8. 用户选择层（DEC-017）

落点 `profile.local.json`（仓库根，gitignore）：

```json
{
  "schemaVersion": 1,
  "disabled": ["help.ollama", "func.sysmon"],
  "enabled": []
}
```

语义：`default` 决定初始态，`disabled` 减去，`enabled` 补上（用于 `default: false` 的组）。缺失文件 = 全部按 `default`。文件损坏 = 全部按 `default` + `erge profile doctor` 报错，不静默。

`erge profile` 命令面（每条都对应一个用户动作，不是罗列信息）：

| 命令 | 输出 | 解决的问题 |
| --- | --- | --- |
| `erge profile` | 组列表：启用 / 禁用 / 缺依赖跳过 + 各组耗时 | "我现在到底开了什么" |
| `erge profile disable <id>` | 写入 `disabled`，提示重启生效 | "我不想要这组" |
| `erge profile enable <id>` | 写入 `enabled`，缺依赖时同时打印安装命令 | "我想要但没开" |
| `erge profile doctor` | `failed` 组的原因 + `skipped` 组的 `requires` 明细 + 可直接复制的安装命令 | "为什么这组没生效" |
| `erge profile diff` | 当前有效状态 vs `tests/snapshots` 基线的差异摘要 | "我改了什么" |

`doctor` 的安装命令来自 `deps.json` 的 `wingetId`，不另写一份——这是"检查类功能必须闭环"的落点：发现问题 → 原因 → 方案 → 可执行入口。

## 9. 等价验收方案

Phase 2 每个迁移步骤都走同一套判定：

```powershell
# 迁移前（基线已存在）
pwsh -NoProfile -File tools/Snapshot-Env.ps1 -IncludeBash -StartupRuns 10

# 迁移后
pwsh -NoProfile -File tools/Snapshot-Env.ps1 -IncludeBash -StartupRuns 10 -OutFile tests/snapshots/pwsh-after.json

# 判定：diff 必须恰好等于声明取消的组
pwsh -NoProfile -File tools/Compare-EnvSnapshot.ps1 `
    -Before tests/snapshots/pwsh-profile.json -After tests/snapshots/pwsh-after.json
```

三档判定：

| 迁移类型 | 期望 diff |
| --- | --- |
| 纯结构迁移（行为不变） | `removed=0 added=0 changed=0` |
| 取消某组 | diff 恰好 = 该组条目 |
| 新增某组 | diff 恰好 = 该组条目 |

另外三条快照测不到的，必须人工确认，且不得写成"已验证"：

1. 真实窗口的 `PredictionSource`（快照恒为 `None`）与 `→` 接受预测。
2. Tab 菜单补全、`Ctrl+r` 模糊历史的实际手感。
3. WezTerm 键位（本机未装，需另一台机器补采）。

## 10. 迁移路径

| 阶段 | 内容 | 生效配置改动 |
| --- | --- | --- |
| Phase 2a | 建调色板模块 + 契约测试；profile 改为从模块取色，旧变量名保留别名 | 改 `PowerShell/` |
| Phase 2b | 建 `groups.json` + 校验器 + `Get-ProfilePlan`（纯函数）+ Pester | 不改生效配置 |
| Phase 2c | profile 改为 `Invoke-ProfilePlan`；`erge-tools.ps1` 拆成 `PowerShell/Modules/TerminalConfig.Groups/` 下的函数模块 | 改 `PowerShell/` |
| Phase 2d | Deploy 生成 `Bash/lib/00-groups.sh` 与 `00-colors.sh`；CI 加"生成物未过期"检查 | 改 `Bash/`、`tools/` |
| Phase 2e | `erge profile` 命令面 + `doctor` | 改 `PowerShell/` |

每一步结束跑一次快照比对并停等你确认。`Microsoft.PowerShell_profile.ps1` 在 Phase 2c 之后只剩"守卫 + 调用加载器"，是薄转发层，不回退成胖文件。

## 11. 风险与未决项

| 风险 | 影响 | 处置 |
| --- | --- | --- |
| 生成物漂移 | bash 分组与实际声明不符 | Deploy 每次重生成 + CI 比对，不一致即失败 |
| 懒加载 stub 取色时机 | stub 在调用时才解析调色板，若调色板未加载则无色 | 调色板 stage 0 且 eager，stub 内加 `Get-ErgePalette` 断言 |
| 键位冲突 | 两组争同一 chord，后者静默胜出 | 校验器强制唯一 |
| 品牌名两处定义 | 改一处漏一处 | `brand.logo` 与 `brand.prompt` 分立，校验器断言两者同时启用/禁用 |
| 帮助文本与 manifest 双源 | 又回到维护两份 | `erge` 只从 manifest 渲染，删除 here-string |
| WezTerm 未纳入 | 键位分组对 WezTerm 无效 | 显式声明 `shells` 不含 wezterm；待有机器后补 |

**未决（需要你判断，我已给倾向）**：

1. `func.sysmon` / `func.vram-watch` 默认值。倾向 `false`（理由见第 4 节：无 N 卡机器上必然不可用）。若你换机频率低且始终有 N 卡，可改 `true` 省一次启用。
2. `help.monitor` 是否与 `func.sysmon`/`func.vram-watch` 绑定联动。倾向**不绑定**：帮助里说明"这组需要 nvidia-smi"即可，强行联动会让 `erge` 输出随硬件变化，跨机器不一致反而难排查。

## 12. 本阶段明确不做

- 不改 `PowerShell/`、`Bash/`、`Wezterm/` 下任何生效配置。
- 不建 manifest 文件与加载器代码（Phase 2b 起）。
- 不引入新运行时依赖；`jq` 仅作开发/CI 工具。
- 不动 WezTerm 基座与 `~/.config/wezterm`。
- 不改 `config-preview.html` 生成器（Phase 2 结束后再评估是否需要感知分组）。
