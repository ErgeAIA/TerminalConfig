local wezterm = require('wezterm')

-- local font_family = 'Maple Mono NF'
local font_family = 'JetBrainsMono Nerd Font Mono'
-- local font_family = 'CartographCF Nerd Font'

-- Windows 侧原为 upstream 的 9.75，在 2K/4K 屏上过小到不可读；两侧统一 12
local font_size = 12

---@type Config
return {
   font = wezterm.font({ family = font_family }),
   font_size = font_size,

   --ref: https://wezfurlong.org/wezterm/config/lua/config/freetype_pcf_long_family_names.html#why-doesnt-wezterm-use-the-distro-freetype-or-match-its-configuration
   freetype_load_target = 'Normal', ---@type 'Normal'|'Light'|'Mono'|'HorizontalLcd'
   freetype_render_target = 'Normal', ---@type 'Normal'|'Light'|'Mono'|'HorizontalLcd'
}
