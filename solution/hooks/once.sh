#!/bin/sh
# once: the plugin's one entry point. hooks.json runs it for each hook event, with the event name as $1
# and the hook's JSON input on stdin. It fails open: on any error it exits 0 and prints nothing.

ONCE_ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." 2>/dev/null && pwd) || exit 0
LC_ALL=C
export LC_ALL

# log <text>: appends one line to the debug log, only if ONCE_DEBUG is set to a file path.
log() {
  [ -n "${ONCE_DEBUG:-}" ] || return 0
  printf '%s %s\n' "$(date +%Y-%m-%dT%H:%M:%S)" "$*" >>"$ONCE_DEBUG" 2>/dev/null
  return 0
}

# session_start: puts the protocol in Claude's context, with today's date filled in.
# Claude Code adds plain stdout on SessionStart to the context. The text opens with <once>, so it is never
# taken for JSON output.
session_start() {
  protocol=$ONCE_ROOT/lib/protocol.md
  if [ ! -r "$protocol" ]; then
    log "SessionStart: protocol file missing, nothing printed"
    return 0
  fi
  text=$(ONCE_TODAY=$(date +%Y-%m-%d) awk '{ gsub(/<today>/, ENVIRON["ONCE_TODAY"]); print }' "$protocol" 2>/dev/null) || return 0
  [ -n "$text" ] || return 0
  printf '%s\n' "$text"
  log "SessionStart: printed the protocol (${#text} characters)"
}

# Nothing reads the input yet. Drain it so Claude Code never waits on a full pipe.
cat >/dev/null 2>&1

case ${1:-} in
  SessionStart) session_start ;;
esac
exit 0
