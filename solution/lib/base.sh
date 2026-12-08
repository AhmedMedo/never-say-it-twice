# base.sh: helpers every hook uses. Sourced by hooks/once.sh. POSIX sh.

# log <text>: appends one line to the debug log, only if ONCE_DEBUG is set to a file path. The line goes through
# the scrubber first, once an awk has been chosen; until then only fixed words are logged.
log() {
  [ -n "${ONCE_DEBUG:-}" ] || return 0
  _m=$*
  if [ -n "${ONCE_AWK:-}" ]; then
    _m=$(printf '%s\n' "$_m" | $ONCE_AWK -v SCRUB_MAIN=1 -f "$ONCE_ROOT/lib/scrub.awk" 2>/dev/null) || _m="(a line the scrubber could not read)"
  fi
  printf '%s %s\n' "$(date +%Y-%m-%dT%H:%M:%S)" "$_m" >>"$ONCE_DEBUG" 2>/dev/null
  return 0
}

# The project: CLAUDE_PROJECT_DIR, which Claude Code sets for hooks, else the current folder.
ONCE_PROJECT=${CLAUDE_PROJECT_DIR:-$PWD}
export ONCE_PROJECT
ONCE_DIR=$ONCE_PROJECT/.claude/once
ONCE_RULES=$ONCE_PROJECT/.claude/rules/once.md
ONCE_MOMENTS=$ONCE_DIR/moments.md

# The project's .env files, one per line, for the scrubber: every file named .env* anywhere in the project (api/.env
# as well as .env.local at the root), and links to such files, but never inside .git, node_modules, vendor or
# .worklog.
ONCE_ENVFILES=
_list=$(CDPATH='' cd -- "$ONCE_PROJECT" 2>/dev/null && find . \( -name .git -o -name node_modules -o -name vendor -o \
  -name .worklog \) -prune -o -name '.env*' \( -type f -o -type l \) -print 2>/dev/null)
_ifs=$IFS
set -f
IFS='
'
for _f in $_list; do ONCE_ENVFILES="$ONCE_ENVFILES$ONCE_PROJECT/${_f#./}
"; done
IFS=$_ifs
set +f
_list=
export ONCE_ENVFILES

# once_state_get <key>, once_state_set <key> <value>: plain "key: value" lines in .claude/once/state. The caller
# holds the lock for a set.
once_state_get() { $ONCE_AWK -v k="$1: " 'index($0, k) == 1 { print substr($0, length(k) + 1); exit }' "$ONCE_DIR/state" 2>/dev/null; }
once_state_set() {
  { grep -v "^$1: " "$ONCE_DIR/state" 2>/dev/null; printf '%s: %s\n' "$1" "$2"; } | once_write "$ONCE_DIR/state"
}
once_state_del() {
  grep -q "^$1: " "$ONCE_DIR/state" 2>/dev/null || return 0
  grep -v "^$1: " "$ONCE_DIR/state" | once_write "$ONCE_DIR/state"
}

# once_read_input: keeps the hook's JSON input in ONCE_INPUT. It stays in memory and is never written to disk,
# because it can hold anything the user pasted.
once_read_input() { ONCE_INPUT=$(cat 2>/dev/null); }

# json_get <path>: prints the value at that path of the hook input; exit status as in lib/json.awk.
json_get() { printf '%s' "$ONCE_INPUT" 2>/dev/null | $ONCE_AWK -v path="$1" -f "$ONCE_ROOT/lib/json.awk"; }

# once_write <file>: replaces the file with stdin. It writes a sibling file first, then renames it over the old one.
once_write() {
  _t="$1.tmp.$$"
  if cat >"$_t" && mv -f "$_t" "$1"; then return 0; fi
  rm -f "$_t"
  return 1
}

# once_lock <folder> [waits], once_unlock: making <folder>/.lock with mkdir is the lock for a write there. It
# waits up to two seconds (or the number of seconds given) and then gives up, so the caller can fail open. A lock
# older than ten seconds was left by a hook that died, and is taken over.
once_lock() {
  ONCE_LOCK=$1/.lock
  _n=0
  while ! mkdir "$ONCE_LOCK" 2>/dev/null; do
    _at=$(cat "$ONCE_LOCK/at" 2>/dev/null)
    _now=$(date +%s 2>/dev/null)
    case $_at in '' | *[!0-9]*) ;; *)
      case $_now in '' | *[!0-9]*) ;; *)
        if [ $((_now - _at)) -gt 10 ]; then rm -rf "$ONCE_LOCK"; continue; fi ;;
      esac ;;
    esac
    _n=$((_n + 1))
    [ "$_n" -gt "${2:-2}" ] && return 1
    sleep 1
  done
  date +%s >"$ONCE_LOCK/at" 2>/dev/null
  return 0
}
once_unlock() { rm -rf "$ONCE_LOCK"; }

# once_tmpdir: makes a new private folder under the scratch folder and prints its path. It uses mktemp -d when
# the self-check found it working, and mkdir with the process id and a counter when not.
once_tmpdir() {
  if [ "${ONCE_MKTEMP:-no}" = yes ]; then mktemp -d "$ONCE_SCRATCH_DIR/t.XXXXXX" 2>/dev/null && return 0; fi
  _i=0
  while [ "$_i" -lt 100 ]; do
    _d=$ONCE_SCRATCH_DIR/t.$$.$_i
    if (umask 077 && mkdir "$_d") 2>/dev/null; then printf '%s\n' "$_d"; return 0; fi
    _i=$((_i + 1))
  done
  return 1
}

# once_cksum: prints a checksum of stdin. It uses cksum when the self-check found it working; the fallback does
# the same job in awk, a character at a time, so it is only for short text such as a command or an id.
once_cksum() {
  if [ "${ONCE_CKSUM:-no}" = yes ]; then cksum | $ONCE_AWK '{ print $1; exit }'; return; fi
  $ONCE_AWK 'BEGIN { for (i = 1; i < 256; i++) ord[sprintf("%c", i)] = i; h = 0 }
    { s = $0 "\n"; n = length(s); for (i = 1; i <= n; i++) h = (h * 31 + ord[substr(s, i, 1)]) % 4294967291 }
    END { printf "%.0f\n", h }'
}

# once_path_files: sets ONCE_FILES to the names of the path files in .claude/rules (once-<area>.md), one per line.
once_path_files() {
  ONCE_FILES=
  for _f in "$ONCE_PROJECT"/.claude/rules/once-*.md; do
    [ -f "$_f" ] || continue
    _b=${_f##*/}
    case $_b in *[!a-z0-9.-]* | *..*) continue ;; esac
    ONCE_FILES="$ONCE_FILES$_b
"
  done
}

# once_dest <name>: the path of a lesson file that lib/stop.awk names. Any other name fails, so text from a lesson
# can never point a write elsewhere.
once_dest() {
  case $1 in
    once.md) printf '%s\n' "$ONCE_RULES" ;;
    moments.md) printf '%s\n' "$ONCE_MOMENTS" ;;
    once-?*.md)
      case $1 in *[!a-z0-9.-]* | *..*) return 1 ;; esac
      printf '%s\n' "$ONCE_PROJECT/.claude/rules/$1" ;;
    *) return 1 ;;
  esac
}

# once_file <stop|start>: files the reply in ONCE_REPLY (empty at session start) with lib/stop.awk, under the
# lock, after the sweep's look-ups (lib/endings.sh): the lessons whose until is met, and the paths in the
# instruction files that are gone. Moves each file it changed into place, and keeps the counters in state. The
# caller sets ONCE_AGAIN, ONCE_LASTING, ONCE_REPEAT, ONCE_NAMES, ONCE_GITNAME, ONCE_TARGET and ONCE_OPEN for a
# reply. Sets ONCE_BLOCK, ONCE_JSON, ONCE_LOGLINE and ONCE_NOTES (lines for Claude at session start), and adds the
# lines for Claude's next prompt to the session's notice file. At turn end it also hands lib/stop.awk the turn's
# record of failed and succeeding commands (the session's "turn" file) and counts, once per session, each command
# that failed and did not succeed later: "failed <checksum>: <sessions> <last day>" in state. Fails, writing
# nothing, when the lesson files are busy or the filing step fails.
once_file() {
  ONCE_BLOCK= ONCE_JSON= ONCE_LOGLINE= ONCE_NOTES=
  mkdir -p "$ONCE_DIR" 2>/dev/null && once_gitignore
  once_lock "$ONCE_DIR" || { ONCE_LOGLINE="$1: the lesson files are busy, nothing filed"; return 1; }
  _nd=$ONCE_DIR/.new.$$
  rm -rf "$_nd"
  if ! mkdir "$_nd" 2>/dev/null; then once_unlock; return 1; fi
  once_until_met
  once_others
  once_stale
  once_path_files
  _out=$(printf '%s\n' "${ONCE_REPLY:-}" | ONCE_MODE=$1 ONCE_TODAY=$(date +%Y-%m-%d) ONCE_NEXT=$(once_state_get next) \
    ONCE_GITNAME=${ONCE_GITNAME:-} ONCE_RULESDIR=$ONCE_PROJECT/.claude/rules ONCE_DIR=$ONCE_DIR ONCE_FILES=$ONCE_FILES \
    ONCE_NEW=$_nd ONCE_LASTING=${ONCE_LASTING:-} ONCE_REPEAT=${ONCE_REPEAT:-} ONCE_NAMES=${ONCE_NAMES:-} \
    ONCE_AGAIN=${ONCE_AGAIN:-} ONCE_OTHERS=$ONCE_OTHERS ONCE_MET=$ONCE_MET ONCE_HOMES=$ONCE_HOMES \
    ONCE_LOSTSEEN=$(cat "$ONCE_SESSION_DIR/lostseen" 2>/dev/null) ONCE_GONE=$(cat "$ONCE_SESSION_DIR/gone" 2>/dev/null) \
    ONCE_TARGET=${ONCE_TARGET:-} ONCE_OPEN=${ONCE_OPEN:-} \
    ONCE_TURN=$([ "$1" = stop ] && cat "$ONCE_SESSION_DIR/turn" 2>/dev/null) \
    ONCE_FAILCOUNTED=$(cat "$ONCE_SESSION_DIR/failcounted" 2>/dev/null) ONCE_STATE=$ONCE_DIR/state \
    $ONCE_AWK -f "$ONCE_ROOT/lib/scrub.awk" -f "$ONCE_ROOT/lib/lessons.awk" -f "$ONCE_ROOT/lib/stop.awk" 2>/dev/null) || {
    rm -rf "$_nd"
    once_unlock
    return 1
  }
  _tab=$(printf '\t')
  _said= _forget= _ended=0 _notice= _seen= _fails=
  _ifs=$IFS
  set -f
  IFS='
'
  for _l in $_out; do
    case $_l in
      "next$_tab"*) case ${_l#next"$_tab"} in '' | *[!0-9]*) ;; *) once_state_set next "${_l#next"$_tab"}" ;; esac ;;
      "write$_tab"*)
        _n=${_l#write"$_tab"}
        _d=$(once_dest "$_n") && [ -s "$_nd/$_n" ] && mkdir -p "${_d%/*}" && once_inside "$_d" && mv -f "$_nd/$_n" "$_d" ;;
      "remove$_tab"*) _d=$(once_dest "${_l#remove"$_tab"}") && once_inside "$_d" && rm -f "$_d" ;;
      "other$_tab"*)
        _k=${_l#other"$_tab"}
        _n=${_k#*"$_tab"}
        _k=${_k%%"$_tab"*}
        case $_k in '' | *[!0-9]*) continue ;; esac
        # The usual IFS for this call: ONCE_AWK may be two words, such as "busybox awk".
        IFS=$_ifs
        _d=$(once_other_path "$_k" "$_n") && [ -f "$_nd/other-$_k" ] && once_rewrite "$_d" <"$_nd/other-$_k"
        IFS='
' ;;
      "said${_tab}L"*) _said="$_said ${_l#said"$_tab"}" ;;
      "failcount$_tab"*) _fails="$_fails ${_l#failcount"$_tab"}" ;;
      "forget${_tab}L"*) _forget="$_forget ${_l#forget"$_tab"}" ;;
      "ended$_tab"*) case ${_l#ended"$_tab"} in '' | *[!0-9]*) ;; *) _ended=${_l#ended"$_tab"} ;; esac ;;
      "lostseen$_tab"*) _seen="$_seen${_l#lostseen"$_tab"}
" ;;
      "note$_tab"*) ONCE_NOTES="$ONCE_NOTES- ${_l#note"$_tab"}
" ;;
      "notice$_tab"*) _notice="$_notice- ${_l#notice"$_tab"}
" ;;
      "block$_tab"*) ONCE_BLOCK=${_l#block"$_tab"} ;;
      "json$_tab"*) ONCE_JSON=${_l#json"$_tab"} ;;
      "log$_tab"*) ONCE_LOGLINE=${_l#log"$_tab"} ;;
    esac
  done
  IFS=$_ifs
  set +f
  for _i in $_said; do once_said "$_i"; done
  for _k in $_fails; do
    case $_k in '' | *[!0-9]*) continue ;; esac
    grep -qx "$_k" "$ONCE_SESSION_DIR/failcounted" 2>/dev/null && continue
    _c=$(once_state_get "failed $_k")
    _c=${_c%% *}
    case $_c in '' | *[!0-9]*) _c=0 ;; esac
    once_state_set "failed $_k" "$((_c + 1)) $(date +%Y-%m-%d)"
    printf '%s\n' "$_k" >>"$ONCE_SESSION_DIR/failcounted" 2>/dev/null
  done
  for _i in $_forget; do
    case ${_i#L} in '' | *[!0-9]*) continue ;; esac
    once_state_del "said $_i"
    once_state_del "denied $_i"
  done
  if [ "$_ended" -gt 0 ]; then
    _c=$(once_state_get ended)
    case $_c in '' | *[!0-9]*) _c=0 ;; esac
    once_state_set ended $((_c + _ended))
  fi
  [ -n "$_seen" ] && printf '%s' "$_seen" >>"$ONCE_SESSION_DIR/lostseen" 2>/dev/null
  # The ids that ended, for the rest of the session (" L1 L2").
  [ -n "$_forget" ] && printf '%s' "$_forget" >>"$ONCE_SESSION_DIR/gone" 2>/dev/null
  [ -n "$_notice" ] && printf '%s' "$_notice" >>"$ONCE_SESSION_DIR/notice" 2>/dev/null
  rm -rf "$_nd"
  once_unlock
  return 0
}

# once_said L<n>: counts in state that the user said this lesson's rule once more ("said L<n>: <times>"; a rule
# said again was said twice). Each lesson counts once per turn: the ids counted are kept in the session's scratch
# until the next prompt. The caller holds the lock.
once_said() {
  case ${1#L} in '' | *[!0-9]*) return 0 ;; esac
  grep -qx "$1" "$ONCE_SESSION_DIR/counted" 2>/dev/null && return 0
  _c=$(once_state_get "said $1")
  case $_c in '' | *[!0-9]*) _c=1 ;; esac
  once_state_set "said $1" $((_c + 1))
  printf '%s\n' "$1" >>"$ONCE_SESSION_DIR/counted" 2>/dev/null
  return 0
}

# once_stops <bash|file> <tool> <subject>: runs lib/stops.awk on the command or the project-relative path. When a
# lesson's stop refuses the call, it prints the message on stderr, keeps a check's hold in the session's scratch,
# counts the deny in state ("denied L<n>: <times> <last day>"), logs it, sets ONCE_EXIT to 2 and succeeds.
# Otherwise it fails and sets ONCE_STOPLOG for the caller's log line. A busy lock skips the count, never the deny.
once_stops() {
  ONCE_STOPLOG=
  _today=$(date +%Y-%m-%d)
  once_until_met
  # Where a command runs, for the stop of a lesson that holds in some folders only: the hook input's cwd, from the
  # project root ("" the root, "-" outside the project, "?" not known).
  _cwd=$(json_get cwd) || _cwd=
  case $_cwd in
    '') _cwd='?' ;;
    "$ONCE_PROJECT" | "$ONCE_PROJECT"/) _cwd= ;;
    *) _cwd=$(once_relpath "$_cwd") || _cwd=- ;;
  esac
  _out=$(printf '%s\n' "$3" | ONCE_CWD=$_cwd ONCE_MATCH=$1 ONCE_TOOL=$2 ONCE_TODAY=$_today ONCE_FILES=$ONCE_FILES ONCE_MET=$ONCE_MET \
    ONCE_RULESDIR=$ONCE_PROJECT/.claude/rules ONCE_DIR=$ONCE_DIR ONCE_HELD=$ONCE_SESSION_DIR/held \
    ONCE_STATE=$ONCE_DIR/state $ONCE_AWK -f "$ONCE_ROOT/lib/scrub.awk" -f "$ONCE_ROOT/lib/lessons.awk" \
    -f "$ONCE_ROOT/lib/stops.awk" 2>/dev/null) || { ONCE_STOPLOG="the stop check failed"; return 1; }
  _deny= _msg= _held= _hits=
  _tab=$(printf '\t')
  _ifs=$IFS
  set -f
  IFS='
'
  for _l in $_out; do
    case $_l in
      "deny$_tab"*) _deny=${_l#deny"$_tab"} ;;
      "msg$_tab"*) _msg="$_msg${_l#msg"$_tab"}
" ;;
      "held${_tab}L"*) _held="$_held${_l#held"$_tab"}
" ;;
      "hit${_tab}L"*) _hits="$_hits ${_l#hit"$_tab"}" ;;
      "log$_tab"*) ONCE_STOPLOG=${_l#log"$_tab"} ;;
    esac
  done
  IFS=$_ifs
  set +f
  [ -n "$_deny" ] && [ -n "$_msg" ] || return 1
  printf '%s' "$_msg" >&2
  ONCE_EXIT=2
  [ -n "$_held" ] && printf '%s' "$_held" >>"$ONCE_SESSION_DIR/held" 2>/dev/null
  if [ -n "$_hits" ] && once_lock "$ONCE_DIR" 0; then
    for _i in $_hits; do
      case ${_i#L} in '' | *[!0-9]*) continue ;; esac
      _c=$(once_state_get "denied $_i")
      _c=${_c%% *}
      case $_c in '' | *[!0-9]*) _c=0 ;; esac
      once_state_set "denied $_i" "$((_c + 1)) $_today"
    done
    once_unlock
  fi
  log "PreToolUse $2: $ONCE_STOPLOG"
  return 0
}

# once_command: reads the Bash command of the hook input and sets ONCE_CMD to what the failure record keeps of it
# (lib/fail.awk: the parts that do something, scrubbed) and ONCE_CK to its checksum. Fails for a command that only
# looks around, or one it can't read.
once_command() {
  ONCE_CMD= ONCE_CK=
  _c=$(json_get tool_input.command) || return 1
  _l=$(printf '%s\n' "$_c" | $ONCE_AWK -f "$ONCE_ROOT/lib/scrub.awk" -f "$ONCE_ROOT/lib/lessons.awk" \
    -f "$ONCE_ROOT/lib/fail.awk" 2>/dev/null)
  _c=
  _tab=$(printf '\t')
  case $_l in "cmd$_tab"?*) ;; *) return 1 ;; esac
  ONCE_CMD=${_l#cmd"$_tab"}
  ONCE_CK=$(printf '%s' "$ONCE_CMD" | once_cksum)
  case $ONCE_CK in '' | *[!0-9]*) return 1 ;; esac
  return 0
}

# once_related: runs lib/related.awk on the prompt (stdin) and prints its lines. It reads the lesson files and the
# project's instruction files: CLAUDE.md, CLAUDE.local.md, .claude/CLAUDE.md and the other files in .claude/rules.
once_related() {
  _tab=$(printf '\t')
  _rel=
  [ -f "$ONCE_RULES" ] && _rel="L$_tab.claude/rules/once.md$_tab$ONCE_RULES
"
  for _f in "$ONCE_PROJECT"/.claude/rules/once-*.md; do
    [ -f "$_f" ] && _rel="${_rel}L$_tab.claude/rules/${_f##*/}$_tab$_f
"
  done
  [ -f "$ONCE_MOMENTS" ] && _rel="${_rel}L$_tab.claude/once/moments.md$_tab$ONCE_MOMENTS
"
  for _n in CLAUDE.md CLAUDE.local.md .claude/CLAUDE.md; do
    [ -f "$ONCE_PROJECT/$_n" ] && _rel="${_rel}F$_tab$_n$_tab$ONCE_PROJECT/$_n
"
  done
  for _f in "$ONCE_PROJECT"/.claude/rules/*.md; do
    case ${_f##*/} in once.md | once-*.md) continue ;; esac
    [ -f "$_f" ] && _rel="${_rel}F$_tab.claude/rules/${_f##*/}$_tab$_f
"
  done
  ONCE_RELMODE=${ONCE_RELMODE:-} ONCE_RELFILES=$_rel $ONCE_AWK -f "$ONCE_ROOT/lib/scrub.awk" -f "$ONCE_ROOT/lib/lessons.awk" \
    -f "$ONCE_ROOT/lib/related.awk" 2>/dev/null
}

# once_guard <tool> <project-relative path>: before an Edit, Write or MultiEdit of an instruction file (CLAUDE.md or
# CLAUDE.local.md in any folder, anything under .claude/rules/ or .claude/once/), reads the new text the call would
# put there (content, new_string, or each edit's new_string) and refuses the call when it holds a secret, or, in a
# file of the plugin's own, any .env value the scrubber would replace with its variable's name: exit 2, with a
# message that names the .env variable and never the value. Nothing of the text is kept. A file that is not the
# plugin's is judged strictly (lib/scrub.awk), so an ordinary word is never taken for a secret there. Succeeds when
# it refused the call.
once_guard() {
  # Any letter case: on a file system that ignores case, claude.md is CLAUDE.md.
  _lc=$(printf '%s' "$2" | tr 'ABCDEFGHIJKLMNOPQRSTUVWXYZ' 'abcdefghijklmnopqrstuvwxyz')
  case $_lc in
    claude.md | */claude.md | claude.local.md | */claude.local.md | .claude/rules/* | .claude/once/*) ;;
    *) return 1 ;;
  esac
  _strict=yes
  case $_lc in .claude/rules/once.md | .claude/rules/once-*.md | .claude/once/*) _strict=no ;; esac
  # The patterns open with "(": an older bash can't read a case inside $( ) without it.
  _out=$(
    case $1 in
      (Write) json_get tool_input.content ;;
      (Edit) json_get tool_input.new_string ;;
      (MultiEdit)
        _i=0
        while [ "$_i" -lt 100 ] && json_get "tool_input.edits.$_i.new_string"; do printf '\n'; _i=$((_i + 1)); done ;;
    esac | ONCE_STRICT=$_strict $ONCE_AWK -f "$ONCE_ROOT/lib/scrub.awk" -f "$ONCE_ROOT/lib/guard.awk" 2>/dev/null
  )
  _hits=0 _names=
  _tab=$(printf '\t')
  _ifs=$IFS
  set -f
  IFS='
'
  for _l in $_out; do
    case $_l in
      "hits$_tab"*) _hits=${_l#hits"$_tab"} ;;
      "names$_tab"*) _names=${_l#names"$_tab"} ;;
    esac
  done
  IFS=$_ifs
  set +f
  case $_hits in '' | *[!0-9]*) _hits=0 ;; esac
  [ "$_hits" -gt 0 ] || return 1
  printf 'Refused by the once plugin: the new text for %s holds a secret or a value from the project'"'"'s .env files%s. Instruction files go into git and into every session, so such a value must never be written there. Write the change again with the name of the variable%s in place of its value, or leave the value out.\n' \
    "$2" "${_names:+ (the value of $_names)}" "${_names:+ ($_names)}" >&2
  ONCE_EXIT=2
  log "PreToolUse $1: refused, the new text for $2 holds a secret (${_names:-no .env name})"
  return 0
}

# once_match <prompt|file|bash> [tool] [new file: yes|no]: runs lib/match.awk on stdin and prints its lines.
once_match() {
  once_path_files
  ONCE_MATCH=$1 ONCE_TOOL=${2:-} ONCE_NEWFILE=${3:-no} ONCE_FILES=$ONCE_FILES ONCE_RULESDIR=$ONCE_PROJECT/.claude/rules \
    ONCE_DIR=$ONCE_DIR ONCE_SHOWN=$ONCE_SESSION_DIR/shown ONCE_PROJECT=$ONCE_PROJECT \
    $ONCE_AWK -f "$ONCE_ROOT/lib/scrub.awk" -f "$ONCE_ROOT/lib/lessons.awk" -f "$ONCE_ROOT/lib/match.awk" 2>/dev/null
}

# once_take <lines of match.awk>: adds the ids shown, or loaded by Claude Code, to this session's list, and sets
# ONCE_TEXT (prompt context), ONCE_JSON (tool context) and ONCE_LOGLINE.
once_take() {
  ONCE_TEXT= ONCE_JSON= ONCE_LOGLINE=
  _ids=
  _tab=$(printf '\t')
  _ifs=$IFS
  set -f
  IFS='
'
  for _l in $1; do
    case $_l in
      "show${_tab}L"* | "seen${_tab}L"*)
        _i=${_l#*"$_tab"}
        case ${_i#L} in '' | *[!0-9]*) ;; *) _ids="$_ids$_i
" ;; esac ;;
      "text$_tab"*) ONCE_TEXT="$ONCE_TEXT${_l#text"$_tab"}
" ;;
      "json$_tab"*) ONCE_JSON=${_l#json"$_tab"} ;;
      "log$_tab"*) ONCE_LOGLINE=${_l#log"$_tab"} ;;
    esac
  done
  IFS=$_ifs
  set +f
  [ -n "$_ids" ] && printf '%s' "$_ids" >>"$ONCE_SESSION_DIR/shown" 2>/dev/null
  return 0
}

# once_relpath <path>: the path relative to the project root; fails for a path outside the project.
once_relpath() {
  case $1 in
    "$ONCE_PROJECT"/*) printf '%s\n' "${1#"$ONCE_PROJECT"/}"; return 0 ;;
    /*) ;;
    *) printf '%s\n' "${1#./}"; return 0 ;;
  esac
  _real=$(CDPATH='' cd -- "$ONCE_PROJECT" 2>/dev/null && pwd -P) || return 1
  case $1 in "$_real"/*) printf '%s\n' "${1#"$_real"/}"; return 0 ;; esac
  return 1
}
