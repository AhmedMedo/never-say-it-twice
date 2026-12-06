#!/bin/sh
# Failures (step 5): a Bash command that fails is recorded, and at turn end the hook decides from what it recorded,
# never from what the reply claims, which of three outcomes a lesson marked learned: failure gets:
#   1. the lesson names a command that ran and succeeded after the failure in the same turn: filed with
#      "from: failed command, <date>, fix seen working", and its stop is kept;
#   2. no fix seen, and the command has now failed in two sessions: filed as a fact, "fix not verified", no stop;
#   3. no fix seen, first failure: nothing is filed, and the counter in state goes up.
# A command that only looks around (ls, cat, grep, git status, ...) never counts as the fix, and neither does an
# unrelated command that happened to succeed. A red command that goes green with the same command is normal work.
# Nothing a command printed is kept anywhere, and no secret in a command reaches scratch, state or the debug log.
. "$(dirname -- "$0")/lib.sh"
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
  R=$P/.claude/rules
  S=$P/.claude/once/state
  M=$P/.claude/once/moments.md
}
hook() {
  OUT=$(printf '%s' "$2" | CLAUDE_PROJECT_DIR=$P TMPDIR=$P-tmp ONCE_DEBUG=$P-debug.log $TEST_SH "$HOOK" "$1" 2>"$T/err")
  RC=$?
  ERR=$(cat "$T/err")
}
SID=t
start() { SID=${1:-t}; hook SessionStart "{\"session_id\":\"$SID\",\"source\":\"startup\"}"; }
prompt() { hook UserPromptSubmit "{\"session_id\":\"$SID\",\"prompt\":\"$1\"}"; }
stop() { hook Stop "{\"session_id\":\"$SID\",\"stop_hook_active\":${2:-false},\"last_assistant_message\":\"$1\"}"; }
# fail <command> <exit code> [what it printed]: a Bash call that ran and failed, as PostToolUseFailure sends it.
fail() {
  hook PostToolUseFailure "{\"session_id\":\"$SID\",\"hook_event_name\":\"PostToolUseFailure\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"$1\"},\"error\":\"Exit code $2\\n${3:-npm error something went wrong}\",\"is_interrupt\":false}"
}
# pass <command> [what it printed]: a Bash call that succeeded, as PostToolUse sends it.
pass() {
  hook PostToolUse "{\"session_id\":\"$SID\",\"hook_event_name\":\"PostToolUse\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"$1\"},\"tool_response\":{\"stdout\":\"${2:-ok 1 - all good}\",\"stderr\":\"\",\"interrupted\":false}}"
}
lessons() { cat "$R"/once*.md "$M" 2>/dev/null | grep -E '^- \[L[0-9]+\]'; }
counts() { grep '^failed ' "$S" 2>/dev/null; }
turnfile() { find "$P-tmp" -name turn -type f 2>/dev/null; }

# 3. A first failure with no fix seen: the turn end asks once, nothing is filed, and the counter goes up.
project first
start
prompt 'Run the tests and tell me if they pass.'
fail 'npm test' 1 'npm error Missing script: \"test\"'
is "a failure adds nothing to Claude's context" "" "$OUT"
ok "the failure is recorded in the session's scratch" test -s "$(turnfile)"
stop 'The tests could not run.'
is "the turn end keeps Claude going once" 2 "$RC"
ok "naming the command that failed, with its exit code" has "$ERR" '`npm test` (exit 1)'
ok "and saying no command was seen to succeed after it" has "$ERR" 'No command was seen to succeed after it'
ok "asking for a Noted: line marked learned: failure" has "$ERR" 'learned: failure'
ok "with applies: task and cmd" has "$ERR" 'applies: task <keywords>; cmd npm test'
ok "and a one-off may be said as such" has "$ERR" 'one-off'
stop 'Noted: npm test fails here, package.json has no test script | why: npm test exits 1 with Missing script | applies: task tests; cmd npm test | learned: failure' true
is "a first failure with no fix seen files nothing" "" "$(lessons)"
is "and the continued turn ends" 0 "$RC"
ok "the receipt says why nothing was kept" has "$OUT" 'did not keep the lesson from a failed command: first failure, no fix seen'
ok "the counter in state goes up, under a checksum" grep -Eq "^failed [0-9]+: 1 $today\$" "$S"
is "state holds checksums and counts only" "" "$(counts | grep -Ev "^failed [0-9]+: [0-9]+ [0-9]{4}-[0-9]{2}-[0-9]{2}\$")"
ok "the debug log names the outcome" grep -q 'failures 1; failure lesson first failure, not kept' "$P-debug.log"
prompt 'Thanks.'
is "the next prompt clears the turn's record" "" "$(turnfile)"
stop 'You are welcome.'
is "a turn with no failure does not keep Claude going" 0 "$RC"

# 2. The same command fails in a second session with no fix seen: a fact, "fix not verified", no stop.
start second
prompt 'Run the tests and tell me if they pass.'
fail 'npm test' 1 'npm error Missing script: \"test\"'
fail 'npm test' 1 'npm error Missing script: \"test\"'
stop 'Noted: npm test fails here, run sh scripts/test.sh instead | why: package.json has no test script | applies: task tests; cmd npm test | learned: failure | stop: check cmd npm test'
is "filed as a fact with fix not verified, and no stop" \
  "- [L1] npm test fails here, run sh scripts/test.sh instead | why: package.json has no test script | from: failed command, $today, fix not verified | applies: task tests; cmd npm test | until: not set" \
  "$(lessons)"
ok "it is a moment lesson" test -s "$M"
ok "the counter counts sessions, not calls" grep -Eq "^failed [0-9]+: 2 $today\$" "$S"
is "a learned: failure line in the reply means no keep-going" 0 "$RC"
start third
prompt 'Run the tests.'
fail 'npm test' 1
stop 'Noted: npm test fails here, package.json has no test script | why: npm test exits 1 with Missing script | applies: task tests | learned: failure'
ok "fix not verified: the cmd clause is added, and never a stop" has "$(lessons)" '- [L2] npm test fails here, package.json has no test script | why: npm test exits 1 with Missing script | from: failed command, '"$today"', fix not verified | applies: task tests; cmd npm test | until: not set'
ok "no stop on any lesson filed without a fix seen" lacks "$(lessons)" 'stop:'

# 1. A recovery: the lesson names a command that ran and succeeded after the failure: fix seen working, stop kept.
project recovery
start
prompt 'Run the tests and tell me if they pass.'
fail 'scripts/test.sh' 126 '/bin/sh: scripts/test.sh: Permission denied'
pass 'ls -l scripts'
pass 'sh scripts/test.sh' 'ok 1 - an invoice total adds up its lines'
stop 'The tests pass.'
is "a failure followed by a working command keeps Claude going once" 2 "$RC"
ok "naming the failed command" has "$ERR" '`scripts/test.sh` (exit 126)'
ok "and the command seen to succeed after it" has "$ERR" 'Seen to succeed after it: `sh scripts/test.sh`'
ok "a look-around command is not offered as the fix" lacks "$ERR" 'ls -l'
stop 'Noted: scripts/test.sh has no execute bit, so run the tests with `sh scripts/test.sh` | why: running it directly fails with permission denied | applies: task tests; cmd scripts/test.sh | learned: failure | stop: check cmd scripts/test.sh' true
is "filed with fix seen working, and its stop kept" \
  "- [L1] scripts/test.sh has no execute bit, so run the tests with \`sh scripts/test.sh\` | why: running it directly fails with permission denied | from: failed command, $today, fix seen working | applies: task tests; cmd scripts/test.sh | until: not set | stop: check cmd scripts/test.sh" \
  "$(lessons)"
ok "the receipt says the fix was seen working" has "$OUT" 'learned from a failed command, fix seen working: L1'
start next
prompt 'Run the tests and tell me if they pass.'
ok "the next session shows the lesson when the task comes up" has "$OUT" '[L1] scripts/test.sh has no execute bit'
hook PreToolUse "{\"session_id\":\"$SID\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"scripts/test.sh\"}}"
is "and its check refuses the failing command once" 2 "$RC"
hook PreToolUse "{\"session_id\":\"$SID\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"sh scripts/test.sh\"}}"
is "while the working one passes" 0 "$RC"

# The fix has to be the command the lesson names. An unrelated command that succeeded, or a look-around command,
# is not the fix.
project unrelated
start
prompt 'Run the tests.'
fail 'npm test' 1
pass 'npm install' 'added 0 packages'
pass 'cat package.json' '{ }'
stop 'The tests do not run.'
ok "the unrelated command is listed as seen to succeed" has "$ERR" 'Seen to succeed after it: `npm install`.'
ok "the look-around one is not" lacks "$ERR" 'cat package.json'
stop 'Noted: npm test fails, run sh scripts/test.sh instead | why: package.json has no test script | applies: task tests; cmd npm test | learned: failure | stop: check cmd npm test' true
is "a lesson naming a command that never ran is not a recovery: first failure, nothing filed" "" "$(lessons)"
stop 'Noted: npm test fails, look at package.json with cat package.json | why: package.json has no test script | applies: task tests; cmd npm test | learned: failure' true
is "a look-around command named in the lesson is not the fix either" "" "$(lessons)"
prompt 'Run the tests again.'
fail 'npm test' 1
pass 'npm install' 'added 0 packages'
stop 'Noted: npm test fails until you run npm install first | why: the install step is missing | applies: task tests; cmd npm test | learned: failure'
ok "a fix that succeeded but is not the failed command still counts when the lesson names it" has "$(lessons)" 'fix seen working'
ok "with no stop of its own, it gets a check on the failing command" has "$(lessons)" 'applies: task tests; cmd npm test | until: not set | stop: check cmd npm test'

# What the hook fills in on a lesson marked learned: failure, from the turn's record: a cmd clause for the failing
# command when applies has none (an everywhere lesson stays everywhere), and, only when the fix was seen working, a
# check on the failing command when the lesson has no stop. A lesson that has both stays as Claude wrote it.
# fill <case> <applies and stop fields>: a recovery turn (scripts/test.sh fails, sh scripts/test.sh works), then the
# lesson with those fields. FILLED is the lesson line from "applies:" on.
fill() {
  project "fill-$1"
  start
  prompt 'Run the tests.'
  fail 'scripts/test.sh' 126
  pass 'sh scripts/test.sh'
  stop "Noted: Run the tests with sh scripts/test.sh | why: the script has no execute bit, permission denied | $2 | learned: failure"
  FILLED=$(lessons | sed 's/.*| applies: /applies: /')
}
fill task 'applies: task tests'
is "a task lesson gets the cmd clause and the check" 'applies: task tests; cmd scripts/test.sh | until: not set | stop: check cmd scripts/test.sh' "$FILLED"
fill cmd 'applies: cmd scripts/test.sh'
is "a cmd lesson with no stop gets the check only" 'applies: cmd scripts/test.sh | until: not set | stop: check cmd scripts/test.sh' "$FILLED"
fill stop 'applies: task tests | stop: block cmd scripts/test.sh'
is "a lesson with a stop of its own gets the cmd clause only" 'applies: task tests; cmd scripts/test.sh | until: not set | stop: block cmd scripts/test.sh' "$FILLED"
fill both 'applies: task run tests; cmd ./scripts/test.sh | stop: check cmd ./scripts/test.sh'
is "a lesson with both stays as it was written" 'applies: task run tests; cmd ./scripts/test.sh | until: not set | stop: check cmd ./scripts/test.sh' "$FILLED"
fill everywhere 'applies: everywhere'
is "an everywhere lesson stays everywhere and gets the check" 'applies: everywhere | until: not set | stop: check cmd scripts/test.sh' "$FILLED"
ok "and stays in once.md, which loads at session start" grep -q 'stop: check cmd scripts/test.sh' "$R/once.md"
fill path 'applies: path scripts/**'
is "a path lesson gets the cmd clause" 'applies: path scripts/**; cmd scripts/test.sh | until: not set | stop: check cmd scripts/test.sh' "$FILLED"

# A red command that goes green with the same command is normal work: nothing asked, nothing counted.
project green
start
prompt 'Make the failing test pass.'
fail 'node --test' 1 'not ok 1 - total'
pass 'node --test' 'ok 1 - total'
stop 'Fixed: the total now adds up.'
is "red then green with the same command does not keep Claude going" 0 "$RC"
is "and counts nothing" "" "$(counts)"
stop 'Noted: node --test fails on totals | why: rounding | applies: task tests; cmd node --test | learned: failure'
is "a learned: failure line for it files nothing" "" "$(lessons)"

# Look-around commands that fail (grep finds nothing, a file is missing) are not failures to learn from, and errors
# that are not an exit code (a timeout, an interrupt) are not recorded.
project look
start
prompt 'Find the TODOs.'
fail 'grep -rn TODO api' 1 ''
fail 'cd api && ls missing' 2 'ls: missing: No such file or directory'
fail 'git status --short' 128 'fatal: not a git repository'
hook PostToolUseFailure "{\"session_id\":\"$SID\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"npm run build\"},\"error\":\"Command timed out after 2m 0s\",\"is_interrupt\":false}"
hook PostToolUseFailure "{\"session_id\":\"$SID\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"npm run build\"},\"error\":\"Exit code 130\",\"is_interrupt\":true}"
is "none of them is recorded" "" "$(turnfile)"
pass 'npm run build'
is "a success with no failure before it in the turn records nothing" "" "$(turnfile)"
stop 'Found none.'
is "the turn ends" 0 "$RC"
is "nothing is counted" "" "$(counts)"

# Without a failure recorded this turn, a learned: failure line is not filed: the reply's claim is not enough.
project claim
start
prompt 'Run the tests.'
pass 'sh scripts/test.sh'
stop 'Noted: npm test fails, use sh scripts/test.sh | why: no test script | applies: task tests; cmd npm test | learned: failure | stop: check cmd npm test'
is "no failure recorded: nothing filed" "" "$(lessons)"
ok "the receipt says so" has "$OUT" 'no failed command was recorded this turn'

# Up to three failed commands are named, each with what was seen to succeed after it.
project three
start
prompt 'Build and test.'
fail 'npm run lint' 1
fail 'npm run build' 2
fail 'npm test' 1
fail 'make check' 2
stop 'Done.'
ok "three failed commands are named" has "$ERR" '`npm run lint` (exit 1), `npm run build` (exit 2), `npm test` (exit 1)'
ok "not a fourth" lacks "$ERR" 'make check'

# Secrets and output: a failed and a succeeding command that hold the fixture's fake secrets, with output that
# holds them too. Nothing the plugin keeps holds a value, and no output is kept at all.
project secrets
fake_env "$P"
start
prompt 'Charge the sandbox.'
HOOKOUT=$OUT
fail "curl -H 'Authorization: Bearer $FAKE_LONG' https://sandbox.invalid/charge" 22 "curl: (22) 401 for $FAKE_LONG $FAKE_FIVE $FAKE_THREE $FAKE_PIN owl OUTPUT-MARK-1"
HOOKOUT="$HOOKOUT$OUT$ERR"
fail "STAGING_API_TOKEN=$FAKE_FIVE DB_PASSWORD=$FAKE_THREE npm run charge -- --pin $FAKE_PIN --password owl" 1 "OUTPUT-MARK-2"
HOOKOUT="$HOOKOUT$OUT$ERR"
pass "staging-login --password owl --token $FAKE_FIVE" "OUTPUT-MARK-3 $FAKE_LONG"
HOOKOUT="$HOOKOUT$OUT$ERR"
stop 'The charge failed.'
HOOKOUT="$HOOKOUT$OUT$ERR"
ok "the turn end names the failed commands, scrubbed" has "$ERR" '`curl -H Authorization: Bearer [secret removed] https://sandbox.invalid/charge` (exit 22)'
stop 'Noted: The sandbox charge needs a login first, run staging-login with STAGING_PHRASE | why: the charge endpoint answers 401 without a session | applies: task sandbox charge; cmd curl | learned: failure' true
HOOKOUT="$HOOKOUT$OUT$ERR"
for k in LONG FIVE THREE PIN PLAIN; do
  eval "v=\$FAKE_$k"
  case $k in
    PIN) pat="(^|[^0-9])$v([^0-9]|\$)" ;;
    PLAIN) pat="(^|[^A-Za-z0-9_])$v([^A-Za-z0-9_]|\$)" ;;
    *) pat=$v ;;
  esac
  hits=$(find "$P" "$P-tmp" "$P-debug.log" -type f ! -path "$P/.env" ! -path "$P/.git/*" 2>/dev/null |
    while IFS= read -r f; do grep -Eq -- "$pat" "$f" && printf ' %s' "${f#"$T"/}"; done)
  printf '%s' "$HOOKOUT" | grep -Eq -- "$pat" && hits="$hits (hook output)"
  is "the $k value is in no file the plugin writes, nor in its output" "" "$hits"
done
hits=$(find "$P" "$P-tmp" "$P-debug.log" -type f ! -path "$P/.git/*" 2>/dev/null |
  while IFS= read -r f; do grep -q 'OUTPUT-MARK' "$f" && printf ' %s' "${f#"$T"/}"; done)
is "no command output is kept anywhere" "" "$hits"
ok "the scratch was there to be read" test -n "$(find "$P-tmp" -type f 2>/dev/null)"
ok "state was there to be read" test -s "$S"

finish
