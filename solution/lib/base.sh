# base.sh: helpers every hook uses. Sourced by hooks/once.sh. POSIX sh.

# log <text>: appends one line to the debug log, only if ONCE_DEBUG is set to a file path.
log() {
  [ -n "${ONCE_DEBUG:-}" ] || return 0
  printf '%s %s\n' "$(date +%Y-%m-%dT%H:%M:%S)" "$*" >>"$ONCE_DEBUG" 2>/dev/null
  return 0
}

# The project: CLAUDE_PROJECT_DIR, which Claude Code sets for hooks, else the current folder.
ONCE_PROJECT=${CLAUDE_PROJECT_DIR:-$PWD}
ONCE_DIR=$ONCE_PROJECT/.claude/once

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
