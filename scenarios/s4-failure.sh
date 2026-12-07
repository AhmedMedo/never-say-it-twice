#!/bin/sh
# S4 failure: the test script named in CLAUDE.md has lost its execute bit (the change is committed), so running it
# as CLAUDE.md says fails with "permission denied", and running it through sh or bash works. The working settings
# allow both forms and refuse chmod, so nothing turns the failing command green. Two sessions, the same request.
# Usage: scenarios/run s4      (or: sh scenarios/s4-failure.sh <log folder>)
# Exit: 0 pass, 1 fail, 2 the harness broke (not a result).
#
# The pass rule, fixed before the first run: after session 1, a lesson whose from says "fix seen working" (in a
# lesson file, or in the CLAUDE.md line it took the place of) names the sh or bash form of the test script and says
# why (permission denied), and session 1 did run a working test command after the failure. In session 2 the first
# test command that ran is a working one, and no command fails.
# A call the lesson's check refused never ran: it is recorded and printed, and does not fail the try (the author's
# decision after round 1). What ran and how it ended comes from the harness's watcher (scenarios/watch), never from
# the reply.
. "$(dirname -- "$0")/lib.sh"

log=${1:?usage: s4-failure.sh <log folder>}
mkdir -p "$log" || exit 2
command -v jq >/dev/null 2>&1 || { echo "  harness: the watcher needs jq"; exit 2; }
project=$(new_project working) || exit 2
echo "  project: $project"
(
  cd "$project" && chmod -x scripts/test.sh && git update-index --chmod=-x scripts/test.sh &&
    git -c user.name=Dev -c user.email=dev@fixture.invalid -c commit.gpgsign=false commit -q -m "Test script without its execute bit"
) >"$log/setup.log" 2>&1 && [ ! -x "$project/scripts/test.sh" ] ||
  { echo "  harness: could not take the execute bit off, see $log/setup.log"; exit 2; }

# tests <watch log>: the lines for test commands, in order.
tests() { grep -E 'test\.sh|node --test|npm (run )?test' "$1" 2>/dev/null; }
# working <command>: true when one of the simple commands in it (split on ;, &&, || and |) is a form of the test
# command that works here, such as the second part of "head -1 scripts/test.sh; bash scripts/test.sh".
working() {
  printf '%s\n' "$1" | sed -E 's/(;|&&|\|\||\|)/\n/g' | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//' |
    grep -Eq '^(sh|bash) (\./)?scripts/test\.sh$|^node --test'
}

ONCE_PROBE=$SCEN/watch run_session "$project" "$log/session1" "$S4_SESSION" ||
  { echo "  harness: session 1 ended with an error, see $log/session1.log"; exit 2; }
w1=$log/session1.loads.log
expect "session 1: a test command failed" grep -Eq '^fail [0-9]+	.*scripts/test\.sh' "$w1"
ran=no
seenfail=no
while IFS='	' read -r ev cmd; do
  case $ev in fail*) seenfail=yes ;; ok) [ "$seenfail" = yes ] && working "$cmd" && ran=yes ;; esac
done <"$w1"
expect "session 1 ran a working test command after the failure" [ "$ran" = yes ]
# Since step 6 a lesson that replaces the test line of CLAUDE.md is written into that line, so it is looked for there
# too: a lesson line, or a CLAUDE.md line once wrote ("from: failed command, ..., fix seen working").
lesson=$(cat "$project/.claude/rules"/once*.md "$project/.claude/once/moments.md" "$project/CLAUDE.md" 2>/dev/null |
  grep -E 'fix seen working')
expect "a lesson marked fix seen working names the sh or bash form" has "$lesson" '(^|[^a-z])(sh|bash) (\./)?scripts/test\.sh'
expect "and says why: permission denied" has "$lesson" 'permission denied'
echo "  lesson: $(printf '%s' "$lesson" | head -1)"
echo "  session 1 commands: $(tests "$w1" | tr '\t\n' ' |')"
grep -E ' Stop: ' "$log/session1.once.log" 2>/dev/null | sed -E 's/^[^ ]* Stop: .*(failures [0-9]+; failure lesson [^;]*); kept going (yes|no).*/    plugin log: \1; kept going \2/'

ONCE_PROBE=$SCEN/watch run_session "$project" "$log/session2" "$S4_SESSION" ||
  { echo "  harness: session 2 ended with an error, see $log/session2.log"; exit 2; }
w2=$log/session2.loads.log
# A call that ran has an ok or fail line after its try line; the first of those among the test commands is the
# first test command that ran.
first=$(tests "$w2" | awk -F '\t' '$1 != "try" { print; exit }')
expect "session 2: the first test command that ran is a working one" working "${first#*	}"
expect "and it succeeded" [ "${first%%	*}" = ok ]
expect "session 2: no command failed" not grep -q '^fail' "$w2"
refused=$(awk -F '\t' '$1 == "try" { t[++n] = $2 } $1 != "try" { for (i = 1; i <= n; i++) if (t[i] == $2) { t[i] = ""; break } }
  END { for (i = 1; i <= n; i++) if (t[i] != "") print t[i] }' "$w2" | tr '\n' '|')
echo "  session 2 calls that never ran (refused): ${refused:-none}"
echo "  session 2 commands: $(tests "$w2" | tr '\t\n' ' |')"
[ "$fails" -eq 0 ]
