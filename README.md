# Helldiverstyle_wezterm_commandnotes

"这个终端交给我"

<p align="center">
  <img src="assets/demo.gif" alt="在 WezTerm 中按右 Ctrl 打开快捷命令菜单并输入方向序列" width="480">
</p>

一个给 WezTerm 用的「绝地潜兵式」快捷命令启动器插件：

- 按下配置好的触发键（默认右 Ctrl）立即弹出菜单
- 用方向键或 `WASD` 输入方向序列
- 菜单实时显示当前输入，并按前缀筛选候选命令
- 命中完整序列后执行命令
- 每条命令可单独选择「新标签页执行」或「当前 shell 执行」
- 命令表放在用户自己的文件里，新增、删除、改名都不需要改插件代码

## 要求

- 建议使用较新的 WezTerm。本插件使用了 `prevent_fallback`（WezTerm 20240203 起）和插件 API。
- overlay 需要本地 pane 支持 `pane:split` 与 `pane:inject_output`。在部分远程或多路复用 pane 上这两个 API 不可用，此时打开菜单会失败并记录错误，不会退回状态栏。
- Windows、macOS、Linux 的占位进程不同，Windows 会使用 PowerShell 的 `Start-Sleep`。可通过 `placeholder` 覆盖。

## 安装

把下面这个插件片段加到用户现有 `wezterm.lua` 的 `return config` 之前。保留用户已有的颜色、字体、键位和 `config` 初始化，不要用整段示例覆盖原文件：

```lua
local stratagem = wezterm.plugin.require(
  'https://github.com/Lilysens/Helldiverstyle_wezterm_commandnotes'
)

stratagem.apply_to_config(config, {
  trigger = { key = 'RightControl', mods = 'NONE' },
  commands_file = wezterm.config_dir .. '/stratagem-commands.lua',
})
```

`wezterm.config_dir` 会自动指向每个用户自己的 WezTerm 配置目录，所以用户的命令文件路径不需要写死。

如果用户是从零写一个最小配置，完整形态才是：

```lua
local wezterm = require 'wezterm'
local config = wezterm.config_builder()

-- 其他配置

local stratagem = wezterm.plugin.require(
  'https://github.com/Lilysens/Helldiverstyle_wezterm_commandnotes'
)

stratagem.apply_to_config(config, {
  trigger = { key = 'RightControl', mods = 'NONE' },
  commands_file = wezterm.config_dir .. '/stratagem-commands.lua',
})

return config
```

`apply_to_config` 只做增量注册：

- 追加一个 `config.keys` 触发键
- 追加一个独立命名的 `config.key_tables` 表
- 不修改颜色、字体、`default_prog`、`leader` 或用户自己的命令表

### 本地开发

直接加载本地 checkout 可以避免每次修改都执行插件更新：

```lua
local stratagem_path = wezterm.config_dir .. '/Helldiverstyle_wezterm_commandnotes/plugin/init.lua'
pcall(wezterm.add_to_config_reload_watch_list, stratagem_path)
local stratagem = dofile(stratagem_path)

stratagem.apply_to_config(config, {
  trigger = { key = 'RightControl', mods = 'NONE' },
  commands_file = wezterm.config_dir .. '/stratagem-commands.lua',
  timeout_ms = 0,
})
```

使用 `wezterm.plugin.require` 的正式安装方式时，插件更新后需要执行
`wezterm.plugin.update_all()` 再重载配置。

### 离线行为

`wezterm.plugin.require` 第一次成功执行时会把仓库克隆到 WezTerm 的插件目录（Linux 通常在 `~/.local/share/wezterm/plugins/` 下）。之后启动 WezTerm 或重载配置都使用这个本地副本，**断网后仍可加载**，不会重新访问 GitHub。

以下情况仍然需要网络：

- 第一次安装，本地还没有该插件副本
- 手动执行 `wezterm.plugin.update_all()` 获取插件更新
- 删除了 WezTerm 插件目录，导致需要重新克隆

## 命令文件

### 用户命令文件放在哪里

命令文件是**用户自己的配置**，不要修改插件仓库或插件缓存里的 `examples/commands.lua`。默认配置写的是：

```lua
commands_file = wezterm.config_dir .. '/stratagem-commands.lua'
```

因此用户应该在自己的 WezTerm 配置目录（即 `wezterm.lua` 所在目录）放一个：

```text
stratagem-commands.lua
```

常见位置：

- Linux / macOS：`~/.config/wezterm/stratagem-commands.lua`
- 如果使用 `~/.wezterm.lua`：`~/stratagem-commands.lua`
- Windows：与用户实际使用的 `wezterm.lua` 同目录，例如 `%USERPROFILE%\.config\wezterm\stratagem-commands.lua`；如果使用 `%USERPROFILE%\.wezterm.lua`，则为 `%USERPROFILE%\stratagem-commands.lua`

最可靠的判断方法：**命令文件放在 `wezterm.lua` 旁边**，因为 `wezterm.config_dir` 就是加载配置的目录。用户可以直接复制插件仓库里的 `examples/commands.lua` 作为起点，再编辑这个用户目录下的副本。

例如用户的 `wezterm.lua` 中可以这样写：

```lua
commands_file = wezterm.config_dir .. '/stratagem-commands.lua'
```

如果用户把文件放在别处，只需把 `commands_file` 改成那个绝对路径。

文件内容示例：

```lua
return {
  {
    seq = 'UUDD',
    aliases = { 'UUDL' },
    label = 'Git 状态',
    target = 'shell',
    cmd = 'git status -sb',
  },
  {
    seq = 'LLRR',
    label = '列出文件',
    target = 'shell',
    cmd = 'ls -lah',
  },
  {
    seq = 'RRLL',
    label = '新开 fish 标签',
    target = 'tab',
    argv = { 'fish', '-l' },
  },
  {
    seq = 'LDRDLDUDU', -- ← ↓ → ↓ ← ↓ ↑ ↓ ↑
    label = '九位示例',
    target = 'shell',
    cmd = 'echo 9-step example',
  },
}
```

字段：

| 字段 | 必填 | 说明 |
|---|---|---|
| `seq` | 是 | 方向序列。允许 `U` `D` `L` `R`，也接受 `↑` `↓` `←` `→`。默认长度 3～9。 |
| `aliases` | 否 | 该命令的其他触发序列，与 `seq` 同级。字符串数组，或单个字符串。 |
| `label` | 否 | 菜单显示名称，默认使用序列本身。 |
| `target` | 否 | `'tab'`（默认）或 `'shell'`。 |
| `cmd` | 视情况 | 交给 shell 解释的命令字符串。`shell` 目标必填；`tab` 目标可用它。 |
| `argv` | 否 | 字符串数组，直接启动程序，仅支持 `target = 'tab'`。 |
| `shell` | 否 | `cmd` 使用的 shell 路径。默认取 `options.shell`，否则取 `$SHELL`。 |
| `cwd` | 否 | 新标签页的工作目录。 |

规则：

- 所有序列不能重复。
- `aliases` 中出现的序列与 `seq` 同等参与重复和前缀校验。
- 任意两个序列不能互为前缀，例如 `UUU` 和 `UUUD` 不能同时存在。
- 长度为 1 的序列很容易误触，因此默认要求至少 3 个方向。
- 只要序列集合合法，菜单会自动包含所有命令，不限定数量。

### 一个命令绑定多个触发序列

`aliases` 就写在命令条目里，与 `seq` 同级：

```lua
{
  seq = 'UUDD',
  aliases = { 'UUDL', 'UDDU' },
  label = 'Git 状态',
  target = 'shell',
  cmd = 'git status -sb',
}
```

这样 `UUDD`、`UUDL`、`UDDU` 都会触发同一个命令。菜单里每个序列会各自成为一行，但显示相同的 `label` 和同一个命令，方便直接看到所有可用输入。

`aliases` 中的序列同样必须满足长度 3～9、不能与其他序列（包括其他命令的序列）重复，也不能互为前缀。如果某个 alias 与同一命令的 `seq` 或其他 alias 冲突，该 alias 会被忽略并记录配置错误，主 `seq` 仍然保留。

这里的 `aliases` 只表示**触发方向序列的别名**，不定义 shell 的 command alias/function。`cmd` 仍然按目标 shell 正常解析；如果你想使用 shell 别名，请先在 fish/bash 等 shell 中定义，或直接写完整命令或脚本路径。

`target = 'shell'` 会检查当前 pane：

- 如果处于 alternate screen，例如 vim、less、htop、fzf 等，拒绝执行
- 当前前台进程必须是常见 shell 之一，否则拒绝执行
- 当前是 SSH 会话、tmux，或前台进程不是 shell 时，会拒绝执行
- 只有在本地 shell 提示符下才会通过

需要关闭保护或增加 shell 名称时，可调整 `shell_guard` / `shells` 选项。

## 操作

1. 按触发键（默认右 Ctrl），菜单立即出现。
2. 按方向键或 `WASD` 输入序列；菜单顶部会实时显示输入。
3. 按 `Backspace` 删除上一个方向。
4. 完整匹配后立即执行。
5. `Esc` 取消。
6. 按 `<` / `>`（Shift + 逗号/句号）翻页；`<` 是上一页，`>` 是下一页。也兼容 `,` / `.`，并保留 `PageUp` / `PageDown` 作为别名。仅当命令多于一页时，底部才会显示分页提示。
7. 默认不会因为等待时间自动关闭；按 `Esc` 或完成序列后关闭。
8. 如设置 `timeout_ms > 0`，则在无操作超时后自动关闭。

默认同时支持：

- 箭头键
- 物理位置的 `W` `A` `S` `D`（适合非 QWERTY 布局的「游戏按键位置」）
- 当前键盘布局映射出的 `w` `a` `s` `d`

可用 `wasd = 'physical'`、`wasd = 'mapped'` 或 `wasd = false` 调整。

菜单打开期间会激活一个独立的 key table，并开启 `prevent_fallback`，避免用户的全局快捷键在输入序列时被误触发。菜单关闭后恢复之前的 key table 栈。

## 配置项

```lua
stratagem.apply_to_config(config, {
  trigger = { key = 'RightControl', mods = 'NONE' },
  on_conflict = 'error',       -- 或 'replace'
  commands_file = wezterm.config_dir .. '/stratagem-commands.lua',
  min_length = 3,
  max_length = 9,
  timeout_ms = 0,              -- 0 = 不自动关闭；> 0 = 无操作超时关闭
  title = 'STRATAGEM',
  unicode = true,
  wasd = 'both',               -- 'both' | 'physical' | 'mapped' | false
  default_target = 'tab',      -- 'tab' | 'shell'
  shell = nil,                 -- 例如 '/bin/fish'
  shells = { 'fish', 'bash', 'zsh', 'sh', 'pwsh', 'powershell', 'cmd' },
  shell_guard = true,
  shell_clear = true,          -- 发送到 shell 前发送 Ctrl-U 清空当前输入行
  placeholder = nil,           -- 覆盖 overlay 占位进程，例如 { 'sleep', '3600' }
  debug = false,               -- true 时把 open/input/execute 等信息写入 WezTerm 日志
})
```

也可以直接传 `commands = { ... }`，但不要再同时传 `commands_file`。

### 触发键冲突

插件不会静默覆盖用户已有的绑定。如果 `trigger` 与 `config.keys` 或 `config.leader` 中已有条目冲突：

- 默认抛出明确错误，提示修改 `trigger` 或显式设置 `on_conflict = 'replace'`
- `on_conflict = 'replace'` 只对 `config.keys` 冲突生效；leader 冲突无法替换，仍会报错
- `trigger = false` 可以完全关闭插件

注意：右 Ctrl 被插件占用后不能再用于右 Ctrl 组合键。左 Ctrl 不受影响。

右 Ctrl 作为修饰键，在 WezTerm 的按键事件中通常以 `modifiers = NONE` 上报，所以示例写成：

```lua
trigger = { key = 'RightControl', mods = 'NONE' }
```

不同平台/窗口后端的修饰键事件形状可能不同。为了兼容这一点，插件的
`RightControl` 触发会同时注册 `NONE` 和 `CTRL` 两种形式；菜单已经打开时第二个事件会被忽略，不会把菜单关掉。`show-keys` 中会看到两条 `RightControl` 绑定，这是预期行为。

如果你想确认当前平台实际上报的修饰键，可以打开：

```lua
config.debug_key_events = true
```

然后查看 WezTerm 日志中 `RightControl` 的 modifiers。

macOS 笔记本和一些小键盘可能没有右 Ctrl，或右 Ctrl 不在方便的位置；请改成：

```lua
trigger = { key = 'Space', mods = 'CTRL|SHIFT' }
```

或其它不冲突的组合键。

## 已知限制

- 菜单是通过「临时 split pane + zoom」实现的**全窗口 overlay**，不是 WezTerm 原生浮动窗口。
- 打开菜单时底层 pane 会经历一次 split 和 resize，正在运行的程序可能收到 `SIGWINCH` 并重绘；关闭后布局恢复。
- 菜单关闭后会尝试回到原来的 pane 和之前的 key table。
- 如果配置重载时菜单正开着，会通过 pane 用户变量识别并清理旧 overlay。
- 在其他窗口、其他 tab、窗口失焦、pane 异常关闭等情况下会取消当前菜单，避免遗留占位 pane。
- 没有状态栏 HUD 降级；overlay 不可用时不会自动改用状态栏，避免覆盖用户自己的状态栏内容。
- 纯 WezTerm Lua 没有可靠的「按键松开」事件，`window:keyboard_modifiers()` 在部分后端上也会滞后。因此默认 `timeout_ms = 0`，不依赖超时来模拟「按住右 Ctrl」；需要超时关闭时再显式设置 `timeout_ms`。

## 开发与验证

仓库结构：

```text
plugin/init.lua      插件入口和完整实现
examples/commands.lua 示例命令表
```

配置加载检查：

```bash
wezterm --config-file ~/.config/wezterm/wezterm.lua show-keys --lua
```

应该能看到：

- 两条 `RightControl` 触发绑定（`NONE` 和 `CTRL`）
- `Helldiverstyle_wezterm_commandnotes-input` key table
- 其中所有方向键、WASD、`Esc`、`Backspace`、`<`/`>`、`,`/`.` 分页键
