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
ONCE_DIR=$ONCE_PROJECT/.claude/once
ONCE_RULES=$ONCE_PROJECT/.claude/rules/once.md
ONCE_MOMENTS=$ONCE_DIR/moments.md

# The project's .env files, one per line, for the scrubber.
ONCE_ENVFILES=
for _f in "$ONCE_PROJECT"/.env*; do
  [ -f "$_f" ] && ONCE_ENVFILES="$ONCE_ENVFILES$_f
"
done
export ONCE_ENVFILES

# once_state_get <key>, once_state_set <key> <value>: plain "key: value" lines in .claude/once/state. The caller
# holds the lock for a set.
once_state_get() { $ONCE_AWK -v k="$1: " 'index($0, k) == 1 { print substr($0, length(k) + 1); exit }' "$ONCE_DIR/state" 2>/dev/null; }
once_state_set() {
  { grep -v "^$1: " "$ONCE_DIR/state" 2>/dev/null; printf '%s: %s\n' "$1" "$2"; } | once_write "$ONCE_DIR/state"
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

# once_lock <folder>, once_unlock: making <folder>/.lock with mkdir is the lock for a write there. It waits up to
# two seconds and then gives up, so the caller can fail open. A lock older than ten seconds was left by a hook
# that died, and is taken over.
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
    [ "$_n" -gt 2 ] && return 1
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
# lock, and moves each lesson file it changed into place. The caller sets ONCE_AGAIN, ONCE_LASTING, ONCE_NAMES and
# ONCE_GITNAME for a reply. Sets ONCE_BLOCK, ONCE_JSON and ONCE_LOGLINE. Fails, writing nothing, when the lesson
# files are busy or the filing step fails.
once_file() {
  ONCE_BLOCK= ONCE_JSON= ONCE_LOGLINE=
  mkdir -p "$ONCE_DIR" 2>/dev/null && once_gitignore
  once_lock "$ONCE_DIR" || { ONCE_LOGLINE="$1: the lesson files are busy, nothing filed"; return 1; }
  _nd=$ONCE_DIR/.new.$$
  rm -rf "$_nd"
  if ! mkdir "$_nd" 2>/dev/null; then once_unlock; return 1; fi
  once_path_files
  _out=$(printf '%s\n' "${ONCE_REPLY:-}" | ONCE_MODE=$1 ONCE_TODAY=$(date +%Y-%m-%d) ONCE_NEXT=$(once_state_get next) \
    ONCE_GITNAME=${ONCE_GITNAME:-} ONCE_RULESDIR=$ONCE_PROJECT/.claude/rules ONCE_DIR=$ONCE_DIR ONCE_FILES=$ONCE_FILES \
    ONCE_NEW=$_nd ONCE_LASTING=${ONCE_LASTING:-} ONCE_NAMES=${ONCE_NAMES:-} ONCE_AGAIN=${ONCE_AGAIN:-} \
    $ONCE_AWK -f "$ONCE_ROOT/lib/scrub.awk" -f "$ONCE_ROOT/lib/lessons.awk" -f "$ONCE_ROOT/lib/stop.awk" 2>/dev/null) || {
    rm -rf "$_nd"
    once_unlock
    return 1
  }
  _tab=$(printf '\t')
  _ifs=$IFS
  set -f
  IFS='
'
  for _l in $_out; do
    case $_l in
      "next$_tab"*) case ${_l#next"$_tab"} in '' | *[!0-9]*) ;; *) once_state_set next "${_l#next"$_tab"}" ;; esac ;;
      "write$_tab"*)
        _n=${_l#write"$_tab"}
        _d=$(once_dest "$_n") && [ -s "$_nd/$_n" ] && mkdir -p "${_d%/*}" && mv -f "$_nd/$_n" "$_d" ;;
      "remove$_tab"*) _d=$(once_dest "${_l#remove"$_tab"}") && rm -f "$_d" ;;
      "block$_tab"*) ONCE_BLOCK=${_l#block"$_tab"} ;;
      "json$_tab"*) ONCE_JSON=${_l#json"$_tab"} ;;
      "log$_tab"*) ONCE_LOGLINE=${_l#log"$_tab"} ;;
    esac
  done
  IFS=$_ifs
  set +f
  rm -rf "$_nd"
  once_unlock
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
