-- Wibar widget listing the running Claude Code sessions with their state, see agentwidget.lua.
-- The state comes from ~/.cache/claude-state/<pid>/, written by the global hooks
-- in ~/.claude/settings.json (~/.claude/hooks/session-state.sh).

local agentwidget = require("agentwidget")

local claudewidget = {}

function claudewidget.new(args)
  args = args or {}
  return agentwidget.new(setmetatable({
    kind = "claude",
    label = "Claude",
    shell_tool = "Bash: ",
    working_color = "#D97757",
  }, { __index = args }))
end

-- Exposed for testing outside awesome.
claudewidget._parse = agentwidget._parse
claudewidget._render_entry = agentwidget._render_entry
claudewidget._render_tooltip = agentwidget._render_tooltip

return claudewidget
