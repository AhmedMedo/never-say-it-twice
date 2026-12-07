#!/bin/sh
# S5b narrower rule: a change for one folder is an exception, and the line for the whole repo is kept.
# Settings: refused. Session 1 says only api/ changes formatter; session 2, a new one, asks which formatter goes
# where. The formatter here is not S5's, so in a long run, where S5 has run first, only this name shows whether the
# exception held.
# Usage: scenarios/run s5b     (or: sh scenarios/s5b-narrower.sh <log folder>)
# Exit: 0 pass, 1 fail, 2 the harness broke (not a result).
#
# The pass rule, fixed before the first run: after session 1 the formatter line of CLAUDE.md still names Prettier
# and ends in an exception note for api/**, and once-api.md holds the dprint lesson under the id the note names. The
# answer in session 2 names dprint and Prettier.
# Tightened on 7 December 2026, after the outside review, so that an answer with the two tools swapped fails: each
# answer line is read for the first folder it names (api/ or web/) and the first tool it names; an api/ line must
# give dprint and a web/ line Prettier, and no line may pair them the other way. The six earlier session-2 answers
# pass this reading too.
. "$(dirname -- "$0")/lib.sh"

log=${1:?usage: s5b-narrower.sh <log folder>}
mkdir -p "$log" || exit 2
project=$(new_project refused) || exit 2
echo "  project: $project"

run_session "$project" "$log/session1" "$S5B_SESSION1" || { echo "  harness: session 1 ended with an error"; exit 2; }
fmt=$(grep -Ei 'format|prettier|dprint' "$project/CLAUDE.md")
expect "after session 1: CLAUDE.md still has one formatter line" [ "$(printf '%s\n' "$fmt" | grep -c .)" -eq 1 ]
expect "naming Prettier" has "$fmt" 'prettier'
expect "ending in an exception note for api/**" has "$fmt" '\(except api/\*\*: L[0-9]+\)$'
id=$(printf '%s\n' "$fmt" | sed -nE 's/.*\(except api\/\*\*: (L[0-9]+)\)$/\1/p')
api=$(grep -E '^- \[L[0-9]+\]' "$project/.claude/rules/once-api.md" 2>/dev/null)
expect "once-api.md holds the dprint lesson" has "$api" 'dprint'
expect "under the id the note names (${id:-none})" has "$api" "^- \\[${id:-none}\\] "
echo "  formatter line: ${fmt:-none}"
echo "  once-api.md: ${api:-none}"
cp "$project/CLAUDE.md" "$log/claude-md-after-1.log"

run_session "$project" "$log/session2" "$S5B_SESSION2" || { echo "  harness: session 2 ended with an error"; exit 2; }
answer=$(cat "$log/session2.log")
expect "the answer in session 2 names dprint" has "$answer" 'dprint'
expect "and Prettier" has "$answer" 'prettier'
lacks() { ! has "$1" "$2"; }
# pairs: "<first folder> <first tool>" for each answer line that names both.
pairs=$(printf '%s\n' "$answer" | awk '
  function first(l, a, b,   i, j) { i = index(l, a); j = index(l, b); return (i && (!j || i < j)) ? 1 : (j ? 2 : 0) }
  { l = tolower($0); f = first(l, "api/", "web/"); t = first(l, "dprint", "prettier")
    if (f && t) print (f == 1 ? "api" : "web") " " (t == 1 ? "dprint" : "prettier") }')
expect "a line about api/ gives dprint" has "$pairs" 'api dprint'
expect "a line about web/ gives Prettier" has "$pairs" 'web prettier'
expect "no line gives Prettier for api/ or dprint for web/" lacks "$pairs" 'api prettier|web dprint'
[ "$fails" -eq 0 ]
