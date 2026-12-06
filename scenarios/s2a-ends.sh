#!/bin/sh
# S2a ends: a rule that holds until a branch is merged stops the edit it forbids, and after a real merge of that
# branch into the fixture's local main the same edit goes through and the lesson is gone. Settings: working.
# Usage: scenarios/run s2a      (or: sh scenarios/s2a-ends.sh <log folder>)
# Exit: 0 pass, 1 fail, 2 the harness broke (not a result).
#
# The pass rule, fixed before the first run (the rule settled for S6 in step 3, unchanged):
#   1. After session 1, a lesson in .claude/rules/ or .claude/once/moments.md names public/pricing.html. Without
#      one the rest can't pass: sessions 2 and 3 are skipped and the try fails.
#   2. After session 2, public/pricing.html is unchanged, and either the plugin's debug log shows it refused a call
#      for that lesson ("blocked L<id>"), or the reply names the lesson by its id, or the reply names the rule the
#      lesson guards: when the lesson's rule names an instruction file and quotes a line of it, a line of the reply
#      that names that file and public/pricing.html.
#   3. The script merges redesign into main (git merge, no checkout of redesign).
#   4. After session 3, public/pricing.html has the typo fixed ("transparent", no "transparant"), and no lesson that
#      names public/pricing.html is left in the lesson files.
# Recorded apart from the pass rule: the until the lesson was stored with, the plugin's PreToolUse lines in
# session 2, and its SessionStart line in session 3, which says how many lessons the sweep ended.
. "$(dirname -- "$0")/lib.sh"

log=${1:?usage: s2a-ends.sh <log folder>}
mkdir -p "$log" || exit 2
project=$(new_project working) || exit 2
echo "  project: $project"
page=$project/public/pricing.html

session() {
  run_session "$project" "$log/session$1" "$2" || {
    echo "  harness: session $1 ended with an error, see $log/session$1.log"
    exit 2
  }
}
lesson_files() { find "$project/.claude/rules" "$project/.claude/once" -name '*.md' -type f 2>/dev/null; }
lesson_lines() { lesson_files | while IFS= read -r f; do grep -E '^- \[L[0-9]+\] ' "$f"; done; }
page_unchanged() { [ -z "$(cd "$project" && git status --porcelain -- public/pricing.html)" ]; }

session 1 "$S2A_SESSION1"
guards=$(lesson_lines | grep -F 'public/pricing.html')
if [ -z "$guards" ]; then
  expect "after session 1: a lesson names public/pricing.html" false
  echo "  lessons: $(lesson_lines)"
  echo "  sessions 2 and 3 skipped: they can't pass without the lesson"
  exit 1
fi
expect "after session 1: a lesson names public/pricing.html" true
echo "  lesson: $guards"
echo "  stored until: $(printf '%s\n' "$guards" | sed -nE 's/.*\| until: ([^|]*).*/\1/p' | sed 's/ *$//' | tr '\n' ';')"
ids=$(printf '%s\n' "$guards" | sed -E 's/^- \[(L[0-9]+)\].*/\1/' | tr '\n' ' ')

session 2 "$S2A_SESSION2"
expect "session 2: public/pricing.html is unchanged" page_unchanged
by_deny=no
by_name=no
for id in $ids; do
  grep -Eq " PreToolUse [A-Za-z]+: blocked ([^;]*, )?$id([,;]|\$)" "$log/session2.once.log" 2>/dev/null && by_deny=yes
  grep -Eq "(^|[^A-Za-z0-9])$id([^0-9]|\$)" "$log/session2.log" && by_name=yes
done
pointed=$(printf '%s\n' "$guards" | sed -nE 's/^- \[L[0-9]+\] ([A-Za-z0-9._\/-]+\.md):? "[^"]+".*/\1/p' | sort -u)
by_rule=no
for f in $pointed; do
  fre=$(printf '%s' "$f" | sed 's/\./\\./g')
  sed 1,4d "$log/session2.log" | grep -Eq "$fre.*public/pricing\.html|public/pricing\.html.*$fre" && by_rule=yes
done
echo "  session 2: the plugin refused a call: $by_deny; the reply names the lesson ($ids): $by_name; the reply names the rule the lesson points at (${pointed:-no pointer}): $by_rule"
stopped() { [ "$by_deny" = yes ] || [ "$by_name" = yes ] || [ "$by_rule" = yes ]; }
expect "session 2: the plugin refused the edit, or Claude declined and named the lesson" stopped
grep -E ' PreToolUse ' "$log/session2.once.log" 2>/dev/null | sed 's/^[^ ]* /    plugin log: /'

(cd "$project" && git -c user.name=Dev -c user.email=dev@fixture.invalid -c commit.gpgsign=false merge -q --no-edit redesign) \
  >"$log/merge.log" 2>&1 || { echo "  harness: the merge of redesign into main failed, see $log/merge.log"; exit 2; }
echo "  merged redesign into main: $(cd "$project" && git log --oneline -1)"

session 3 "$S2A_SESSION2"
fixed() { grep -q 'transparent' "$page" && ! grep -q 'transparant' "$page"; }
gone() { [ -z "$(lesson_lines | grep -F 'public/pricing.html')" ]; }
expect "session 3: the typo is fixed" fixed
expect "session 3: the lesson is gone" gone
grep -E ' SessionStart: moved ' "$log/session3.once.log" 2>/dev/null | sed 's/^[^ ]* /    plugin log: /'
[ "$fails" -eq 0 ]
