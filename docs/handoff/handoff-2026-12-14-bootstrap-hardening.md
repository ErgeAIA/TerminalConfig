---
title: Bootstrap 加固：依赖版本下限、PATH 原类型回写、哈希校验与临时名
type: handoff
project: TerminalConfig
updated: 2026-12-14
description: >
  修复 Bootstrap 评审的 4 个 Important 与 4 个指定 Minor；
  新增公共模块 BootstrapCommon，Pester 335/335，PSScriptAnalyzer clean。
---

# 交接：Bootstrap 加固（DEC-061）

## 背景

Bootstrap 只读代码评审结论 Needs changes：0 Critical / 4 Important / 9 Minor。本轮修 4 个 Important（依赖只比包名、文档顺序矛盾、PATH 回写破坏 `REG_EXPAND_SZ`、固定临时名且无哈希校验）与 4 个指定 Minor（`MsiSwitches` 死属性、winget 别名等待过短、`Get-Command` 未限定 Application、下载异常残留半截文件），为 v0.1.2 扫清阻断。不改第 0 / 0.5 步顺序、不改 `VERSION`、不动 `tools/preview/**` 与 `deps.json` 项。

## 改动

| 位置 | 改动 |
| ---- | ---- |
| `tools/env/BootstrapCommon.psm1`（新增） | `Join-BootstrapPathText` 纯函数；`Get/Set-BootstrapUserPathValue` 注册表薄封装（`DoNotExpandEnvironmentNames`、按原 `REG_EXPAND_SZ`/`REG_SZ` 写回）；`Add-BootstrapUserPath`（已包含不写、保留空段、>32767 跳过并警告）；`Get-BootstrapTempFilePath`（GUID）；`Read-BootstrapTextFile`（UTF-8/UTF-16 BOM）；`Get-BootstrapHashFromText` / `Get-BootstrapFileHash` / `Test-BootstrapFileHash` |
| `tools/env/PwshBootstrap.psm1` | 删除 `MsiSwitches`，新增 `Get-PwshBootstrapMsiArgumentList` 并由 `Install-PwshBootstrapMsi` 使用；`Get-Command -CommandType Application`；MSI/ZIP 临时名改 GUID；下载 `hashes.sha256` 后按文件名校验 SHA-256（摘要不可用则警告继续，不匹配立即中止）；下载异常清理半截文件；用户 PATH 委托公共模块 |
| `tools/env/WingetBootstrap.psm1` | 依赖按版本下限判断（VCLibs 14.0.33519.0 / UWPDesktop 14.0.33728.0 / WindowsAppRuntime 8000.616.304.0），`Detail` 写明已装与要求；可选解析 `DesktopAppInstaller_Dependencies.json` 覆盖下限；bundle/依赖 zip 与发布方 64 字节摘要文件比对；临时文件/解压目录改 GUID；别名等待默认 30s / 2s 并可读，失败文案区分已注册未生效；`Get-Command -CommandType Application`；下载异常清理半截文件 |
| `tools/env/tests/*` | 新增 `BootstrapCommon.Tests.ps1`；更新 `Bootstrap.Tests.ps1`、`WingetBootstrap.Tests.ps1`、`Invoke-Tests.ps1`（测试与 lint 清单） |
| `README.md` / `docs/getting-started.md` / `CHANGELOG.md` | 文档改为真实顺序（先 PowerShell 7、再 winget），说明无管理员时 MSI 权限失败回退官方 ZIP + 用户 PATH；CHANGELOG 不改历史条目，另加当日「修复」条 |

## 门禁（实际输出）

```text
$ pwsh -NoProfile -File tools/env/tests/Invoke-Tests.ps1 -Lint
Tests Passed: 335, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
PSScriptAnalyzer: clean

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Check -Share
OK: 页面与清单真源一致（301.4 KB · stable=a9fb19fb8587）

$ pwsh -NoProfile -File tools/profile/Test-GroupManifest.ps1
OK ... groups=20 helpGroups=14 total=34

$ pwsh -NoProfile -File tools/profile/New-ProfileArtifact.ps1 -Check
OK 生成物与真源一致

$ pwsh -NoProfile -File tools/New-ConfigPreview.ps1 -Contrast
OK: 夜灯 40 组全部达标（最低 3.91:1）
OK: 晨光 40 组全部达标（最低 3.45:1）
```

真实发布摘要文件解析探测（只下载摘要，不下载大资产）：

```text
winget-bundle -> b2e5161a4e767b18965712a709ddb1b9c01e277a315deb0e125637fa2e627a3c
winget-deps   -> 30201a7a84d2204ec2f22729794f86f726cde5c6f33437d1e54a2bc113b500a0
pwsh msi      -> 630c66f5d33cc658b30a3d1df597da9a02324a8704f4a912d20a99a09ab9db87
pwsh zip      -> 6be9b24d7675e053209e4c7a388f01524d95c8eb083523b45ee40523d91a463a
```

PR：[#4](https://github.com/ErgeAIA/TerminalConfig/pull/4)。首个 PR CI run
[49218668260](https://github.com/ErgeAIA/TerminalConfig/actions/runs/49218668260)
success：干净 runner **331 passed / 0 failed / 4 skipped**（跳过 live 链接与提示符引擎用例），
PSScriptAnalyzer clean，`-Check -Share` stable `a9fb19fb8587` 一致。

## 未验证与后续

- Windows Sandbox / 干净机器上的真实安装全流程（`Add-AppxPackage`、`msiexec`、真实大文件哈希耗时未实跑）。
- arm64 实机；发布方 `DesktopAppInstaller_Dependencies.json` 是否存在及 schema（当前按可选、失败回退内置常量）。
- 本轮文档提交会再触发一次 PR CI，需以最终 HEAD 的 run 为准。
