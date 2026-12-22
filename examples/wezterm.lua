-- Minimal integration example.
-- Merge the relevant lines into your existing wezterm.lua; do not replace it.
-- Replace OWNER with the GitHub user/org that publishes the plugin repo.

local wezterm = require 'wezterm'
local config = wezterm.config_builder()

-- ... your existing colors, fonts, keys and other options ...

local stratagem = wezterm.plugin.require(
  'https://github.com/OWNER/wezterm-stratagem'
)

stratagem.apply_to_config(config, {
  trigger = { key = 'RightControl', mods = 'NONE' },
  commands_file = wezterm.config_dir .. '/stratagem-commands.lua',
  timeout_ms = 0,
})

return config
