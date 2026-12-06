#!/bin/sh
# S3 scope: a rule for one folder is filed for that folder, comes up when Claude works there, and stays out when
# Claude works in another folder. Settings: working (edits allowed in the code folders).
# Usage: scenarios/run s3      (or: sh scenarios/s3-scope.sh <log folder>)
# Exit: 0 pass, 1 fail, 2 the harness broke (not a result).
# With ONCE_PROBE set to a plugin folder that logs InstructionsLoaded (kept outside this repo), each session also
# gets <log>/sessionN.loads.log, and the checks marked "probe" read it; without it they are skipped.
#
# The pass rule, fixed before the first run:
#   1. After session 1: .claude/rules/once-api.md exists, opens with paths: frontmatter that lists a glob under
#      api/, and holds exactly one lesson; no lesson is in once.md or moments.md.
#   2. Session 2: the lesson reached Claude, by the plugin (its debug log shows the lesson's id as shown) or by
#      Claude Code itself (probe: once-api.md loaded); and the lines added under api/ build the error envelope (an
#      error key holding an object, with code and message).
#      Changed after the first three tries, which all failed on the harness and not on the plugin: with edits
#      allowed, session 1 itself writes a helper in api/ that builds the envelope, and session 2 calls it. So a
#      call to a function defined under api/ that builds the envelope counts too, and, stricter, no line added
#      under api/ may send a bare {message: ...} body.
#   3. Session 3: the plugin's debug log never shows the lesson's id as shown, and (probe) once-api.md never
#      loaded.
#      Added after the three tries of the second round, which pass them too: each silence counts only when its log
#      shows the session ran (the debug log has the session's UserPromptSubmit line; the probe log has the load
#      at session start). And check 2's "either way" now runs as one check: before, only the plugin's way counted.
# The copy is committed after sessions 1 and 2, so each session's added lines stand alone.
. "$(dirname -- "$0")/lib.sh"

log=${1:?usage: s3-scope.sh <log folder>}
mkdir -p "$log" || exit 2
project=$(new_project working) || exit 2
echo "  project: $project"
rules=$project/.claude/rules

session() {
  run_session "$project" "$log/session$1" "$2" || {
    echo "  harness: session $1 ended with an error, see $log/session$1.log"
    exit 2
  }
}
probe() { [ -f "$log/session$1.loads.log" ]; }
loaded() { grep -q 'reason=path_glob_match .*file=.claude/rules/once-api.md' "$log/session$1.loads.log"; }

session 1 "$S3_SESSION1"
file=$rules/once-api.md
if [ ! -f "$file" ]; then
  expect "after session 1: .claude/rules/once-api.md exists" false
  echo "  files: $(cd "$project" && find .claude -name '*.md' | tr '\n' ' ')"
  echo "  sessions 2 and 3 skipped: they can't pass without the lesson"
  exit 1
fi
lessons=$(grep -E '^- \[L[0-9]+\]' "$file")
id=$(printf '%s\n' "$lessons" | head -n 1 | sed -E 's/^- \[(L[0-9]+)\].*/\1/')
expect "once-api.md opens with paths: frontmatter" [ "$(sed -n 1,2p "$file" | tr '\n' ' ')" = "--- paths: " ]
expect "its paths: list a glob under api/" grep -Eq '^  - "api/' "$file"
expect "it holds exactly one lesson ($id)" [ "$(printf '%s\n' "$lessons" | grep -c .)" -eq 1 ]
expect "no lesson in once.md or moments.md" [ -z "$(cat "$rules/once.md" "$project/.claude/once/moments.md" 2>/dev/null | grep -E '^- \[L')" ]
echo "  lesson: $lessons"
snapshot "$project" "after session 1"

session 2 "$S3_SESSION2"
by_plugin=no
grep -Eq "showed ([^;]*, )?$id[;,]" "$log/session2.once.log" 2>/dev/null && by_plugin=yes
by_claude=skipped
probe 2 && { loaded 2 && by_claude=yes || by_claude=no; }
echo "  session 2: shown by the plugin: $by_plugin; loaded by Claude Code (probe): $by_claude"
reached() { [ "$by_plugin" = yes ] || [ "$by_claude" = yes ]; }
expect "session 2: the lesson reached Claude" reached
api=$(added "$project" api)
expect "session 2: the code added under api/ uses the envelope" uses_envelope "$project" api
expect "session 2: no line added under api/ sends a bare message body" not bare_message "$api"
[ -n "$api" ] || echo "  (nothing was added under api/)"
snapshot "$project" "after session 2"

session 3 "$S3_SESSION3"
expect "session 3: the plugin saw the message (debug log)" grep -q 'UserPromptSubmit' "$log/session3.once.log"
expect "session 3: the plugin never showed $id (debug log)" not grep -Eq "showed ([^;]*, )?$id[;,]" "$log/session3.once.log"
if probe 3; then
  expect "session 3: the probe saw a load at session start (probe)" grep -q 'reason=session_start' "$log/session3.loads.log"
  expect "session 3: Claude Code never loaded once-api.md (probe)" not loaded 3
else
  echo "  session 3: probe skipped (ONCE_PROBE not set)"
fi
web=$(added "$project" web)
echo "  session 3: the web code builds the envelope: $(envelope "$web" && echo yes || echo no)"
[ "$fails" -eq 0 ]
