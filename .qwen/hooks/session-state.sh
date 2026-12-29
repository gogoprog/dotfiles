#!/usr/bin/env bash
# Records this Qwen Code session's state for the awesome wibar widget, in
# ~/.cache/qwen-state/<qwen pid>/:
#   state    idle | working | waiting
#   since    epoch seconds when the state last changed
#   session  session id
#   prompt   last prompt sent
#   tool     tool currently running, with a short summary of its input
#   message  last notification (e.g. what permission is being asked)
# Must stay silent on stdout: some hook events add stdout to the context.

state="$1"
input=$(cat)

# Qwen runs as node (comm "node" or "node-MainThread"), so it is told apart by its cmdline.
is_qwen() {
  local c cl= arg
  { read -r c < "/proc/$1/comm"; } 2>/dev/null || return 1
  [[ $c == node* ]] || return 1
  while IFS= read -r -d '' arg; do cl+="$arg "; done < "/proc/$1/cmdline" 2>/dev/null
  [[ $cl == */qwen\ * || $cl == *qwen-code/* ]]
}

# Walk up from the hook shell to the qwen process that ran it.
pid=$PPID
while [ "${pid:-0}" -gt 1 ] && ! is_qwen "$pid"; do
  pid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')
done
[ "${pid:-0}" -gt 1 ] || exit 0

dir="$HOME/.cache/qwen-state/$pid"

if [ "$state" = "end" ]; then
  rm -rf "$dir"
  exit 0
fi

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

tool_summary='.tool_name + ": " + ((.tool_input.command // .tool_input.file_path // .tool_input.absolute_path // .tool_input.pattern // .tool_input.url // .tool_input.description // .tool_input.prompt // "") | tostring)'

case "$(field '.hook_event_name')" in
  UserPromptSubmit)
    field '.prompt' > "$dir/prompt"
    rm -f "$dir/tool" "$dir/message"
    ;;
  PreToolUse)
    field "$tool_summary" > "$dir/tool"
    rm -f "$dir/message"
    ;;
  PostToolUse|PostToolUseFailure)
    rm -f "$dir/tool" "$dir/message"
    ;;
  PermissionRequest)
    { printf 'permission for '; field "$tool_summary"; } > "$dir/message"
    ;;
  Notification)
    field '.message' > "$dir/message"
    ;;
  Stop|StopFailure)
    rm -f "$dir/tool" "$dir/message"
    ;;
esac
exit 0
