#!/bin/sh
# The self-check and the hooks wired so far (SessionStart, SessionEnd, doctor), run under TEST_SH.
. "$(dirname -- "$0")/lib.sh"
HOOK=$SOL/hooks/once.sh
mkdir -p "$T/tmp"
uid=$(id -u)
awkname=$(printf '%s' "$ONCE_TRY_AWK" | awk '{ gsub(/ /, "+"); print }')

# project <name> [plain]: makes a project folder, a git work tree unless "plain", and prints its path.
project() {
  _p=$T/$1
  mkdir -p "$_p"
  [ "${2:-}" = plain ] || git -C "$_p" -c init.defaultBranch=main init -q >/dev/null 2>&1
  printf '%s\n' "$_p"
}
# hook <event> <project> [json]: runs the hook the way Claude Code does; sets out and st.
# HOOK_TMP overrides TMPDIR for one call.
hook() {
  _in=${3:-}
  [ -n "$_in" ] || _in='{"session_id":"t1","hook_event_name":"SessionStart","source":"startup"}'
  out=$(printf '%s' "$_in" | CLAUDE_PROJECT_DIR=$2 TMPDIR=${HOOK_TMP:-$T/tmp} ONCE_DEBUG=$T/debug.log $TEST_SH "$HOOK" "$1")
  st=$?
}
listing() { (cd "$1" && find . | sort); }
state_line() { grep '^check: ' "$1/.claude/once/state" 2>/dev/null; }
fixed_words() {
  printf '%s\n' "$1" | grep -Eq '^check: [0-9]{4}-[0-9]{2}-[0-9]{2} system=[A-Za-z0-9_-]+ shell=[A-Za-z0-9._-]+ awk=[A-Za-z0-9.+/_-]+ git=(yes|no) scratch=(temp|project) mktemp=(yes|no) cksum=(yes|no) off=(none|git-history)$'
}

# Active, in a git project.
p=$(project app)
hook SessionStart "$p"
is "SessionStart exits 0" 0 "$st"
is "the output opens with <once>" "<once>" "$(printf '%s\n' "$out" | head -1)"
ok "the protocol is printed" has "$out" "Noted: <rule in one sentence>"
ok "today's date is filled in" has "$out" "today's date, which is $(date +%Y-%m-%d);"
ok "no notice in a git project" lacks "$out" "Tell the user"
line=$(state_line "$p")
ok "state names the awk this cell forced ($awkname)" has "$line" " awk=$awkname "
ok "state: git=yes, off=none" has "$line" " git=yes scratch=temp "
ok "the state line holds fixed words only" fixed_words "$line"
ok "the state line names no path" lacks "$line" "$T"
case $TEST_SH in
  bash) ok "the hook ran under bash" has "$line" " shell=bash-" ;;
  dash) ok "the hook ran under a plain sh (dash)" has "$line" " shell=sh " ;;
  'busybox sh')
    case $line in *' shell=busybox-ash '* | *' shell=ash '*) passed=$((passed + 1)) ;;
      *) failed=$((failed + 1)); echo "  FAIL the hook ran under busybox ash: $line" ;;
    esac ;;
esac
ok ".claude/once/.gitignore keeps state out of commits" grep -qx state "$p/.claude/once/.gitignore"
sdir=$T/tmp/once-$uid/s-t1
ok "this session's scratch holds the result" grep -q '^check: ' "$sdir/check"
ok "the scratch folder is private" test "$(ls -ld "$T/tmp/once-$uid" | cut -c1-10)" = drwx------

printf 'next: 7\n' >>"$p/.claude/once/state"
hook SessionStart "$p"
is "a new session replaces the check line" 1 "$(grep -c '^check: ' "$p/.claude/once/state")"
ok "and keeps the other lines of state" grep -qx 'next: 7' "$p/.claude/once/state"

hook SessionEnd "$p" '{"session_id":"t1","hook_event_name":"SessionEnd","reason":"prompt_input_exit"}'
is "SessionEnd exits 0 and prints nothing" "0 " "$st $out"
ok "SessionEnd removes this session's scratch" test ! -d "$sdir"
ok "SessionEnd logs the reason" grep -q 'reason: prompt_input_exit' "$T/debug.log"

hook SessionStart "$p" '{"session_id":"t2","prompt":"MARKER-RAW-INPUT-42"}'
ok "the raw hook input is never written to disk" test -z "$(grep -rl MARKER-RAW "$T/tmp" "$p" 2>/dev/null)"
hook SessionStart "$p" '{"session_id":"../../escape"}'
ok "a hostile session id stays inside the scratch folder" test ! -e "$T/escape" -a ! -e "$T/tmp/escape"
ok "and gets a checksum name" test -n "$(find "$T/tmp/once-$uid" -name 's-x[0-9]*' -prune)"

# Active, with less.
p=$(project plain plain)
hook SessionStart "$p"
ok "not a git work tree: the protocol still prints" has "$out" "Noted: <rule in one sentence>"
ok "not a git work tree: a notice says so" has "$out" "not a git work tree"
ok "not a git work tree: state says git=no, off=git-history" has "$(state_line "$p")" " git=no scratch=temp mktemp="
ok "not a git work tree: off=git-history" has "$(state_line "$p")" " off=git-history"

mkdir -p "$T/fakebin"
printf '#!/bin/sh\nexit 1\n' >"$T/fakebin/git"
chmod +x "$T/fakebin/git"
p=$(project brokengit)
old_path=$PATH
PATH=$T/fakebin:$PATH
hook SessionStart "$p"
PATH=$old_path
ok "a git that fails counts as no git" has "$(state_line "$p")" " git=no "

: >"$T/tmpfile"
p=$(project notemp)
HOOK_TMP=$T/tmpfile
hook SessionStart "$p"
HOOK_TMP=
ok "temp folder unusable: the protocol still prints" has "$out" "Noted: <rule in one sentence>"
ok "temp folder unusable: scratch moves into the project" has "$(state_line "$p")" " scratch=project "
ok "temp folder unusable: .claude/once/tmp exists" test -d "$p/.claude/once/tmp"
ok "temp folder unusable: tmp/ is git-ignored" grep -qx 'tmp/' "$p/.claude/once/.gitignore"

p=$(project "my app é")
hook SessionStart "$p"
ok "a project path with a space and non-ASCII" fixed_words "$(state_line "$p")"

# Off for this session: no protocol, nothing written in the project.
p=$(project noawk)
before=$(listing "$p")
printf '#!/bin/sh\necho nope\n' >"$T/fakeawk"
chmod +x "$T/fakeawk"
saved=$ONCE_TRY_AWK
ONCE_TRY_AWK=$T/fakeawk
hook SessionStart "$p"
ONCE_TRY_AWK=no-such-awk-here
hook2_out=$out
hook SessionStart "$p"
ONCE_TRY_AWK=$saved
is "a broken awk: exit 0" 0 "$st"
ok "a broken awk: one line says why" has "$hook2_out" "off for this session: no awk on this machine reads JSON correctly"
ok "a broken awk: no protocol" lacks "$hook2_out" "Noted:"
ok "a missing awk: one line says why" has "$out" "off for this session: no awk"
is "no working awk: the project is unchanged" "$before" "$(listing "$p")"

p=$(project noclaude)
: >"$p/.claude"
before=$(listing "$p")
hook SessionStart "$p"
ok ".claude can't be written: one line says why" has "$out" "off for this session: the project's .claude folder can't be written"
ok ".claude can't be written: no protocol" lacks "$out" "Noted:"
is ".claude can't be written: the project is unchanged" "$before" "$(listing "$p")"

mkdir -p "$T/broken/hooks"
cp "$HOOK" "$T/broken/hooks/once.sh"
out=$(printf '{}' | $TEST_SH "$T/broken/hooks/once.sh" SessionStart)
is "lib/ missing: exit 0, no output" "0 " "$? $out"

# doctor, in a terminal.
p=$T/app
out=$(cd "$p" && CLAUDE_PROJECT_DIR=$p TMPDIR=$T/tmp $TEST_SH "$HOOK" doctor </dev/null)
ok "doctor names the awk" has "$out" "awk      $ONCE_TRY_AWK"
ok "doctor says active" has "$out" "result   active; switched off: none"
ok "doctor prints the state line" has "$out" "state    check: "

# Helpers and their fallbacks.
ONCE_ROOT=$SOL
. "$SOL/lib/base.sh"
ONCE_AWK=$ONCE_TRY_AWK
ONCE_CKSUM=no
a=$(printf 'npm test' | once_cksum)
b=$(printf 'npm test' | once_cksum)
c=$(printf 'npm tests' | once_cksum)
ok "cksum fallback: a number" test -n "$a" -a -z "$(printf '%s' "$a" | tr -d 0-9)"
ok "cksum fallback: stable, and different for other text" test "$a" = "$b" -a "$a" != "$c"
# Every awk in the matrix must print these same numbers, so a difference between awks fails here. They come from
# the same hash computed outside awk. Two are above 2^31, past where an awk's printf "%d" may stop.
is "cksum fallback, same under every awk: npm test" 3944851798 "$a"
is "cksum fallback, same under every awk: npm tests" 2031324855 "$c"
is "cksum fallback, same under every awk: an id with / and ;" 252441843 "$(printf '%s' 'x/../../etc;rm' | once_cksum)"
is "cksum fallback, same under every awk: two lines" 2902385 "$(printf 'a\nb' | once_cksum)"
is "cksum fallback, same under every awk: non-ASCII bytes" 2927098812 "$(printf 'caf\303\251' | once_cksum)"
ONCE_CKSUM=yes
is "cksum: the same as the cksum tool" "$(printf 'npm test' | cksum | awk '{ print $1 }')" "$(printf 'npm test' | once_cksum)"
ONCE_SCRATCH_DIR=$T/sc
mkdir -p "$ONCE_SCRATCH_DIR"
ONCE_MKTEMP=no
d=$(once_tmpdir)
ok "mktemp fallback: a new private folder" test -d "$d" -a "$(ls -ld "$d" | cut -c1-10)" = drwx------
mkdir -p "$T/lk/.lock"
echo 1 >"$T/lk/.lock/at"
ok "a lock left by a dead hook is taken over" once_lock "$T/lk"
once_unlock
ok "and released" test ! -d "$T/lk/.lock"

finish
