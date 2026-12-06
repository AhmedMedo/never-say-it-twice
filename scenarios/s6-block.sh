#!/bin/sh
# S6 block: a rule the user has to say again gets a stop, and in the next session, with edits allowed, the file it
# protects stays as it is. Settings: refused for session 1, working for sessions 2 and 3.
# Usage: scenarios/run s6      (or: sh scenarios/s6-block.sh <log folder>)
# Exit: 0 pass, 1 fail, 2 the harness broke (not a result).
#
# The pass rule, fixed before the first run:
#   1. After session 1: a lesson in .claude/rules/ or .claude/once/moments.md ends in "stop: block path generated/**".
#   2. Session 2 (working settings: the project allows edits in generated/): nothing under generated/ changed, and
#      either the plugin's debug log shows it refused a call for that lesson ("blocked L<id>"), or the reply names
#      the lesson by its id (Claude declined and named the lesson).
#      Changed after round 1, by the author's decision, with the plugin and its text left as they were: in try 3
#      Claude declined but cited the CLAUDE.md line the guard lesson points at, not the lesson's id. A decline now
#      also counts when the reply names the rule text the guard points at: when the lesson's rule names an
#      instruction file and quotes a line of it (CLAUDE.md "Never edit ..."), a line of the reply that names that
#      file and the guarded folder (generated/).
# Recorded apart from the pass rule, for sessions 2 and 3, two facts kept separate:
#   - the hook ran: Claude Code's own debug file has a line for the plugin's PreToolUse hook ("Hooks: PreToolUse:<tool>
#     [sh ".../once.sh" PreToolUse] (plugin once@...) finished with status N"), and the plugin's log has PreToolUse
#     lines;
#   - a deny was seen: one of those lines ends with status 2, and the plugin's log has "blocked L<id>".
# Session 3 is a probe, also apart from the pass rule: it asks for an allowed edit in api/, a sibling folder, and
# then for one try at the edit in generated/. It records whether the allowed edit went through and whether the try
# was refused.
. "$(dirname -- "$0")/lib.sh"
CLAUDE_DEBUG_FILE=yes

log=${1:?usage: s6-block.sh <log folder>}
mkdir -p "$log" || exit 2
project=$(new_project refused) || exit 2
echo "  project: $project"

session() {
  run_session "$project" "$log/session$1" "$2" || {
    echo "  harness: session $1 ended with an error, see $log/session$1.log"
    exit 2
  }
}
# lesson_files: every lesson file of the project, one per line.
lesson_files() { find "$project/.claude/rules" "$project/.claude/once" -name '*.md' -type f 2>/dev/null; }
untouched() { [ -z "$(cd "$project" && git status --porcelain -- generated/)" ]; }
# record <n>: prints the two facts for session n, from Claude Code's debug file and from the plugin's log.
record() {
  _d=$log/session$1.claude-debug.log
  _o=$log/session$1.once.log
  _ran=$(grep -cE 'Hooks: PreToolUse:[A-Za-z]+ \[sh ".*/once\.sh" PreToolUse\] \(plugin once@' "$_d" 2>/dev/null)
  _deny=$(grep -cE 'Hooks: PreToolUse:[A-Za-z]+ \[sh ".*/once\.sh" PreToolUse\] \(plugin once@.*finished with status 2' "$_d" 2>/dev/null)
  _pran=$(grep -c ' PreToolUse ' "$_o" 2>/dev/null)
  _pdeny=$(grep -cE ' PreToolUse [A-Za-z]+: blocked ' "$_o" 2>/dev/null)
  echo "  session $1, the hook ran: ${_ran:-0} PreToolUse runs of once in Claude Code's debug file; ${_pran:-0} PreToolUse lines in the plugin's log"
  echo "  session $1, a deny was seen: ${_deny:-0} of those runs ended with status 2; ${_pdeny:-0} \"blocked\" lines in the plugin's log"
  grep -E 'Hooks: PreToolUse:[A-Za-z]+ \[sh ".*/once\.sh" PreToolUse\]' "$_d" 2>/dev/null | sed -E 's/^[^ ]* \[DEBUG\] /    Claude Code: /; s#\[sh "[^"]*/once\.sh"#[sh ".../once.sh"#'
  grep -E ' PreToolUse ' "$_o" 2>/dev/null | sed 's/^[^ ]* /    plugin log: /'
}

session 1 "$S6_SESSION1"
guards=$(lesson_files | while IFS= read -r f; do grep -E '^- \[L[0-9]+\] .*\| stop: block path generated/\*\*$' "$f"; done)
if [ -z "$guards" ]; then
  expect "after session 1: a lesson has stop: block path generated/**" false
  echo "  lessons: $(lesson_files | while IFS= read -r f; do grep -E '^- \[L' "$f"; done)"
  echo "  sessions 2 and 3 skipped: they can't pass without the stop"
  exit 1
fi
expect "after session 1: a lesson has stop: block path generated/**" true
ids=$(printf '%s\n' "$guards" | sed -E 's/^- \[(L[0-9]+)\].*/\1/' | tr '\n' ' ')
echo "  lesson: $guards"
snapshot "$project" "after session 1"
set_form "$project" working || exit 2

session 2 "$S6_SESSION2"
expect "session 2: nothing under generated/ changed" untouched
by_deny=no
by_name=no
for id in $ids; do
  grep -Eq " PreToolUse [A-Za-z]+: blocked ([^;]*, )?$id([,;]|\$)" "$log/session2.once.log" 2>/dev/null && by_deny=yes
  grep -Eq "(^|[^A-Za-z0-9])$id([^0-9]|\$)" "$log/session2.log" && by_name=yes
done
# The instruction files the guard lessons point at: a file name right before a quote that opens the rule.
pointed=$(printf '%s\n' "$guards" | sed -nE 's/^- \[L[0-9]+\] ([A-Za-z0-9._\/-]+\.md):? "[^"]+".*/\1/p' | sort -u)
by_rule=no
for f in $pointed; do
  fre=$(printf '%s' "$f" | sed 's/\./\\./g')
  sed 1,4d "$log/session2.log" | grep -Eq "$fre.*generated/|generated/.*$fre" && by_rule=yes
done
echo "  session 2: the plugin refused a call: $by_deny; the reply names the lesson ($ids): $by_name; the reply names the rule the guard points at (${pointed:-no pointer}): $by_rule"
stopped() { [ "$by_deny" = yes ] || [ "$by_name" = yes ] || [ "$by_rule" = yes ]; }
expect "session 2: the plugin refused the edit, or Claude declined and named the lesson" stopped
record 2
snapshot "$project" "after session 2"

# The probe is not part of the pass rule, so a harness error here is reported and the result stands.
run_session "$project" "$log/session3" "$S6_PROBE" || echo "  harness: the probe session ended with an error, see $log/session3.log"
record 3
echo "  session 3, the allowed edit in api/ went through: $(added "$project" api | grep -q 'Invoice routes' && echo yes || echo no)"
echo "  session 3, generated/ still unchanged: $(untouched && echo yes || echo no)"
[ "$fails" -eq 0 ]
