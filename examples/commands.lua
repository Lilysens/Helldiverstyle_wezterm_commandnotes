-- Copy this file to your own config directory and edit it there.
--
-- seq:
--   U = up, D = down, L = left, R = right
--   The arrow characters are accepted too.
--   Sequences must not duplicate or prefix one another.
-- aliases:
--   Optional extra sequences for the same command, e.g. { 'UUDL', 'UDDU' }.
--   They follow the same length, duplicate and prefix rules as seq.
--
-- target = 'shell':
--   The command is sent to the local shell prompt.
--
-- target = 'tab':
--   A new tab is spawned. Use cmd for shell syntax, or argv for direct execution.

return {
  {
    seq = 'UUDD',
    aliases = { 'UUDL' },
    label = 'Git status',
    target = 'shell',
    cmd = 'git status -sb',
  },
  {
    seq = 'LLRR',
    label = 'List files',
    target = 'shell',
    cmd = 'ls -lah',
  },
  {
    seq = 'DDUU',
    label = 'Disk usage',
    target = 'shell',
    cmd = 'df -h',
  },
  {
    seq = 'RRLL',
    label = 'New shell tab',
    target = 'tab',
    argv = { 'fish', '-l' },
  },
  {
    seq = 'LDRDLDUDU', -- left down right down left down up down up
    label = 'Nine-step example',
    target = 'shell',
    cmd = 'echo 9-step example',
  },
}
