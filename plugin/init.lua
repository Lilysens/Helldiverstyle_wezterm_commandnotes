-- Helldiverstyle_wezterm_commandnotes
--
-- A modal, Helldivers-style command launcher for WezTerm.
--
-- The plugin intentionally only appends to config.keys and config.key_tables.
-- It does not replace colors, fonts, default_prog, leader or other settings.

local wezterm = require 'wezterm'
local act = wezterm.action

local M = {}

M.version = '0.1.0'

local KEY_TABLE = 'Helldiverstyle_wezterm_commandnotes-input'
local ANCHOR_VAR = 'wezterm_stratagem'
local ANCHOR_VALUE = '1'

local RESET = '\x1b[0m'
local DIM = '\x1b[90m'
local ACCENT = '\x1b[36m'
local TITLE = '\x1b[1;36m'
local INPUT = '\x1b[1;33m'
local ERROR = '\x1b[1;31m'

local DIRECTION_NAMES = {
  U = true,
  D = true,
  L = true,
  R = true,
}

local DIRECTION_KEYS = {
  U = 'UpArrow',
  D = 'DownArrow',
  L = 'LeftArrow',
  R = 'RightArrow',
}

local WASD_KEYS = {
  U = 'w',
  D = 's',
  L = 'a',
  R = 'd',
}

local DEFAULT_SHELLS = {
  'fish',
  'bash',
  'zsh',
  'sh',
  'dash',
  'ksh',
  'tcsh',
  'csh',
  'elvish',
  'xonsh',
  'nu',
  'pwsh',
  'powershell',
  'cmd',
}

local DEFAULTS = {
  trigger = { key = 'RightControl', mods = 'NONE' },
  on_conflict = 'error',
  commands = nil,
  commands_file = nil,
  min_length = 3,
  max_length = 9,
  timeout_ms = 0,
  title = 'STRATAGEM',
  unicode = true,
  wasd = 'both',
  default_target = 'tab',
  shell = nil,
  shells = DEFAULT_SHELLS,
  shell_guard = true,
  shell_clear = true,
  placeholder = nil,
  debug = false,
}

local states = {}
local active_commands = {}
local active_errors = {}
local active_options = nil
local events_registered = false
local initialized = false

local function log(message)
  wezterm.log_error('Helldiverstyle_wezterm_commandnotes: ' .. tostring(message))
end

local function debug_log(options, message)
  if options and options.debug then
    wezterm.log_info('Helldiverstyle_wezterm_commandnotes: ' .. tostring(message))
  end
end

local function trim(value)
  return (value:gsub('^%s+', ''):gsub('%s+$', ''))
end

local function platform_is_windows()
  local triple = wezterm.target_triple or ''
  return triple:find('windows', 1, true) ~= nil
end

local function basename(path)
  if type(path) ~= 'string' then
    return ''
  end
  return path:match '([^/\\]+)$' or path
end

local function normalize_mods(mods)
  if mods == nil or mods == '' then
    return 'NONE'
  end

  local parts = {}
  local text = tostring(mods):upper():gsub('%s+', '')
  for part in text:gmatch '[^|]+' do
    parts[#parts + 1] = part
  end
  table.sort(parts)
  return table.concat(parts, '|')
end

local function normalize_key(key)
  if type(key) ~= 'string' then
    return nil
  end
  if key:match '^raw:' then
    return nil
  end
  key = key:gsub('^phys:', ''):gsub('^mapped:', '')
  return key:lower()
end

local function normalize_sequence(raw)
  if type(raw) ~= 'string' then
    return nil, 'seq must be a string'
  end

  raw = raw:gsub('↑', 'U')
  raw = raw:gsub('↓', 'D')
  raw = raw:gsub('←', 'L')
  raw = raw:gsub('→', 'R')
  raw = raw:gsub('%s+', ''):upper()

  if raw == '' then
    return nil, 'seq must not be empty'
  end

  for i = 1, #raw do
    local c = raw:sub(i, i)
    if not DIRECTION_NAMES[c] then
      return nil, 'seq may only contain U, D, L, R (or ↑ ↓ ← →)'
    end
  end

  return raw
end

local function is_absolute_path(path)
  if type(path) ~= 'string' then
    return false
  end
  if path:sub(1, 1) == '/' then
    return true
  end
  if path:match '^[A-Za-z]:[\\/]' then
    return true
  end
  if path:sub(1, 2) == '\\\\' then
    return true
  end
  return false
end

local function expand_path(path)
  if type(path) ~= 'string' then
    return path
  end

  if path == '~' then
    return wezterm.home_dir
  end
  if path:sub(1, 2) == '~/' or path:sub(1, 2) == '~\\' then
    return wezterm.home_dir .. path:sub(2)
  end
  if not is_absolute_path(path) then
    return (wezterm.config_dir or '.') .. '/' .. path
  end
  return path
end

local function copy_table(source)
  local result = {}
  for k, v in pairs(source or {}) do
    result[k] = v
  end
  return result
end

local function merge_options(user_options)
  local options = {}
  for key, value in pairs(DEFAULTS) do
    if type(value) == 'table' then
      options[key] = copy_table(value)
    else
      options[key] = value
    end
  end

  if user_options ~= nil then
    if type(user_options) ~= 'table' then
      error('Helldiverstyle_wezterm_commandnotes: options must be a table')
    end
    for key, value in pairs(user_options) do
      if type(value) == 'table' then
        options[key] = copy_table(value)
      else
        options[key] = value
      end
    end
  end

  if options.trigger ~= false then
    if type(options.trigger) ~= 'table' then
      error('Helldiverstyle_wezterm_commandnotes: trigger must be a table or false')
    end
    options.trigger = {
      key = options.trigger.key or 'RightControl',
      mods = options.trigger.mods or 'CTRL',
    }
    if type(options.trigger.key) ~= 'string' or options.trigger.key == '' then
      error('Helldiverstyle_wezterm_commandnotes: trigger.key must be a non-empty string')
    end
    if type(options.trigger.mods) ~= 'string' then
      error('Helldiverstyle_wezterm_commandnotes: trigger.mods must be a string')
    end
  end

  if type(options.min_length) ~= 'number' or options.min_length < 1 then
    error('Helldiverstyle_wezterm_commandnotes: min_length must be a positive number')
  end
  if type(options.max_length) ~= 'number' or options.max_length < options.min_length then
    error('Helldiverstyle_wezterm_commandnotes: max_length must be >= min_length')
  end
  if type(options.timeout_ms) ~= 'number' or options.timeout_ms < 0 then
    error('Helldiverstyle_wezterm_commandnotes: timeout_ms must be a non-negative number')
  end
  if type(options.title) ~= 'string' then
    error('Helldiverstyle_wezterm_commandnotes: title must be a string')
  end
  if options.default_target ~= 'tab' and options.default_target ~= 'shell' then
    error("Helldiverstyle_wezterm_commandnotes: default_target must be 'tab' or 'shell'")
  end
  if options.on_conflict ~= 'error' and options.on_conflict ~= 'replace' then
    error("Helldiverstyle_wezterm_commandnotes: on_conflict must be 'error' or 'replace'")
  end

  local wasd = options.wasd
  if wasd ~= false and wasd ~= 'both' and wasd ~= 'physical' and wasd ~= 'mapped' then
    error("Helldiverstyle_wezterm_commandnotes: wasd must be false, 'both', 'physical' or 'mapped'")
  end

  if type(options.shells) ~= 'table' then
    error('Helldiverstyle_wezterm_commandnotes: shells must be a table')
  end

  if type(options.debug) ~= 'boolean' then
    error('Helldiverstyle_wezterm_commandnotes: debug must be a boolean')
  end

  return options
end

local function new_registry(source, options)
  local errors = {}
  local candidates = {}

  for index, raw_input in ipairs(source) do
    local raw = raw_input
    local where = 'command #' .. index
    local ok = true

    if type(raw) ~= 'table' then
      errors[#errors + 1] = where .. ': entry must be a table'
      ok = false
      raw = {}
    end

    local seq
    if ok then
      local seq_error
      seq, seq_error = normalize_sequence(raw.seq)
      if not seq then
        errors[#errors + 1] = where .. ': ' .. seq_error
        ok = false
      end
    end

    if ok and (#seq < options.min_length or #seq > options.max_length) then
      errors[#errors + 1] = string.format(
        '%s: seq %s has length %d; expected %d..%d',
        where,
        seq,
        #seq,
        options.min_length,
        options.max_length
      )
      ok = false
    end

    local sequences = {}
    if ok then
      sequences[#sequences + 1] = seq

      if raw.aliases ~= nil then
        local aliases = raw.aliases
        if type(aliases) == 'string' then
          aliases = { aliases }
        end

        if type(aliases) ~= 'table' then
          errors[#errors + 1] = where
            .. ': aliases must be a table of sequences (or a single string)'
        else
          for alias_index, alias in ipairs(aliases) do
            local alias_seq, alias_error = normalize_sequence(alias)
            if not alias_seq then
              errors[#errors + 1] = string.format(
                '%s: aliases[%d]: %s',
                where,
                alias_index,
                alias_error
              )
            elseif #alias_seq < options.min_length or #alias_seq > options.max_length then
              errors[#errors + 1] = string.format(
                '%s: aliases[%d] (%s) has length %d; expected %d..%d',
                where,
                alias_index,
                alias_seq,
                #alias_seq,
                options.min_length,
                options.max_length
              )
            else
              local conflict
              for _, existing in ipairs(sequences) do
                if existing == alias_seq
                  or existing:sub(1, #alias_seq) == alias_seq
                  or alias_seq:sub(1, #existing) == existing
                then
                  conflict = existing
                  break
                end
              end

              if conflict then
                errors[#errors + 1] = string.format(
                  '%s: aliases[%d] (%s) conflicts with seq %s',
                  where,
                  alias_index,
                  alias_seq,
                  conflict
                )
              else
                sequences[#sequences + 1] = alias_seq
              end
            end
          end
        end
      end
    end

    local label
    if ok then
      label = raw.label
      if label == nil then
        label = seq
      end
      if type(label) ~= 'string' then
        errors[#errors + 1] = where .. ': label must be a string'
        ok = false
      else
        label = trim(label)
        if label == '' then
          label = seq
        end
      end
    end

    local target = raw.target or options.default_target
    if ok and target ~= 'tab' and target ~= 'shell' then
      errors[#errors + 1] = where .. ": target must be 'tab' or 'shell'"
      ok = false
    end

    local argv
    local command = raw.cmd
    if ok then
      if raw.argv ~= nil then
        if target == 'shell' then
          errors[#errors + 1] = where .. ': argv is only supported with target=tab'
          ok = false
        elseif type(raw.argv) ~= 'table' or #raw.argv == 0 then
          errors[#errors + 1] = where .. ': argv must be a non-empty array'
          ok = false
        else
          argv = {}
          for i = 1, #raw.argv do
            if type(raw.argv[i]) ~= 'string' then
              errors[#errors + 1] = where .. ': argv entries must be strings'
              ok = false
              break
            end
            argv[i] = raw.argv[i]
          end
        end
      elseif type(command) ~= 'string' then
        errors[#errors + 1] = where .. ': cmd must be a string (or provide argv for target=tab)'
        ok = false
      elseif trim(command) == '' then
        errors[#errors + 1] = where .. ': cmd must not be empty'
        ok = false
      elseif target == 'shell' and command:find('[\r\n]') then
        errors[#errors + 1] = where .. ': shell commands must be a single line'
        ok = false
      end
    end

    if ok and raw.shell ~= nil and type(raw.shell) ~= 'string' then
      errors[#errors + 1] = where .. ': shell must be a string'
      ok = false
    end

    if ok and raw.cwd ~= nil and type(raw.cwd) ~= 'string' then
      errors[#errors + 1] = where .. ': cwd must be a string'
      ok = false
    end

    if ok then
      for _, sequence in ipairs(sequences) do
        candidates[#candidates + 1] = {
          seq = sequence,
          label = label,
          target = target,
          cmd = command,
          argv = argv,
          shell = raw.shell,
          cwd = raw.cwd,
          index = index,
        }
      end
    end
  end

  local invalid = {}

  for i = 1, #candidates do
    for j = i + 1, #candidates do
      if not invalid[i] and not invalid[j] then
        local a = candidates[i]
        local b = candidates[j]

        if a.seq == b.seq then
          errors[#errors + 1] = string.format(
            'commands #%d and #%d both use seq %s',
            a.index,
            b.index,
            a.seq
          )
          invalid[i] = true
          invalid[j] = true
        elseif a.seq:sub(1, #b.seq) == b.seq or b.seq:sub(1, #a.seq) == a.seq then
          errors[#errors + 1] = string.format(
            'commands #%d (%s) and #%d (%s) have a prefix conflict',
            a.index,
            a.seq,
            b.index,
            b.seq
          )
          invalid[i] = true
          invalid[j] = true
        end
      end
    end
  end

  local commands = {}
  for i = 1, #candidates do
    if not invalid[i] then
      commands[#commands + 1] = candidates[i]
    end
  end

  table.sort(commands, function(a, b)
    return a.seq < b.seq
  end)

  return commands, errors
end

local function load_commands(options)
  if options.commands ~= nil and options.commands_file ~= nil then
    return {}, { 'specify only one of commands and commands_file' }
  end

  local source = options.commands

  if options.commands_file ~= nil then
    if type(options.commands_file) ~= 'string' then
      return {}, { 'commands_file must be a string' }
    end

    local path = expand_path(options.commands_file)
    pcall(wezterm.add_to_config_reload_watch_list, path)

    local chunk, load_error = loadfile(path)
    if not chunk then
      return {}, {
        string.format('cannot load commands file %s: %s', path, load_error or 'unknown error'),
      }
    end

    local ok, result = pcall(chunk)
    if not ok then
      return {}, {
        string.format('commands file %s failed: %s', path, tostring(result)),
      }
    end
    source = result
  end

  if source == nil then
    return {}, {}
  end

  if type(source) ~= 'table' then
    return {}, { 'commands must be a table or a file returning a table' }
  end

  if #source == 0 and type(source.commands) == 'table' then
    source = source.commands
  end

  return new_registry(source, options)
end

local function find_conflict(config, trigger)
  local trigger_key = normalize_key(trigger.key)
  local trigger_mods = normalize_mods(trigger.mods)

  if type(config.keys) == 'table' then
    for _, entry in ipairs(config.keys) do
      if type(entry) == 'table'
        and normalize_key(entry.key) == trigger_key
        and normalize_mods(entry.mods) == trigger_mods
      then
        return 'config.keys'
      end
    end
  end

  if type(config.leader) == 'table'
    and normalize_key(config.leader.key) == trigger_key
    and normalize_mods(config.leader.mods) == trigger_mods
  then
    return 'config.leader'
  end

  return nil
end

local function trigger_bindings(options)
  local result = {
    {
      key = options.trigger.key,
      mods = options.trigger.mods,
    },
  }

  -- WezTerm reports the modifier state on a modifier's own KeyPress
  -- differently across backends: X11 has been observed to report NONE,
  -- while some Wayland/Windows paths can include the modifier that is
  -- being pressed. Bind both forms for RightControl so the plugin works
  -- on either event shape. open_menu() is idempotent while a menu is open,
  -- so a platform that emits both forms cannot toggle the menu closed.
  if normalize_key(options.trigger.key) == 'rightcontrol' then
    local mods = normalize_mods(options.trigger.mods)
    if mods == 'NONE' then
      result[#result + 1] = {
        key = options.trigger.key,
        mods = 'CTRL',
      }
    elseif mods == 'CTRL' then
      result[#result + 1] = {
        key = options.trigger.key,
        mods = 'NONE',
      }
    end
  end

  return result
end

local function get_dimensions(pane)
  local ok, dims = pcall(function()
    return pane:get_dimensions()
  end)
  if not ok or type(dims) ~= 'table' then
    return 80, 24
  end
  return dims.cols or 80, dims.viewport_rows or dims.rows or 24
end

local function column_width(text)
  local ok, width = pcall(wezterm.column_width, text)
  if ok and type(width) == 'number' then
    return width
  end
  return #text
end

local function truncate_right(text, width)
  if width <= 0 then
    return ''
  end
  if column_width(text) <= width then
    return text
  end
  local ok, result = pcall(wezterm.truncate_right, text, width)
  if ok and type(result) == 'string' then
    return result
  end
  return text:sub(1, width)
end

local function fit_right(text, width)
  text = truncate_right(text, width)
  local padding = width - column_width(text)
  if padding > 0 then
    text = text .. string.rep(' ', padding)
  end
  return text
end

local function center_text(text, width)
  text = truncate_right(text, width)
  local padding = width - column_width(text)
  if padding <= 0 then
    return text
  end
  local left = math.floor(padding / 2)
  return string.rep(' ', left) .. text .. string.rep(' ', padding - left)
end

local function sequence_tokens(sequence, unicode)
  local tokens = {}
  local map = unicode
    and { U = '↑', D = '↓', L = '←', R = '→' }
    or { U = '^', D = 'v', L = '<', R = '>' }

  for i = 1, #sequence do
    tokens[#tokens + 1] = map[sequence:sub(i, i)]
  end
  return tokens
end

local function display_sequence(sequence, unicode, spaced)
  local tokens = sequence_tokens(sequence, unicode)
  return table.concat(tokens, spaced and ' ' or '')
end

local function command_item(command, unicode)
  local sequence = display_sequence(command.seq, unicode, false)
  local target = command.target == 'shell' and '[shell]' or '[tab]'
  return sequence .. '  ' .. command.label .. '  ' .. target
end

local function filter_commands(commands, buffer)
  if buffer == '' then
    return commands
  end

  local matches = {}
  local length = #buffer
  for _, command in ipairs(commands) do
    if command.seq:sub(1, length) == buffer then
      matches[#matches + 1] = command
    end
  end
  return matches
end

local function find_exact(commands, buffer)
  for _, command in ipairs(commands) do
    if command.seq == buffer then
      return command
    end
  end
  return nil
end

local function build_frame(state)
  local pane = state.overlay
  if not pane then
    return nil
  end

  local cols, rows = get_dimensions(pane)
  cols = math.max(20, cols)
  rows = math.max(12, rows)

  local options = state.options
  local unicode = options.unicode ~= false
  local box
  if unicode then
    box = { tl = '╭', tr = '╮', bl = '╰', br = '╯', h = '─', v = '│' }
  else
    box = { tl = '+', tr = '+', bl = '+', br = '+', h = '-', v = '|' }
  end

  local panel_width = math.min(76, math.max(30, cols - 4))
  if panel_width > cols - 2 then
    panel_width = cols - 2
  end
  local content_width = panel_width - 4
  if content_width < 1 then
    content_width = 1
  end

  local error_text = state.message
  if error_text == nil and #active_errors > 0 then
    error_text = 'Config: ' .. active_errors[1]
    if #active_errors > 1 then
      error_text = error_text .. ' (+' .. (#active_errors - 1) .. ' more)'
    end
  end

  local filtered = filter_commands(active_commands, state.buffer)
  local two_columns = content_width >= 58
  local columns = two_columns and 2 or 1
  local item_width = two_columns and math.floor((content_width - 3) / 2) or content_width

  local max_panel_height = rows - 2
  local error_extra = error_text and 2 or 0
  local fixed_height = 8 + error_extra
  local max_item_lines = math.max(1, max_panel_height - fixed_height)
  local per_page = math.max(1, max_item_lines * columns)
  local page_count = math.max(1, math.ceil(#filtered / per_page))

  if state.page < 0 then
    state.page = 0
  elseif state.page >= page_count then
    state.page = page_count - 1
  end

  local page_start = state.page * per_page + 1
  local page_end = math.min(#filtered, page_start + per_page - 1)

  local item_lines = {}
  if #filtered == 0 then
    if #active_commands == 0 then
      if #active_errors > 0 then
        item_lines[1] = 'Fix the command file and reload.'
      else
        item_lines[1] = 'No commands configured.'
        item_lines[2] = 'Set commands_file or pass commands.'
      end
    else
      item_lines[1] = 'No match. Backspace to edit.'
    end
  else
    local index = page_start
    while index <= page_end do
      local left = command_item(filtered[index], unicode)
      local row = fit_right(left, item_width)
      if two_columns and index + 1 <= page_end then
        local right = command_item(filtered[index + 1], unicode)
        row = row .. '   ' .. fit_right(right, item_width)
        index = index + 2
      else
        index = index + 1
      end
      item_lines[#item_lines + 1] = row
    end
  end

  local title = options.title
  if #active_commands > 0 then
    title = title .. '  ' .. (#active_commands) .. ' commands'
  end

  local input_line
  if state.buffer == '' then
    input_line = 'INPUT  type arrows or WASD'
  else
    input_line = 'INPUT  ' .. display_sequence(state.buffer, unicode, true)
  end

  local footer = 'Esc cancel  Backspace undo'
  if page_count > 1 then
    footer = footer
      .. '  < prev  > next  ['
      .. (state.page + 1)
      .. '/'
      .. page_count
      .. ']'
  end

  local left_border = ACCENT .. box.v .. RESET
  local right_border = ACCENT .. box.v .. RESET

  local function content_line(content, style)
    return left_border
      .. ' '
      .. (style or '')
      .. fit_right(content, content_width)
      .. RESET
      .. ' '
      .. right_border
  end

  local panel_lines = {}
  panel_lines[#panel_lines + 1] = ACCENT
    .. box.tl
    .. string.rep(box.h, panel_width - 2)
    .. box.tr
    .. RESET
  panel_lines[#panel_lines + 1] = content_line(center_text(title, content_width), TITLE)
  panel_lines[#panel_lines + 1] = content_line('', nil)
  panel_lines[#panel_lines + 1] = content_line(center_text(input_line, content_width), INPUT)
  panel_lines[#panel_lines + 1] = content_line('', nil)

  if error_text then
    panel_lines[#panel_lines + 1] = content_line(error_text, ERROR)
    panel_lines[#panel_lines + 1] = content_line('', nil)
  end

  for _, line in ipairs(item_lines) do
    panel_lines[#panel_lines + 1] = content_line(line, nil)
  end

  panel_lines[#panel_lines + 1] = content_line('', nil)
  panel_lines[#panel_lines + 1] = content_line(footer, DIM)
  panel_lines[#panel_lines + 1] = ACCENT
    .. box.bl
    .. string.rep(box.h, panel_width - 2)
    .. box.br
    .. RESET

  local panel_height = #panel_lines
  local left_padding = math.floor((cols - panel_width) / 2)
  local top_padding = math.max(0, math.floor((rows - panel_height) / 2))

  local marker = '\x1b]1337;SetUserVar=' .. ANCHOR_VAR .. '=' .. 'MQ==' .. '\x07'
  local frame = {
    '\x1b[?25l',
    marker,
    '\x1b[2J\x1b[H',
  }

  if top_padding > 0 then
    frame[#frame + 1] = string.rep('\r\n', top_padding)
  end

  for index, line in ipairs(panel_lines) do
    if index > 1 then
      frame[#frame + 1] = '\r\n'
    end
    if left_padding > 0 then
      frame[#frame + 1] = string.rep(' ', left_padding)
    end
    frame[#frame + 1] = line
  end

  return table.concat(frame)
end

local function render(state)
  if not state or not state.overlay then
    return false
  end

  local ok, frame_or_error = pcall(build_frame, state)
  if not ok then
    log('failed to build menu: ' .. tostring(frame_or_error))
    return false
  end

  local injected, inject_error = pcall(function()
    state.overlay:inject_output(frame_or_error)
  end)
  if not injected then
    log('failed to draw menu: ' .. tostring(inject_error))
    return false
  end

  return true
end

local function cleanup_marked_panes(window)
  local ok, mux = pcall(function()
    return window:mux_window()
  end)
  if not ok or not mux then
    return
  end

  local tabs_ok, tabs = pcall(function()
    return mux:tabs()
  end)
  if not tabs_ok or type(tabs) ~= 'table' then
    return
  end

  local marked = {}
  for _, tab in ipairs(tabs) do
    local panes_ok, panes = pcall(function()
      return tab:panes()
    end)
    if panes_ok and type(panes) == 'table' then
      for _, pane in ipairs(panes) do
        local vars_ok, vars = pcall(function()
          return pane:get_user_vars()
        end)
        if vars_ok and type(vars) == 'table' and vars[ANCHOR_VAR] == ANCHOR_VALUE then
          marked[#marked + 1] = pane
        end
      end
    end
  end

  for _, pane in ipairs(marked) do
    pcall(function()
      window:perform_action(act.CloseCurrentPane { confirm = false }, pane)
    end)
  end
end

local function is_anchor_pane(pane)
  if not pane or not pane.get_user_vars then
    return false
  end
  local ok, vars = pcall(function()
    return pane:get_user_vars()
  end)
  return ok and type(vars) == 'table' and vars[ANCHOR_VAR] == ANCHOR_VALUE
end

local function close_menu(window, state)
  if not state or state.closed then
    return
  end
  state.closed = true
  state.generation = state.generation + 1
  states[state.window_id] = nil
  local overlay_id
  pcall(function()
    if state.overlay then
      overlay_id = state.overlay:pane_id()
    end
  end)
  debug_log(state.options, 'closing overlay, pane=' .. tostring(overlay_id))

  local target = state.target
  if target then
    for _ = 1, 16 do
      local current
      pcall(function()
        current = window:active_key_table()
      end)
      if current == state.prior_table then
        break
      end
      if current == nil then
        break
      end
      pcall(function()
        window:perform_action(act.PopKeyTable, target)
      end)
    end
  end

  if state.overlay then
    pcall(function()
      window:perform_action(act.CloseCurrentPane { confirm = false }, state.overlay)
    end)
  end

  if target then
    pcall(function()
      if target.activate then
        target:activate()
      end
    end)
  end
end

local function keyboard_modifiers(window)
  local ok, mods = pcall(function()
    return window:keyboard_modifiers()
  end)
  if not ok or type(mods) ~= 'string' then
    return ''
  end
  return mods
end

local function ctrl_is_down(window)
  local mods = keyboard_modifiers(window)
  for part in mods:gmatch '[^|]+' do
    local upper_part = part:upper()
    if upper_part == 'CTRL' or upper_part == 'LEFT_CTRL' or upper_part == 'RIGHT_CTRL' then
      return true
    end
  end
  return false
end

local function wait_for_ctrl_release(state, generation)
  wezterm.time.call_after(0.1, function()
    local current = states[state.window_id]
    if current ~= state or current.generation ~= generation or current.closed then
      return
    end

    if ctrl_is_down(current.window) then
      wait_for_ctrl_release(current, generation)
      return
    end

    debug_log(current.options, 'ctrl released after timeout; closing overlay')
    close_menu(current.window, current)
  end)
end

local function schedule_timeout(state)
  if not state or state.closed then
    return
  end

  state.generation = state.generation + 1
  local generation = state.generation
  local window_id = state.window_id
  local timeout_ms = state.options.timeout_ms

  if timeout_ms <= 0 then
    return
  end

  wezterm.time.call_after(timeout_ms / 1000, function()
    local current = states[window_id]
    if current == state and current.generation == generation then
      local mods = keyboard_modifiers(current.window)
      debug_log(current.options, 'timeout reached; modifiers=' .. mods)
      if ctrl_is_down(current.window) then
        debug_log(current.options, 'ctrl is held; waiting for release')
        wait_for_ctrl_release(current, generation)
      else
        close_menu(current.window, current)
      end
    end
  end)
end

local function shell_name(path)
  local name = basename(path):lower()
  name = name:gsub('%.exe$', '')
  return name
end

local function is_allowed_shell(name, options)
  for _, shell in ipairs(options.shells) do
    local candidate = tostring(shell):lower():gsub('%.exe$', '')
    if candidate == name then
      return true
    end
  end
  return false
end

local function can_send_to_shell(pane, options)
  if not options.shell_guard then
    return true
  end

  if pane.is_alt_screen_active then
    local ok, active = pcall(function()
      return pane:is_alt_screen_active()
    end)
    if ok and active then
      return false, 'alternate screen is active'
    end
  end

  if not pane.get_foreground_process_name then
    return false, 'foreground process is unavailable'
  end

  local ok, process = pcall(function()
    return pane:get_foreground_process_name()
  end)
  if not ok or type(process) ~= 'string' or process == '' then
    return false, 'foreground process is unavailable'
  end

  local name = shell_name(process)
  if not is_allowed_shell(name, options) then
    return false, 'foreground process is ' .. name
  end

  return true
end

local function default_shell()
  local shell = os.getenv 'SHELL'
  if type(shell) == 'string' and shell ~= '' then
    return shell
  end

  if platform_is_windows() then
    shell = os.getenv 'ComSpec'
    if type(shell) == 'string' and shell ~= '' then
      return shell
    end
    return 'powershell.exe'
  end

  return 'sh'
end

local function command_argv(command, options)
  if command.argv then
    local result = {}
    for i, value in ipairs(command.argv) do
      result[i] = value
    end
    return result
  end

  local shell = command.shell or options.shell or default_shell()
  local name = shell_name(shell)

  if name == 'pwsh' or name == 'powershell' then
    return { shell, '-NoLogo', '-NoProfile', '-Command', command.cmd }
  elseif name == 'cmd' then
    return { shell, '/d', '/s', '/c', command.cmd }
  elseif name == 'nu' then
    return { shell, '-c', command.cmd }
  else
    return { shell, '-lc', command.cmd }
  end
end

local function placeholder_argv(options)
  if options.placeholder ~= nil then
    if type(options.placeholder) == 'table' then
      return options.placeholder
    end
    if type(options.placeholder) == 'string' then
      return { options.placeholder }
    end
    error('Helldiverstyle_wezterm_commandnotes: placeholder must be a table or string')
  end

  if platform_is_windows() then
    return {
      'powershell.exe',
      '-NoLogo',
      '-NoProfile',
      '-Command',
      'Start-Sleep -Seconds 86400',
    }
  end

  return {
    'sh',
    '-c',
    'stty -echo 2>/dev/null; exec sleep 86400',
  }
end

local function execute_command(window, state, command)
  local target = state.target
  if not target then
    close_menu(window, state)
    return
  end

  if command.target == 'shell' then
    local allowed, reason = can_send_to_shell(target, state.options)
    if not allowed then
      state.message = 'Shell target blocked: ' .. reason
      state.buffer = ''
      state.page = 0
      schedule_timeout(state)
      render(state)
      return
    end
  end

  close_menu(window, state)

  pcall(function()
    if target.activate then
      target:activate()
    end
  end)

  local action
  debug_log(state.options, string.format(
    'execute seq=%s target=%s label=%s',
    command.seq,
    command.target,
    command.label
  ))
  if command.target == 'shell' then
    local prefix = state.options.shell_clear and '\x15' or ''
    action = act.SendString(prefix .. command.cmd .. '\r')
  else
    action = act.SpawnCommandInNewTab {
      args = command_argv(command, state.options),
      cwd = command.cwd,
      label = command.label,
      domain = 'CurrentPaneDomain',
    }
  end

  local ok, error_message = pcall(function()
    window:perform_action(action, target)
  end)
  if not ok then
    log('failed to run command: ' .. tostring(error_message))
  end
end

local function step(window, pane, direction)
  local state = states[window:window_id()]
  if not state then
    return
  end

  if state.overlay and pane and pane:pane_id() ~= state.overlay:pane_id() then
    close_menu(window, state)
    return
  end

  state.message = nil
  state.buffer = state.buffer .. direction
  state.page = 0
  debug_log(state.options, 'input=' .. state.buffer)

  local exact = find_exact(active_commands, state.buffer)
  if exact then
    execute_command(window, state, exact)
    return
  end

  if #filter_commands(active_commands, state.buffer) == 0 then
    state.message = 'No command starts with '
      .. display_sequence(state.buffer, state.options.unicode ~= false, true)
  end

  if not render(state) then
    close_menu(window, state)
    return
  end
  schedule_timeout(state)
end

local function backspace(window, pane)
  local state = states[window:window_id()]
  if not state then
    return
  end

  if state.overlay and pane and pane:pane_id() ~= state.overlay:pane_id() then
    close_menu(window, state)
    return
  end

  if #state.buffer == 0 then
    return
  end

  state.buffer = state.buffer:sub(1, -2)
  state.message = nil
  state.page = 0
  debug_log(state.options, 'input=' .. state.buffer)

  if not render(state) then
    close_menu(window, state)
    return
  end
  schedule_timeout(state)
end

local function page_by(window, pane, delta)
  local state = states[window:window_id()]
  if not state then
    return
  end

  if state.overlay and pane and pane:pane_id() ~= state.overlay:pane_id() then
    close_menu(window, state)
    return
  end

  state.page = math.max(0, state.page + delta)
  debug_log(state.options, 'page=' .. state.page)
  if not render(state) then
    close_menu(window, state)
    return
  end
  schedule_timeout(state)
end

local function cancel(window, pane)
  local state = states[window:window_id()]
  if state then
    close_menu(window, state)
  end
end

local function open_menu(window, target)
  local window_id = window:window_id()
  local existing = states[window_id]
  if existing then
    -- The same physical modifier press may be reported once with NONE and
    -- once with CTRL, depending on the windowing backend. Ignore duplicates.
    return
  end

  if is_anchor_pane(target) then
    pcall(function()
      window:perform_action(act.CloseCurrentPane { confirm = false }, target)
    end)
    return
  end

  cleanup_marked_panes(window)

  local prior_table
  pcall(function()
    prior_table = window:active_key_table()
  end)

  local placeholder = placeholder_argv(active_options)

  local split_ok, overlay = pcall(function()
    return target:split { args = placeholder }
  end)
  if not split_ok or not overlay then
    log('could not create overlay pane: ' .. tostring(overlay))
    return
  end

  pcall(function()
    if overlay.activate then
      overlay:activate()
    end
  end)
  pcall(function()
    window:perform_action(act.TogglePaneZoomState, overlay)
  end)

  local state = {
    window = window,
    window_id = window_id,
    target = target,
    overlay = overlay,
    prior_table = prior_table,
    buffer = '',
    page = 0,
    message = nil,
    generation = 0,
    closed = false,
    options = active_options,
  }
  states[window_id] = state
  debug_log(active_options, 'overlay opened, pane=' .. tostring(overlay:pane_id()))

  if not render(state) then
    close_menu(window, state)
    return
  end

  local activated, activation_error = pcall(function()
    window:perform_action(
      act.ActivateKeyTable {
        name = KEY_TABLE,
        one_shot = false,
        replace_current = false,
        prevent_fallback = true,
      },
      overlay
    )
  end)
  if not activated then
    log('could not activate input key table: ' .. tostring(activation_error))
    close_menu(window, state)
    return
  end

  schedule_timeout(state)
end

local function safe_callback(callback)
  return wezterm.action_callback(function(window, pane)
    local ok, error_message = pcall(callback, window, pane)
    if not ok then
      log('callback failed: ' .. tostring(error_message))
    end
  end)
end

local function build_key_table(options)
  local table_entries = {}

  local function add(key, mods, callback)
    table_entries[#table_entries + 1] = {
      key = key,
      mods = mods,
      action = safe_callback(callback),
    }
  end

  local directions = { 'U', 'D', 'L', 'R' }
  for _, direction in ipairs(directions) do
    local keys = { DIRECTION_KEYS[direction] }

    if options.wasd == 'both' then
      keys[#keys + 1] = 'phys:' .. WASD_KEYS[direction]
      keys[#keys + 1] = 'mapped:' .. WASD_KEYS[direction]
    elseif options.wasd == 'physical' then
      keys[#keys + 1] = 'phys:' .. WASD_KEYS[direction]
    elseif options.wasd == 'mapped' then
      keys[#keys + 1] = 'mapped:' .. WASD_KEYS[direction]
    end

    for _, key in ipairs(keys) do
      for _, mods in ipairs { 'NONE', 'CTRL' } do
        add(key, mods, function(window, pane)
          step(window, pane, direction)
        end)
      end
    end
  end

  for _, mods in ipairs { 'NONE', 'CTRL' } do
    add('Escape', mods, cancel)
    add('Backspace', mods, backspace)
  end

  local function add_page_binding(key, mods, delta)
    add(key, mods, function(window, pane)
      page_by(window, pane, delta)
    end)
  end

  -- Prefer the comma/period keys with Shift, which are labelled as angle
  -- brackets on many keyboards. Bind the unshifted forms too, and keep the
  -- PageUp/PageDown names as compatibility aliases.
  for _, mods in ipairs { 'NONE', 'SHIFT', 'CTRL', 'SHIFT|CTRL' } do
    add_page_binding('<', mods, -1)
    add_page_binding('>', mods, 1)
    add_page_binding(',', mods, -1)
    add_page_binding('.', mods, 1)
  end

  for _, mods in ipairs { 'NONE', 'CTRL' } do
    add('PageUp', mods, function(window, pane)
      page_by(window, pane, -1)
    end)
    add('PageDown', mods, function(window, pane)
      page_by(window, pane, 1)
    end)
  end

  return table_entries
end

local function register_events()
  if events_registered then
    return
  end
  events_registered = true

  wezterm.on('update-status', function(window, pane)
    local state = states[window:window_id()]
    if state and state.overlay and pane and pane:pane_id() ~= state.overlay:pane_id() then
      close_menu(window, state)
    end
  end)

  wezterm.on('window-focus-changed', function(window)
    if not window:is_focused() then
      local state = states[window:window_id()]
      if state then
        close_menu(window, state)
      end
    end
  end)

  wezterm.on('window-resized', function(window)
    local state = states[window:window_id()]
    if state then
      render(state)
    end
  end)

  wezterm.on('window-config-reloaded', function(window)
    cleanup_marked_panes(window)
  end)
end

function M.apply_to_config(config, user_options)
  local options = merge_options(user_options)
  initialized = true
  active_options = options

  local commands, command_errors = load_commands(options)
  active_commands = commands
  active_errors = command_errors

  for _, message in ipairs(command_errors) do
    log(message)
  end

  if options.trigger == false then
    return M
  end

  local bindings = trigger_bindings(options)
  for _, binding in ipairs(bindings) do
    local conflict = find_conflict(config, binding)
    if conflict then
      if conflict == 'config.leader' or options.on_conflict ~= 'replace' then
        error(
          string.format(
            "Helldiverstyle_wezterm_commandnotes: trigger %s+%s is already used in %s. "
              .. "Change options.trigger, or use on_conflict='replace' for a key binding.",
            binding.key,
            binding.mods,
            conflict
          )
        )
      end
    end
  end

  if type(config.keys) ~= 'table' then
    config.keys = {}
  end
  if type(config.key_tables) ~= 'table' then
    config.key_tables = {}
  end
  if config.key_tables[KEY_TABLE] ~= nil then
    error('Helldiverstyle_wezterm_commandnotes: key table ' .. KEY_TABLE .. ' is already defined')
  end

  config.key_tables[KEY_TABLE] = build_key_table(options)
  for _, binding in ipairs(bindings) do
    table.insert(config.keys, {
      key = binding.key,
      mods = binding.mods,
      action = safe_callback(open_menu),
    })
  end

  register_events()

  return M
end

M.is_initialized = function()
  return initialized
end

return M
