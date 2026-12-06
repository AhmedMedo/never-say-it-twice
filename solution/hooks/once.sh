#!/bin/sh
# once: the plugin's one entry point. hooks.json runs it for each hook event, with the event name as $1 and the
# hook's JSON input on stdin. `sh hooks/once.sh doctor` shows, in a terminal, what the self-check finds.
# It fails open: on any error it exits 0 and prints nothing.

ONCE_ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." 2>/dev/null && pwd) || exit 0
for _f in base.sh selfcheck.sh json.awk; do
  if [ ! -r "$ONCE_ROOT/lib/$_f" ]; then
    [ "${1:-}" = doctor ] || cat >/dev/null 2>&1
    exit 0
  fi
done
LC_ALL=C
export LC_ALL
. "$ONCE_ROOT/lib/base.sh"
. "$ONCE_ROOT/lib/selfcheck.sh"

# session_start: runs the self-check and puts the protocol in Claude's context, with today's date filled in.
# Claude Code adds plain stdout on SessionStart to the context. The text opens with <once>, so it is never
# taken for JSON output.
session_start() {
  once_selfcheck
  if [ "$ONCE_ACTIVE" != yes ]; then
    log "SessionStart: off for this session: $ONCE_WHY"
    printf '<once>\nThe once plugin is off for this session: %s. Nothing from this session will be kept. Tell the user this once.\n</once>\n' "$ONCE_WHY"
    return 0
  fi
  once_session_dir
  once_sweep
  once_save_check
  text=$(ONCE_TODAY=$(date +%Y-%m-%d) $ONCE_AWK '{ gsub(/<today>/, ENVIRON["ONCE_TODAY"]); print }' "$ONCE_ROOT/lib/protocol.md" 2>/dev/null) || return 0
  [ -n "$text" ] || return 0
  printf '%s\n' "$text"
  if [ "$ONCE_GIT" = no ]; then
    printf '<once>\nThis project is not a git work tree, or git is missing, so once finds moved files by searching the files on disk and keeps a "merged" condition as "said". Tell the user this once.\n</once>\n'
  fi
  log "SessionStart: printed the protocol (${#text} characters); $(once_check_line)"
}

# session_end: deletes this session's scratch folder.
session_end() {
  once_load
  [ "$ONCE_ACTIVE" = yes ] || return 0
  _reason=$(json_get reason) || _reason=none
  case $_reason in *[!a-z_]*) _reason=other ;; esac
  rm -rf "$ONCE_SESSION_DIR"
  log "SessionEnd: removed this session's scratch (reason: $_reason)"
}

case ${1:-} in
  doctor) once_doctor ;;
  SessionStart) once_read_input; session_start ;;
  SessionEnd) once_read_input; session_end ;;
  *) cat >/dev/null 2>&1 ;;
esac
exit 0
