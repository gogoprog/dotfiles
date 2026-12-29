-- Wibar widget listing the running sessions of a coding agent (Claude Code, Qwen Code)
-- with their state. The state comes from ~/.cache/<kind>-state/<pid>/, written by the
-- agent's global hooks (~/.claude/hooks/session-state.sh, ~/.qwen/hooks/session-state.sh).
-- Working sessions get an animated spinner; each entry has its own tooltip.
-- claudewidget.lua and qwenwidget.lua set this up for each agent.

local awful = require("awful")
local gears = require("gears")
local wibox = require("wibox")
local naughty = require("naughty")

local agentwidget = {}

-- One line per session, tab separated:
-- pid, elapsed, tty, rss, state, state since, session, branch, tool, message, prompt, X window,
-- tmux, background shells, cwd
-- tmux is "<socket>\x1f<pane>" when the session runs inside tmux, empty otherwise.
-- Background shells are "<seconds running> <command>" items separated by \x1f.
-- Runs every poll, so it sticks to bash builtins: only ps and readlink are spawned.
-- Sessions are found via ~/.cache/<kind>-state/ (one dir per pid, created by the
-- SessionStart hook) instead of pgrep, which walks all of /proc: measured on the
-- real script, ~3200 syscalls per poll instead of ~16900. SessionEnd is missed on
-- SIGKILL and leaves a stale dir behind, so each pid is confirmed alive and still
-- the agent: claude is named claude, qwen is node running qwen.
-- Arguments: kind (claude or qwen), prefix of the shell tool in the state's tool field.
local list_script = [=[
kind=$1 shell_tool=$2
root="$HOME/.cache/$kind-state"

cmdline() {
  local -n out=$2
  local arg
  out=
  while IFS= read -r -d '' arg; do out+="$arg "; done < "/proc/$1/cmdline" 2>/dev/null
}

is_agent() {
  local c cl
  { read -r c < "/proc/$1/comm"; } 2>/dev/null || return 1
  case $kind in
    claude) [ "$c" = claude ] ;;
    qwen)
      [[ $c == node* ]] || return 1
      cmdline "$1" cl
      [[ $cl == */qwen\ * || $cl == *qwen-code/* ]]
      ;;
    *) return 1 ;;
  esac
}

pids=
for d in "$root"/*; do
  [ -d "$d" ] || continue
  p=${d##*/}
  case $p in ''|*[!0-9]*) continue ;; esac
  is_agent "$p" || continue
  pids+="$p"$'\n'
done
pids=${pids%$'\n'}
[ -n "$pids" ] || exit 0
read -r uptime _ < /proc/uptime
uptime=${uptime%.*}
declare -A elapsed tty rss
while read -r p e t r; do
  elapsed[$p]=$e tty[$p]=$t rss[$p]=$r
done < <(ps -o pid=,etimes=,tty=,rss= -p "${pids//$'\n'/,}")

# Reads the first line of a state file into the variable named $1, tabs replaced.
f() {
  local -n var=$1
  var=
  { IFS= read -r var < "$d/$1"; } 2>/dev/null
  var=${var//$'\t'/ }
}

for p in $pids; do
  d="$root/$p"
  cwd=$(readlink "/proc/$p/cwd")
  f state; f since; f session; f tool; f message; f prompt

  branch= dir=$cwd
  while [ -n "$dir" ]; do
    if [ -f "$dir/.git/HEAD" ]; then
      IFS= read -r head < "$dir/.git/HEAD"
      branch=${head#ref: refs/heads/}
      break
    fi
    dir=${dir%/*}
  done

  window= tmux= pane=
  while IFS= read -r -d '' kv; do
    case $kv in
      WINDOWID=*) window=${kv#WINDOWID=} ;;
      TMUX=*) tmux=${kv#TMUX=} ;;
      TMUX_PANE=*) pane=${kv#TMUX_PANE=} ;;
    esac
  done < "/proc/$p/environ" 2>/dev/null
  [ -n "$tmux" ] && [ -n "$pane" ] && tmux="${tmux%%,*}"$'\x1f'"$pane" || tmux=

  # Shells started by the shell tool are children: for claude they source a shell
  # snapshot and the command is the eval'd string, for qwen they are "bash -c <command>"
  # (hooks run the same way and are skipped). The one the current shell tool call runs
  # is not background.
  shells= kids=()
  for t in /proc/$p/task/*/children; do
    k=()
    { read -r -a k < "$t"; } 2>/dev/null
    kids+=("${k[@]}")
  done
  for c in "${kids[@]}"; do
    cmdline "$c" cl
    case $kind in
      claude)
        [[ $cl == *shell-snapshots* ]] || continue
        cmd=${cl#*&& eval \'}
        cmd=${cmd%\' < /dev/null*}
        cmd=${cmd//\'\"\'\"\'/\'}
        ;;
      qwen)
        [[ $cl == bash\ -c\ * && $cl != *session-state.sh* ]] || continue
        cmd=${cl#bash -c }
        cmd=${cmd% }
        ;;
    esac
    cmd=${cmd//[$'\t\n']/ }
    n=${#shell_tool}
    [ "$state" = working ] && [ "${tool:0:n}" = "$shell_tool" ] && [ "${tool:n:40}" = "${cmd:0:40}" ] && continue
    { read -r stat < "/proc/$c/stat"; } 2>/dev/null || continue
    set -- ${stat##*) }
    shells+="${shells:+$'\x1f'}$((uptime - ${20} / 100)) ${cmd:0:400}"
  done

  printf '%s\t' "$p" "${elapsed[$p]}" "${tty[$p]}" "${rss[$p]}" "$state" "${since:-0}" \
    "$session" "${branch:0:40}" "$tool" "$message" "$prompt" "$window" "$tmux" "$shells"
  printf '%s\n' "$cwd"
done
]=]

local spinner_frames = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }

-- working is overridden per agent with its brand color.
local colors = {
  working = "#D97757",
  waiting = "#EB8F8F",
  idle    = "#8FEB8F",
  unknown = "#666666",
  shells  = "#8FB8EB",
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
    if #f == 15 and f[1]:match("^%d+$") then
      local shells = {}
      for item in f[14]:gmatch("[^\31]+") do
        local seconds, cmd = item:match("^(%-?%d+) (.*)$")
        if seconds then
          -- Drop leading "VAR=value;" assignments so the actual command shows.
          local stripped
          repeat
            stripped = cmd
            cmd = cmd:gsub("^[%a_][%w_]*=%S*;%s*", "")
          until cmd == stripped
          table.insert(shells, { elapsed = math.max(0, tonumber(seconds)), cmd = cmd })
        end
      end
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
        tmux    = f[13]:match("^([^\31]+)\31(.+)$") and {
          socket = f[13]:match("^([^\31]+)"),
          pane   = f[13]:match("\31(.+)$"),
        } or nil,
        shells  = shells,
        dir     = f[15],
        name    = f[15]:match("([^/]+)/*$") or f[15],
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

-- Selects the session's tmux pane, then prints "window <X window>" for a tmux client attached
-- to its tmux session in a local terminal, or "detached <tmux session id>" when there is none.
local tmux_cmd = [=[
sock=$1 pane=$2
id=$(tmux -S "$sock" display-message -p -t "$pane" '#{session_id}') || exit 1
tmux -S "$sock" select-window -t "$pane" \; select-pane -t "$pane"
for c in $(tmux -S "$sock" list-clients -t "$id" -F '#{client_pid}'); do
  while IFS= read -r -d '' kv; do
    [[ $kv == WINDOWID=* ]] && echo "window ${kv#WINDOWID=}"
  done < "/proc/$c/environ" 2>/dev/null
done
echo "detached $id"
]=]

-- Brings up the terminal a session runs in. Inside tmux, focuses a terminal attached to it or
-- opens a new one attaching to it. Otherwise focuses its terminal window, and when there is
-- none (closed, or started over ssh) opens a terminal in the session's directory.
local function focus_session(s, terminal, label)
  if s.tmux then
    awful.spawn.easy_async({ "bash", "-c", tmux_cmd, "-", s.tmux.socket, s.tmux.pane }, function(stdout)
      for window in stdout:gmatch("window (%d+)") do
        if focus_window(tonumber(window)) then
          return
        end
      end
      local id = stdout:match("detached (%S+)")
      if id then
        awful.spawn({ terminal, "-e", "tmux", "-S", s.tmux.socket, "attach", "-t", id })
      else
        naughty.notify({ text = "tmux pane of " .. label .. " session " .. s.name .. " not found" })
      end
    end)
    return
  end
  if focus_window(s.window) then
    return
  end
  naughty.notify({ text = "No terminal window for " .. label .. " session " .. s.name
    .. (s.tty ~= "?" and " (" .. s.tty .. ")" or "") .. ", opening one in its directory" })
  awful.spawn({ terminal, "-cd", s.dir })
end

local function span(color, text)
  return string.format("<span foreground='%s'>%s</span>", color, gears.string.xml_escape(text))
end

-- Idle sessions still running background shells (e.g. a long build) keep animating, in blue.
local function busy_in_background(s)
  return #s.shells > 0 and (s.state == "idle" or s.state == "unknown")
end

local function is_animated(s)
  return s.state == "working" or busy_in_background(s)
end

local function render_entry(s, frame, working_color)
  local color, icon
  if s.state == "working" then
    color, icon = working_color or colors.working, spinner_frames[frame]
  elseif s.state == "waiting" then
    color, icon = colors.waiting, "!"
  elseif busy_in_background(s) then
    color, icon = colors.shells, spinner_frames[frame]
  elseif s.state == "idle" then
    color, icon = colors.idle, "✓"
  else
    color, icon = colors.unknown, "?"
  end

  local text = span(color, icon .. " " .. s.name)
  if #s.shells > 0 then
    text = text .. span(colors.shells, " ⚙" .. #s.shells)
  end
  return text
end

local function render_tooltip(s, now)
  local header = s.name .. " — " .. s.state
  if s.state ~= "unknown" and s.since > 0 then
    header = header .. " for " .. format_duration(math.max(0, now - s.since))
  end
  if #s.shells > 0 then
    header = header .. string.format(", %d background shell%s", #s.shells, #s.shells > 1 and "s" or "")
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
  for i, shell in ipairs(s.shells) do
    add(i == 1 and "shells" or "", format_duration(shell.elapsed) .. "  " .. truncate(shell.cmd, 72))
  end
  add("session", s.session:sub(1, 8))
  add("process", string.format("pid %s · %s · up %s · %d MB",
    s.pid, s.tty, format_duration(s.elapsed), math.floor(s.rss / 1024)))
  table.insert(lines, "")
  if s.tmux then
    table.insert(lines, "click to focus its tmux pane")
  elseif s.window then
    table.insert(lines, "click to focus its terminal")
  else
    table.insert(lines, "terminal window unknown, click to open one in its directory")
  end

  return table.concat(lines, "\n")
end

-- args.kind (claude or qwen), args.label (agent name for notifications), args.shell_tool
-- (prefix of the shell tool in the state's tool field) and args.working_color are set by
-- the agent's module; the other args are the user's.
function agentwidget.new(args)
  args = args or {}
  local kind = args.kind
  local label = args.label or kind
  local font = args.font
  local terminal = args.terminal or awful.util.terminal or "xterm"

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

  local entry_padding = args.entry_padding or 6
  local outer_padding = args.outer_padding or 8

  local layout = wibox.layout.fixed.horizontal()
  local none = wibox.widget.textbox()
  set_markup(none, span(colors.unknown, kind .. ": none"))

  local sessions = {}
  local entries = {} -- pid -> { textbox, tooltip }
  local shown_pids = nil
  local frame = 1

  -- Every set_markup relayouts the wibar, so only touch entries whose text changed.
  local function redraw(only_animated)
    for _, s in ipairs(sessions) do
      if not only_animated or is_animated(s) then
        local entry = entries[s.pid]
        local text = render_entry(s, frame, args.working_color)
        if text ~= entry.markup then
          entry.markup = text
          set_markup(entry.textbox, text)
        end
      end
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
      layout:add(entries[s.pid].widget)
    end
  end

  local spinner = gears.timer({
    timeout = args.frame_time or 0.25,
    callback = function()
      frame = frame % #spinner_frames + 1
      redraw(true)
    end,
  })

  local function update(stdout)
    sessions = parse(stdout)

    local alive = {}
    local working = false
    local now = os.time()
    for _, s in ipairs(sessions) do
      alive[s.pid] = true
      working = working or is_animated(s)
      if not entries[s.pid] then
        local textbox = wibox.widget.textbox()
        -- The padding is part of the entry, so it also shows the tooltip and takes clicks.
        local padded = wibox.container.margin(textbox, entry_padding, entry_padding)
        local entry = {
          textbox = textbox,
          widget = padded,
          tooltip = awful.tooltip({ objects = { padded }, font = font }),
        }
        padded:buttons(gears.table.join(awful.button({ }, 1, function()
          focus_session(entry.session, terminal, label)
        end)))
        entries[s.pid] = entry
      end
      local entry = entries[s.pid]
      entry.session = s
      local tip = render_tooltip(s, now)
      if tip ~= entry.tip then
        entry.tip = tip
        entry.tooltip.text = tip
      end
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

  local list_cmd = { "bash", "-c", list_script, "-", kind, args.shell_tool or "" }
  awful.widget.watch(list_cmd, args.timeout or 2, function(_, stdout) update(stdout) end, layout)

  return wibox.container.margin(layout, outer_padding, outer_padding)
end

-- Exposed for testing outside awesome.
agentwidget._parse = parse
agentwidget._render_entry = render_entry
agentwidget._render_tooltip = render_tooltip

agentwidget._list_script = list_script

return agentwidget
