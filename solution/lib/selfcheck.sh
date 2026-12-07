# selfcheck.sh: finds what this machine and project offer, decides what once can do, and keeps the result.
# It tests what each tool does and never goes by the name of the system. Sourced by hooks/once.sh.
#
#   Finding                                          Decision
#   no awk reads JSON correctly                      plugin off until the session ends; a single line gives the
#                                                    reason, and nothing is written
#   the project's .claude/ folder can't be written   the same
#   git missing, or the project is no git work tree  on; a file named in the instructions that moved is not
#                                                    repaired, and a "merged" condition is kept as "said"
#                                                    (off=git-history)
#   the system temp folder can't be used             scratch goes under .claude/once/tmp/
#   mktemp or cksum missing                          a built-in fallback (lib/base.sh)
#
# The result is one line of fixed words: kept in this session's scratch and in .claude/once/state, and printed
# by `sh hooks/once.sh doctor`. It names no path and no person.

# once_try_awk <awk command>: true when that awk reads three tricky cases right: a key name inside another
# string and an escaped quote and newline, a run of backslashes before a closing quote, and \u escapes.
once_try_awk() {
  _r=$(printf '%s' '{"note":"see \"cmd\": here","tool_input":{"cmd":"a \"b\"\nc"}}' |
    $1 -v path=tool_input.cmd -f "$ONCE_ROOT/lib/json.awk" 2>/dev/null) || return 1
  [ "$_r" = "$(printf 'a "b"\nc')" ] || return 1
  _r=$(printf '%s' '{"k":"a\\\\","m":"z"}' | $1 -v path=m -f "$ONCE_ROOT/lib/json.awk" 2>/dev/null) || return 1
  [ "$_r" = z ] || return 1
  _r=$(printf '%s' '{"u":"café A\/x"}' | $1 -v path=u -f "$ONCE_ROOT/lib/json.awk" 2>/dev/null) || return 1
  [ "$_r" = 'café A/x' ]
}

# once_pick_awk: sets ONCE_AWK to the first awk that passes. When ONCE_TRY_AWK is set (the tests set it), that
# awk is the only one tried.
once_pick_awk() {
  ONCE_AWK=
  if [ -n "${ONCE_TRY_AWK:-}" ]; then
    case $ONCE_TRY_AWK in *[!A-Za-z0-9./_\ -]*) return 1 ;; esac
    once_try_awk "$ONCE_TRY_AWK" && ONCE_AWK=$ONCE_TRY_AWK
  else
    for _a in awk gawk mawk nawk 'busybox awk'; do
      command -v "${_a%% *}" >/dev/null 2>&1 || continue
      if once_try_awk "$_a"; then ONCE_AWK=$_a; break; fi
    done
  fi
  [ -n "$ONCE_AWK" ]
}

once_shell_kind() {
  if [ -n "${BASH_VERSION:-}" ]; then printf 'bash-%s' "${BASH_VERSION%%[!0-9.]*}"
  elif [ -n "${BB_ASH_VERSION:-}" ]; then printf 'busybox-ash'
  elif [ -n "${ZSH_VERSION:-}" ]; then printf 'zsh'
  elif [ -n "${KSH_VERSION:-}" ]; then printf 'ksh'
  elif [ -n "${RANDOM:-}" ]; then printf 'ash' # busybox builds without BB_ASH_VERSION still have RANDOM; dash has not
  else printf 'sh'
  fi
}

# once_claude_writable: true when .claude/ and .claude/once/ exist as folders that can be written, or can be made,
# and neither they nor .claude/rules/ lead outside the project through a link.
once_claude_writable() {
  [ -d "$ONCE_PROJECT" ] || return 1
  if [ -d "$ONCE_PROJECT/.claude/rules" ]; then once_inside "$ONCE_PROJECT/.claude/rules/x" || return 1; fi
  for _d in "$ONCE_PROJECT/.claude" "$ONCE_DIR"; do
    if [ -e "$_d" ] || [ -h "$_d" ]; then
      [ -d "$_d" ] && [ -w "$_d" ] && once_inside "$_d/x" || return 1
    else
      [ -w "$(dirname -- "$_d")" ]
      return
    fi
  done
  return 0
}

once_git_ok() {
  command -v git >/dev/null 2>&1 &&
    [ "$(git -C "$ONCE_PROJECT" rev-parse --is-inside-work-tree 2>/dev/null)" = true ]
}

# once_temp_base: prints this user's private scratch folder under the system temp folder, and makes it if needed.
# Fails when it can't be made, is not a folder of this user's, or can't be written.
once_temp_base() {
  _u=$(id -u 2>/dev/null) || return 1
  _b=${TMPDIR:-/tmp}
  _b=${_b%/}/once-$_u
  [ -d "$_b" ] || (umask 077 && mkdir "$_b") 2>/dev/null || return 1
  [ -d "$_b" ] && [ ! -h "$_b" ] && [ -w "$_b" ] || return 1
  [ -n "$(find "$_b" -prune -user "$_u" 2>/dev/null)" ] || return 1
  printf '%s\n' "$_b"
}

# once_gitignore: keeps state, scratch and the lock out of commits; the lesson files stay shared.
once_gitignore() {
  [ -f "$ONCE_DIR/.gitignore" ] && return 0
  printf '# Written by the once plugin. These stay local; commit the lesson files beside them.\nstate\ntmp/\n.lock/\n.new.*/\n' |
    once_write "$ONCE_DIR/.gitignore"
}

# once_selfcheck: runs every check and sets ONCE_ACTIVE (yes or no), ONCE_WHY when off, and the facts.
once_selfcheck() {
  ONCE_ACTIVE=no ONCE_WHY= ONCE_GIT=no ONCE_OFF=none ONCE_SCRATCH=none ONCE_MKTEMP=no ONCE_CKSUM=no
  ONCE_SYSTEM=$(uname -s 2>/dev/null)
  case $ONCE_SYSTEM in '' | *[!A-Za-z0-9_-]*) ONCE_SYSTEM=unknown ;; esac
  ONCE_SHELL=$(once_shell_kind)
  if ! once_pick_awk; then ONCE_WHY="no awk on this machine reads JSON correctly"; return 0; fi
  if ! once_claude_writable; then ONCE_WHY="the project's .claude folder can't be written, or leads outside the project"; return 0; fi
  if once_git_ok; then ONCE_GIT=yes; else ONCE_OFF=git-history; fi
  if ONCE_SCRATCH_DIR=$(once_temp_base); then
    ONCE_SCRATCH=temp
  else
    ONCE_SCRATCH=project
    ONCE_SCRATCH_DIR=$ONCE_DIR/tmp
    if ! (umask 077 && mkdir -p "$ONCE_SCRATCH_DIR") 2>/dev/null; then
      ONCE_WHY="no scratch folder can be written"
      return 0
    fi
    once_gitignore
  fi
  _d=$(mktemp -d "$ONCE_SCRATCH_DIR/t.XXXXXX" 2>/dev/null) && [ -d "$_d" ] && rmdir "$_d" && ONCE_MKTEMP=yes
  case $(printf 'abc' | cksum 2>/dev/null) in [0-9]*' '[0-9]*) ONCE_CKSUM=yes ;; esac
  ONCE_ACTIVE=yes
}

# once_session_dir: sets ONCE_SESSION_DIR from the session id; an id that is not plain letters, digits, - and _
# is replaced by its checksum, so it can never point outside the scratch folder.
once_session_dir() {
  _s=$(json_get session_id) || _s=
  case $_s in '' | *[!A-Za-z0-9_-]*) _s=x$(printf '%s' "$_s" | once_cksum) ;; esac
  [ "${#_s}" -le 80 ] || _s=x$(printf '%s' "$_s" | once_cksum)
  ONCE_SESSION_DIR=$ONCE_SCRATCH_DIR/s-$_s
}

once_check_line() {
  printf 'check: %s system=%s shell=%s awk=%s git=%s scratch=%s mktemp=%s cksum=%s off=%s\n' \
    "$(date +%Y-%m-%d)" "$ONCE_SYSTEM" "$ONCE_SHELL" "$(printf '%s' "$ONCE_AWK" | $ONCE_AWK '{ gsub(/ /, "+"); print }')" \
    "$ONCE_GIT" "$ONCE_SCRATCH" "$ONCE_MKTEMP" "$ONCE_CKSUM" "$ONCE_OFF"
}

# once_save_check: keeps the result for the other hooks of this session and in .claude/once/state.
once_save_check() {
  _line=$(once_check_line)
  (umask 077 && mkdir -p "$ONCE_SESSION_DIR") 2>/dev/null
  printf '%s\n' "$ONCE_AWK" | once_write "$ONCE_SCRATCH_DIR/awk"
  printf '%s\n' "$_line" | once_write "$ONCE_SESSION_DIR/check"
  mkdir -p "$ONCE_DIR" 2>/dev/null || return 0
  once_gitignore
  once_lock "$ONCE_DIR" || return 0
  once_state_set check "${_line#check: }"
  once_unlock
}

# once_load: the result saved at session start, or a fresh check when there is none.
once_load() {
  ONCE_SCRATCH_DIR=$(once_temp_base) || ONCE_SCRATCH_DIR=$ONCE_DIR/tmp
  ONCE_AWK=$(cat "$ONCE_SCRATCH_DIR/awk" 2>/dev/null)
  if [ -n "$ONCE_AWK" ]; then
    once_session_dir
    _line=$(cat "$ONCE_SESSION_DIR/check" 2>/dev/null)
    case $_line in 'check: '*)
      ONCE_ACTIVE=yes
      for _w in $_line; do
        case $_w in
          git=*) ONCE_GIT=${_w#git=} ;; scratch=*) ONCE_SCRATCH=${_w#scratch=} ;; off=*) ONCE_OFF=${_w#off=} ;;
          mktemp=*) ONCE_MKTEMP=${_w#mktemp=} ;; cksum=*) ONCE_CKSUM=${_w#cksum=} ;;
        esac
      done
      return 0 ;;
    esac
  fi
  once_selfcheck
  [ "$ONCE_ACTIVE" = yes ] && once_session_dir
  return 0
}

# once_sweep: removes scratch folders of sessions that ended more than a day ago without SessionEnd.
once_sweep() {
  for _d in "$ONCE_SCRATCH_DIR"/s-*; do
    [ -d "$_d" ] && [ "$_d" != "$ONCE_SESSION_DIR" ] || continue
    [ -n "$(find "$_d" -prune -mtime +1 2>/dev/null)" ] && rm -rf "$_d"
  done
  return 0
}

once_doctor() {
  once_selfcheck
  echo "once doctor: what this machine and project give the plugin"
  echo "  project  $ONCE_PROJECT"
  echo "  system   $ONCE_SYSTEM"
  echo "  shell    $ONCE_SHELL"
  echo "  awk      ${ONCE_AWK:-none passes the JSON reader test}"
  if [ "$ONCE_ACTIVE" = yes ]; then
    echo "  git      $ONCE_GIT"
    echo "  scratch  $ONCE_SCRATCH ($ONCE_SCRATCH_DIR)"
    echo "  mktemp   $ONCE_MKTEMP (no: a built-in fallback is used)"
    echo "  cksum    $ONCE_CKSUM (no: a built-in fallback is used)"
    echo "  result   active; switched off: $ONCE_OFF"
    echo "  state    $(once_check_line)"
  else
    echo "  result   off for this session: $ONCE_WHY"
  fi
}
