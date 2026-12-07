#!/bin/sh
# once: the plugin's one entry point. hooks.json runs it for each hook event, with the event name as $1 and the
# hook's JSON input on stdin. `sh hooks/once.sh doctor` shows, in a terminal, what the self-check finds.
# It fails open: on any error it exits 0 and prints nothing. It exits 2 only on purpose: to keep Claude going at
# Stop, or to refuse a tool call that a lesson's stop forbids.

ONCE_ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." 2>/dev/null && pwd) || exit 0
for _f in base.sh selfcheck.sh endings.sh json.awk scrub.awk lessons.awk stop.awk match.awk flags.awk stops.awk \
  related.awk until.awk stale.awk fail.awk guard.awk; do
  if [ ! -r "$ONCE_ROOT/lib/$_f" ]; then
    [ "${1:-}" = doctor ] || cat >/dev/null 2>&1
    exit 0
  fi
done
LC_ALL=C
export LC_ALL
. "$ONCE_ROOT/lib/base.sh"
. "$ONCE_ROOT/lib/selfcheck.sh"
. "$ONCE_ROOT/lib/endings.sh"

# session_start: runs the self-check, sweeps (the lessons whose until is met end, and paths that moved are repaired
# in the instruction files), and puts the protocol in Claude's context, with today's date filled in, then what the
# sweep changed. Claude Code adds plain stdout on SessionStart to the context. The text opens with <once>, so it is
# never taken for JSON output.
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
  # After a compaction the lessons shown so far are gone from the context, so each may be shown once more.
  [ "$(json_get source)" = compact ] && rm -f "$ONCE_SESSION_DIR/shown"
  # The sweep. A lesson an earlier version kept in the wrong file also moves to the right one, with its id.
  ONCE_REPLY=
  once_file start && [ -n "$ONCE_LOGLINE" ] && log "$ONCE_LOGLINE"
  text=$(ONCE_TODAY=$(date +%Y-%m-%d) $ONCE_AWK '{ gsub(/<today>/, ENVIRON["ONCE_TODAY"]); print }' "$ONCE_ROOT/lib/protocol.md" 2>/dev/null) || return 0
  [ -n "$text" ] || return 0
  printf '%s\n' "$text"
  if [ "$ONCE_GIT" = no ]; then
    printf '<once>\nThis project is not a git work tree, or git is missing, so once can'"'"'t tell when a file named in the instructions has moved, and keeps a "merged" condition as "said". Tell the user this once.\n</once>\n'
  fi
  # A repaired line is given with its new text: Claude Code loaded CLAUDE.md and the rules files before this hook
  # ran, so the copy in Claude's context still has the old path.
  if [ -n "$ONCE_NOTES" ]; then
    printf '<once>\nThe once plugin changed these at the start of this session, after CLAUDE.md and the rules files were loaded into your context. The copy you were given is out of date at each line named here: the text below is what the file says now, so answer from it. A lesson that ended no longer applies, even if you saw it in a rules file:\n%sTell the user in one short line what once changed, giving the new text only.\n</once>\n' "$ONCE_NOTES"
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
# value from the project's .env files, it names that variable, never the value, and raises the flag too. When the
# user may be saying a rule again because it was broken, it raises the repeat flag as well, asks for a stop, and
# lists what is written already on the same subject. Nothing of the prompt is written.
prompt_submit() {
  once_load
  [ "$ONCE_ACTIVE" = yes ] || return 0
  (umask 077 && mkdir -p "$ONCE_SESSION_DIR") 2>/dev/null
  # A new turn: the record of the last turn's commands goes too.
  rm -f "$ONCE_SESSION_DIR/lasting" "$ONCE_SESSION_DIR/names" "$ONCE_SESSION_DIR/repeat" "$ONCE_SESSION_DIR/counted" \
    "$ONCE_SESSION_DIR/turn"
  _prompt=$(json_get prompt) || _prompt=
  _out=$(printf '%s\n' "$_prompt" | $ONCE_AWK -f "$ONCE_ROOT/lib/scrub.awk" -f "$ONCE_ROOT/lib/flags.awk" 2>/dev/null)
  _lasting=no
  _repeat=no
  _happened=no
  _related=
  _names=
  _ifs=$IFS
  set -f
  IFS='
'
  for _l in $_out; do
    case $_l in
      lasting) _lasting=yes ;;
      repeat) _repeat=yes ;;
      happened) _happened=yes ;;
      "env "*) _names="$_names${_names:+, }${_l#env }" ;;
    esac
  done
  IFS=$_ifs
  set +f
  # What the sweep at the end of the last turn changed, for Claude: it may still have the old lines in context.
  _notice=$(cat "$ONCE_SESSION_DIR/notice" 2>/dev/null)
  rm -f "$ONCE_SESSION_DIR/notice"
  _ended=
  _endlog=
  if [ "$_happened" = yes ]; then
    _list=$(once_until_list)
    _tab=$(printf '\t')
    _ifs=$IFS
    set -f
    IFS='
'
    for _l in $_list; do
      case $_l in
        "text$_tab"*) _ended="$_ended${_l#text"$_tab"}
" ;;
        "log$_tab"*) _endlog="; ${_l#log"$_tab"}" ;;
      esac
    done
    IFS=$_ifs
    set +f
  fi
  once_take "$(printf '%s\n' "$_prompt" | once_match prompt)"
  _rellog=
  if [ "$_repeat" = yes ] || [ "$_lasting" = yes ]; then
    _rel=$(printf '%s\n' "$_prompt" | ONCE_RELMODE=$([ "$_repeat" = yes ] && echo repeat || echo lasting) once_related)
    _tab=$(printf '\t')
    _ifs=$IFS
    set -f
    IFS='
'
    for _l in $_rel; do
      case $_l in
        "text$_tab"*) _related="$_related${_l#text"$_tab"}
" ;;
        "log$_tab"*) _rellog="; ${_l#log"$_tab"}" ;;
      esac
    done
    IFS=$_ifs
    set +f
  fi
  _prompt=
  _flag=no
  [ "$_lasting" = yes ] || [ "$_repeat" = yes ] || [ -n "$_names" ] && _flag=yes
  if [ "$_flag" = no ] && [ -z "$ONCE_TEXT" ] && [ -z "$_notice" ] && [ -z "$_ended" ]; then
    log "UserPromptSubmit: no flag; $ONCE_LOGLINE"
    return 0
  fi
  if [ "$_flag" = yes ]; then
    printf 'lasting\n' | once_write "$ONCE_SESSION_DIR/lasting"
    [ -n "$_names" ] && printf '%s\n' "$_names" | once_write "$ONCE_SESSION_DIR/names"
    [ "$_repeat" = yes ] && printf 'repeat\n' | once_write "$ONCE_SESSION_DIR/repeat"
  fi
  printf '<once>\n'
  [ -n "$_notice" ] && printf 'Since your last reply, the once plugin changed these. What you saw of these lines earlier in this session is out of date: the text below is what the file says now. A lesson that ended no longer applies, even if you saw it earlier in this session:\n%s\n' "$_notice"
  if [ -n "$_ended" ]; then
    printf '%s\n' "The user's message may say that something has happened. These lessons end on an event. If the message fulfils one, end your reply with Ended: L<id> | why: <what happened>, one line per lesson; if it fulfils none, leave them:"
    printf '%s' "$_ended"
  fi
  if [ "$_repeat" = yes ]; then
    printf '%s\n' "The user may be saying a rule again because it was broken. If so, end your reply with a Noted: line for that rule with a stop, so the once plugin refuses the action from now on: stop: block path <glob> for edits to files, stop: block cmd <start of command> for a command. Do this even when the rule is already written. When it is a line of CLAUDE.md or a rules file, the new lesson guards that line: for its rule, write the file name and five to eight words copied from the line, in quotes, instead of restating it. When it is one of the lessons below, write that lesson's rule and applies again, in the same words, with the stop. If the message repeats no rule, end your reply with the words: Nothing to keep."
    [ -n "$_related" ] && printf '%s' "$_related"
  elif [ "$_lasting" = yes ]; then
    printf '%s\n' "The user's message may hold something to keep for later sessions. If it does, end your reply with the Noted: line or lines of the once protocol. If it holds nothing lasting, end your reply with the words: Nothing to keep."
    if [ -n "$_related" ]; then
      printf '%s' "$_related"
      printf '%s\n' "If what the user says changes one of these, the new rule takes its place: add replaces: with its id or its file:line, so once rewrites that line instead of keeping two. If it only changes one folder, command or kind of task and the old rule still holds everywhere else, add except: with the same reference instead."
    fi
  fi
  [ -n "$_names" ] && printf '%s\n' "The user's message holds the value of $_names from the project's .env files. Never write that value. If it is worth keeping, end your reply with a Noted: line that names $_names instead of the value; if not, end it with the words: Nothing to keep."
  [ -n "$ONCE_TEXT" ] && printf '%s' "$ONCE_TEXT"
  printf '</once>\n'
  log "UserPromptSubmit: lasting flag $_flag (lasting words: $_lasting; repeat words: $_repeat; happened words: $_happened; .env names: ${_names:-none}); $ONCE_LOGLINE$_rellog$_endlog"
}

# pre_tool: before Claude edits or writes a file in the project, or runs a command, first checks the lessons'
# stops (lib/stops.awk): when one forbids the call, it is refused with exit 2 and a message for Claude on stderr,
# before any permission prompt. Otherwise it adds the scoped lessons for that file or command that were not shown
# yet this session (lib/match.awk picks them), as context only, and the normal permission flow goes on. Every call
# gets one line in the debug log, so the log shows the hook ran.
pre_tool() {
  once_load
  [ "$ONCE_ACTIVE" = yes ] || return 0
  _tool=$(json_get tool_name) || return 0
  _new=no
  case $_tool in
    Bash)
      _subj=$(json_get tool_input.command) || return 0
      _mode=bash ;;
    Edit | Write | MultiEdit | NotebookEdit)
      _abs=$(json_get tool_input.file_path) || _abs=$(json_get tool_input.notebook_path) || return 0
      _subj=$(once_relpath "$_abs") || { log "PreToolUse $_tool: no stop; a file outside the project"; return 0; }
      [ "$_tool" = Write ] && [ ! -e "$_abs" ] && _new=yes
      _mode=file ;;
    *) return 0 ;;
  esac
  case $_tool in Edit | Write | MultiEdit) once_guard "$_tool" "$_subj" && return 0 ;; esac
  once_path_files
  if [ -z "$ONCE_FILES" ] && [ ! -f "$ONCE_MOMENTS" ] && [ ! -f "$ONCE_RULES" ]; then
    log "PreToolUse $_tool: no stop; no lesson files"
    return 0
  fi
  (umask 077 && mkdir -p "$ONCE_SESSION_DIR") 2>/dev/null
  once_stops "$_mode" "$_tool" "$_subj" && return 0
  if [ -z "$ONCE_FILES" ] && [ ! -f "$ONCE_MOMENTS" ]; then
    log "PreToolUse $_tool: $ONCE_STOPLOG; no scoped lessons"
    return 0
  fi
  once_take "$(printf '%s\n' "$_subj" | once_match "$_mode" "$_tool" "$_new")"
  log "PreToolUse $_tool: $ONCE_STOPLOG; $ONCE_LOGLINE"
  [ -n "$ONCE_JSON" ] && printf '%s\n' "$ONCE_JSON"
  return 0
}

# failure: a Bash command ran and failed (PostToolUseFailure). Only the first line of the error is read, and only
# when it is "Exit code N"; the rest is what the command printed, and it is never kept. A command that only looks
# around is not recorded. The turn's record, in the session's scratch, gets "fail <checksum> <exit> <command>",
# with the command scrubbed. It is cleared at the next prompt. The counter in state goes up at turn end (stop).
failure() {
  once_load
  [ "$ONCE_ACTIVE" = yes ] || return 0
  [ "$(json_get tool_name)" = Bash ] || return 0
  [ "$(json_get is_interrupt)" = true ] && { log "PostToolUseFailure Bash: interrupted, not recorded"; return 0; }
  _code=$(json_get error | $ONCE_AWK 'NR == 1 { if ($0 ~ /^Exit code [0-9]+$/) print substr($0, 11) + 0; exit }')
  case $_code in '' | *[!0-9]*) log "PostToolUseFailure Bash: not an exit code, not recorded"; return 0 ;; esac
  once_command || { log "PostToolUseFailure Bash: exit $_code; a look-around command, not recorded"; return 0; }
  (umask 077 && mkdir -p "$ONCE_SESSION_DIR") 2>/dev/null
  printf 'fail\t%s\t%s\t%s\n' "$ONCE_CK" "$_code" "$ONCE_CMD" >>"$ONCE_SESSION_DIR/turn" 2>/dev/null
  log "PostToolUseFailure Bash: exit $_code; recorded $ONCE_CK"
}

# success: a Bash command succeeded (PostToolUse). It matters only after a failure in the same turn, so with no
# record for this turn it returns before reading the command. Otherwise a command that does something is added to
# the record as "ok <checksum> <command>": the commands that may be the fix. Its output is never read.
success() {
  once_load
  [ "$ONCE_ACTIVE" = yes ] || return 0
  [ -s "$ONCE_SESSION_DIR/turn" ] || return 0
  [ "$(json_get tool_name)" = Bash ] || return 0
  once_command || { log "PostToolUse Bash: a look-around command after a failure, not a fix"; return 0; }
  printf 'ok\t%s\t%s\n' "$ONCE_CK" "$ONCE_CMD" >>"$ONCE_SESSION_DIR/turn" 2>/dev/null
  log "PostToolUse Bash: succeeded after a failure this turn; recorded $ONCE_CK"
}

# stop: files the Noted: and Ended: lines of the reply (lib/stop.awk does the work), shows the receipt, and keeps
# Claude going once when something needs its answer. It files even when Claude is already continuing, but then
# never keeps it going again. The repeat flag stays until the next prompt, so a rule written while continuing is
# still counted as said again.
stop() {
  once_load
  [ "$ONCE_ACTIVE" = yes ] || return 0
  _flag=no
  [ -f "$ONCE_SESSION_DIR/lasting" ] && _flag=yes
  _names=$(cat "$ONCE_SESSION_DIR/names" 2>/dev/null)
  rm -f "$ONCE_SESSION_DIR/lasting" "$ONCE_SESSION_DIR/names"
  ONCE_REPLY=$(json_get last_assistant_message) || { log "Stop: no reply text in the hook input"; return 0; }
  ONCE_AGAIN=$(json_get stop_hook_active) || ONCE_AGAIN=false
  ONCE_GITNAME=
  [ "$ONCE_GIT" = yes ] && ONCE_GITNAME=$(git -C "$ONCE_PROJECT" config user.name 2>/dev/null)
  ONCE_REPEAT=no
  [ -f "$ONCE_SESSION_DIR/repeat" ] && ONCE_REPEAT=yes
  ONCE_LASTING=$_flag ONCE_NAMES=$_names
  # A merged condition is filed with its target branch; git is asked only when the reply may hold one.
  ONCE_TARGET= ONCE_OPEN=
  case $ONCE_REPLY in *[Mm][Ee][Rr][Gg][Ee]*) once_branches ;; esac
  if ! once_file stop; then
    log "${ONCE_LOGLINE:-Stop: the filing step failed, nothing written}"
    return 0
  fi
  log "$ONCE_LOGLINE"
  if [ -n "$ONCE_BLOCK" ]; then
    printf '%s\n' "$ONCE_BLOCK" >&2
    ONCE_EXIT=2
  elif [ -n "$ONCE_JSON" ]; then
    printf '%s\n' "$ONCE_JSON"
  fi
}

ONCE_EXIT=0
case ${1:-} in
  doctor) once_doctor ;;
  SessionStart) once_read_input; session_start ;;
  UserPromptSubmit) once_read_input; prompt_submit ;;
  PreToolUse) once_read_input; pre_tool ;;
  PostToolUseFailure) once_read_input; failure ;;
  PostToolUse) once_read_input; success ;;
  Stop) once_read_input; stop ;;
  SessionEnd) once_read_input; session_end ;;
  *) cat >/dev/null 2>&1 ;;
esac
exit "$ONCE_EXIT"
