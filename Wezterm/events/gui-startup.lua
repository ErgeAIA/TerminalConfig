local wezterm = require('wezterm')
local mux = wezterm.mux

local M = {}

M.setup = function()
   wezterm.on('gui-startup', function(cmd)
      -- upstream 在此处强制 window:gui_window():maximize()，会盖掉 initial_cols/rows；
      -- 去掉后新窗口按 config.general 的初始尺寸打开，需要最大化用 Alt+Enter
      mux.spawn_window(cmd or {})
   end)
end

return M
