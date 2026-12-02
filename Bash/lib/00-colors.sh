# ==========================================
# 颜色配置（ANSI 24-bit True Color）
# 模块：00-colors.sh
#
# 本文件由 tools/profile/New-ProfileArtifact.ps1 从调色板生成，请勿手改。
# 真源：PowerShell/Modules/TerminalConfig.Palette/TerminalConfig.Palette.psm1
# ==========================================
ESC=$'\033'
reset="${ESC}[0m"

# 语义名 brand（旧名 electricPurple）
brand="${ESC}[38;2;193;137;252m"
electricPurple="${brand}"

# 语义名 accent（旧名 neonPink）
accent="${ESC}[38;2;251;108;160m"
neonPink="${accent}"

# 语义名 info（旧名 neonCyan）
info="${ESC}[38;2;0;188;197m"
neonCyan="${info}"

# 语义名 link（旧名 cyberBlue）
link="${ESC}[38;2;59;156;246m"
cyberBlue="${link}"

# 语义名 ok（旧名 neonGreen）
ok="${ESC}[38;2;17;188;109m"
neonGreen="${ok}"

# 语义名 warn（旧名 fluorescentOrange）
warn="${ESC}[38;2;230;152;37m"
fluorescentOrange="${warn}"

# 语义名 danger（旧名 laserRed）
danger="${ESC}[38;2;233;110;80m"
laserRed="${danger}"

# 语义名 highlight（旧名 neonYellow）
highlight="${ESC}[38;2;183;184;64m"
neonYellow="${highlight}"

# 语义名 text（旧名 neonWhite）
text="${ESC}[38;2;219;215;205m"
neonWhite="${text}"

# 语义名 muted（旧名 gray）
muted="${ESC}[38;2;102;105;111m"
gray="${muted}"
