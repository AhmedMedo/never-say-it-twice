# Shared by the unit tests: sourced, never run on its own. POSIX sh.
# tests/run sets TEST_SH, the shell the hook runs under, and ONCE_TRY_AWK, the only awk the plugin may use.
# Each test file works in its own temp folder and prints one RESULT line for tests/run.

ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
SOL=$ROOT/solution
TEST_SH=${TEST_SH:-sh}
ONCE_TRY_AWK=${ONCE_TRY_AWK:-awk}
LC_ALL=C
export ONCE_TRY_AWK LC_ALL
unset ONCE_DEBUG CLAUDE_PROJECT_DIR

T=$(mktemp -d "${TMPDIR:-/tmp}/once-test.XXXXXX") || exit 2
trap 'rm -rf "$T"' 0
trap 'exit 2' 1 2 15

passed=0
failed=0

# is <name> <expected> <got>
is() {
  if [ "$2" = "$3" ]; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    printf '  FAIL %s\n    expected: %s\n    got:      %s\n' "$1" "$2" "$3"
  fi
}

# ok <name> <command...>: passes when the command succeeds.
ok() {
  name=$1
  shift
  if "$@"; then passed=$((passed + 1)); else failed=$((failed + 1)); printf '  FAIL %s\n' "$name"; fi
}

# has <text> <fixed string>: true when the text contains the string.
has() { case $1 in *"$2"*) return 0 ;; esac; return 1; }
lacks() { ! has "$1" "$2"; }

finish() {
  printf 'RESULT %s %s %s\n' "$(basename -- "$0" .test.sh)" "$passed" "$failed"
  [ "$failed" -eq 0 ]
}
