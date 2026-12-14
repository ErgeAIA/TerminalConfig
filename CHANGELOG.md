# 更新日志

本项目所有值得注意的变更都记录在此文件中，按日期倒序排列（不使用版本号）。

## 2026-12-14

### 0.1.2

#### 新增
- 全新机器不再需要先手动装 winget 或 PowerShell 7：Bootstrap 缺 PowerShell 7 时自动安装固定 LTS 7.6.11（有 winget 优先用 winget，失败回退官方 MSI，非管理员且 MSI 因权限失败时回退官方 ZIP + 用户 PATH），装好自动以 pwsh 7 重跑（DEC-059）
- Bootstrap 缺 winget 时按用户安装 App Installer（固定 winget-cli v1.30.320）及缺失的 VCLibs / Windows App Runtime，无需管理员、不弹 UAC；安装失败时给出一行可复制手动命令并继续原计划（DEC-060）

#### 变更
- Bootstrap 安装 winget 依赖前先比较版本（VCLibs 14.0.33519.0、VCLibs.UWPDesktop 14.0.33728.0、WindowsAppRuntime 8000.616.304.0），低于下限会重新安装而不是误跳过；README 与上手指南改为真实执行顺序（先 PowerShell 7、再 winget）（DEC-061）

#### 修复
- Bootstrap 下载 MSI / ZIP / MSIX bundle / 依赖 zip 后校验 SHA-256：摘要文件不可用时警告并记录「未校验」，哈希不匹配立即中止并清理；临时文件与解压目录改用 GUID 名，下载异常也会删除半截文件（DEC-061）
- 写入用户 PATH 时保留 `REG_EXPAND_SZ` 类型、`%VAR%` 原文与空段，已包含目标目录不重复追加，合并后超过 32767 字符时跳过并提示（DEC-061）

### 修复
- 更正 Bootstrap 执行顺序的文档表述：真实顺序为先确保 PowerShell 7（有 winget 时用 winget，失败回退官方 MSI，非管理员且 MSI 因权限失败时改用官方 ZIP + 用户 PATH），再确保 winget（缺失时按用户安装 App Installer 及运行库）；README、`docs/getting-started.md` 与同日「变更」条目的措辞按真实顺序修正（DEC-061）
- Bootstrap 在缺少 winget 的 Windows 上按用户安装“应用安装程序”（App Installer）：PowerShell 7 就绪后先检测 winget，缺失时从固定 `winget-cli v1.30.320` 下载官方 MSIX bundle，`Add-AppxPackage` 按用户注册（无需管理员、不弹 UAC）；bundle 报 `0x80073CF3` 时再下载依赖 zip，按 VCLibs → VCLibs.UWPDesktop → Windows App Runtime 顺序补齐缺失框架后重试；已装依赖跳过，已注册但别名未生效时只刷新 PATH；安装后在 `%LOCALAPPDATA%\Microsoft\WindowsApps` 刷新 PATH、复检 `winget --version` 并执行一次 `winget source update --disable-interactivity`（`source update` 不接受 `--accept-source-agreements`；失败时先 `winget source reset --force` 再重试一次）；失败时给出一行可复制的手动命令并继续原计划（DEC-060）
- Bootstrap 在缺少 winget 的 Windows 上不再停在「PowerShell 7 仍不可用」并退出 2：没有 pwsh 时自动从官方固定 LTS 版本（7.6.11）下载 MSI 静默安装（`/qn /norestart ADD_PATH=1`）；非管理员且 MSI 因权限失败（1603/1625/1620）时，回退到官方 ZIP 解压到 `%LOCALAPPDATA%\Microsoft\PowerShell\7` 并写入用户 PATH，不弹 UAC；安装后刷新会话 PATH，找到 pwsh 即自动重跑（DEC-059）

### 新增
- 新增 `tools/env/WingetBootstrap.psm1` 与 `WingetBootstrap.Tests.ps1`：固定版本 URL、架构映射、依赖选择与安装顺序、`Add-AppxPackage` 已安装/占用/依赖错误分支、PATH 刷新、已装 App Installer 分支与失败手动命令均由 mock 覆盖，不联网、不调用 winget 或 `Add-AppxPackage`（DEC-060）
- 新增 `tools/env/PwshBootstrap.psm1` 与 `Bootstrap.Tests.ps1`：固定版本 URL/架构映射/MSI 参数、缺 winget、winget 失败回退、ZIP 回退与手动命令均由 mock 覆盖，不联网、不调用 winget 或 msiexec（DEC-059）

### 变更
- README 与 `docs/getting-started.md` 的 winget 前置说明同步：Bootstrap 会先确保 winget（缺失时按用户安装 App Installer 及依赖），再安装 PowerShell 7 与依赖；仅缺 PowerShell 7 时仍可直接下载官方 MSI（DEC-060）
- README 与 `docs/getting-started.md` 的 winget 前置说明同步：仅缺 PowerShell 7 时不需要 winget，Bootstrap 会直接下载官方 MSI（DEC-059）

## 2026-12-13

### 新增
- 配置总览页首屏「首次使用」改为三步走：只读检测 → 安装/修复 → 生成本页；每步一行命令 + 一行预期结果，首屏顺序从只读检测开始（DEC-054）
- 配置总览页新增 `-Share` 脱敏分享版：仓库路径、用户目录、用户名、主机名替换为 `<repo>` / `C:\Users\<user>` / `<user>` / `<host>`；`-Check -Share` 校验提交版（DEC-055）
- 新增 MIT 许可证：仓库根 `LICENSE`（版权 2026 ErgeAIA），README 末尾新增「许可证」小节
- 配置总览页 verdict 卡新增移动端「下一步」入口：有动作时直达「需要你处理」，健康态回到首次使用两步，失败态直达重跑命令；桌面隐藏，1440 布局不变（DEC-047）
- 配置总览页在缺 winget 的 Windows 上显示前置说明与「应用安装程序」Microsoft Store 网页入口，不再只给会失败的 `winget install` 命令（DEC-047）
- 配置总览页动作面板底部新增「重新体检」与「重新生成」两条命令，含仓库根前提与 pwsh 回退说明（DEC-047）
- 配置总览页页脚新增「本页生成于 <sha>；仓库可能已更新，重新生成以同步」提示，不改变 `-Check` 稳定投影（DEC-047）
- 配置总览页首屏新增「首次使用（推荐）」两步命令：第一步 `powershell -NoProfile -File tools\Bootstrap.ps1`（无 pwsh 也可用，先装 PowerShell 7、依赖、链接与 WT 设置），第二步 `pwsh -NoProfile -File tools\New-ConfigPreview.ps1`；两步在 1440 与 390 首屏都保持可见，并给出仓库根目录前提与可复制 `Set-Location`（DEC-046）
- 配置总览页动作面板新增「一键引导（推荐）」卡与「复制全部命令」（按执行顺序、每条前带 `#` 注释）；逐项修复命令收进默认折叠的「逐项处理」，操作从 11 次复制执行降为 1 次 Bootstrap + 1 次重新生成（DEC-046）
- 配置总览页新增 EnvCheck 失败 / 环境不支持面板：显示错误、原因、`powershell` 与 `pwsh` 两条重跑体检命令和重新生成命令，不再用 all-clear 掩盖「未检测」（DEC-046）
- README 首屏新增一张当前界面图：夜灯主题 1440×900 首屏，alt 为「TerminalConfig 配置情境仪表盘（夜灯主题）」；同轮重拍夜灯/晨光首屏图并新增 390 备用图（DEC-044）
- 配置总览页补全 head 元信息：`description`、Open Graph（含 1200×630 `og-1200x630.jpg`）、`twitter:card`、内联 SVG favicon 与夜灯/晨光两组 `theme-color`，全部由模板生成（DEC-043）
- 配置总览页首屏新增「生成者机器快照 · 非你的机器」标识：说明数据来自生成者的机器、不检测打开者的终端，并提供一条可复制的 `pwsh -NoProfile -File tools\New-ConfigPreview.ps1` 命令，便于在你自己机器上生成属于你的这页（DEC-039）

### 变更
- 配置总览页体积上限由 300 KB 提高到 320 KiB：`-Check` 上限、失败文案、测试断言与设计文档同步（DEC-056）
- 分享版隐藏工作区脏标记：页脚与状态区显示「分享版」，不再展示工作区是否有未提交改动；内嵌 `tc-snapshot.git.dirty` 记为 null，本机版保持原逻辑（DEC-056）
- README 开篇改为陌生人能懂的两句：这是什么、装完得到什么；真源/链接说明移到维护者视角；「3 步快速开始」与页面统一为检测 → 安装 → 验收（DEC-054）
- 配置总览页动作面板与页脚的仓库根前提改为 `cd <你的克隆目录>` 占位，不再渲染生成者路径；「复制全部」只复制实际命令（DEC-054）
- 仓库提交的 `config-preview.html` 与截图改用 `-Share` 分享版生成；`docs/release/v0.1.0.md` 同步三步与脱敏口径（DEC-055）
- 配置总览页快照通栏改为终端会话式首次使用：说明压成内容列内一行，下方为通栏终端面板（`$` + `Set-Location`、Bootstrap、生成页面三行命令 + 行尾注释 + 逐行复制 + 复制全部）；「复制全部」按顺序复制三条命令、不含注释；≤720px 命令换行、注释移到命令下方、复制按钮 44px，移除旧编号步骤与两步列表样式（DEC-052）
- README「3 步快速开始」新增一句两步最短路径指引（`powershell ... Bootstrap.ps1` → `pwsh ... New-ConfigPreview.ps1`），三步流程保持不变；删除 vendored `PSGetModuleInfo.xml` 的 `InstalledLocation` 本机路径，并补仓库根 `.gitignore` 的 `.screenshots/` 规则（DEC-051）
- 配置总览页 01「现在健康吗」改为单列：verdict 卡在上、动作面板在下，两卡均占满内容列宽；四格数字在满宽下等分四列，动作面板顺序与内容不变（DEC-050）
- 配置总览页 05「变更」改为单列：「最近提交」独立卡片移到变更区顶部，变更日志在其下，二者均满内容列宽；日志条目与顺序不变（DEC-050）
- 配置总览页快照通栏在 ≥1024px 固定左 32% / 右 68%，首次使用三条命令在 1440 与 1024 均完整显示；≤1023px 沿用 flex 换行，≤720px 仍为单列（DEC-050）
- 全页分栏按「高度差 ≤ 较短栏 30% 且无截断」判据复审：02 分组/链接两栏（差 26.4%–29.7%）与 hero 两栏（差 5.4%）保留，03/04/06 本身为单列，未做统一改动（DEC-050）
- 运行态测试纪律固化：Pester 用例只用合成快照 fixture，新增「全新机器 / EnvCheck 失败 / exit 3」三条状态分支守卫；本机与干净 runner 均 243/243，PSScriptAnalyzer 无告警（DEC-049）
- 配置总览页快照标识改为「生成时快照 · 数据来自生成者机器」，说明同时覆盖生成者与打开者，不再断言「非你的机器」；历史 CHANGELOG 条目保留旧措辞（DEC-047）
- 配置总览页动作卡删除逐卡「来源：」，EnvCheck 原因行并入「为什么」段落；「来源」只在动作面板底部出现一次，每卡固定为问题/原因/命令/入口四块（DEC-047）
- 配置总览页健康结论改为生成时限定：verdict 显示「生成时快照 · 总体状态 / 生成时健康 / 生成者机器：全部就绪」，数字标签改「生成时正常」，不再让打开者把生成者的「健康」当成自己的状态（DEC-046）
- 配置总览页动作卡补「为什么」与原因行（来源 `deps.json` 的 `why[0]`/`summary` 与 EnvCheck `item.Detail`），命令不再重复进 detail；exit 1 的 verdict 区分「可自动修复 N 项 · 需人工 M 项」；PSFzf 缺失改为 Repair + `tools\Deploy.ps1`，Manual 卡固定给「重新体检」入口（DEC-046）
- 配置总览页快照条、动作面板、重生成附录与工具章节统一「在仓库根目录打开终端」前提，并提供可复制的 `Set-Location '<仓库路径>'`（DEC-046）
- 配置总览页 P3 收尾：导航内边距与内容列对齐（24/16px）；折叠行 hover、控件按压态；移动端解除速查/分组嵌套滚动并在桌面加吸顶条数；≤720px 导航有溢出时加右缘渐隐与箭头；搜索框改用 ≥3:1 的 `--control-line` 边界；健康必装项折叠文案随展开状态切换；快照文案在窄屏换行不再单字断行（DEC-044）
- 配置总览页窄屏可用性：≤720px 主题切换、复制、筛选、主题 pill、返回当前与速查行统一 44px 点按高度，≤430px 眉标链接 44px；生成信息折叠为一行详情，快照命令收进「重新生成」，390×844 首屏可同时看到结论数字与体检退出码（DEC-043）
- 配置总览页筛选选中态改用 accent 填充（与当前主题 pill 一致），速查行 hover 改为 8% accent 混合；「必装」改为中性描边 pill，绿色只给「已装」；元数据字号提升到 11–11.5px、速查标题 13px；状态、配置与变更卡片按内容收尾，不再被拉出空白边（DEC-043）
- 配置总览页 GitHub 徽章移入顶部眉标行，与版本号和「Star 一下」合为一个仓库链接（14px 内联图标、默认无下划线、hover/focus 整段下划线）；hero 最后一行只保留夜灯/晨光切换（DEC-041）
- 配置总览页「生成者机器快照」标识从 hero 右栏移到导航上方，改为占满内容列的通栏状态带（浅底 + 1px 上边框，桌面 55px 单行）；≤720px 命令块换行到下一行，390px 无横向溢出（DEC-040）

### 修复
- 修复配置总览页「本机版仍渲染真实路径」测试在干净 runner 上依赖 live 链接与 EnvCheck 的问题：改用显式合成链接 fixture，无 live 链接时也能稳定通过（BUG-007）
- 修复配置总览页首屏与动作面板暴露生成者磁盘路径的问题：改用 `cd <你的克隆目录>` 占位，且占位行不提供复制（DEC-054）
- 配置总览页导航（Tab）下方分隔线由通屏改为内容列宽度，与内容边缘对齐；导航背景与吸顶行为不变（DEC-053）
- 修复干净 runner 上 verdict「下一步」的健康态断言：`Get-PreviewSnapshot` 除 EnvCheck 覆盖外仍按 live 链接注入 WezTerm 动作，健康态 fixture 现显式锁定「无动作」分支（DEC-048 / BUG-006）
- 修复配置总览页在 EnvCheck 失败/非 Windows 时显示绿色「无需处理」的断链：失败态不再出现「无需处理」「没有需要你执行的修复动作」或 ✓，exit 3 / 非 Windows 不再输出 winget 安装动作，健康明细为空时写明「未返回任何检测项」及原因（DEC-046）
- 修复配置总览页 Manual 动作没有可执行入口的问题：`deps.json` 的 `psfzf` 增加 `repair: { type: "deploy" }`，其余 Manual 卡固定显示「重新体检」命令，不再出现空命令卡（DEC-046）
- 修复 CI 干净 runner 上的 P3 断言失败：`Preview.Tests.ps1` 不再依赖「本机无修复动作」的运行时文案，改为断言「处理卡片无非法 `<p>` 嵌套」并按 all-clear（含/不含 note）与动作卡两分支分别校验；本机与模拟缺依赖条件下 Pester 均 226/226（DEC-045 / BUG-005）
- 配置总览页导航滚动高亮同步 `aria-current="location"`，并清理其余项；眉标窄屏圆点贴住第一行品牌文字；`.flash` 不再是死代码，切换主题时提示符框闪一次 200ms 外环（降低动态时省略）；「判决」改为「结论」；「需要你处理」卡片不再嵌套 `<p>`（DEC-044）
- 配置总览页速查行点击复制不再抹掉行内标签、标题与元数据：只 flash 行内 `.qcopy`，1.3 s 后还原，行的 DOM 结构与高度全程不变（DEC-043 / P1）
- 配置总览页折叠行、速查行与导航的键盘焦点环改为内收 4px，不再被 `overflow`/粘顶容器裁掉；所有复制按钮补 `aria-label="复制命令：<命令>"`，工具速查行补工具名，可聚焦名称恰为「复制」的重复项归零（DEC-043 / P2）
- 配置总览页快照状态带的上/下分隔线与浅底由整宽改为内容列宽（1180 居中），两侧不再露出长线；下边线与导航共用一条并去掉导航通宽上边框（DEC-042 / item 52）
- 主题预览改为清单驱动：`brand.prompt` 为 `skipped`（如未安装 oh-my-posh 的干净 runner）时，页面仍从 `groups.json` 显示当前主题与主题文件，并标注「引擎缺失未生效」；主题 pill 按清单全量渲染，文件路径、切换命令与当前标记不再依赖提示符是否渲染成功。`disabled` 的组仍保持「无当前主题」语义（DEC-038 / BUG-004）

## 2026-12-12

### 新增
- 配置总览页支持品牌双主题：夜灯（默认深色）与晨光（浅色），hero 可显式切换、`localStorage` 记忆，首次访问固定夜灯；两套主题各自的对比度报告与 `-Contrast` 门禁
- 配置总览页新增「工具」章节：覆盖 `tools/env/deps.json` 全部 21 项依赖，每项说明定位、用途、常用命令、安装方式与当前状态；默认折叠、命令可复制，并进入快速搜索
- 配置总览页重构为「情境仪表盘」：首屏回答健康/待处理，以下为当前配置、可搜索速查、变更摘要与数据出处；新增需要你处理的可复制命令、五处生效链接实况、启动缓存新鲜度、对比度报告
- 新用户上手指南 `docs/getting-started.md`：只读体检 → 安装部署 → 新窗口验收 → 日常排错，命令、退出码与状态词均标注出处
- README 首屏重构并按 shuxu 优化：3 步快速开始、核心功能速览、目录树与链接修正
- 可选提示符引擎 `brand.prompt.starship`：无字体依赖的 ASCII 提示符，与 oh-my-posh 互斥，`erge profile enable` 一键切换，两端缓存自动刷新
- 可选工具链（不装不影响默认配置）：eza 的 `ll/la/lt`、ripgrep、fd（fzf 默认文件来源）、delta（diff 着色参考）；`sysmon` / `vram-watch` 检测到 bottom / nvitop 时优先使用，否则回退并提示安装

### 变更
- 配置总览页工具章节常用命令由每项 2 条扩充到 3–5 条（共 82 条，DEC-033）：保留仓库原有命令，补充日常高频用法并在描述中标注 PowerShell / Git Bash 差异；调研来源记入决策日志，不显示在页面上
- 配置总览页 chrome 配色从 `TerminalConfig.Palette` 改为 ThemeVault `erge` 夜灯/晨光（DEC-027）；终端侧配色仍由 `TerminalConfig.Palette` 提供，DEC-015 不变
- `tools/env/deps.json` 新增 `summary` / `why` / `usage` / `install` 字段；`-Check` 稳定投影以 `guideHash` 覆盖工具文案，改文案会使校验失败
- 配置总览页「调色板与对比度」附录改为两套主题各一行摘要，逐组明细仍由 `-Contrast` 输出（为新增工具章节保留 250 KB 页面上限）
- 配置总览页体积上限由 250 KB 提高到 300 KB（DEC-031）：工具章节为必需内容、页面保持单文件与零外部请求，保留 300 KB 作为防膨胀预算；50 KB 下限、页面内容与生成逻辑不变
- `tools/New-ConfigPreview.ps1` 拆为入口 + `tools/preview/`（数据/渲染模块 + HTML 模板）；新增 `-Check`（页面内嵌清单与仓库真源比对）与 `-Contrast`（WCAG AA 报告），CI 增加对应步骤
- 启动提速（同机多轮）：Git Bash 登录 p50 1515 → 711 ms；PowerShell 加载 p50 1011 → 755 ms
- PowerShell 改为预生成启动产物（输入变化时自动重建），Bash 分组开关与配色改为生成物
- `erge` 支持关键词过滤与 `erge list`；`erge profile` 支持按行号/区间/组 id 开关，互斥组自动切换并回退默认

### 移除
- 配置总览页删除不能回答固定问题的卡片：模块/脚本清单、`powershell.config.json`、终端尺寸字体对比、Windows Terminal 通用快捷键；相关内容降为文件地图或附录
- 清理 6 个零引用第三方模块（Terminal-Icons、PowerToys.Configure、NerdFonts、Fonts、Admin、DynamicParams），仓库约减 1.3 MB

### 修复
- 配置总览页复审修复：缺依赖 runner 上 `WingetId` 属性缺失导致 CI 红；git 不可用误报干净；`-Check` 漏检 items/主题/模板漂移；主题测试依赖本机 oh-my-posh；JSON 注入、锚点校验、HTML 转义、WezTerm 解析与速查状态等边界问题
- 配置总览页首屏导语不再留孤行（DEC-030）：导语 `max-width` 由 58ch 放宽到 `min(100%, 66em)`，并对导语、区块导语、说明文字与页脚启用 `text-wrap: pretty`；1440/1280/1162/1024 整句一行，390 为两行且末行 13 字
- 配置总览页品牌色分两档（DEC-029）：标题强调词等大字与装饰改用品牌主色（夜灯 `#F2570F`、晨光 `#B84A14`），小字强调用 `--brand-text`（`accent-secondary`）；`-Contrast` 新增两档断言，每套主题 28 → 36 组
- 关闭提示符分组后 Bash 仍加载 oh-my-posh
- 无参数 `ll` / `la` / `lt` 输出为空
- `groups.json` 尾逗号导致非 PowerShell 解析失败；新增严格 JSON 门禁

## 2026-12-02

### 新增
- 配置分组化落地（DEC-015/016/017/018）：`PowerShell/Modules/TerminalConfig.Palette`（语义色名唯一色源）、`TerminalConfig.Groups`（清单校验 + 纯函数计划器 `Get-ProfilePlan`）、`TerminalConfig.Profile`（加载器 `Invoke-ProfilePlan` + 各组实现 + `erge profile`）
- `tools/profile/groups.json`：29 个分组、75 条帮助条目的单一真源；`erge` 帮助文本改由清单渲染，不再维护 here-string 副本
- `tools/profile/Test-GroupManifest.ps1`：schema / naming / referential / conflict 四类校验，CI 强制
- `tools/profile/New-ProfileArtifact.ps1`：由真源生成 `Bash/lib/00-colors.sh` 与 `Bash/lib/05-groups.sh`，`-Check` 供 CI 检测过期
- `erge profile` 命令面：`list` / `disable <id>` / `enable <id>` / `doctor` / `diff`；`doctor` 对缺依赖的组给出 `winget install` 命令与关闭入口
- `profile.local.json`（gitignore）作为用户选择层：纯数据，缺失或损坏时回退全默认
- `tools/env/tests/ProfileGroups.Tests.ps1`：15 项单测（校验器三类错误、计划器四态、调色板契约、生成物一致性）

### 变更
- `Microsoft.PowerShell_profile.ps1` 由 224 行瘦身为约 75 行薄转发层；`PowerShell/erge-tools.ps1` 删除，实现迁入模块
- `Bash/lib/00-colors.sh` 改为生成物；`Bash/lib/10-logo.sh`、`30-welcome.sh` 增加分组开关，颜色优先取语义名、旧名兜底
- `tools/Deploy.ps1` 部署前先生成 Bash 产物；`tools/New-ConfigPreview.ps1` 改为从清单与调色板读数据（不再正则扫 profile 文本）
- CI 新增「分组清单校验与生成物比对」步骤
- `tools/env/deps.json` 新增 `jq`（scope=dev、可选，仅开发/CI 使用，不在 bash 启动路径上）

### 已知代价
- 启动 p50 由 813ms 升至 942ms（同机同法 15 轮，+129ms）；组关闭可回收（关 brand.prompt -283ms、再关 zoxide -206ms）。优化另开任务
- 5 个内部函数改名（`Show-ErgeAiaLogo`→`Write-ErgeLogo` 等），外部引用旧名需改

## 2026-11-30

### 新增
- 新增环境管理阶段 2（执行 / 修复）：`tools/env/TerminalEnv.Apply.psm1`（动作分发、winget 静默安装/升级含超时与重试、链接修复去重、WT 设置写入、JSONL 日志、`-WhatIf`）与 `tools/Invoke-EnvSetup.ps1`（检测后列出带用途的清单、默认全选、编号/区间切换、`-Yes`/`-Only`/`-WhatIf`、执行后复检对比；退出码 0/1/2/3）
- 新增环境管理阶段 1（只读）：`tools/env/deps.json` 声明式依赖清单、`tools/env/TerminalEnv.psm1` 检测与计划模块、`tools/Invoke-EnvCheck.ps1` 体检入口（表格 / `-Json`）。按清单逐项检测命令版本、字体、模块、live 链接与 Windows Terminal 设置，并做功能自检；输出 Install/Upgrade/Repair/Configure/Skip/Manual 计划；退出码 0/1/2/3；不安装、不修改宿主文件
- 新增 `tools/env/tests/`：20 项 Pester 单测与 `Invoke-Tests.ps1`（支持 `-Install` 下载 Pester 5+ / PSScriptAnalyzer 到 `%LOCALAPPDATA%\TerminalConfig\devmodules`，不污染仓库）
- 新增 `tools/Bootstrap.ps1`：新机 / 新 Windows 用户一键引导——检查并安装 PowerShell 7、oh-my-posh、zoxide、bat、fzf、JetBrainsMono NF，调用 `Deploy.ps1` 建当前账户链接，并尽力自动把 Windows Terminal 默认 profile 改为 PowerShell 7、字体改为 `JetBrainsMono NF`（含注释的 `settings.json` 跳过改写并提示）；幂等，可重复执行
- 补登 fzf 为 PSFzf 2.x 运行时依赖（README 依赖清单、AGENTS Toolchain）
- 新增 GitHub Actions CI（`.github/workflows/ci.yml`）：`windows-latest` 上运行 Pester 与 PSScriptAnalyzer，并执行只读干净运行冒烟——`Invoke-EnvCheck.ps1 -Json` 断言 JSON 合法、项数与清单一致、退出码自洽、可自动安装项不判为人工且未创建 live 链接；不执行 winget 安装
- CI 加深：新增入口 dry-run 冒烟（`Invoke-EnvSetup.ps1 -Yes -WhatIf`，断言退出码 0、WhatIf 正常收尾且未写执行日志）与自维护脚本语法解析（`tools/**` 与 `PowerShell/` 根目录，不含 vendored `PowerShell/Modules/`）
- PowerShell 侧新增 `z` / `zi` 的 TAB 补全：按当前词从共享 zoxide 目录库补全，含空格路径自动加单引号，与 Git Bash 侧口径一致
- 开启预测性 IntelliSense：仓库内置 PowerShell 官方 `CompletionPredictor` 0.1.1，profile 把 `PredictionSource` 改为 `HistoryAndPlugin`，输入 `z ` 时自动出现目录候选（按 → 接受），Tab 菜单补全保留
- 新增专用 `ZoxidePredictor`（`PowerShell/Modules/ZoxidePredictor/`）：缓存 zoxide 目录库，输入 `z` 或 `z + 空格` 时自动给出候选，补齐 `CompletionPredictor` 跳过的场景；Tab 仍可循环选择

### 变更
- `tools/Bootstrap.ps1` 改为非交互清单驱动入口：删除重复的依赖列表，统一复用 `tools/env/deps.json` 与执行模块；缺 PowerShell 7 时先安装并自动以 pwsh 重跑，最后复检并列出需人工项
- 环境模块单测由 20 项扩到 35 项，PSScriptAnalyzer 检查范围覆盖 `TerminalEnv.Apply.psm1`、`Invoke-EnvSetup.ps1` 与 `Bootstrap.ps1`
- 欢迎屏硬件行由写死改为启动时探测：PowerShell 读注册表取 CPU 与独显，Git Bash 用 `/proc/cpuinfo` + `nvidia-smi`（缺失回退 `reg.exe`）；换机 / 换用户零改文件
- `go` 的硬件自检与驱动版本行改为实测（`Get-MachineHardwareLabel` + `nvidia-smi` 的 driver_version / CUDA Version）
- `Bash/lib/40-aliases.sh` 的 bsk CLI 路径由写死的 `C:\Users\GigaByte` 改为 `$HOME`；`Bash/.bashrc` 注释同步去掉旧用户名
- `Deploy.ps1` 与 `New-ConfigPreview.ps1` 的系统文档目录改用 `[Environment]::GetFolderPath('MyDocuments')`，适配 OneDrive 重定向的账户
- Windows Terminal 默认 profile 改为 PowerShell 7、默认字体设为 `JetBrainsMono NF`（宿主设置，已由 Bootstrap 支持自动配置）
- `Invoke-EnvSetup.ps1` 向执行模块显式转发 `-WhatIf`，dry-run 保证不再依赖偏好变量的隐式穿透

### 修复
- `Test-Verification` 仅在检测为 `Ok` 时执行功能自检：避免干净机器上 `Missing` 被覆盖成 `Misconfigured`，导致 oh-my-posh / zoxide 的计划退化为 `Manual` 而不被安装；单测增至 36 项

## 2026-10-03

### 新增
- 收编 Git Bash 登录 shell 入口 `~/.bash_profile` 为仓库真源（`Bash/.bash_profile`，内容仅 source `~/.bashrc`），`tools/Deploy.ps1` 新增 2b 段：运行态 `~/.bash_profile` 建成指向仓库的文件符号链接（提权不足降级为 loader 文件）。此前该文件是仓库外的游离普通文件，部署脚本不管理、换机即缺；live 原文件已备份 `~/.bash_profile.bak-20261003-135537`
- zoxide × Git Bash 兼容性实测验证（零改码）：确认 zoxide 0.10.0 官方支持 bash 且仓库已配好可用——`Bash/lib/50-zoxide.sh` 对 init 生成的 `__zoxide_pwd` 的 MSYS 引号 bug 修复必要且有效、PROMPT_COMMAND 链 `[__zoxide_hook, _omp_hook]` 完整、与 PowerShell 共享 `%LOCALAPPDATA%\zoxide\db.zo`、交互式登录 shell 冒烟通过；新增经验 T5（`bash` 解析到 WSL）/ T6（上游 shell-init 在 MSYS 下不可盲信），见 `docs/.ai/experience/terminal/cross-shell-rendering.md`
- Git Bash 侧 zoxide `z`/`zi` 增加 TAB 补全（`Bash/lib/50-zoxide.sh` 内自写 `_zoxide_complete_z`，按前缀从共享目录库补全；上游 init 不生成 bash 补全、官方 `contrib/completions/zoxide.bash` 也只覆盖 `zoxide` 命令本身，均经实测后决定自写）

### 变更
- `AGENTS.md` Commands 部署行补 `~/.bash_profile` 符号链接；`README.md` 目录树与部署说明同步（处置记录见 `docs/.ai/agents-changelog.md`）

## 2026-09-24

### 修复
- CodeBuddy 集成终端里 oh-my-posh unicorn 主题时间段的 Nerd Font 时钟图标渲染为方块字（tofu）：根因在宿主用户设置 `%APPDATA%\CodeBuddy CN\User\settings.json` 缺 `terminal.integrated.fontFamily`（仅有 `terminal.integrated.fontSize`），`editor.fontFamily` 链管不到集成终端；补 `"terminal.integrated.fontFamily": "'JetBrainsMono NF', 'MesloLGS NF', monospace"`（family 名经字体注册表 + InstalledFontCollection 枚举核实，本机为 Nerd Fonts v3 命名，无 `JetBrainsMono Nerd Font`）。此修复落在宿主设置、不在仓库内，仓库配置零改动（详见 `docs/.ai/experience/terminal/cross-shell-rendering.md` G2）

## 2026-09-22

### 新增
- 收编 WezTerm 为第三个终端真源：定制层 `Wezterm/config/`、`Wezterm/events/`（12 个 lua）入仓，运行态 `~/.config/wezterm/{config,events}` 改为指向仓库的目录 junction；基座（入口 `wezterm.lua`、`utils/`、`colors/`、`backdrops/` 与 76M 素材）保留在 upstream clone，不搬进本仓库，仍可 fetch 追更（见 `docs/.ai/decision-log.md` 的 DEC-004）
- `tools/Deploy.ps1` 支持 WezTerm 两个定制目录的幂等接链：已建链则跳过，遇真实目录则先备份原目录再建 junction
- 配置总览页新增「终端配置清单（尺寸 · 字体 · 关键项）」卡：按 WezTerm / PowerShell / Git Bash 三列对比初始窗口尺寸、字体与字号、内边距、改字号是否缩放窗口、提示符、启动横幅、配色来源与真源位置。WezTerm 一列由生成时解析 `Wezterm/config/fonts.lua`、`appearance.lua` 取值，窗口尺寸是对仓库定制层与基座入口全树检索 `initial_size`/`initial_cols`/`initial_rows` 的结果；PowerShell 与 Git Bash 一列改为读宿主（Windows Terminal `settings.json`）的 `fontFace`/`fontSize`/`initialCols`/`initialRows` 实况，未设即写「未设」，不猜默认值
- 配置总览页新增「WezTerm 配置（定制层真源 · 基座留 upstream）」卡片：逐目录显示仓库真源、运行态链接指向与建链状态，并给出收录文件数与 `wezterm --version` 实测版本；WezTerm 键位卡的「真源」表述改为仓库路径（原先指向运行态副本）

### 变更
- WezTerm 字号由 upstream 的 9.75 改为 12（`Wezterm/config/fonts.lua`，Windows 高分屏上过小不可读），并新增初始窗口尺寸 `initial_cols = 120` / `initial_rows = 34`（`Wezterm/config/general.lua`）；此前两项均未设置，新窗口尺寸由 WezTerm 内建默认与上次尺寸决定
- WezTerm 启动不再自动最大化：去掉 `events/gui-startup.lua` 中 upstream 写死的 `maximize()` 调用（它会让新设的 `initial_cols`/`initial_rows` 失效），最大化改由 `Alt+Ctrl+Enter` 手动触发（见 `docs/.ai/decision-log.md` 的 DEC-005）
- `AGENTS.md` 的 Toolchain 新增 WezTerm 行（版本经 `wezterm --version` 实测）、Commands 部署行补 WezTerm junction、Conventions 真源范围由「PowerShell/ 与 Bash/」扩为三终端；处置记录见 `docs/.ai/agents-changelog.md`

## 2026-09-20

### 新增
- 创建 TerminalConfig 仓库，确立为 PowerShell 终端配置的唯一真源
- 从 PSScript 收编 PowerShell 配置到 `Profile/`（`Microsoft.PowerShell_profile.ps1`、`erge-tools.ps1`、自定义 oh-my-posh 主题 `erge-cyberpunk.omp.json`、11 个备选主题 `themes/`）
- 生成协作契约 `AGENTS.md` 与 `docs/.ai/` 过程文档（项目进度、决策日志、调试日志、契约变更记录、初始化报告、经验库）
- 初始化 Git 仓库（默认分支 `main`）与 CodeGraph 索引
- 配置远程仓库 `origin` = `ErgeAIA/TerminalConfig`
- 新增 `config-preview.html`：配置总览页（自包含、暗色赛博风），可视化项目已配置的全部内容——部署形态、当前主题（含 oh-my-posh 真实渲染提示符）、工具链、PSReadLine 键位、别名、Profile/工具函数、Modules、Scripts、powershell.config.json、OKLCH 配色板、变更日志摘要
- 新增 `New-ConfigPreview.ps1` 生成器：实时读取 `Profile/` 产出 `config-preview.html`，与单一真源同步；主题提示符由 oh-my-posh 真实渲染（不可用时降级为样式示意）
- 新增 `Bash/.bashrc`：Git Bash 赛博朋克配置收编为项目权威源（ErgeAIA 像素 Logo + 黄历欢迎屏、别名、zoxide 及 MSYS 修复），Prompt 改用 oh-my-posh 渲染，与 PowerShell 同款主题 `unicorn`；live `~/.bashrc` 为指向本文件的软链接
- 新增 `Deploy.ps1`：一键建立 live 软链接（`Documents\PowerShell` 目录 junction + `~/.bashrc` 文件符号链接，提权不足时降级为 loader）

### 变更
- oh-my-posh 主题路径改为基于 `$PSScriptRoot` 的相对引用，仓库即真源，不再依赖 `$PROFILE` 绝对路径
- 部署方式由「复制三件套」改为「目录 junction 软连接」：live 系统 profile 目录链接到项目 `Profile/`，项目成为唯一权威源；收编 live 独有 `Modules/`、`Scripts/`、`powershell.config.json` 入项目
- oh-my-posh 主题由 erge-cyberpunk 切换为 unicorn（仍经 `$PSScriptRoot` 相对引用 `themes/unicorn.omp.json`）；erge-cyberpunk 保留为备选主题
- 修复 `config-preview.html`：提示符字体栈自动探测已安装 Nerd Font（如 `JetBrainsMono NF`）以正确渲染图标字形，并剥离 oh-my-posh 输出的 OSC 窗口标题转义序列

- 修复 `config-preview.html` 主题预览三处问题：① 抓取 oh-my-posh 输出统一按 UTF-8 解码（改用独立进程 + `StandardOutputEncoding`，原先在 GBK 控制台下整体乱码）；② 每套主题渲染前固定 `POSH_THEME`，避免继承终端环境导致 `--config` 失效、12 套主题全部渲染成同一个；③ ANSI 转换器支持背景色/反显/256 色，还原 powerline 色条，并折叠右对齐填充的长空格
- 新增 `.vscode/settings.json`：把集成终端字体设为 Nerd Font（`JetBrainsMono NF`），修复 CodeBuddy/VS Code 集成终端里 oh-my-posh 图标字形回退成中文乱码的问题
- 美化 `config-preview.html`：重写为统一强调色（青）/锁定暗色/单一圆角体系的结构化页面；变更日志由源码 `<pre>` 改为解析 `CHANGELOG.md` 的结构化 HTML 渲染；主题选择器改为胶囊式并修正此前错位（标签与实际布局不符）的问题
- 升级 `config-preview.html` 为「终端配置手册」：手册各分组改为手风琴（首个展开、其余收起）；新增左侧浮动跳转菜单（由卡片标题自动生成、点击平滑滚动 + 滚动高亮）；当前主题名独立成行；Git Bash 卡片改为展示权威源文件与软链接部署状态；渲染失败的主题不再进入切换列表；WezTerm 快捷键改为读取本机真实 `bindings.lua`
- 目录按终端整理：`Profile/` → `PowerShell/`（live junction 同步重建指向新路径）；仓库工具（`Deploy.ps1`、`New-ConfigPreview.ps1`）从根目录移入 `tools/`；新增 `docs/.ai/agents-changelog.md`
- Git Bash 配置模块化：`.bashrc` 收敛为入口（非交互守卫 + 解析仓库根 + 按序加载模块），功能拆分为 `Bash/lib/` 下 `00-colors` / `10-logo` / `20-fortune` / `30-welcome` / `40-aliases` / `50-zoxide` / `60-prompt` 七个模块，对齐 PowerShell 的分离式写法
- Git Bash 欢迎屏的 ErgeAIA 像素 Logo 改为按终端宽度**自动水平居中**（对齐 PowerShell 的 `Get-CenteredIndent` 逻辑），窗口过窄放不下方块 Logo 时降级为单行 `⚡ ERGEAIA`，避免折行

### 移除
- 删除 `archive/` 归档目录（旧 PSScript 资料，含会误导 AI 的旧 `AGENTS.md`/`CLAUDE.md`）
