local wezterm = require('wezterm')
local umath = require('utils.math')
local Cells = require('utils.cells')
local OptsValidator = require('utils.opts-validator')

local nf = wezterm.nerdfonts
local attr = Cells.attr

---Nil-safe Nerd Font glyph lookup. wezterm.nerdfonts is generated from the
---Nerd Fonts cheatsheet; some names (e.g. fa_computer) simply do not exist in
---the table and would evaluate to nil. This guarantees we never concatenate a
---nil value and crash module load.
---@param field string
---@param fallback string
---@return string
local function icon_or(field, fallback)
   local g = nf[field]
   if g == nil or g == '' then
      return fallback
   end
   return g
end

---@alias Event.RightStatusOptionsInput { date_format?: string }

---@alias Event.RightStatusOptions { date_format: string }

---Setup options for the right status bar
---@type OptsValidator
local EVENT_OPTS = OptsValidator:new({
   {
      name = 'date_format',
      type = 'string',
      default = '%a %H:%M:%S',
   },
})

local M = {}

local ICON_SEPARATOR = icon_or('oct_dash', '|')
local ICON_DATE = icon_or('fa_calendar', '')
local ICON_HOST = icon_or('fa_desktop', 'WS') -- workspace/host (fa_computer DNE)
local ICON_DIR = icon_or('fa_folder_open', 'DIR') -- current working dir
local ICON_CPU = icon_or('fa_microchip', 'CPU')
local ICON_MEM = icon_or('fa_memory', 'MEM')

---@type string[]
local discharging_icons = {
   nf.md_battery_10,
   nf.md_battery_20,
   nf.md_battery_30,
   nf.md_battery_40,
   nf.md_battery_50,
   nf.md_battery_60,
   nf.md_battery_70,
   nf.md_battery_80,
   nf.md_battery_90,
   nf.md_battery,
}
---@type string[]
local charging_icons = {
   nf.md_battery_charging_10,
   nf.md_battery_charging_20,
   nf.md_battery_charging_30,
   nf.md_battery_charging_40,
   nf.md_battery_charging_50,
   nf.md_battery_charging_60,
   nf.md_battery_charging_70,
   nf.md_battery_charging_80,
   nf.md_battery_charging_90,
   nf.md_battery_charging,
}

---@type table<string, Cells.SegmentColors>
-- stylua: ignore
local colors = {
   date      = { fg = '#fab387', bg = 'rgba(0, 0, 0, 0.4)' },
   battery   = { fg = '#f9e2af', bg = 'rgba(0, 0, 0, 0.4)' },
   separator = { fg = '#74c7ec', bg = 'rgba(0, 0, 0, 0.4)' },
   host      = { fg = '#89b4fa', bg = 'rgba(0, 0, 0, 0.4)' },
   cwd       = { fg = '#a6e3a1', bg = 'rgba(0, 0, 0, 0.4)' },
   cpu       = { fg = '#f38ba8', bg = 'rgba(0, 0, 0, 0.4)' },
   mem       = { fg = '#cba6f7', bg = 'rgba(0, 0, 0, 0.4)' },
}

local cells = Cells:new()

cells
   :add_segment('date_icon', ICON_DATE .. '  ', colors.date, attr(attr.intensity('Bold')))
   :add_segment('date_text', '', colors.date, attr(attr.intensity('Bold')))
   :add_segment('separator', ' ' .. ICON_SEPARATOR .. '  ', colors.separator)
   :add_segment('battery_icon', '', colors.battery)
   :add_segment('battery_text', '', colors.battery, attr(attr.intensity('Bold')))
   :add_segment('sep_host', ' ' .. ICON_SEPARATOR .. '  ', colors.separator)
   :add_segment('host_icon', ICON_HOST .. ' ', colors.host, attr(attr.intensity('Bold')))
   :add_segment('host_text', '', colors.host, attr(attr.intensity('Bold')))
   :add_segment('sep_cwd', ' ' .. ICON_SEPARATOR .. '  ', colors.separator)
   :add_segment('cwd_icon', ICON_DIR .. ' ', colors.cwd, attr(attr.intensity('Bold')))
   :add_segment('cwd_text', '', colors.cwd, attr(attr.intensity('Bold')))
   :add_segment('sep_cpu', ' ' .. ICON_SEPARATOR .. '  ', colors.separator)
   :add_segment('cpu_icon', ICON_CPU .. ' ', colors.cpu, attr(attr.intensity('Bold')))
   :add_segment('cpu_text', '', colors.cpu, attr(attr.intensity('Bold')))
   :add_segment('sep_mem', ' ' .. ICON_SEPARATOR .. '  ', colors.separator)
   :add_segment('mem_icon', ICON_MEM .. ' ', colors.mem, attr(attr.intensity('Bold')))
   :add_segment('mem_text', '', colors.mem, attr(attr.intensity('Bold')))

---@return string, string
local function battery_info()
   local charge = ''
   local icon = ''

   for _, b in ipairs(wezterm.battery_info()) do
      local idx = umath.clamp(umath.round(b.state_of_charge * 10), 1, 10)
      charge = string.format('%.0f%%', b.state_of_charge * 100)

      if b.state == 'Charging' then
         icon = charging_icons[idx]
      else
         icon = discharging_icons[idx]
      end
   end

   return charge, icon .. ' '
end

-- system stats (cpu% / mem%) cached and refreshed at most every 10s
-- NOTE: wezterm.run_child_process requires WezTerm >= 20240414.
--       On older versions this gracefully degrades to '?'.
local sys_cache = { cpu = '?', mem = '?', updated = 0 }
local has_run_child = type(wezterm.run_child_process) == 'function'

local function refresh_sys_stats()
   local now = os.time()
   if now - sys_cache.updated < 10 then
      return
   end
   sys_cache.updated = now

   if not has_run_child then
      return
   end

   -- run_child_process returns (success:bool, stdout:string, stderr:string)
   -- pcall wraps all returns: pcall_ok, rcp_success, rcp_stdout, rcp_stderr
   local pcall_ok, rcp_success, rcp_stdout = pcall(wezterm.run_child_process, {
      'powershell',
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      '$c=(Get-CimInstance Win32_Processor).LoadPercentage;'
         .. '$m=Get-CimInstance Win32_OperatingSystem;'
         .. '$u=$m.TotalVisibleMemorySize-$m.FreePhysicalMemory;'
         .. '$p=[math]::Round($u/$m.TotalVisibleMemorySize*100);'
         .. '("" + $c + "|" + $p)',
   })
   if pcall_ok and rcp_success and rcp_stdout then
      local cpu, mem = rcp_stdout:match('(%d+)%s*|%s*(%d+)')
      if cpu and mem then
         sys_cache.cpu = cpu
         sys_cache.mem = mem
      end
   end
end

local function basename(path)
   if not path or path == '' then
      return ''
   end
   return path:match('([^\\/]+)[\\/]?$') or path
end

---@param opts? Event.RightStatusOptionsInput Default: {date_format = '%a %H:%M:%S'}
M.setup = function(opts)
   local valid_opts, err = EVENT_OPTS:validate(opts or {})

   if err then
      wezterm.log_error('[right-status] opts validate: ' .. err)
   end

   ---@cast valid_opts Event.RightStatusOptions

   wezterm.on('update-status', function(window, pane)
      local ok, err = pcall(function()
         local battery_text, battery_icon = battery_info()

         refresh_sys_stats()

         -- active workspace name
         local ws = 'default'
         if window.active_workspace then
            ws = window:active_workspace() or 'default'
         end

         -- current working directory (basename)
         local cwd_text = ''
         local cwd_ok, cwd = pcall(function()
            return pane:get_current_working_dir()
         end)
         if cwd_ok and cwd then
            local path = cwd.file_path or tostring(cwd)
            cwd_text = basename(path)
         end

         cells
            :update_segment_text('date_text', wezterm.strftime(valid_opts.date_format))
            :update_segment_text('battery_icon', battery_icon)
            :update_segment_text('battery_text', battery_text)
            :update_segment_text('host_text', ws)
            :update_segment_text('cwd_text', cwd_text)
            :update_segment_text('cpu_text', sys_cache.cpu .. '%')
            :update_segment_text('mem_text', sys_cache.mem .. '%')

         -- dynamic render: on desktops (no battery) skip the battery group
         local ids = { 'date_icon', 'date_text' }
         if battery_text ~= '' then
            table.insert(ids, 'separator')
            table.insert(ids, 'battery_icon')
            table.insert(ids, 'battery_text')
         end
         table.insert(ids, 'sep_host')
         table.insert(ids, 'host_icon')
         table.insert(ids, 'host_text')
         table.insert(ids, 'sep_cwd')
         table.insert(ids, 'cwd_icon')
         table.insert(ids, 'cwd_text')
         table.insert(ids, 'sep_cpu')
         table.insert(ids, 'cpu_icon')
         table.insert(ids, 'cpu_text')
         table.insert(ids, 'sep_mem')
         table.insert(ids, 'mem_icon')
         table.insert(ids, 'mem_text')

         window:set_right_status(wezterm.format(cells:render(ids)))
      end)

      if not ok then
         wezterm.log_error('[right-status] update-status crashed: ' .. tostring(err))
      end
   end)
end

return M
