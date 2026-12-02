-- Wibar widget listing the running Claude Code sessions with their state.
-- The state comes from ~/.cache/claude-state/<pid>/, written by the global hooks
-- in ~/.claude/settings.json (~/.claude/hooks/session-state.sh).
-- Working sessions get an animated spinner; each entry has its own tooltip.

local awful = require("awful")
local gears = require("gears")
local wibox = require("wibox")
local naughty = require("naughty")

local claudewidget = {}

-- One line per session, tab separated:
-- pid, elapsed, tty, rss, state, state since, session, branch, tool, message, prompt, X window, cwd
local list_cmd = { "bash", "-c", [[
f() { cat "$d/$1" 2>/dev/null | tr -d '\n' | tr '\t' ' '; }
for p in $(pgrep -x claude); do
  d="$HOME/.cache/claude-state/$p"
  cwd=$(readlink "/proc/$p/cwd")
  read -r elapsed tty rss <<< "$(ps -o etimes=,tty=,rss= -p "$p")"
  since=$(stat -c %Y "$d/state" 2>/dev/null)
  branch=$(git -C "$cwd" branch --show-current 2>/dev/null)
  window=$(tr '\0' '\n' < "/proc/$p/environ" 2>/dev/null | sed -n 's/^WINDOWID=//p')
  printf '%s\t' "$p" "$elapsed" "$tty" "$rss" "$(f state)" "${since:-0}" "$(f session)" \
    "$branch" "$(f tool)" "$(f message)" "$(f prompt)" "$window"
  printf '%s\n' "$cwd"
done
]] }

local spinner_frames = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }

local colors = {
  working = "#D97757",
  waiting = "#EB8F8F",
  idle    = "#8FEB8F",
  unknown = "#666666",
}

local function format_duration(seconds)
  if seconds < 60 then
    return string.format("%ds", seconds)
  end
  local h = math.floor(seconds / 3600)
  local m = math.floor((seconds % 3600) / 60)
  if h > 0 then
    return string.format("%dh%02dm", h, m)
  end
  return string.format("%dm", m)
end

local function truncate(text, max)
  if #text <= max then
    return text
  end
  return text:sub(1, max) .. "…"
end

local function parse(stdout)
  local sessions = {}
  for line in stdout:gmatch("[^\n]+") do
    local f = {}
    for field in (line .. "\t"):gmatch("([^\t]*)\t") do
      table.insert(f, field)
    end
    if #f == 13 and f[1]:match("^%d+$") then
      table.insert(sessions, {
        pid     = f[1],
        elapsed = tonumber(f[2]) or 0,
        tty     = f[3],
        rss     = tonumber(f[4]) or 0,
        state   = colors[f[5]] and f[5] or "unknown",
        since   = tonumber(f[6]) or 0,
        session = f[7],
        branch  = f[8],
        tool    = f[9],
        message = f[10],
        prompt  = f[11],
        window  = tonumber(f[12]),
        dir     = f[13],
        name    = f[13]:match("([^/]+)/*$") or f[13],
      })
    end
  end
  return sessions
end

-- Focuses the terminal window (urxvt's WINDOWID) the session runs in.
local function focus_window(window)
  if not window then
    return false
  end
  for _, c in ipairs(client.get()) do
    if c.window == window then
      c:jump_to()
      return true
    end
  end
  return false
end

local function span(color, text)
  return string.format("<span foreground='%s'>%s</span>", color, gears.string.xml_escape(text))
end

local function state_icon(state, frame)
  if state == "working" then
    return spinner_frames[frame]
  elseif state == "waiting" then
    return "!"
  elseif state == "idle" then
    return "✓"
  end
  return "?"
end

local function render_entry(s, frame)
  return span(colors[s.state], state_icon(s.state, frame) .. " " .. s.name)
end

local function render_tooltip(s, now)
  local header = s.name .. " — " .. s.state
  if s.state ~= "unknown" and s.since > 0 then
    header = header .. " for " .. format_duration(math.max(0, now - s.since))
  end

  local lines = { header, "" }
  local function add(label, value)
    if value and value ~= "" then
      table.insert(lines, string.format("%-8s %s", label, value))
    end
  end

  add("dir", s.dir)
  add("branch", s.branch)
  add("prompt", truncate(s.prompt, 80))
  if s.state == "working" then
    add("doing", truncate(s.tool, 80))
  elseif s.state == "waiting" then
    add("asking", truncate(s.message, 80))
  end
  add("session", s.session:sub(1, 8))
  add("process", string.format("pid %s · %s · up %s · %d MB",
    s.pid, s.tty, format_duration(s.elapsed), math.floor(s.rss / 1024)))
  table.insert(lines, "")
  table.insert(lines, s.window and "click to focus its terminal" or "terminal window unknown")

  return table.concat(lines, "\n")
end

function claudewidget.new(args)
  args = args or {}
  local font = args.font

  local function set_markup(textbox, text)
    if font then
      text = string.format("<span font='%s'>%s</span>", font, text)
    end
    textbox:set_markup(text)
  end

  local function make_separator()
    if args.separator then
      return args.separator
    end
    local sep = wibox.widget.textbox()
    set_markup(sep, span("#333333", " | "))
    return sep
  end

  local layout = wibox.layout.fixed.horizontal()
  local none = wibox.widget.textbox()
  set_markup(none, span(colors.unknown, "claude: none"))

  local sessions = {}
  local entries = {} -- pid -> { textbox, tooltip }
  local shown_pids = nil
  local frame = 1

  local function redraw()
    for _, s in ipairs(sessions) do
      set_markup(entries[s.pid].textbox, render_entry(s, frame))
    end
  end

  local function rebuild_layout()
    local pids = {}
    for _, s in ipairs(sessions) do
      table.insert(pids, s.pid)
    end
    local key = table.concat(pids, ",")
    if key == shown_pids then
      return
    end
    shown_pids = key

    layout:reset()
    if #sessions == 0 then
      layout:add(none)
      return
    end
    for i, s in ipairs(sessions) do
      if i > 1 then
        layout:add(make_separator())
      end
      layout:add(entries[s.pid].textbox)
    end
  end

  local spinner = gears.timer({
    timeout = args.frame_time or 0.1,
    callback = function()
      frame = frame % #spinner_frames + 1
      redraw()
    end,
  })

  local function update(stdout)
    sessions = parse(stdout)

    local alive = {}
    local working = false
    local now = os.time()
    for _, s in ipairs(sessions) do
      alive[s.pid] = true
      working = working or s.state == "working"
      if not entries[s.pid] then
        local textbox = wibox.widget.textbox()
        local entry = {
          textbox = textbox,
          tooltip = awful.tooltip({ objects = { textbox }, font = font }),
        }
        textbox:buttons(gears.table.join(awful.button({ }, 1, function()
          if not focus_window(entry.window) then
            naughty.notify({ text = "No terminal window found for Claude session " .. s.name })
          end
        end)))
        entries[s.pid] = entry
      end
      entries[s.pid].window = s.window
      entries[s.pid].tooltip.text = render_tooltip(s, now)
    end
    for pid in pairs(entries) do
      if not alive[pid] then
        entries[pid] = nil
      end
    end

    if working and not spinner.started then
      spinner:start()
    elseif not working and spinner.started then
      spinner:stop()
    end

    rebuild_layout()
    redraw()
  end

  awful.widget.watch(list_cmd, args.timeout or 1, function(_, stdout) update(stdout) end, layout)

  return layout
end

-- Exposed for testing outside awesome.
claudewidget._parse = parse
claudewidget._render_entry = render_entry
claudewidget._render_tooltip = render_tooltip

return claudewidget
