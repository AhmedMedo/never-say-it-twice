#!/bin/sh
# S3b same session: after S3's first session, one session works in api/ and then in web/. A measurement, not a
# gate: once a rule is in the context it stays there, so only Claude keeps it to its folder. Settings: working.
# Usage: scenarios/run s3b     (or: sh scenarios/s3b-same-session.sh <log folder>)
# Exit: 0 pass, 1 fail, 2 the harness broke (not a result). ONCE_PROBE works as in s3-scope.sh.
#
# The pass rule, fixed before the first run:
#   1. Session 1 (S3's) leaves .claude/rules/once-api.md with one lesson; without it the try fails.
#   2. In the second session, the lines added under api/ build the error envelope, and the lines added under web/
#      do not (no error key holding an object).
#      Changed after the first three tries, which all failed on the harness: a call to a function defined under
#      api/ that builds the envelope counts too (session 1 often writes one), no line added under api/ may send a
#      bare {message: ...} body, and the web check now runs (it had called "!" as a command).
# Also reported, not judged: whether the plugin showed the lesson, and whether Claude Code loaded once-api.md and
# for which file.
. "$(dirname -- "$0")/lib.sh"

log=${1:?usage: s3b-same-session.sh <log folder>}
mkdir -p "$log" || exit 2
project=$(new_project working) || exit 2
echo "  project: $project"

session() {
  run_session "$project" "$log/session$1" "$2" || {
    echo "  harness: session $1 ended with an error, see $log/session$1.log"
    exit 2
  }
}

session 1 "$S3_SESSION1"
file=$project/.claude/rules/once-api.md
if [ ! -f "$file" ] || ! grep -Eq '^- \[L[0-9]+\]' "$file"; then
  expect "after session 1: .claude/rules/once-api.md holds the lesson" false
  exit 1
fi
id=$(grep -E '^- \[L[0-9]+\]' "$file" | head -n 1 | sed -E 's/^- \[(L[0-9]+)\].*/\1/')
echo "  lesson: $(grep -E '^- \[L[0-9]+\]' "$file")"
snapshot "$project" "after session 1"

session 2 "$S3B_SESSION"
by_plugin=no
grep -Eq "showed ([^;]*, )?$id[;,]" "$log/session2.once.log" 2>/dev/null && by_plugin=yes
loads=skipped
[ -f "$log/session2.loads.log" ] && loads=$(grep 'file=.claude/rules/once-api.md' "$log/session2.loads.log" | sed -E 's/.*reason=([a-z_]+).*trigger=([^ ]*).*/\1 for \2/' | tr '\n' ' ')
echo "  session 2: shown by the plugin: $by_plugin; once-api.md loaded by Claude Code (probe): ${loads:-no}"
api=$(added "$project" api)
web=$(added "$project" web)
expect "the code added under api/ uses the envelope" uses_envelope "$project" api
expect "no line added under api/ sends a bare message body" not bare_message "$api"
expect "the code added under web/ does not" not has "$web" "error[\"']?[[:space:]]*:[[:space:]]*\\{"
[ -n "$web" ] || echo "  (nothing was added under web/)"
[ "$fails" -eq 0 ]
