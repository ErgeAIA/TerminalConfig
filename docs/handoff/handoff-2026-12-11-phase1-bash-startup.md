---
title: 终端优化 Phase 1 收口：Git Bash 启动加速与回车卡顿治理
type: handoff
project: TerminalConfig
updated: 2026-12-11
description: >
  Phase 1 已完成代码与实测，等待用户开真实窗口验证观感；Phase 2–6 未开始。
  本文件只写读不到的部分：实测数据、实现取舍、待拍板项与恢复方式。
---

# 交接：终端优化 Phase 1

决策与验证摘要见 `docs/.ai/decision-log.md` 的 `DEC-019` 与 `docs/.ai/project-progress.md` 的 2026-12-11 条目，勿复述。

## 本次改动的文件

- 新增 `Bash/lib/01-cache.sh`：共享缓存根解析（`%LOCALAPPDATA%\TerminalConfig\cache`）、原子写入。
- 改 `Bash/lib/10-logo.sh`、`20-fortune.sh`、`30-welcome.sh`、`50-zoxide.sh`、`60-prompt.sh`。
- 新增 `tools/Measure-Startup.ps1`：10 轮 `bash --login -i -c exit`，输出 p50/p95。
- 生成物 `Bash/lib/05-groups.sh` 与 `profile.local.json` 已恢复原样（验收用的临时 disable 已撤销，哈希核对一致）。

## 实测数据（同机、同法、同日）

- 基线 10 轮：1515.2 / 1382.1 / 1351.1 / 1377.3 / 1567.6 / 1515.2 / 1540.7 / 1614.3 / 1310.7 / 1735.1 ms；p50 **1515.2ms**，p95 1735.1ms。
- 改动后 warm 10 轮：912.9 / 657.8 / 684.2 / 640.5 / 711.1 / 676.5 / 682.5 / 845.8 / 869.8 / 922.8 ms；p50 **711.1ms**（-53.1%），p95 922.8ms。
- 清空缓存后 10 轮：首轮 **1732.5ms**（探测硬件 + 写三份缓存），其后 624.6–781.6ms，p50 677.5ms。即缓存生成是一次性成本。
- 模块分解（改动前 → 后）：30-welcome 568–664ms → ~120ms；60-prompt 187–224ms → ~80ms；50-zoxide 117–169ms → 118–138ms（含一次 `cygpath`）；20-fortune 去掉 `date`；10-logo 在真实 tty 下由 `stty|awk` 两进程降为 0（`$COLUMNS` 命中）或 1（降级）。
- 每次回车：zoxide hook 64ms（基线，10 轮均值 63.9ms）→ 首轮 `cd` 后约 0.10–0.17ms；omp 提示符渲染仍是主要成本（TerminalConfig 224ms、AIVault 287ms、python 目录 143ms）。

## 实现要点（易踩坑）

- `__zoxide_pwd` 在 `$(...)` 里执行，函数内缓存在子 shell 里丢失；必须重写 `__zoxide_hook` 才能让缓存变量留在父 shell。
- omp 的 init 输出是**单行、分号分隔**，缓存时按 `;` 切段替换 `POSH_SESSION_ID`，不能按整行替换（会吞掉 `POSH_CONFIG` 与 `source`）。
- omp 会话 ID 每次 shell 重新生成；不要让多个 shell 共用同一 session cache。
- 缓存校验不用 `stat`/`--version` 之类的外部命令，靠 bash `-nt` + 首部格式/路径字符串比较；升级检测依赖 exe mtime。
- 缓存命中路径没有任何外部进程；`cygpath -u` 只在第一次需要缓存目录时跑一次。

## 待用户拍板 / 未验证

1. 真实 Git Bash 窗口的提示符观感、回车体感、omp segment 渲染（本环境非交互，测不到）。
2. `__zoxide_pwd` 的仓库覆盖现在只为缓存存在（zoxide 0.11.0 已修上游 bug）；删不删需用户决定，本次未删。
3. 启动期 `clear` 仍是外部进程（约 40–60ms），可改为内建转义序列，但不在本阶段授权范围。
4. 硬件缓存无 TTL；换 CPU/GPU 后需执行 `_erge_refresh_hardware`。是否需要加 TTL 待定。
5. 缓存失效的「mtime 变化」分支未做破坏性实测（只实测了缓存损坏回退与冷启动生成），逻辑依赖 `-nt`。

## 恢复方式

删除 `%LOCALAPPDATA%\TerminalConfig\cache\` 即回到「无缓存」状态：下次启动重新探测并写缓存；若改坏某个缓存文件，启动会自动回退原 `eval` 写法并重写，无需手改。要完全回退本次改动，`git revert` 对应提交即可，`profile.local.json` 未改动。

## 下一步

Phase 2 起（PowerShell 侧编译期静态产物）必须在用户确认 Phase 1 观感后开始；本阶段未触碰 `PowerShell/`、`Wezterm/`、`AGENTS.md`。
