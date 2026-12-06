#!/bin/sh
# once: the plugin's one entry point. hooks.json runs it for each hook event, with the event name as $1 and the
# hook's JSON input on stdin. `sh hooks/once.sh doctor` shows, in a terminal, what the self-check finds.
# It fails open: on any error it exits 0 and prints nothing. It exits 2 only on purpose, to keep Claude going.

ONCE_ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." 2>/dev/null && pwd) || exit 0
for _f in base.sh selfcheck.sh json.awk scrub.awk stop.awk flags.awk; do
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

# prompt_submit: raises the lasting flag for this turn when the prompt may hold something to keep, and asks
# Claude to close its reply with a Noted: line or with "Nothing to keep.". When a whole token of the prompt is a
# value from the project's .env files, it names that variable, never the value, and raises the flag too.
# Nothing of the prompt is written.
prompt_submit() {
  once_load
  [ "$ONCE_ACTIVE" = yes ] || return 0
  (umask 077 && mkdir -p "$ONCE_SESSION_DIR") 2>/dev/null
  rm -f "$ONCE_SESSION_DIR/lasting" "$ONCE_SESSION_DIR/names"
  _out=$(json_get prompt | $ONCE_AWK -f "$ONCE_ROOT/lib/scrub.awk" -f "$ONCE_ROOT/lib/flags.awk" 2>/dev/null)
  _lasting=no
  _names=
  _ifs=$IFS
  set -f
  IFS='
'
  for _l in $_out; do
    case $_l in
      lasting) _lasting=yes ;;
      "env "*) _names="$_names${_names:+, }${_l#env }" ;;
    esac
  done
  IFS=$_ifs
  set +f
  if [ "$_lasting" = no ] && [ -z "$_names" ]; then
    log "UserPromptSubmit: no flag"
    return 0
  fi
  printf 'lasting\n' | once_write "$ONCE_SESSION_DIR/lasting"
  [ -n "$_names" ] && printf '%s\n' "$_names" | once_write "$ONCE_SESSION_DIR/names"
  printf '<once>\n'
  [ "$_lasting" = yes ] && printf '%s\n' "The user's message may hold something to keep for later sessions. If it does, end your reply with the Noted: line or lines of the once protocol. If it holds nothing lasting, end your reply with the words: Nothing to keep."
  [ -n "$_names" ] && printf '%s\n' "The user's message holds the value of $_names from the project's .env files. Never write that value. If it is worth keeping, end your reply with a Noted: line that names $_names instead of the value; if not, end it with the words: Nothing to keep."
  printf '</once>\n'
  log "UserPromptSubmit: lasting flag set (lasting words: $_lasting; .env names: ${_names:-none})"
}

# stop: files the Noted: and Ended: lines of the reply (lib/stop.awk does the work), shows the receipt, and keeps
# Claude going once when something needs its answer. It files even when Claude is already continuing, but then
# never keeps it going again.
stop() {
  once_load
  [ "$ONCE_ACTIVE" = yes ] || return 0
  _flag=no
  [ -f "$ONCE_SESSION_DIR/lasting" ] && _flag=yes
  _names=$(cat "$ONCE_SESSION_DIR/names" 2>/dev/null)
  rm -f "$ONCE_SESSION_DIR/lasting" "$ONCE_SESSION_DIR/names"
  _msg=$(json_get last_assistant_message) || { log "Stop: no reply text in the hook input"; return 0; }
  _again=$(json_get stop_hook_active) || _again=false
  _git=
  [ "$ONCE_GIT" = yes ] && _git=$(git -C "$ONCE_PROJECT" config user.name 2>/dev/null)
  mkdir -p "$ONCE_DIR" 2>/dev/null && once_gitignore
  once_lock "$ONCE_DIR" || { log "Stop: the lesson files are busy, nothing filed"; return 0; }
  _nr=$ONCE_DIR/.new-rules.$$
  _nm=$ONCE_DIR/.new-moments.$$
  _out=$(printf '%s\n' "$_msg" | ONCE_TODAY=$(date +%Y-%m-%d) ONCE_NEXT=$(once_state_get next) ONCE_GITNAME=$_git \
    ONCE_RULES=$ONCE_RULES ONCE_MOMENTS=$ONCE_MOMENTS ONCE_NEW_RULES=$_nr ONCE_NEW_MOMENTS=$_nm \
    ONCE_LASTING=$_flag ONCE_NAMES=$_names ONCE_AGAIN=$_again $ONCE_AWK -f "$ONCE_ROOT/lib/scrub.awk" -f "$ONCE_ROOT/lib/stop.awk" 2>/dev/null) || {
    rm -f "$_nr" "$_nm"
    once_unlock
    log "Stop: the filing step failed, nothing written"
    return 0
  }
  _tab=$(printf '\t')
  _block= _json= _logl=
  _ifs=$IFS
  set -f
  IFS='
'
  for _l in $_out; do
    case $_l in
      "next$_tab"*) case ${_l#next"$_tab"} in '' | *[!0-9]*) ;; *) once_state_set next "${_l#next"$_tab"}" ;; esac ;;
      "write${_tab}rules") [ -s "$_nr" ] && mkdir -p "${ONCE_RULES%/*}" && mv -f "$_nr" "$ONCE_RULES" ;;
      "remove${_tab}rules") rm -f "$ONCE_RULES" ;;
      "write${_tab}moments") [ -s "$_nm" ] && mv -f "$_nm" "$ONCE_MOMENTS" ;;
      "remove${_tab}moments") rm -f "$ONCE_MOMENTS" ;;
      "block$_tab"*) _block=${_l#block"$_tab"} ;;
      "json$_tab"*) _json=${_l#json"$_tab"} ;;
      "log$_tab"*) _logl=${_l#log"$_tab"} ;;
    esac
  done
  IFS=$_ifs
  set +f
  rm -f "$_nr" "$_nm"
  once_unlock
  log "$_logl"
  if [ -n "$_block" ]; then
    printf '%s\n' "$_block" >&2
    ONCE_EXIT=2
  elif [ -n "$_json" ]; then
    printf '%s\n' "$_json"
  fi
}

ONCE_EXIT=0
case ${1:-} in
  doctor) once_doctor ;;
  SessionStart) once_read_input; session_start ;;
  UserPromptSubmit) once_read_input; prompt_submit ;;
  Stop) once_read_input; stop ;;
  SessionEnd) once_read_input; session_end ;;
  *) cat >/dev/null 2>&1 ;;
esac
exit "$ONCE_EXIT"
