# ==========================================
# Erge 工具函数（由 profile 按需加载）
# 依赖 profile 中的颜色变量（$neonPink 等），请勿脱离 profile 单独运行
# ==========================================

# ==========================================
# 环境初始化函数
# ==========================================
function global:go {
    Clear-Host
    Write-Host ("`n" + $gray + '  >>> 正在初始化 Erge AI 开发环境... ' + $reset)
    Start-Sleep -Milliseconds 600
    $hwLabel = if (Get-Command Get-MachineHardwareLabel -ErrorAction SilentlyContinue) { Get-MachineHardwareLabel } else { '本机' }
    Write-Host ($neonWhite + '  >>> 硬件自检：' + $hwLabel + ' ' + $neonGreen + '[OK]' + $reset)
    Start-Sleep -Milliseconds 400
    if (Get-Command nvidia-smi -CommandType Application -ErrorAction SilentlyContinue) {
        $drv = (nvidia-smi --query-gpu=driver_version --format=csv,noheader 2>$null | Select-Object -First 1)
        $cuda = ([regex]::Match((nvidia-smi 2>$null | Out-String), 'CUDA Version:\s*([\d.]+)')).Groups[1].Value
        Write-Host ($neonWhite + '  >>> 驱动版本：' + $drv + $(if ($cuda) { ' | CUDA: ' + $cuda } else { '' }) + ' ' + $neonGreen + '[OK]' + $reset)
    } else {
        Write-Host ($gray + '  >>> 驱动版本：未检测到 nvidia-smi，跳过' + $reset)
    }
    Start-Sleep -Milliseconds 400
    Write-Host ($neonWhite + '  >>> 系统协议：' + $electricPurple + '赛博黄历模式 已开启' + $reset)
    Start-Sleep -Milliseconds 500
    Write-Host ("`n" + $gray + '  ==================================================' + $reset)
    Write-Host ('      ' + $fluorescentOrange + '今日宜：出大片，爆显存，涨粉丝！' + $reset)
    Write-Host ('      ' + $cyberBlue + '欢迎来到 Erge 的工作站，咱们开干！' + $reset)
    Write-Host ($gray + '  ==================================================`n ' + $reset)
}

# ==========================================
# 帮助函数
# ==========================================
function global:erge {
    Clear-Host
    Write-Host ''
    Show-ErgeAiaLogo
    Write-Host ''

    $helpText = @"

  $($neonYellow)🐍 UV 包管理$($reset)
  $($gray)==========================================$($reset)
  $($cyberBlue)uv python install 3.13$($reset)        安装 Python 3.13
  $($cyberBlue)uv python pin 3.13$($reset)            固定项目 Python 版本
  $($cyberBlue)uv init$($reset)                      初始化新项目
  $($cyberBlue)uv venv$($reset)                      创建虚拟环境
  $($cyberBlue)uv run main.py$($reset)               执行脚本（自动激活环境）
  $($cyberBlue)uv add matplotlib$($reset)            安装依赖库

  $($neonGreen)🔧 UV 工具管理$($reset)
  $($gray)==========================================$($reset)
  $($cyberBlue)uv tool install ruff$($reset)         安装全局工具
  $($cyberBlue)uv tool upgrade ruff$($reset)         升级工具
  $($cyberBlue)uv tool list$($reset)                 列出已安装工具
  $($cyberBlue)uv tool uninstall ruff$($reset)       卸载工具

  $($neonPink)🤖 OpenClaw 助手$($reset)
  $($gray)==========================================$($reset)
  $($cyberBlue)openclaw status$($reset)              查看服务状态
  $($cyberBlue)openclaw tui$($reset)                 打开终端聊天界面
  $($cyberBlue)openclaw gateway restart$($reset)     重启网关服务
  $($cyberBlue)openclaw doctor$($reset)              一键诊断问题
  $($cyberBlue)openclaw logs$($reset)                查看运行日志
  $($cyberBlue)/new$($reset)                         TUI内：开启新对话
  $($cyberBlue)/compact$($reset)                    TUI内：压缩上下文（省Token）
  $($cyberBlue)/status$($reset)                     TUI内：查看用量统计

  $($neonCyan)🐧 WSL2 子系统$($reset)
  $($gray)==========================================$($reset)
  $($cyberBlue)wsl --list --verbose$($reset)         查看发行版及状态
  $($cyberBlue)wsl -d Ubuntu-24.04$($reset)          启动指定发行版
  $($cyberBlue)wsl --shutdown$($reset)               关闭所有 WSL 实例
  $($cyberBlue)cd ~ && ls -la$($reset)                回家目录 / 显示隐藏文件
  $($cyberBlue)sudo apt update && sudo apt full-upgrade -y$($reset) 更新系统软件
  $($cyberBlue)sudo systemctl stop openclaw$($reset)  关闭 openclaw 服务

  $($neonYellow)🦙 Ollama 本地模型$($reset)
  $($gray)==========================================$($reset)
  $($cyberBlue)ollama -v$($reset)                    查看 Ollama 版本
  $($cyberBlue)ollama list$($reset)                  列出已下载模型
  $($cyberBlue)ollama pull 模型$($reset)           下载指定模型
  $($cyberBlue)ollama run 模型$($reset)            交互式运行模型
  $($cyberBlue)ollama rm 模型$($reset)             删除模型
  $($cyberBlue)ollama ps$($reset)                   查看运行中的模型

  $($neonPink)📂 基础导航$($reset)
  $($gray)==========================================$($reset)
  $($cyberBlue)cd 路径$($reset)       切换目录
  $($cyberBlue)cd ..$($reset)          返回上级目录
  $($cyberBlue)cd ~$($reset)           返回用户主目录
  $($cyberBlue)ls$($reset)             列出当前目录文件
  $($cyberBlue)cls$($reset)            清屏

  $($neonYellow)📁 文件操作$($reset)
  $($gray)==========================================$($reset)
  $($cyberBlue)code .$($reset)                     用 VSCode 打开当前文件夹
  $($cyberBlue)notepad 文件$($reset)              用记事本打开文件
  $($cyberBlue)copy 源 目标$($reset)            复制文件
  $($cyberBlue)move 源 目标$($reset)            移动/重命名文件
  $($cyberBlue)del 文件$($reset)                  删除文件
  $($cyberBlue)mkdir 目录$($reset)                创建新目录

  $($neonGreen)⚡ 高频增强命令$($reset)
  $($gray)==========================================$($reset)
  $($cyberBlue)ren 旧名 新名$($reset)            重命名文件/文件夹
  $($cyberBlue)type 文件$($reset)                 查看文件内容（Get-Content 别名）
  $($cyberBlue)tree /F$($reset)                     显示目录树结构
  $($cyberBlue)robocopy 源 目标 /E$($reset)      高级复制（保留属性/子目录）
  $($cyberBlue)gci -r -file | measure$($reset)       统计当前目录文件总数（gci = Get-ChildItem）
  $($cyberBlue)gci -r -fi *.py | sls 关键词$($reset)  递归搜索Python文件中的关键词
  $($cyberBlue)echo 内容 > 文件.txt$($reset)       写入内容到文件（覆盖）
  $($cyberBlue)echo 内容 >> 文件.txt$($reset)      追加内容到文件

  $($neonPink)📦 pnpm / npm 包管理$($reset)
  $($gray)==========================================$($reset)
  $($cyberBlue)pnpm install$($reset)                  安装依赖
  $($cyberBlue)pnpm add <pkg>$($reset)               添加依赖（npm 用 install）
  $($cyberBlue)pnpm add -D <pkg>$($reset)            添加开发依赖（npm 用 install -D）
  $($cyberBlue)pnpm add -g <pkg>$($reset)            全局安装（npm 用 install -g）
  $($cyberBlue)pnpm remove <pkg>$($reset)            卸载依赖（npm 用 uninstall）
  $($cyberBlue)pnpm remove -g <pkg>$($reset)          全局卸载（npm 用 uninstall -g）
  $($cyberBlue)pnpm up <pkg>$($reset)                更新指定依赖（npm 用 update）
  $($cyberBlue)pnpm up -g <pkg>$($reset)              全局更新指定包（npm 需用 install -g <pkg> 重新安装）
  $($cyberBlue)pnpm up$($reset)                     更新全部依赖（npm 用 update）
  $($gray)npm install -g npm-check; npm-check -gu$($reset)  批量更新全局包（需先装 npm-check）
  $($cyberBlue)pnpm list -g$($reset)                 查看全局包
  $($cyberBlue)pnpm outdated$($reset)                查看过时包
  $($cyberBlue)pnpm rebuild$($reset)                 重新构建（pnpm 独有）
  $($cyberBlue)pnpm store status$($reset)            查看 store 状态（pnpm 独有）
  $($cyberBlue)pnpm import$($reset)                  从 npm 迁移（pnpm 独有）
  $($cyberBlue)pnpm prune$($reset)                  清理无用依赖（pnpm 独有）
  $($cyberBlue)pnpm run <script>$($reset)            运行脚本
  $($cyberBlue)pnpm init$($reset)                   初始化项目
  $($cyberBlue)pnpm publish$($reset)                 发布包

  $($neonGreen)🖥️ 系统/环境检查$($reset)
  $($gray)==========================================$($reset)
  $($cyberBlue)nvidia-smi$($reset)           查看显卡状态/显存占用
  $($cyberBlue)nvcc -V$($reset)              查看 CUDA 版本
  $($cyberBlue)python --version$($reset)     查看 Python 版本
  $($cyberBlue)pip list$($reset)             查看已安装的 Python 包
  $($cyberBlue)tasklist /fi imagename eq python.exe$($reset)  查看 Python 进程
  $($cyberBlue)ps | sort cpu -d | select -f 10$($reset)  查看CPU占用Top10进程
  $($cyberBlue)winget list$($reset)                   查看已安装应用

  $($neonPink)🛠️ 监控工具$($reset)
  $($gray)==========================================$($reset)
  $($cyberBlue)vram-watch$($reset)                  实时监控显存占用
  $($cyberBlue)sysmon$($reset)                      综合监控（CPU/内存/显存）
  $($cyberBlue)Ctrl+C$($reset)                      退出任意监控工具
"@
    Write-Host $helpText
    Write-Host ''
}

# ==========================================
# GPU 显存信息获取（内部辅助函数）
# ==========================================
function global:Get-GpuMemoryInfo {
    try {
        if (-not (Get-Command nvidia-smi -CommandType Application -ErrorAction SilentlyContinue)) {
            return $null
        }
        $info = nvidia-smi --query-gpu=memory.used,memory.total --format=csv,noheader,nounits 2>$null
        if (-not $info) { return $null }
        # 多 GPU 时只取第一行
        $firstLine = ($info -split "`n")[0].Trim()
        $used, $total = $firstLine -split '\s*,\s*'
        if (-not ($used -and $total)) { return $null }
        $usedInt = [int]$used
        $totalInt = [int]$total
        $percent = [math]::Round(($usedInt / $totalInt) * 100, 1)
        return [PSCustomObject]@{ Used = $usedInt; Total = $totalInt; Percent = $percent }
    }
    catch { return $null }
}

# ==========================================
# 系统监控函数
# ==========================================
function global:sysmon {
    Write-Host ($cyberBlue + '🔍 启动 Erge 系统监控... (Ctrl+C 退出)' + $reset)
    try {
        while ($true) {
            Clear-Host
            Write-Host ($neonYellow + '⏱️ ' + $(Get-Date -Format 'HH:mm:ss') + ' | 🖥️ Erge Monitor' + $reset)
            Write-Host ($gray + '------------------------------------------' + $reset)

            $cpu = (Get-Counter '\Processor(_Total)\% Processor Time' -ErrorAction SilentlyContinue).CounterSamples.CookedValue
            if ($null -ne $cpu) {
                Write-Host ($neonWhite + '🧠 CPU: ' + $([math]::Round($cpu, 1)) + '%' + $reset)
            }
            else {
                Write-Host ($gray + '🧠 CPU: 无法获取信息' + $reset)
            }

            $gpu = Get-GpuMemoryInfo
            if ($gpu) {
                if ($gpu.Percent -gt 90) { $gpuColor = $laserRed }
                elseif ($gpu.Percent -gt 75) { $gpuColor = $fluorescentOrange }
                else { $gpuColor = $neonGreen }
                Write-Host ($gpuColor + '🎮 显存：' + $gpu.Used + 'MB / ' + $gpu.Total + 'MB (' + $gpu.Percent + '%)' + $reset)
            }
            else {
                Write-Host ($gray + '🎮 GPU: 暂时无法获取信息' + $reset)
            }

            Start-Sleep -Seconds 2
        }
    }
    catch [System.Management.Automation.PipelineStoppedException] { }
    catch {
        Write-Host ($laserRed + '❌ 监控过程中发生错误: ' + $($_.Exception.Message) + $reset)
    }
}

# ==========================================
# 显存监控函数
# ==========================================
function global:vram-watch {
    Write-Host ($cyberBlue + '🎮 启动显存监控... (Ctrl+C 退出)' + $reset)
    try {
        while ($true) {
            Clear-Host
            Write-Host ($neonYellow + '⏱️ ' + $(Get-Date -Format 'HH:mm:ss') + ' | 🎮 Erge 显存监控' + $reset)
            Write-Host ($gray + '------------------------------------------' + $reset)

            $gpu = Get-GpuMemoryInfo
            if ($gpu) {
                if ($gpu.Percent -gt 90) { $color = $laserRed }
                elseif ($gpu.Percent -gt 75) { $color = $fluorescentOrange }
                else { $color = $neonGreen }
                Write-Host ($color + '已用: ' + $gpu.Used + 'MB / ' + $gpu.Total + 'MB  |  占用: ' + $gpu.Percent + '%' + $reset)
                Write-Host ($gray + '💡 提示: 大于90%建议检查是否有残留进程' + $reset)
            }
            else {
                Write-Host ($gray + '🎮 GPU: 无法获取显存信息' + $reset)
            }

            Start-Sleep -Seconds 2
        }
    }
    catch [System.Management.Automation.PipelineStoppedException] { }
    catch {
        Write-Host ($laserRed + '❌ 监控过程中发生错误: ' + $($_.Exception.Message) + $reset)
    }
}
