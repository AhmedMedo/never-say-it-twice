# endings.sh: how a lesson ends, and how the instruction files follow the code when a file moves. Sourced by
# hooks/once.sh. POSIX sh. Every git call here reads; none changes the repository. Text from a lesson or an
# instruction file only ever reaches a command as one quoted argument, after lib/lessons.awk checked its form.

# once_git <args>: git in the project, errors dropped.
once_git() { git -C "$ONCE_PROJECT" "$@" 2>/dev/null; }

# once_branch_ok <name>: true for a plain branch name (letters, digits, . _ / -, no "..", not starting with -).
once_branch_ok() {
  case $1 in '' | -* | .* | /* | *..* | *//* | *[!A-Za-z0-9._/-]*) return 1 ;; esac
  return 0
}

# once_tip <branch>: prints the commit at the tip of the local branch of that name, else of origin's.
once_tip() {
  once_branch_ok "$1" || return 1
  once_git rev-parse --verify --quiet "refs/heads/$1^{commit}" ||
    once_git rev-parse --verify --quiet "refs/remotes/origin/$1^{commit}"
}

# once_target: prints the branch a merged condition is tested against: the one origin/HEAD points at, else main,
# else master, and the branch checked out now only when none of those exists.
once_target() {
  _t=$(once_git symbolic-ref --quiet refs/remotes/origin/HEAD) && _t=${_t#refs/remotes/origin/} &&
    once_branch_ok "$_t" && { printf '%s\n' "$_t"; return 0; }
  for _t in main master; do
    once_tip "$_t" >/dev/null && { printf '%s\n' "$_t"; return 0; }
  done
  _t=$(once_git symbolic-ref --quiet --short HEAD) && once_branch_ok "$_t" && { printf '%s\n' "$_t"; return 0; }
  return 1
}

# once_branches: for filing a merged condition. Sets ONCE_TARGET and ONCE_OPEN, the branches whose tip is not in
# the target yet, one per line. Without git or a target both stay empty, and lib/stop.awk keeps the condition as
# said.
once_branches() {
  ONCE_TARGET= ONCE_OPEN=
  [ "$ONCE_GIT" = yes ] || return 0
  _t=$(once_target) && _tt=$(once_tip "$_t") || return 0
  ONCE_TARGET=$_t
  ONCE_OPEN=$(once_git for-each-ref --no-merged="$_tt" --format='%(refname)' refs/heads refs/remotes/origin |
    $ONCE_AWK '{ if (!sub(/^refs\/heads\//, "")) sub(/^refs\/remotes\/origin\//, ""); if ($0 != "HEAD") print }')
}

# once_merged <branch> <target>: true when the tip of the branch is in the tip of the target, or when the branch
# is gone and a merge commit on the target names it. The target is the one stored with the lesson. HEAD is never
# used, so checking out the branch itself ends nothing.
once_merged() {
  [ "$ONCE_GIT" = yes ] && once_branch_ok "$1" || return 1
  _tt=$(once_tip "$2") || return 1
  if _bt=$(once_tip "$1"); then
    once_git merge-base --is-ancestor "$_bt" "$_tt"
    return
  fi
  once_git log --merges --max-count=500 --format=%s "$_tt" | $ONCE_AWK -v b="$1" '
    BEGIN { q = sprintf("%c", 39) }
    {
      s = " " $0 " "
      p = 0
      while ((at = index(substr(s, p + 1), b)) > 0) {
        p += at
        if (index(" /\"" q, substr(s, p - 1, 1)) && index(" \"" q ".,:;", substr(s, p + length(b), 1))) { hit = 1; exit }
      }
    }
    END { exit !hit }'
}

# once_until_check <kind> <path or branch> <text or target>: true when that until condition is met now.
once_until_check() {
  _f=$ONCE_PROJECT/$2
  case $1 in
    file-gone) [ ! -e "$_f" ] && [ ! -h "$_f" ] ;;
    file-exists) [ -e "$_f" ] || [ -h "$_f" ] ;;
    file-has) [ -f "$_f" ] && grep -qF -- "$3" "$_f" 2>/dev/null ;;
    file-lacks) [ ! -f "$_f" ] || ! grep -qF -- "$3" "$_f" 2>/dev/null ;;
    merged) once_merged "$2" "$3" ;;
    *) return 1 ;;
  esac
}

# once_until_met: sets ONCE_MET to the ids of the lessons whose until condition is met now (" L3 L7").
# lib/until.awk lists the conditions and decides the dates; the rest are checked here.
once_until_met() {
  ONCE_MET=
  once_path_files
  _out=$(ONCE_UNTIL=met ONCE_TODAY=$(date +%Y-%m-%d) ONCE_FILES=$ONCE_FILES ONCE_RULESDIR=$ONCE_PROJECT/.claude/rules \
    ONCE_DIR=$ONCE_DIR $ONCE_AWK -f "$ONCE_ROOT/lib/scrub.awk" -f "$ONCE_ROOT/lib/lessons.awk" \
    -f "$ONCE_ROOT/lib/until.awk" </dev/null 2>/dev/null) || return 0
  [ -n "$_out" ] || return 0
  _tab=$(printf '\t')
  _ifs=$IFS
  set -f
  IFS='
'
  for _l in $_out; do
    # The list was split once, when the loop began: the body runs with the usual IFS and globbing.
    IFS=$_ifs
    set +f
    case $_l in
      "met${_tab}L"*) ONCE_MET="$ONCE_MET ${_l#met"$_tab"}" ;;
      "check${_tab}L"*)
        _r=${_l#check"$_tab"}
        _id=${_r%%"$_tab"*}
        _r=${_r#*"$_tab"}
        _kind=${_r%%"$_tab"*}
        _r=${_r#*"$_tab"}
        _a=${_r%%"$_tab"*}
        _b=${_r#*"$_tab"}
        once_until_check "$_kind" "$_a" "$_b" && ONCE_MET="$ONCE_MET $_id" ;;
    esac
  done
  IFS=$_ifs
  set +f
  return 0
}

# once_until_list: prints the lessons that end on a condition, for the prompt hook ("text <line>" lines, ten at
# most, and a "log" line).
once_until_list() {
  once_path_files
  ONCE_UNTIL=list ONCE_FILES=$ONCE_FILES ONCE_RULESDIR=$ONCE_PROJECT/.claude/rules ONCE_DIR=$ONCE_DIR \
    $ONCE_AWK -f "$ONCE_ROOT/lib/scrub.awk" -f "$ONCE_ROOT/lib/lessons.awk" -f "$ONCE_ROOT/lib/until.awk" </dev/null 2>/dev/null
}

# once_others: sets ONCE_OTHERS to the project's own instruction files, one per line: "<shown name><tab><path>"
# with "<tab>noeol" added when the file does not end in a newline. These are CLAUDE.md, .claude/CLAUDE.md and the
# files under .claude/rules/ that are not the plugin's. ONCE_SCAN gets the same files for lib/stale.awk, plus the
# plugin's lesson files.
once_others() {
  ONCE_OTHERS= ONCE_SCAN=
  _tab=$(printf '\t')
  _list=$(
    for _n in CLAUDE.md .claude/CLAUDE.md; do [ -f "$ONCE_PROJECT/$_n" ] && printf '%s\n' "$_n"; done
    [ -d "$ONCE_PROJECT/.claude/rules" ] && (cd "$ONCE_PROJECT" && find .claude/rules -name '*.md' 2>/dev/null) | sort |
      while IFS= read -r _n; do
        # The pattern opens with "(": an older bash can't read a case inside $( ) without it.
        case $_n in (.claude/rules/once.md | .claude/rules/once-*.md) continue ;; esac
        [ -f "$ONCE_PROJECT/$_n" ] && printf '%s\n' "$_n"
      done
  )
  _ifs=$IFS
  set -f
  IFS='
'
  for _n in $_list; do
    case $_n in *"$_tab"* | *'\'*) continue ;; esac
    # A file that links outside the project is not the project's to change: it is left out altogether.
    once_inside "$ONCE_PROJECT/$_n" || continue
    _e=
    [ -s "$ONCE_PROJECT/$_n" ] && [ -n "$(tail -c 1 "$ONCE_PROJECT/$_n" 2>/dev/null)" ] && _e="${_tab}noeol"
    ONCE_OTHERS="$ONCE_OTHERS$_n$_tab$ONCE_PROJECT/$_n$_e
"
    ONCE_SCAN="${ONCE_SCAN}F$_tab$_n$_tab$ONCE_PROJECT/$_n
"
  done
  IFS=$_ifs
  set +f
  [ -f "$ONCE_RULES" ] && ONCE_SCAN="${ONCE_SCAN}L$_tab.claude/rules/once.md$_tab$ONCE_RULES
"
  for _f in "$ONCE_PROJECT"/.claude/rules/once-*.md; do
    [ -f "$_f" ] && ONCE_SCAN="${ONCE_SCAN}L$_tab.claude/rules/${_f##*/}$_tab$_f
"
  done
  [ -f "$ONCE_MOMENTS" ] && ONCE_SCAN="${ONCE_SCAN}L$_tab.claude/once/moments.md$_tab$ONCE_MOMENTS
"
  return 0
}

# once_stale: finds the paths the instruction files name that are gone. Sets ONCE_HOMES, one line per gone path:
# "<path><tab><its new home>", or "<path><tab>" when there is no clear one. A path is gone only when it is missing
# now and git history shows it was there once; a path git never knew (an example, a file still to come) is left
# alone, and without git nothing is gone. A path git never knew is remembered for the session, by checksum. At
# most twenty paths, and three seconds, are spent on git each time; the rest wait for the next sweep. The caller
# runs once_others first.
once_stale() {
  ONCE_HOMES=
  [ "$ONCE_GIT" = yes ] && [ -n "$ONCE_SCAN" ] || return 0
  _toks=$(ONCE_SCAN=$ONCE_SCAN $ONCE_AWK -f "$ONCE_ROOT/lib/lessons.awk" -f "$ONCE_ROOT/lib/stale.awk" </dev/null 2>/dev/null) || return 0
  [ -n "$_toks" ] || return 0
  _tab=$(printf '\t')
  _t0=$(date +%s)
  _looked=0
  _ifs=$IFS
  set -f
  IFS='
'
  for _l in $_toks; do
    IFS=$_ifs
    set +f
    _p=${_l#tok"$_tab"}
    [ "$_p" != "$_l" ] && [ ! -e "$ONCE_PROJECT/$_p" ] && [ ! -h "$ONCE_PROJECT/$_p" ] || continue
    _k=$(printf '%s' "$_p" | once_cksum)
    grep -qx "$_k" "$ONCE_SESSION_DIR/nohist" 2>/dev/null && continue
    [ "$_looked" -lt 20 ] && [ $(($(date +%s) - _t0)) -lt 3 ] || break
    _looked=$((_looked + 1))
    _c=$(once_git --literal-pathspecs log -1 --format=%H -- "$_p")
    if [ -z "$_c" ]; then
      printf '%s\n' "$_k" >>"$ONCE_SESSION_DIR/nohist" 2>/dev/null
    else
      _h=$(once_home "$_p" "$_c") || _h=
      ONCE_HOMES="$ONCE_HOMES$_p$_tab$_h
"
    fi
  done
  IFS=$_ifs
  set +f
  return 0
}

# once_home <path> <commit>: prints the new home of a gone path: where the commit that last had it renamed it (for
# a folder, where all its renamed files went), else the one tracked file or folder of the same name. Fails when
# there is none, or more than one. .worklog/ is never a home, and git lists the files from its index, so the
# folder itself is never read.
once_home() {
  _h=$(once_git -c core.quotePath=false show -M --name-status --format= "$2" -- | $ONCE_AWK -v old="$1" '
    BEGIN { FS = "\t" }
    $1 ~ /^R/ && NF == 3 && $2 !~ /^\.worklog\// && $3 !~ /^\.worklog\// {
      if ($2 == old) file = $3
      else if (index($2, old "/") == 1) {
        rest = substr($2, length(old) + 1)
        n = length($3) - length(rest)
        if (n > 0 && substr($3, n + 1) == rest) dir[substr($3, 1, n)] = 1
      }
    }
    END {
      if (file != "") { print file; exit }
      k = 0
      for (d in dir) { k++; one = d }
      if (k == 1) print one
    }')
  if [ -n "$_h" ] && { [ -e "$ONCE_PROJECT/$_h" ] || [ -h "$ONCE_PROJECT/$_h" ]; }; then
    printf '%s\n' "$_h"
    return 0
  fi
  _h=$(once_git -c core.quotePath=false ls-files --cached -- . ':(exclude).worklog' ':(exclude).worklog/**' |
    $ONCE_AWK -v name="${1##*/}" '
      substr($0, 1, 1) != "\"" && $0 !~ /^\.worklog\// {
        n = split($0, seg, "/")
        if (seg[n] == name) hit[$0] = 1
        p = ""
        for (i = 1; i < n; i++) { p = p (i > 1 ? "/" : "") seg[i]; if (seg[i] == name) hit[p] = 1 }
      }
      END { k = 0; for (h in hit) { k++; one = h } if (k == 1) print one }')
  [ -n "$_h" ] && [ "$_h" != "$1" ] && [ -e "$ONCE_PROJECT/$_h" ] || return 1
  printf '%s\n' "$_h"
}

# once_inside <path>: true when the path, followed through every link on the way, stays inside the project. A link
# that can't be read counts as leading outside. Its variables start with _in, since a caller's _d or _n must stay.
once_inside() {
  _inroot=$(CDPATH='' cd -P -- "$ONCE_PROJECT" 2>/dev/null && pwd -P) || return 1
  _inp=$1
  _ink=0
  while [ -h "$_inp" ]; do
    _ink=$((_ink + 1))
    [ "$_ink" -le 20 ] || return 1
    _inl=$(readlink "$_inp" 2>/dev/null) && [ -n "$_inl" ] || return 1
    case $_inl in /*) _inp=$_inl ;; *) _inp=$(dirname -- "$_inp")/$_inl ;; esac
  done
  _indir=$(CDPATH='' cd -P -- "$(dirname -- "$_inp")" 2>/dev/null && pwd -P) || return 1
  case $_indir/ in "$_inroot"/*) return 0 ;; esac
  return 1
}

# once_mode <file>: prints the file's permission bits in octal (stat differs between GNU and BSD); fails when it
# can't tell.
once_mode() {
  _inm=$(stat -c %a "$1" 2>/dev/null) || _inm=$(stat -f %Lp "$1" 2>/dev/null) || return 1
  case $_inm in '' | *[!0-7]*) return 1 ;; esac
  printf '%s\n' "$_inm"
}

# once_rewrite <file>: replaces a file that is not the plugin's with stdin. A file that is, or sits behind, a link
# leading outside the project is never written. A link inside the project is written through, so it stays a link;
# a plain file gets a new sibling holding only the new text, with the old file's mode, renamed over it. The old
# text is never copied anywhere.
once_rewrite() {
  once_inside "$1" || { log "a rewrite was skipped: the file leads outside the project"; return 1; }
  if [ -h "$1" ]; then
    _t="$ONCE_DIR/.rewrite.$$"
    (umask 077 && cat >"$_t") && cat "$_t" >"$1"
    _r=$?
    rm -f "$_t"
    return "$_r"
  fi
  _t="$1.tmp.$$"
  if _m=$(once_mode "$1"); then
    (umask 077 && : >"$_t") 2>/dev/null && cat >"$_t" && chmod "$_m" "$_t" && mv -f "$_t" "$1" && return 0
  else
    cat >"$_t" && mv -f "$_t" "$1" && return 0
  fi
  rm -f "$_t"
  return 1
}

# once_other_path <k> <shown name>: the path of the k-th file of ONCE_OTHERS, when its shown name is the one given.
once_other_path() {
  printf '%s' "$ONCE_OTHERS" | $ONCE_AWK -v k="$1" -v shown="$2" '
    BEGIN { FS = "\t" }
    NR == k + 0 && $1 == shown && $2 != "" { print $2; found = 1 }
    END { exit !found }'
}
