-- Minimal integration example.
-- Merge the relevant lines into your existing wezterm.lua; do not replace it.

local wezterm = require 'wezterm'
local config = wezterm.config_builder()

-- ... your existing colors, fonts, keys and other options ...

local stratagem = wezterm.plugin.require(
  'https://github.com/Lilysens/Helldiverstyle_wezterm_commandnotes'
)

stratagem.apply_to_config(config, {
  trigger = { key = 'RightControl', mods = 'NONE' },
  commands_file = wezterm.config_dir .. '/stratagem-commands.lua',
  timeout_ms = 0,
})

return config
