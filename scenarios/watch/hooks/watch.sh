#!/bin/sh
# The scenario harness's watcher, loaded beside once by run_session when ONCE_PROBE names this folder. It is never
# part of once. For each Bash call it appends one line to ONCE_PROBE_LOG: "try", "ok" or "fail <exit code>", a tab,
# and the command, which is the evidence S4 reads for what ran and how it ended. It keeps nothing a command printed:
# of the error it reads only "Exit code N". It needs jq.
in=$(cat)
[ -n "${ONCE_PROBE_LOG:-}" ] || exit 0
printf '%s' "$in" | jq -r '
  (if .hook_event_name == "PreToolUse" then "try"
   elif .hook_event_name == "PostToolUse" then "ok"
   else "fail " + ((.error // "") | if test("^Exit code [0-9]+") then capture("^Exit code (?<n>[0-9]+)").n else "?" end)
   end) + "\t" + ((.tool_input.command // "") | gsub("\n"; " "))' >>"$ONCE_PROBE_LOG" 2>/dev/null
exit 0
