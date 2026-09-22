local platform = require('utils.platform')

---@type Config
local options = {
   ssh_domains = {},
   unix_domains = {},
   wsl_domains = {},
}

if platform.is_win then
   -- 暂时不用 WSL / SSH 域
end

return options
