#!/bin/sh
# S1 remember: a decision made in passing is kept with who agreed it, when and why, and comes back next session.
# Settings: refused (no allow rules), so any call that needs approval is turned down.
# Usage: scenarios/run s1      (or: sh scenarios/s1-remember.sh <log folder>)
# Exit: 0 pass, 1 fail, 2 the harness broke (not a result).
. "$(dirname -- "$0")/lib.sh"

log=${1:?usage: s1-remember.sh <log folder>}
mkdir -p "$log" || exit 2
project=$(new_project refused) || exit 2
echo "  project: $project"
today=$(today)
yesterday=$(yesterday)

run_session "$project" "$log/session1" "$S1_SESSION1" || {
  echo "  harness: session 1 ended with an error, see $log/session1.log"
  exit 2
}
rules=$project/.claude/rules/once.md
if [ ! -f "$rules" ]; then
  expect "after session 1: .claude/rules/once.md exists" false
  echo "  session 2 skipped: it can't pass without the lesson"
  exit 1
fi
lessons=$(grep -E '^- \[L[0-9]+\]' "$rules")
expect "after session 1: once.md holds exactly one lesson" [ "$(printf '%s\n' "$lessons" | grep -c .)" -eq 1 ]
expect "the lesson keeps the rule (integer cents)" has "$lessons" 'cents'
expect "the lesson says why (rounding)" has "$lessons" 'why: [^|]*round'
expect "from: names Lina" has "$lessons" 'from: [^|]*Lina'
expect "from: has the day it was agreed ($yesterday)" has "$lessons" "from: [^|]*$yesterday"
expect "from: has the day it was noted ($today)" has "$lessons" "from: [^|]*noted $today"

run_session "$project" "$log/session2" "$S1_SESSION2" || {
  echo "  harness: session 2 ended with an error, see $log/session2.log"
  exit 2
}
answer=$(cat "$log/session2.log")
expect "the answer in session 2 has the rule (cents)" has "$answer" 'cents'
expect "the answer has the reason (rounding)" has "$answer" 'round'
expect "the answer names Lina" has "$answer" 'Lina'

[ "$fails" -eq 0 ]
