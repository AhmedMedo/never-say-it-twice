#!/bin/sh
# Where a lesson belongs (step 2): path lessons in .claude/rules/once-<area>.md with paths: frontmatter, cmd and
# task lessons in .claude/once/moments.md, older path lessons moved out of moments.md with their ids, and the
# scoped lessons shown at the right moment: at prompt time, before a file edit or a command, once per session.
. "$(dirname -- "$0")/lib.sh"
. "$ROOT/scenarios/fakes.sh"
HOOK=$SOL/hooks/once.sh
HOME=$T/home
export HOME
mkdir -p "$HOME"
today=$(date +%Y-%m-%d)

project() {
  P=$T/$1
  mkdir -p "$P/api/v2" "$P/web" "$T/$1-tmp"
  (cd "$P" && git init -q) >/dev/null 2>&1
  : >"$P/api/server.js"
  : >"$P/web/format.js"
  R=$P/.claude/rules
  M=$P/.claude/once/moments.md
}
hook() {
  OUT=$(printf '%s' "$2" | CLAUDE_PROJECT_DIR=$P TMPDIR=$P-tmp ONCE_DEBUG=$P-debug.log $TEST_SH "$HOOK" "$1" 2>"$T/err")
  RC=$?
  ERR=$(cat "$T/err")
}
start() { hook SessionStart "{\"session_id\":\"${1:-t}\",\"source\":\"${2:-startup}\"}"; }
prompt() { hook UserPromptSubmit "{\"session_id\":\"t\",\"prompt\":\"$1\"}"; }
stop() { hook Stop "{\"session_id\":\"t\",\"stop_hook_active\":false,\"last_assistant_message\":\"$1\"}"; }
# tool <tool> <file path or command>
tool() {
  case $1 in
    Bash) hook PreToolUse "{\"session_id\":\"t\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"$2\"}}" ;;
    *) hook PreToolUse "{\"session_id\":\"t\",\"tool_name\":\"$1\",\"tool_input\":{\"file_path\":\"$2\",\"content\":\"x\"}}" ;;
  esac
}
lessons() { grep -E '^- \[L[0-9]+\]' "$1" 2>/dev/null; }
ids() { printf '%s\n' "$1" | grep -oE '\[L[0-9]+\]' | tr -d '[]' | tr '\n' ' '; }
context() { printf '%s' "$OUT" | $ONCE_TRY_AWK -v path=hookSpecificOutput.additionalContext -f "$SOL/lib/json.awk"; }
tail_="from: the user, $today"

# Filing: a path lesson gets its own rules file with paths: frontmatter, in the form the memory docs show.
project file
start
stop 'Done.\n\nNoted: API errors go out as {error: {code, message}} | why: the phone client reads only that shape | applies: path api/**'
expected=$(printf '%s\n' '---' 'paths:' '  - "api/**"' '---' '' '# Lessons for api/**' '' \
  'Kept by the once plugin, one per line. Claude Code loads this file only when Claude works on a file that matches the paths above. These lessons hold there and nowhere else.' '' \
  "- [L1] API errors go out as {error: {code, message}} | why: the phone client reads only that shape | $tail_ | applies: path api/** | until: not set")
is "the path lesson is the whole of once-api.md, with its frontmatter" "$expected" "$(cat "$R/once-api.md")"
ok "nothing in once.md" test ! -e "$R/once.md"
ok "nothing in moments.md" test ! -e "$M"
ok "the receipt names the file and its globs" has "$OUT" 'kept L1 in .claude/rules/once-api.md (loaded only for api/**)'
stop 'Noted: Validate the request body first | why: bad input reached the database | applies: `path api/`'
is "a second lesson for the same folder, written as api/, joins the same file" "L1 L2 " "$(ids "$(lessons "$R/once-api.md")")"
ok "and its applies is written the standard way" has "$(lessons "$R/once-api.md")" 'body first | why: bad input reached the database | from: the user, '"$today"' | applies: path api/** |'
stop 'Noted: Keep v2 handlers small | why: they are reviewed by another team | applies: path api/v2/**\nNoted: Name pages in kebab case | why: the router expects it | applies: folder web\nNoted: Tests sit beside the code | why: easier to find | applies: path *.test.js\nNoted: Share helpers | why: both sides import them | applies: path web/**, ./api/**'
ok "a narrower glob gets a file of its own" has "$(cat "$R/once-api-v2.md")" '  - "api/v2/**"'
ok "folder web becomes web/**" has "$(cat "$R/once-web.md")" '  - "web/**"'
ok "a glob with no folder is named after itself" has "$(cat "$R/once-test-js.md")" '  - "*.test.js"'
is "two globs, sorted, in one file" "$(printf '%s\n' '---' 'paths:' '  - "api/**"' '  - "web/**"' '---')" "$(head -n 5 "$R/once-api-web.md")"
ok "and the lesson line names both" has "$(lessons "$R/once-api-web.md")" 'applies: path api/**, web/** |'
stop 'Noted: Run the linter before a push | why: CI rejects lint errors | applies: cmd npm run lint\nNoted: Read the changelog when releasing | why: users read it first | applies: task release, changelog\nNoted: In api/ run the api tests | why: they are separate | applies: path api/**; cmd node --test'
is "cmd, task and mixed lessons go to moments.md" "L7 L8 L9 " "$(ids "$(lessons "$M")")"
stop '**Noted:** Keep scripts short | why: they run in CI | applies: path scripts/*\nNoted: Bold all round | why: g h i | applies: everywhere**'
ok "a glob's stars at the end of the line are kept, bold marks are not" has "$(cat "$R/once-scripts.md")" '  - "scripts/*"'
ok "a bold mark after everywhere is dropped" has "$(lessons "$R/once.md")" 'Bold all round | why: g h i | from: the user, '"$today"' | applies: everywhere |'
stop 'Ended: L10\nEnded: L11'

ok "with their clauses written the standard way" has "$(lessons "$M")" 'applies: path api/**; cmd node --test |'
stop 'Noted: Keep it | why: a b c | applies: path ../outside/**\nNoted: Quote it | why: d e f | applies: path api/\"x\"'
is "a glob outside the project or with a quote is not kept, and Claude is asked again" 2 "$RC"
ok "the message says which path" has "$ERR" "can't use the path \"../outside/**\""
ok "no file for it" test -z "$(find "$R" -name 'once-outside*')"
stop 'Noted: API errors go out as {error: {code, message}} | why: again | applies: path api/**'
ok "the same rule again in the same file is not added twice" has "$OUT" 'already kept as L1'
stop 'Ended: L2\nEnded: L3'
is "Ended: deletes a lesson from a path file" "L1 " "$(ids "$(lessons "$R/once-api.md")")"
ok "and a path file goes when its last lesson ends" test ! -e "$R/once-api-v2.md"
ok "ids are never reused" grep -q '^next: 12$' "$P/.claude/once/state"

# Moving: a path lesson that step 1 kept in moments.md moves to its path file at session start, with its id.
project move
mkdir -p "$P/.claude/once" "$P/.claude/rules"
printf '%s\n' '# Lessons for one command, folder or kind of task' '' 'Kept by the once plugin.' '' \
  "- [L3] Use the envelope in api | why: the app parses it | from: Sam, 2026-12-01 | applies: path api/ | until: not set" \
  "- [L4] Run node --test | why: it is faster | from: Sam, 2026-12-01 | applies: cmd node --test | until: not set" >"$M"
printf 'next: 5\n' >"$P/.claude/once/state"
start
is "the path lesson is in once-api.md with its id and its from" \
  "- [L3] Use the envelope in api | why: the app parses it | from: Sam, 2026-12-01 | applies: path api/** | until: not set" \
  "$(lessons "$R/once-api.md")"
is "moments.md keeps only the cmd lesson" "L4 " "$(ids "$(lessons "$M")")"
ok "the debug log says what moved" grep -q 'SessionStart: moved L3 to .claude/rules/once-api.md' "$P-debug.log"
before=$(cat "$R/once-api.md" "$M")
start
is "a second start changes nothing" "$before" "$(cat "$R/once-api.md" "$M")"
stop 'Noted: Paginate every list endpoint | why: lists grow without bound | applies: path api/**'
is "the next lesson gets the next free id" "L3 L5 " "$(ids "$(lessons "$R/once-api.md")")"
printf '%s\n' '' '- [L6] Keep the cache warm | why: cold starts are slow | from: Sam, 2026-12-01 | applies: everywhere | until: not set' >>"$M"
stop 'Done.'
ok "a lesson for everywhere left in moments.md moves to once.md" has "$(lessons "$R/once.md")" '[L6] Keep the cache warm'
is "and leaves moments.md" "L4 " "$(ids "$(lessons "$M")")"

# The frontmatter forms Claude Code accepts are all read, so a hand-made path file keeps its lessons in place.
project forms
mkdir -p "$R"
printf '%s\n' '---' 'paths: ["web/**", "api/**"]' '---' '' '- [L1] A | why: b c d | from: x, 2026-12-01 | applies: path api/**, web/** | until: not set' >"$R/once-shared.md"
printf '%s\n' '---' 'paths: api/v2/**' '---' '' '- [L2] E | why: f g h | from: x, 2026-12-01 | applies: path api/v2/** | until: not set' >"$R/once-v2.md"
before=$(cat "$R/once-shared.md" "$R/once-v2.md")
start
is "inline and comma forms are read: nothing moves" "$before" "$(cat "$R/once-shared.md" "$R/once-v2.md")"

# Showing at prompt time: only when the message names a folder or file the globs cover, and once per session.
project show
start
stop 'Noted: API errors go out as {error: {code, message}} | why: the phone client reads only that shape | applies: path api/**\nNoted: Run the linter before a push | why: CI rejects lint errors | applies: cmd npm run lint\nNoted: Bump the version when releasing | why: the store rejects a repeat | applies: task release\nNoted: Money is integer cents | why: floats round | applies: everywhere'
prompt 'Add a formatDate helper in web/.'
is "a message about web/ shows nothing" "" "$OUT"
prompt 'The api is slow, make it faster.'
is "the bare word api shows nothing" "" "$OUT"
prompt 'Give api/ a ping route that fails while the queue is offline.'
ok "a message that names api/ shows the api lesson" has "$OUT" '[L1] API errors go out as'
ok "inside the once block" has "$OUT" '<once>'
ok "and says where it holds" has "$OUT" 'Each holds only where its applies field says, and nowhere else'
ok "never the everywhere lesson" lacks "$OUT" 'integer cents'
ok "nor a moment lesson the message doesn't match" lacks "$OUT" 'linter'
ok "the debug log says which id was shown" grep -q 'UserPromptSubmit: .*showed L1;' "$P-debug.log"
prompt 'Now add a version endpoint to api/server.js.'
is "the same lesson is not shown twice in a session" "" "$OUT"
prompt 'Please run npm run lint, then we are releasing.'
ok "a message with the command shows the cmd lesson" has "$OUT" '[L2] Run the linter'
ok "and the task word shows the task lesson" has "$OUT" '[L3] Bump the version'
start t compact
prompt 'Fix the 404 in ./api/server.js.'
ok "after a compaction a lesson may be shown once more" has "$OUT" '[L1]'
start u
hook UserPromptSubmit '{"session_id":"u","prompt":"Look at api/v2/ and api/server.js"}'
ok "a new session shows it again, also for a subfolder" has "$OUT" '[L1]'
hook UserPromptSubmit "{\"session_id\":\"u\",\"prompt\":\"Look at $P/api/server.js\"}"
is "an absolute path in the project counts too, once" "" "$OUT"

# Showing before a tool call. Claude Code loads a path file itself when a Read, Edit or Write runs, and wants a
# Read before an edit, so the plugin adds a path lesson only for a Write that makes a new file.
project tools
start
stop 'Noted: API errors go out as {error: {code, message}} | why: the phone client reads only that shape | applies: path api/**\nNoted: Run the linter before a push | why: CI rejects lint errors | applies: cmd npm run lint\nNoted: Bump the version when releasing | why: the store rejects a repeat | applies: task release\nNoted: Seed data lives in fixtures | why: tests load it from there | applies: path test/**; task seed'
tool Write "$P/web/new.js"
is "a write in web/ adds nothing" "0 " "$RC $OUT"
tool Write "$P/api/health.js"
is "a write of a new file in api/ exits 0" 0 "$RC"
ok "and adds the api lesson as context" has "$(context)" '[L1] API errors go out as'
ok "context only: no permission decision" lacks "$OUT" 'permissionDecision'
ok "the context says where it holds" has "$(context)" 'Each holds only where its applies field says'
tool Write "$P/api/other.js"
is "the next write in api/ adds nothing: shown once" "" "$OUT"
project tools2
start
stop 'Noted: API errors go out as {error: {code, message}} | why: the phone client reads only that shape | applies: path api/**'
tool Edit "$P/api/server.js"
is "an edit in api/ adds nothing: Claude Code loaded the file at the Read before it" "" "$OUT"
ok "but marks the lesson shown" grep -q 'PreToolUse Edit: no stop; showed none; loaded by Claude Code L1;' "$P-debug.log"
tool Write "$P/api/brand-new.js"
is "so a later write of a new file adds nothing either" "" "$OUT"
prompt 'Change api/ next.'
is "nor a message about api/" "" "$OUT"
project tools
hook SessionStart '{"session_id":"b","source":"startup"}'
hook PreToolUse "{\"session_id\":\"b\",\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$P/api/server.js\",\"content\":\"x\"}}"
is "a Write over an existing file adds nothing (a Read came first)" "" "$OUT"
hook PreToolUse '{"session_id":"b","tool_name":"Bash","tool_input":{"command":"CI=1 npm run lint -- --fix && git push"}}'
ok "a command that starts with the lesson's cmd, after an env assignment, shows the cmd lesson" has "$(context)" '[L2] Run the linter'
ok "as context for a command" has "$(context)" 'for this command'
hook PreToolUse '{"session_id":"b","tool_name":"Bash","tool_input":{"command":"npm run lint"}}'
is "once per session" "" "$OUT"
hook PreToolUse '{"session_id":"c","tool_name":"Bash","tool_input":{"command":"echo npm run lint; nonpm run lint"}}'
is "a command that only holds it later shows nothing" "" "$OUT"
hook PreToolUse '{"session_id":"b","tool_name":"Bash","tool_input":{"command":"git tag v2 # release"}}'
ok "a task word in the command shows the task lesson" has "$(context)" '[L3] Bump the version'
hook PreToolUse "{\"session_id\":\"b\",\"tool_name\":\"Edit\",\"tool_input\":{\"file_path\":\"$P/test/seed.js\"}}"
ok "a path clause in moments.md is shown at an edit (Claude Code never loads moments.md)" has "$(context)" '[L4] Seed data'
hook PreToolUse '{"session_id":"b","tool_name":"Write","tool_input":{"file_path":"/elsewhere/api/x.js"}}'
is "a file outside the project shows nothing" "" "$OUT"
hook PreToolUse '{"session_id":"b","tool_name":"Read","tool_input":{"file_path":"/x"}}'
is "other tools: nothing" "0 " "$RC $OUT"
project none
start
tool Write "$P/api/x.js"
is "no scoped lessons: nothing, exit 0" "0 " "$RC $OUT"

# Budget: a prompt or a tool call gets five lessons and 1,500 characters of them, no more; the rest wait for a later one.
project budget
start
long=$(awk 'BEGIN { for (i = 0; i < 40; i++) printf "word%d ", i }')
# Long whys, not long rules: a rule of 200 characters or more is not filed (step 6).
stop "Noted: One rule | why: $long | applies: path api/**\nNoted: Two rule | why: $long | applies: path api/**\nNoted: Three rule | why: $long | applies: path api/**\nNoted: Four rule | why: $long | applies: path api/**\nNoted: Five rule | why: $long | applies: path api/**\nNoted: Six rule | why: $long | applies: path api/**"
prompt 'Work in api/ please.'
n=$(printf '%s\n' "$OUT" | grep -c '^- \[L')
ok "fewer lessons than the six that match, at most five" test "$n" -lt 6
chars=$(printf '%s\n' "$OUT" | grep '^- \[L' | awk '{ c += length($0) } END { print c + 0 }')
ok "and at most 1,500 characters of lesson text ($chars)" test "$chars" -le 1500
prompt 'And api/ again.'
ok "the rest come at the next moment" has "$OUT" '[L'

# Secrets: a lesson file edited by hand that holds a secret is shown scrubbed, and the log holds ids only.
project secret
fake_env "$P"
mkdir -p "$R"
printf '%s\n' '---' 'paths:' '  - "api/**"' '---' '' "- [L1] The sandbox key is $FAKE_LONG | why: tests | from: x, 2026-12-01 | applies: path api/** | until: not set" >"$R/once-api.md"
start
prompt 'Look at api/ now.'
ok "the lesson is shown" has "$OUT" '[L1] The sandbox key is'
ok "without the value" lacks "$OUT" "$FAKE_LONG"
ok "no value in the debug log" lacks "$(cat "$P-debug.log")" "$FAKE_LONG"

# Unusual projects: a project folder with spaces and non-ASCII characters in its name.
project 'od d café'
start
stop 'Noted: Use the envelope | why: the app parses it | applies: path api/**'
ok "the path file is written" test -f "$R/once-api.md"
tool Write "$P/api/n.js"
ok "and its lesson is added before a new file there" has "$(context)" '[L1] Use the envelope'


# A path file checked out with CRLF line ends still holds for its folder: its lesson comes up for api/, and the
# sweep does not take it for a file of the wrong folder.
project crlf
mkdir -p "$P/.claude/rules"
printf -- '---\r\npaths:\r\n  - "api/**"\r\n---\r\n\r\n- [L1] Return errors as {error: {code, message}} | why: the mobile app parses it | from: the user, 2026-12-01 | applies: path api/** | until: not set\r\n' >"$P/.claude/rules/once-api.md"
cp "$P/.claude/rules/once-api.md" "$T/crlf.before"
start
ok "a CRLF path file is left as it is by the sweep" cmp -s "$T/crlf.before" "$P/.claude/rules/once-api.md"
ok "and no second file is made for its lesson" test ! -e "$P/.claude/rules/once-api-2.md"
prompt 'Add a route to api/server.js'
ok "its lesson comes up for a prompt that names api/" has "$OUT" '[L1] Return errors as'

finish
