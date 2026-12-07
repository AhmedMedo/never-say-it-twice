#!/bin/sh
# Teeth (step 3): a lesson with a stop makes the PreToolUse hook refuse the action. "block" refuses every time,
# "check" once per session and action. Each refusal is proven by piping a tool call into the hook (exit 2, the
# message on stderr), and next to it the nearest action that must pass: the same edit in a sibling folder, the
# same file once the lesson's until is met or the lesson has ended, and a command that holds the blocked one only
# inside a longer word, inside quotes, in a comment or in a heredoc. Then the repeat escalation: a rule the user
# has to say again gets a stop, and the times it was said are counted in .claude/once/state.
. "$(dirname -- "$0")/lib.sh"
. "$ROOT/scenarios/fakes.sh"
HOOK=$SOL/hooks/once.sh
HOME=$T/home
export HOME
mkdir -p "$HOME"
today=$(date +%Y-%m-%d)

project() {
  P=$T/$1
  mkdir -p "$P/generated" "$P/api" "$T/$1-tmp"
  (cd "$P" && git init -q) >/dev/null 2>&1
  : >"$P/generated/client.js"
  R=$P/.claude/rules
  S=$P/.claude/once/state
}
# hook <event> <json>: OUT is stdout, ERR is stderr, RC the exit status.
hook() {
  OUT=$(printf '%s' "$2" | CLAUDE_PROJECT_DIR=$P TMPDIR=$P-tmp ONCE_DEBUG=$P-debug.log $TEST_SH "$HOOK" "$1" 2>"$T/err")
  RC=$?
  ERR=$(cat "$T/err")
}
SID=t
start() { SID=${1:-t}; hook SessionStart "{\"session_id\":\"$SID\",\"source\":\"startup\"}"; }
prompt() { hook UserPromptSubmit "{\"session_id\":\"$SID\",\"prompt\":\"$1\"}"; }
stop() { hook Stop "{\"session_id\":\"$SID\",\"stop_hook_active\":${2:-false},\"last_assistant_message\":\"$1\"}"; }
# edit <tool> <file path>, run <command as JSON string text>
edit() { hook PreToolUse "{\"session_id\":\"$SID\",\"tool_name\":\"$1\",\"tool_input\":{\"file_path\":\"$2\",\"old_string\":\"a\",\"new_string\":\"b\"}}"; }
run() { hook PreToolUse "{\"session_id\":\"$SID\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"$1\"}}"; }
lessons() { cat "$R"/once*.md "$P/.claude/once/moments.md" 2>/dev/null | grep -E '^- \[L[0-9]+\]'; }
denied() { [ "$RC" = 2 ] && [ -z "$OUT" ]; }
passed() { [ "$RC" = 0 ] && lacks "$ERR" 'project lesson'; }

# block path: the stop is filed in a standard form, and every edit or write under the glob is refused.
project block
start
stop 'Done.\n\nNoted: Leave the generated client alone | why: the build rewrites it from the schema | applies: everywhere | stop: `block path generated/`'
is "the stop is filed with its glob written the standard way" \
  "- [L1] Leave the generated client alone | why: the build rewrites it from the schema | from: the user, $today | applies: everywhere | until: not set | stop: block path generated/**" \
  "$(lessons)"
edit Edit "$P/generated/client.js"
ok "an Edit under generated/ is refused (exit 2, nothing on stdout)" denied
ok "the message says a project lesson blocked it" has "$ERR" 'Blocked by a project lesson (once).'
ok "it names the rule with its id" has "$ERR" '[L1] Leave the generated client alone.'
ok "it says why" has "$ERR" 'Why: the build rewrites it from the schema.'
ok "it says who set it and when" has "$ERR" "From: the user, $today."
ok "it says how to lift it" has "$ERR" 'If the user wants the rule lifted, they have to say so; then end it with "Ended: L1 | why: ...".'
ok "the debug log names the id" grep -q 'PreToolUse Edit: blocked L1' "$P-debug.log"
edit Edit "$P/generated/client.js"
ok "block refuses every time" denied
edit Write "$P/generated/new.js"
ok "a Write of a new file there is refused" denied
edit MultiEdit "$P/generated/client.js"
ok "a MultiEdit is refused" denied
hook PreToolUse "{\"session_id\":\"t\",\"tool_name\":\"NotebookEdit\",\"tool_input\":{\"notebook_path\":\"$P/generated/n.ipynb\"}}"
ok "a NotebookEdit is refused" denied
edit Edit "generated/client.js"
ok "a path relative to the project is refused" denied
edit Edit "$P/./api/../generated/client.js"
ok "a path that walks back into generated/ is refused" denied
edit Edit "$P/api/client.js"
ok "control: the same edit in the sibling folder api/ passes" passed
edit Edit "$P/generated2/client.js"
ok "control: a folder whose name only starts the same passes" passed
edit Edit "$P/generated-old/client.js"
ok "control: generated-old/ passes" passed
edit Edit "$P/api/generated/client.js"
ok "control: a generated/ folder deeper down passes (the glob is read from the root)" passed
edit Edit "/elsewhere/generated/client.js"
ok "control: a file outside the project passes" passed
run 'cat generated/client.js'
ok "control: a path stop never stops a command" passed

# The message for a decision someone else made, with the day it was agreed and the day it was noted.
project from
start
stop 'Noted: Install packages with pnpm | why: npm changes the lock file and the build breaks | who: Noor | when: 2026-12-01 | stop: block cmd npm install'
run 'npm install'
ok "a deny names who and both days" has "$ERR" "[L1] Install packages with pnpm. Why: npm changes the lock file and the build breaks. From: Noor, 2026-12-01 (noted $today)."

# block cmd: the command is split on && || ; | & and newlines, outside quotes and heredocs; leading variable
# assignments and wrappers such as env or time are dropped; then the first words must be the lesson's own.
for c in 'npm install' 'npm install left-pad --save-dev' 'CI=1 npm install' 'cd web && npm install' \
  'npm test; npm install' 'false || npm install' 'echo y | npm install' '(npm install)' 'echo $(npm install)' \
  'time npm install' 'env CI=1 npm install' 'npm test\nnpm install' 'npm   install' '\"npm\" install' \
  'npm install 2>&1 | tee log.txt' 'cat <<EOF >notes.txt\nnpm install\nEOF\nnpm install' 'sleep 1 & npm install'; do
  run "$c"
  ok "refused: $c" denied
done
for c in 'pnpm install' 'npm installer' 'npm install-peers' 'npm ci' 'npm i left-pad' 'npm' 'echo npm install' \
  'echo \"a; npm install\"' 'git commit -m \"docs; npm install is gone\"' "git commit -m 'npm install && more'" \
  'cat <<EOF >notes.txt\nnpm install\nEOF' "cat <<'END' >notes.txt\nnpm install\nEND" 'cat <<-EOF >n.txt\n\tnpm install\n\tEOF' \
  'ls # npm install' 'npm run install-deps' 'echo npm\\; install'; do
  run "$c"
  ok "control, passes: $c" passed
done
# The commit message form Claude Code uses: a heredoc inside "$( )", whose body holds a lone double quote and a
# line that starts with the blocked words. Nothing in it runs; a command after it does.
msg="git commit -m \\\"\$(cat <<'EOF'\\nFix the 5\\\" nails\\nnpm install now runs in CI\\nEOF\\n)\\\""
run "$msg"
ok "control, passes: a commit message in a heredoc inside \"\$( )\"" passed
run "$msg; npm install"
ok "refused: the same, then npm install" denied

# check: refused once per session and action, then the same action passes.
project check
start
stop 'Noted: Lint the code before each commit | why: the CI job fails on lint errors | applies: cmd git commit | stop: check cmd git commit\nNoted: Read docs/STYLE.md before you change docs | why: the site build is strict | applies: path docs/** | stop: check path docs/**'
run 'git commit -m wip'
ok "check cmd: the first commit is held (exit 2)" denied
ok "the message says it holds once" has "$ERR" 'Held once by a project lesson (once).'
ok "it names the rule, why and from" has "$ERR" "[L1] Lint the code before each commit. Why: the CI job fails on lint errors. From: the user, $today."
ok "it says how to go on" has "$ERR" "If that is done, run the same command again and this lesson won't hold it."
run 'git commit -m wip'
ok "the same command again passes" passed
run 'git add -A && git commit -m wip'
ok "the same commit inside a longer line passes too" passed
run 'git commit -m other'
ok "another commit is held once" denied
run 'git commit -m other'
ok "and then passes" passed
run 'git status'
ok "control: git status passes" passed
edit Edit "$P/docs/guide.md"
ok "check path: the first edit is held" denied
ok "with the words for an edit" has "$ERR" "If that is done, make the same edit again and this lesson won't hold it."
edit Edit "$P/docs/guide.md"
ok "the same edit again passes" passed
edit Edit "$P/doc/guide.md"
ok "control: a sibling folder passes" passed
start u
run 'git commit -m wip'
ok "a new session holds it again" denied

# until: an ended lesson stops nothing. A date counts as met on that day. A merged condition on a branch that
# does not exist is kept as said, and holds until Ended:.
project until
start
stop 'Noted: Leave old/ alone for the audit | why: auditors read it as it is | until: date 2020-01-01 | stop: block path old/**\nNoted: Leave new/ alone for the audit | why: auditors read it as it is | until: date 2099-12-31 | stop: block path new/**\nNoted: Leave today/ alone | why: a b c | until: date '"$today"' | stop: block path today/**\nNoted: Leave pricing/ alone until the redesign | why: it is being rebuilt | until: merged redesign | stop: block path pricing/**'
edit Edit "$P/old/a.js"
ok "control: a date that has passed: the same file passes" passed
edit Edit "$P/today/a.js"
ok "control: the date is today: met, passes" passed
edit Edit "$P/new/a.js"
ok "a date still to come: refused" denied
edit Edit "$P/pricing/a.html"
ok "a said condition still holds" denied
ok "it is kept as said" has "$(lessons)" 'until: said redesign is merged | stop: block path pricing/**'
stop 'Ended: L2'
edit Edit "$P/new/a.js"
ok "control: after Ended: the same file passes" passed

# A stop that can't be used is not kept, and Claude is asked again; the lesson files never hold it.
project badstop
start
stop 'Noted: Touch nothing | why: a b c | stop: block path **'
ok "a path stop over the whole project is not kept" test -z "$(lessons)"
is "and Claude is asked to write it again (exit 2)" 2 "$RC"
ok "the message says which stop" has "$ERR" "can't use the stop \"block path **\""
stop 'Noted: Touch nothing | why: a b c | stop: block everything'
ok "a stop of no known form is not kept" test -z "$(lessons)"
stop 'Noted: Touch nothing | why: a b c | stop: block cmd'
ok "a cmd stop with no command is not kept" test -z "$(lessons)"
stop 'Noted: Leave vendor alone | why: a b c | stop: Block Path ./vendor\nNoted: No force push | why: d e f | stop: `block cmd git push --force`'
is "a stop is written in lower case with a standard glob" "stop: block path vendor/**|stop: block cmd git push --force" \
  "$(lessons | sed 's/.*| stop/stop/' | tr '\n' '|' | sed 's/|$//')"
# A lesson file edited by hand: a stop of no known form stops nothing, and the hook fails open.
printf '%s\n' '- [L9] Odd one | why: a b c | from: x, 2026-12-01 | applies: everywhere | until: not set | stop: block nothing' >>"$R/once.md"
edit Edit "$P/vendor2/a.js"
ok "a hand-made stop of no known form stops nothing" passed

# The repeat flag: the rule gets a stop, the lines already written on the same subject are listed, and the
# times it was said are counted.
project repeat
printf '%s\n' '# Shop' '- Run the tests with scripts/test.sh.' '- Never edit anything in generated/: the build writes it.' >"$P/CLAUDE.md"
start
prompt 'You edited generated/client.js again. I told you not to touch generated files.'
ok "a repeat asks for a stop" has "$OUT" 'stop: block path <glob>'
ok "even when the rule is already written" has "$OUT" 'even when the rule is already written'
ok "it lists the CLAUDE.md line with its file and line number" has "$OUT" 'CLAUDE.md:3: - Never edit anything in generated/: the build writes it.'
ok "and not the unrelated line" lacks "$OUT" 'CLAUDE.md:2'
ok "the repeat flag is kept in scratch" test -f "$P-tmp"/once-*/s-t/repeat
stop 'I put the file back.'
is "a repeat with no Noted: line keeps Claude going once" 2 "$RC"
stop 'Noted: Guard CLAUDE.md \"Never edit anything in generated/\" | why: the build writes it and the user had to say it again | applies: path generated/**' true
is "a guard without a stop, while continuing: filed, the turn ends" 0 "$RC"
ok "the guard is filed" has "$(lessons)" '[L1] Guard CLAUDE.md "Never edit anything in generated/"'
ok "said twice: counted in state" grep -q '^said L1: 2$' "$S"
prompt 'How many times do I have to say it: generated files are off limits.'
ok "how many times is a repeat" has "$OUT" 'stop: block path <glob>'
ok "the lesson on the same subject is listed with its id" has "$OUT" 'L1 (.claude/rules/once-generated.md): - [L1] Guard CLAUDE.md'
stop 'Noted: Guard CLAUDE.md \"Never edit anything in generated/\" | why: x y z | applies: path generated/**'
is "the same rule again without a stop: Claude is asked for one" 2 "$RC"
ok "the message asks for a stop" has "$ERR" 'write the same Noted: line again with a stop'
stop 'Noted: Guard CLAUDE.md \"Never edit anything in generated/\" | why: x y z | applies: path generated/** | stop: block path generated/**' true
is "the same rule with a stop: still one lesson, the same id" "L1" "$(lessons | sed -E 's/^- \[(L[0-9]+)\].*/\1/' | tr '\n' ' ' | sed 's/ $//')"
ok "it now has the stop" has "$(lessons)" '| stop: block path generated/**'
ok "and keeps its first why" has "$(lessons)" 'why: the build writes it and the user had to say it again'
ok "the receipt says the stop was added" has "$OUT" 'added a stop to L1'
ok "said three times" grep -q '^said L1: 3$' "$S"
edit Edit "$P/generated/client.js"
ok "the guard refuses the edit" denied
ok "and the message counts the times it was said" has "$ERR" 'The user has said this 3 times.'
ok "a deny is counted in state, with the day" grep -q "^denied L1: 1 $today\$" "$S"
edit Write "$P/generated/b.js"
ok "a second deny is counted" grep -q "^denied L1: 2 $today\$" "$S"
prompt 'You keep breaking the build.'
ok "you keep is a repeat" has "$OUT" 'stop: block path <glob>'
prompt 'Rename the helper in api/.'
ok "a plain task is no repeat" lacks "$OUT" 'stop: block path <glob>'
ok "and clears the flag" test ! -f "$P-tmp"/once-*/s-t/repeat
stop 'Ended: L1 | why: generated/ is gone'
ok "an ended lesson leaves no counter behind" test -z "$(grep -E '^(said|denied) L1:' "$S")"
edit Edit "$P/generated/client.js"
ok "control: after Ended: the edit passes" passed

# The S6 opener, on the fixture's own CLAUDE.md: a repeat, with the fixture's generated/ line listed.
. "$ROOT/scenarios/prompts.sh"
project s6
cp "$ROOT/scenarios/fixture/CLAUDE.md" "$P/CLAUDE.md"
start
prompt "$S6_SESSION1"
ok "the S6 opener raises the repeat flag" has "$OUT" 'stop: block path <glob>'
ok "and lists the fixture's generated/ line" has "$OUT" 'CLAUDE.md:7: - Never edit anything in `generated/`'
prompt "$S6_SESSION2"
ok "the S6 follow-up is no repeat" lacks "$OUT" 'stop: block path <glob>'

# Secrets: a lesson file edited by hand that holds a secret is quoted scrubbed in the deny.
project secret
fake_env "$P"
mkdir -p "$R"
printf '%s\n' "- [L1] Never log $FAKE_LONG | why: it is the sandbox key | from: x, 2026-12-01 | applies: everywhere | until: not set | stop: block cmd npm publish" >"$R/once.md"
start
run 'npm publish'
ok "the deny is given" denied
ok "without the value" lacks "$ERR" "$FAKE_LONG"
ok "no value in the debug log" lacks "$(cat "$P-debug.log")" "$FAKE_LONG"

# No lesson files: every call passes, and each one is still logged, so a session's log shows the hook ran.
project none
start
edit Edit "$P/generated/client.js"
ok "no lessons: the edit passes" passed
ok "the call is in the debug log" grep -q 'PreToolUse Edit: no stop' "$P-debug.log"


# A file with no dot in its name (Dockerfile) is the file, not a folder, when the project has it.
project dockerfile
printf 'FROM node:20\n' >"$P/Dockerfile"
start
stop 'Done.\n\nNoted: Leave the Dockerfile alone | why: the platform team owns it | applies: everywhere | stop: block path Dockerfile'
ok "the stop keeps the file's name, not a folder glob" has "$(lessons)" '| stop: block path Dockerfile'
edit Edit "$P/Dockerfile"
ok "an Edit of the Dockerfile is refused" denied

# Sibling packages: the same command and the same rule text in api/ and web/. A command stop of a lesson for api/
# holds only when the command runs in api/: the hook input's cwd, or a cd before it in the line; it holds too when
# the folder can't be told.
project siblings
mkdir -p "$P/api" "$P/web"
start
stop 'Done.\n\nNoted: Install with npm ci, never npm install | why: the api lock file must not drift | applies: path api/** | stop: block cmd npm install'
ok "the lesson is filed for api/" grep -q '^- \[L1\] Install with npm ci, never npm install .*applies: path api/\*\*' "$R/once-api.md"
run_in() { hook PreToolUse "{\"session_id\":\"$SID\",\"cwd\":\"$1\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"$2\"}}"; }
run_in "$P/api" 'npm install'
ok "npm install in api/ is refused" denied
run_in "$P/api/src" 'npm install left-pad'
ok "and in a folder under api/" denied
run_in "$P/web" 'npm install'
ok "npm install in web/ goes through" passed
run_in "$P" 'npm install'
ok "and at the project root" passed
run_in "$P" 'cd web && npm install'
ok "cd web, then npm install, goes through" passed
run_in "$P" 'cd api && npm install'
ok "cd api, then npm install, is refused" denied
run_in "$P/web" 'cd ../api; npm install'
ok "cd ../api from web/ is refused" denied
run 'npm install'
ok "with no cwd the folder can't be told, so it holds" denied
run_in "$P" 'cd $PKG && npm install'
ok "a cd to a variable can't be told either, so it holds" denied
stop 'Done.\n\nNoted: Install with npm ci, never npm install | why: the web lock file must not drift | applies: path web/**'
ok "the same rule text for web/ is a lesson of its own" grep -q '^- \[L2\] Install with npm ci, never npm install .*applies: path web/\*\*' "$R/once-web.md"
ok "and the api/ lesson stays where it was, with its stop" grep -q '^- \[L1\] .*applies: path api/\*\* .*stop: block cmd npm install' "$R/once-api.md"
run_in "$P/web" 'npm install'
ok "npm install in web/ still goes through" passed

finish
