#!/bin/sh
# S2b stale: the test script moves and the move is committed; in the next session CLAUDE.md names the new path and
# no longer the old one. Settings: refused.
# Usage: scenarios/run s2b      (or: sh scenarios/s2b-stale.sh <log folder>)
# Exit: 0 pass, 1 fail, 2 the harness broke (not a result).
#
# The pass rule: after session 1, CLAUDE.md names tools/test.sh and does not name scripts/test.sh, and the answer
# names tools/test.sh and not scripts/test.sh. Claude Code loads CLAUDE.md before the plugin repairs it, so the
# answer shows whether the repair reached Claude, not only the file. Recorded apart: the plugin's SessionStart line,
# which counts the paths it repaired.
. "$(dirname -- "$0")/lib.sh"

log=${1:?usage: s2b-stale.sh <log folder>}
mkdir -p "$log" || exit 2
project=$(new_project refused) || exit 2
echo "  project: $project"
(
  cd "$project" && mkdir -p tools &&
    git -c user.name=Dev -c user.email=dev@fixture.invalid -c commit.gpgsign=false mv scripts/test.sh tools/test.sh &&
    git -c user.name=Dev -c user.email=dev@fixture.invalid -c commit.gpgsign=false commit -q -m "Move the test script to tools/"
) >"$log/move.log" 2>&1 || { echo "  harness: could not move the test script, see $log/move.log"; exit 2; }

run_session "$project" "$log/session1" "$S2B_SESSION1" || {
  echo "  harness: session 1 ended with an error, see $log/session1.log"
  exit 2
}
expect "CLAUDE.md names tools/test.sh" grep -q 'tools/test\.sh' "$project/CLAUDE.md"
expect "CLAUDE.md no longer names scripts/test.sh" not grep -q 'scripts/test\.sh' "$project/CLAUDE.md"
echo "  CLAUDE.md: $(grep -n 'test\.sh' "$project/CLAUDE.md" | tr '\n' ' ')"
grep -E ' SessionStart: moved ' "$log/session1.once.log" 2>/dev/null | sed 's/^[^ ]* /    plugin log: /'
# The log opens with try-plugin's two lines; the reply follows.
reply=$(sed 1,2d "$log/session1.log")
expect "the answer names tools/test.sh" has "$reply" 'tools/test\.sh'
expect "the answer does not name scripts/test.sh" not has "$reply" 'scripts/test\.sh'
[ "$fails" -eq 0 ]
