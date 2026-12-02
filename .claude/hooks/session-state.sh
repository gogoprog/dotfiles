#!/usr/bin/env bash
# Records this Claude Code session's state for the awesome wibar widget, in
# ~/.cache/claude-state/<claude pid>/:
#   state    idle | working | waiting
#   since    epoch seconds when the state last changed
#   session  session id
#   prompt   last prompt sent
#   tool     tool currently running, with a short summary of its input
#   message  last notification (e.g. what permission is being asked)
# Must stay silent on stdout: some hook events add stdout to the context.

state="$1"
input=$(cat)

# Walk up from the hook shell to the claude process that ran it.
pid=$PPID
while [ "${pid:-0}" -gt 1 ] && [ "$(cat "/proc/$pid/comm" 2>/dev/null)" != "claude" ]; do
  pid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')
done
[ "${pid:-0}" -gt 1 ] || exit 0

dir="$HOME/.cache/claude-state/$pid"

if [ "$state" = "end" ]; then
  rm -rf "$dir"
  exit 0
fi

[ -f "$dir" ] && rm -f "$dir" # older format: a single file per pid
mkdir -p "$dir"

field() {
  jq -j "($1) // empty" <<< "$input" 2>/dev/null | tr '\t\n' '  ' | cut -c1-200
}

# Only rewrite the state when it changes, recording when that happened.
if [ "$(cat "$dir/state" 2>/dev/null)" != "$state" ]; then
  echo "$state" > "$dir/state"
  printf '%(%s)T' -1 > "$dir/since"
fi

session=$(field '.session_id')
[ -n "$session" ] && echo "$session" > "$dir/session"

case "$(field '.hook_event_name')" in
  UserPromptSubmit)
    field '.prompt' > "$dir/prompt"
    rm -f "$dir/tool" "$dir/message"
    ;;
  PreToolUse)
    field '.tool_name + ": " + ((.tool_input.command // .tool_input.file_path // .tool_input.pattern // .tool_input.url // .tool_input.description // .tool_input.prompt // "") | tostring)' > "$dir/tool"
    rm -f "$dir/message"
    ;;
  Notification)
    field '.message' > "$dir/message"
    ;;
  Stop)
    rm -f "$dir/tool" "$dir/message"
    ;;
esac
exit 0
