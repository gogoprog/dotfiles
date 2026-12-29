-- Wibar widget listing the running Qwen Code sessions with their state, see agentwidget.lua.
-- The state comes from ~/.cache/qwen-state/<pid>/, written by the global hooks
-- in ~/.qwen/settings.json (~/.qwen/hooks/session-state.sh).

local agentwidget = require("agentwidget")

local qwenwidget = {}

function qwenwidget.new(args)
  args = args or {}
  return agentwidget.new(setmetatable({
    kind = "qwen",
    label = "Qwen",
    shell_tool = "run_shell_command: ",
    working_color = "#8B7CF6",
  }, { __index = args }))
end

-- Exposed for testing outside awesome.
qwenwidget._parse = agentwidget._parse
qwenwidget._render_entry = agentwidget._render_entry
qwenwidget._render_tooltip = agentwidget._render_tooltip

return qwenwidget
