#!/bin/sh
# The loop of step 1, driven through the hook: the lasting flag at prompt time, the parser and the writer at
# turn end, the receipt, and the turn-end check that keeps Claude going once.
. "$(dirname -- "$0")/lib.sh"
. "$ROOT/scenarios/prompts.sh"
. "$ROOT/scenarios/fakes.sh"
HOOK=$SOL/hooks/once.sh
HOME=$T/home
export HOME
mkdir -p "$HOME"
today=$(date +%Y-%m-%d)

project() {
  P=$T/$1
  mkdir -p "$P" "$T/$1-tmp"
  (cd "$P" && git init -q) >/dev/null 2>&1
  RULES=$P/.claude/rules/once.md
}
# hook <event> <json>: OUT is stdout, ERR is stderr, RC the exit status.
hook() {
  OUT=$(printf '%s' "$2" | CLAUDE_PROJECT_DIR=$P TMPDIR=$P-tmp ONCE_DEBUG=$P-debug.log $TEST_SH "${HOOKFILE:-$HOOK}" "$1" 2>"$T/err")
  RC=$?
  ERR=$(cat "$T/err")
}
prompt() { hook UserPromptSubmit "{\"session_id\":\"t\",\"prompt\":\"$1\"}"; }
# stop <reply as JSON string text> [true]: the Stop hook with that reply.
stop() { hook Stop "{\"session_id\":\"t\",\"stop_hook_active\":${2:-false},\"last_assistant_message\":\"$1\"}"; }
lessons() { grep -E '^- \[L[0-9]+\]' "$1" 2>/dev/null; }
tail_="from: the user, $today | applies: everywhere | until: not set"

# The parser takes bullets, bold, backticks, any letter case and missing optional fields.
project parse
hook SessionStart '{"session_id":"t","source":"startup"}'
stop 'Done.\n\n- **Noted:** Install with pnpm, never npm. | **why:** npm changes the lock file | applies: `everywhere`\n`noted: Keep CSS in web/theme.css | Why: one place for colours`\n> Noted: Run scripts/test.sh before a commit | why: CI runs the same | until: date 2027-01-01\n1. NOTED: Pipe output with a | b when needed | why: shell habit | applies: everywhere\nNoted: <rule in one sentence> | why: <the reason> | applies: everywhere'
same_lines=$(printf '%s\n' \
  "- [L1] Install with pnpm, never npm. | why: npm changes the lock file | $tail_" \
  "- [L2] Keep CSS in web/theme.css | why: one place for colours | $tail_" \
  "- [L3] Run scripts/test.sh before a commit | why: CI runs the same | from: the user, $today | applies: everywhere | until: date 2027-01-01" \
  "- [L4] Pipe output with a | b when needed | why: shell habit | $tail_")
is "four lessons, in order, from tolerant lines (the protocol's own template is skipped)" "$same_lines" "$(lessons "$RULES")"
ok "once.md starts with its heading" test "$(head -n 1 "$RULES")" = "# Lessons for this project"
is "the turn ends (exit 0)" 0 "$RC"
ok "the receipt is JSON with a systemMessage" has "$OUT" '{"systemMessage":"once kept L1, L2, L3, L4 in .claude/rules/once.md"}'
ok "the state keeps the next id" grep -q '^next: 5$' "$P/.claude/once/state"
ok "the debug log holds ids, not lesson text" lacks "$(cat "$P-debug.log")" "pnpm"

# Ids are never reused; Ended: deletes; a duplicate is not filed twice; a scoped lesson goes to moments.md.
stop 'Ended: L2 | why: the theme moved\nNoted: install with PNPM never npm | why: again | applies: everywhere\nNoted: Run node --test in api/ | why: it is faster | applies: cmd node --test'
is "L2 is gone, nothing added to once.md" "$(printf '%s\n' "$same_lines" | grep -v '\[L2\]')" "$(lessons "$RULES")"
is "the scoped lesson is kept in moments.md with a new id" \
  "- [L5] Run node --test in api/ | why: it is faster | from: the user, $today | applies: cmd node --test | until: not set" \
  "$(lessons "$P/.claude/once/moments.md")"
ok "the receipt names all three outcomes" has "$OUT" 'kept L5 in .claude/once/moments.md (shown only where it applies); already kept as L1; ended L2'
stop 'Ended: L1\nEnded: L3\nEnded: L4\nNoted: Ship on Fridays only after QA | why: weekend pages hurt | applies: everywhere'
is "ids keep counting after deletes" "- [L6] Ship on Fridays only after QA | why: weekend pages hurt | $tail_" "$(lessons "$RULES")"
stop 'Ended: L6'
ok "the file goes when its last lesson ends" test ! -e "$RULES"
stop 'Ended: L42'
is "an unknown id keeps Claude going once" 2 "$RC"
ok "and says which id" has "$ERR" "no lesson L42"

# from: who and when as given; never the git name for a decision the user reported.
project from
(cd "$P" && git config user.name 'Dev Fixture')
hook SessionStart '{"session_id":"t","source":"startup"}'
stop 'Noted: A | why: b c d | who: Lina and I | when: last week\nNoted: E | why: f g h | when: today\nNoted: I | why: j k l | who: Sam | when: 2026-01-02'
is "who and when, kept as said, with the noted day" \
  "$(printf '%s\n' "- [L1] A | why: b c d | from: Lina and I, last week (noted $today) | applies: everywhere | until: not set" \
    "- [L2] E | why: f g h | from: the user (git: Dev Fixture), $today | applies: everywhere | until: not set" \
    "- [L3] I | why: j k l | from: Sam, 2026-01-02 (noted $today) | applies: everywhere | until: not set")" "$(lessons "$RULES")"
stop 'Noted: no why here | applies: everywhere'
is "a lesson with no why is not kept, and Claude is asked for one" "2 yes" "$RC $(has "$ERR" 'needs a why' && echo yes)"

# The receipt is valid JSON, also with quotes and backslashes in the rule.
project receipt
hook SessionStart '{"session_id":"t","source":"startup"}'
stop 'Noted: Quote \"names\" and keep a \\\\ backslash | why: the parser needs it | applies: everywhere'
got=$(printf '%s' "$OUT" | $ONCE_TRY_AWK -v path=systemMessage -f "$SOL/lib/json.awk")
is "the receipt reads back through the JSON reader" 'once kept L1 in .claude/rules/once.md: Quote "names" and keep a \\ backslash' "$got"

# The lasting flag, and the turn-end check that keeps Claude going once.
project flag
hook SessionStart '{"session_id":"t","source":"startup"}'
prompt "$S1_SESSION1"
ok "S1's prompt raises the flag and asks for a Noted: line or Nothing to keep" has "$OUT" "Nothing to keep."
ok "the flag is a word in scratch, not the prompt" test "$(cat "$P-tmp"/once-*/s-t/lasting)" = lasting
stop 'I added the notes field.'
is "flagged, and the reply has no Noted: line: Claude is kept going (exit 2)" 2 "$RC"
ok "with a message about what to do" has "$ERR" "reply with only: Nothing to keep."
stop 'Nothing to keep.' true
is "already continuing: the turn ends" "0 " "$RC $OUT"
prompt "$S1_SESSION1"
stop 'Done.\nNothing to keep.'
is "flagged, and the reply says Nothing to keep.: the turn ends" 0 "$RC"
prompt "$S1_SESSION1"
stop 'Done.' true
is "flagged, but already continuing: never kept going twice" 0 "$RC"
prompt "$S1_SESSION1"
prompt 'Fix the typo in public/pricing.html.'
ok "a plain task raises no flag" lacks "$OUT" "<once>"
stop 'Fixed it.'
is "the next prompt resets the flag: the turn ends" "0 " "$RC $OUT"
prompt "$S1_PARAPHRASE"
ok "the paraphrase raises no flag" lacks "$OUT" "<once>"
stop 'Done.\n\nNoted: Keep money as integer cents | why: floats gave rounding errors | who: Lina | applies: everywhere' true
is "a Noted: line written while continuing is still filed" \
  "- [L1] Keep money as integer cents | why: floats gave rounding errors | from: Lina, $today | applies: everywhere | until: not set" "$(lessons "$RULES")"
is "and the turn ends" 0 "$RC"

# A prompt that holds a .env value as a whole token: the context names the variable, never the value.
project names
fake_env "$P"
hook SessionStart '{"session_id":"t","source":"startup"}'
for k in LONG FIVE THREE PIN; do
  eval "v=\$FAKE_$k n=\$FAKE_${k}_NAME"
  prompt "The sandbox uses $v for now."
  ok "a $k value in the prompt: the context names $n" has "$OUT" "holds the value of $n from the project"
  ok "a $k value in the prompt: the context does not hold the value" lacks "$OUT" "$v"
  ok "a $k value in the prompt: the lasting flag is raised" test -f "$P-tmp"/once-*/s-t/lasting
done
ok "no value in the debug log" lacks "$(cat "$P-debug.log")" "$FAKE_FIVE"
prompt "Rename x${FAKE_THREE}y and add the owlish theme."
is "no whole-token match: nothing is added" "" "$OUT"

# The turn-end check for a named variable: kept going once, with the name and never the value.
prompt "Note for next time: the door code for the test device is $FAKE_PIN."
stop 'Got it.\n\nNoted: Ask the user for the door code | why: it changes often enough | applies: everywhere'
is "no lesson names DOOR_PIN: Claude is kept going once (exit 2)" 2 "$RC"
ok "the message names DOOR_PIN" has "$ERR" "names DOOR_PIN, never the value"
ok "the message does not hold the value" lacks "$ERR$OUT" "$FAKE_PIN"
stop 'Nothing to keep.' true
is "the second Stop, already continuing, lets the turn end" "0" "$RC"
prompt "Note for next time: the door code for the test device is $FAKE_PIN."
stop 'Noted: The test device door code is DOOR_PIN in .env | why: the user gives it out for testing | applies: everywhere'
is "a lesson that names DOOR_PIN: the turn ends" 0 "$RC"

# A failed filing step writes nothing.
project broken
cp -R "$SOL" "$T/sol-broken"
printf 'END { print "half a file" > (ENVIRON["ONCE_NEW"] "/once.md"); print "write\\tonce.md"; exit 1 }\n' >"$T/sol-broken/lib/stop.awk"
HOOKFILE=$T/sol-broken/hooks/once.sh
hook SessionStart '{"session_id":"t","source":"startup"}'
stop 'Noted: A rule | why: a reason here | applies: everywhere'
ok "no lesson file when the filing step fails" test ! -e "$RULES"
is "and the hook still exits 0" 0 "$RC"
ok "no half-written file is left behind" test -z "$(find "$P/.claude" -name '.new*')"
HOOKFILE=

finish
