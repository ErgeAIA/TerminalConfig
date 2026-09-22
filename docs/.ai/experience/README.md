---
title: 可复用经验库
type: experience-index
project: TerminalConfig
updated: 2026-09-22
description: >
  从本项目开发过程蒸馏出的可复用经验总索引。
  AI 在本文件新增或修改任何条目后，必须同步更新 frontmatter 的 updated 字段为当日日期（YYYY-MM-DD）。
---

# 可复用经验库

> 从本项目开发过程蒸馏而来。条目分三级：🔴 红线（任何项目成立）/ 🟡 倾向（风格偏好，按语境采纳）/ 🟢 参数（仅本项目，**换项目必须替换**）。
> 维护：`vibe-distill`；修订记 [changelog.md](./changelog.md)。

## 适用范围

来自「多终端配置以单一仓库为真源」这一场景：Windows 上的 PowerShell 7 与 Git Bash（MSYS），依赖 oh-my-posh / zoxide / PSFzf 等外部运行时，生效位置是用户目录下的固定路径。

换项目时必须重新判定的前提：

- 生效路径能否由用户自己写入（企业机策略可能禁止建符号链接）
- 目标平台是否支持链接语义（junction 免提权、符号链接需提权，二者不通用）
- 终端是否交互式（非交互 shell 里宽度、颜色、清屏全部不可信）

## 使用步骤

1. 先看下方「🔴 速查」——红线问题优先修
2. 按主题进 [`terminal/README.md`](./terminal/README.md) 取该域条目清单
3. 命中 🟢 参数时，先核对是否适用于当前技术栈，不适用就替换，**不盲抄**

## 🔴 速查

| # | 红线 | 详见 |
|---|---|---|
| R1 | 配置真源在仓库，运行态一律做成链接，不做复制式部署 | 见 [`terminal/single-source-links.md`](./terminal/single-source-links.md) |
| R2 | 声称「部署已生效」前必须核验链接类型与指向，不能只看文件存在 | 见 [`terminal/single-source-links.md`](./terminal/single-source-links.md) |

## 主题索引

| 主题 | 内容 | 条目数 |
|---|---|---|
| [terminal](./terminal/README.md) | 终端配置的真源部署形态与跨 shell 渲染 | 🔴2 / 🟡4 / 🟢1 |

## 外送汇总的前置条件

本目录可作为基料交给外部知识系统蒸馏。为保证对方能解析，**每条必须齐全**：

- 主张 / 适用 / Why / How / 反例
- 事实源：commit 区间、`DEC-NNN`、`BUG-NNN` 或实测数字

**不入汇总的**：

- 🟢 参数——数值只对当前项目成立，进汇总会污染其它项目
- 项目名、绝对路径、账号等可识别信息
