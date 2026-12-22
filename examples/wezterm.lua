-- Minimal integration example.
-- Merge the relevant lines into your existing wezterm.lua; do not replace it.

local wezterm = require 'wezterm'
local config = wezterm.config_builder()

-- ... your existing colors, fonts, keys and other options ...

local stratagem = wezterm.plugin.require(
  'https://github.com/<your-github-user>/wezterm-stratagem'
)

stratagem.apply_to_config(config, {
  trigger = { key = 'RightControl', mods = 'NONE' },
  commands_file = wezterm.config_dir .. '/stratagem-commands.lua',
  timeout_ms = 2500,
})

return config
