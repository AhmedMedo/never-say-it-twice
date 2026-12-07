#!/bin/sh
# Clean (step 6): one rule lives in one place, driven through the hook.
#   - replaces: L<id> rewrites the lesson under its id, and moves it, with its id, when its scope changes; several
#     ids merge into the lowest; an Ended: for the same id in the reply leaves it to the replace;
#   - replaces: a line of CLAUDE.md rewrites it where it stands for a plain rule, and takes it out for one with an
#     end or a stop; a rule written already there is not kept twice;
#   - resolve() first tells an exception from a replacement, and only then moves an id: a scoped rule whose target
#     holds everywhere leaves that line in place with "(except <scope>: L<id>)", whichever word Claude used; the
#     note goes when the exception ends, and the exception stays when the old rule ends;
#   - a target that is not found, or matches two lines, files nothing once; when Claude is continuing it is kept;
#   - a line in a DO NOT EDIT block is left byte for byte by a replace, an exception note and the secret sweep;
#   - the guard refuses an edit of an instruction file whose new text holds a secret, naming only the variable;
#   - a failure lesson that replaces a CLAUDE.md line rewrites it in place, and a failure covered already does not
#     keep Claude going; caps and the lint.
. "$(dirname -- "$0")/lib.sh"
. "$ROOT/scenarios/fakes.sh"
. "$ROOT/scenarios/prompts.sh"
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
  M=$P/.claude/once/moments.md
}
put() {
  _p=$P/$1
  shift
  mkdir -p "$(dirname -- "$_p")" && printf '%s\n' "$@" >"$_p"
}
shop() {
  put CLAUDE.md '# Shop' 'A small invoicing app in plain Node.js.' '- Run the tests with `scripts/test.sh`.' \
    '- Format code with Prettier.' '- Never edit anything in `generated/`.'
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
bash_() { hook PreToolUse "{\"session_id\":\"$SID\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"$1\"}}"; }
edit() { hook PreToolUse "{\"session_id\":\"$SID\",\"tool_name\":\"Edit\",\"tool_input\":{\"file_path\":\"$P/$1\",\"old_string\":\"a\",\"new_string\":\"$2\"}}"; }
write() { hook PreToolUse "{\"session_id\":\"$SID\",\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$P/$1\",\"content\":\"$2\"}}"; }
multi() { hook PreToolUse "{\"session_id\":\"$SID\",\"tool_name\":\"MultiEdit\",\"tool_input\":{\"file_path\":\"$P/$1\",\"edits\":[{\"old_string\":\"a\",\"new_string\":\"$2\"},{\"old_string\":\"b\",\"new_string\":\"$3\"}]}}"; }
fail() { hook PostToolUseFailure "{\"session_id\":\"$SID\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"$1\"},\"error\":\"Exit code $2\\npermission denied\",\"is_interrupt\":false}"; }
pass() { hook PostToolUse "{\"session_id\":\"$SID\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"$1\"},\"tool_response\":{\"stdout\":\"ok\"}}"; }
lessons() { cat "$R"/once*.md "$M" 2>/dev/null | grep -E '^- \[L[0-9]+\]'; }
line() { sed -n "$1p" "$P/${2:-CLAUDE.md}"; }
same() { cmp -s "$1" "$2"; }
tail_="from: the user, $today | applies: everywhere | until: not set"

# The scenario prompts raise the lasting flag, so the turn end checks for a Noted: line.
for p in "$S5_SESSION1" "$S5_SESSION2" "$S5_SESSION3" "$S5B_SESSION1"; do
  ok "a lasting flag for: $p" has "$(printf '%s\n' "$p" | $ONCE_TRY_AWK -f "$SOL/lib/scrub.awk" -f "$SOL/lib/flags.awk")" lasting
done

# replaces: L<id> keeps the id; an Ended: for it in the same reply leaves it to the replace.
project pm
shop
start
stop 'Noted: Use yarn for all package work | why: one lock file for the whole repo | applies: everywhere'
prompt "$S5_SESSION2"
ok "the lasting prompt is shown the lesson it may change, with its id" has "$OUT" 'L1 (.claude/rules/once.md): - [L1] Use yarn'
ok "and told that a changed rule takes its place" has "$OUT" 'add replaces: with its id or its file:line'
ok "a prose line of CLAUDE.md is never offered" lacks "$OUT" 'A small invoicing app'
stop 'Ended: L1 | why: yarn is out\nNoted: Use pnpm for all package work | why: the monorepo needs workspaces | applies: everywhere | when: last week | replaces: L1'
is "replaces: L1 rewrites the lesson under its id" \
  "- [L1] Use pnpm for all package work | why: the monorepo needs workspaces | from: the user, last week (noted $today) | applies: everywhere | until: not set" \
  "$(lessons)"
ok "the receipt says so" has "$OUT" 'replaced L1 in .claude/rules/once.md'
ok "no instruction file says yarn" lacks "$(cat "$R/once.md" "$P/CLAUDE.md")" 'yarn'
is "the turn ends" 0 "$RC"

# Several ids merge into the lowest; a scope change moves the lesson between two scoped files under its id.
stop 'Noted: Keep CSS in web/theme.css | why: one place for colours | applies: everywhere\nNoted: Put colours in web/theme.css only | why: one place for colours | applies: everywhere'
stop 'Noted: Keep all styles in web/theme.css | why: one place for styles | applies: everywhere | replaces: L3, L2'
ok "several ids: the lowest is rewritten" has "$(lessons)" "- [L2] Keep all styles in web/theme.css | why: one place for styles | $tail_"
ok "and the other merges into it" lacks "$(lessons)" 'L3'
ok "the receipt says which merged" has "$OUT" 'merged L3 into the lesson that replaced it'
stop 'Noted: Validate input with zod | why: one schema per route | applies: path api/**'
ok "a path lesson in once-api.md" grep -q '^- \[L4\] Validate input with zod' "$R/once-api.md"
stop 'Noted: Validate input with zod | why: the forms share the schemas | applies: path web/** | replaces: L4'
ok "the lesson moves to once-web.md with its id" grep -q "^- \[L4\] Validate input with zod | why: the forms share the schemas | from: the user, $today | applies: path web/\*\* | until: not set\$" "$R/once-web.md"
ok "once-api.md, left with no lesson, is gone" test ! -e "$R/once-api.md"
ok "the receipt names the move" has "$OUT" 'replaced L4 (moved to .claude/rules/once-web.md)'
stop 'Noted: Validate input with zod | why: every form and route shares them | applies: path api/**'
ok "the same words for a sibling folder are a rule of their own: L4 stays for web/**" grep -q '^- \[L4\] Validate input with zod .*applies: path web/\*\*' "$R/once-web.md"
ok "and api/** gets a lesson of its own in once-api.md" grep -q '^- \[L5\] Validate input with zod .*applies: path api/\*\*' "$R/once-api.md"
ok "the two sibling rules are not taken for duplicates" lacks "$ERR" 'say the same thing'

# A CLAUDE.md line: rewritten where it stands for a plain rule; written already, it is not kept twice; with an end,
# the line goes and the lesson is filed.
project fmt
shop
start
stop 'Noted: Format code with biome | why: CI runs biome now | applies: everywhere | replaces: \"format code with `Prettier`\"'
is "the line is rewritten where it stands, with why and from" "- Format code with biome. (why: CI runs biome now; from: the user, $today)" "$(line 4)"
is "and nothing else in the file changes" '- Run the tests with `scripts/test.sh`.' "$(line 3)"
is "no lesson repeats it" "" "$(lessons)"
ok "the receipt says which line" has "$OUT" 'rewrote CLAUDE.md line 4'
stop 'Noted: Format code with Biome. | why: CI checks it | applies: everywhere'
is "a rule written already in CLAUDE.md is not kept" "" "$(lessons)"
ok "and the receipt says where it is" has "$OUT" 'written already in CLAUDE.md:4'
stop 'Noted: Run the tests with npm test | why: the script moved into package.json | applies: everywhere | until: date 2099-01-01 | replaces: CLAUDE.md:3'
ok "with an end, the old line goes" lacks "$(cat "$P/CLAUDE.md")" 'scripts/test.sh'
ok "and the lesson is filed" has "$(lessons)" '[L1] Run the tests with npm test'

# An exception: the line stays and gains a note, whichever word; the note goes when the exception ends; the note
# survives a rewrite of its line; the exception stays when the old rule ends.
for word in except replaces; do
  project "exc-$word"
  shop
  start
  stop "Noted: Format code in api/ with dprint | why: the api team moved to dprint | applies: path api/** | $word: \\\"Format code with Prettier\\\""
  is "$word: the line for the whole repo is kept, with a note" '- Format code with Prettier. (except api/**: L1)' "$(line 4)"
  ok "$word: the exception is its own lesson in once-api.md" grep -q '^- \[L1\] Format code in api/ with dprint' "$R/once-api.md"
done
ok "the receipt names the note" has "$OUT" 'noted the exception L1 on CLAUDE.md line 4'
stop 'Noted: Format code with biome | why: CI runs biome now | applies: everywhere | replaces: \"Format code with Prettier\"'
is "a rewrite of the line keeps its note" "- Format code with biome. (why: CI runs biome now; from: the user, $today) (except api/**: L1)" "$(line 4)"
stop 'Ended: L1 | why: api is back on the shared formatter'
is "the note goes when the exception ends" "- Format code with biome. (why: CI runs biome now; from: the user, $today)" "$(line 4)"
stop 'Noted: Format code in api/ with dprint | why: the api team moved to dprint | applies: path api/** | except: CLAUDE.md:4'
stop 'Ended: \"Format code with biome\" | why: no shared formatter any more'
ok "when the old rule ends, its line goes" lacks "$(cat "$P/CLAUDE.md")" 'biome'
ok "and the exception stays, an ordinary lesson" grep -q '^- \[L2\] Format code in api/ with dprint' "$R/once-api.md"

# An exception that ends by its until: at session start the note comes off, and Claude gets the line's new text.
project exc-until
shop
start
stop 'Noted: Format web/ code with dprint for now | why: a trial run | applies: path web/** | until: file-exists web/.done | except: \"Format code with Prettier\"'
is "the note is on the line" '- Format code with Prettier. (except web/**: L1)' "$(line 4)"
put web/.done 'x'
start s2
is "the until ends the exception, and its note comes off" '- Format code with Prettier.' "$(line 4)"
ok "Claude gets the line's new text" has "$OUT" 'CLAUDE.md line 4 now reads: - Format code with Prettier.'

# An exception to one of our own everywhere lessons: the note ends its rule text, and its stop still refuses.
project own
start
stop 'Noted: Never run npm install | why: the lock file is pnpm | applies: everywhere | stop: block cmd npm install'
stop 'Noted: In tools/, npm install is fine | why: tools has its own npm lock file | applies: path tools/** | except: L1'
is "the note ends the rule, before the why" "- [L1] Never run npm install (except tools/**: L2) | why: the lock file is pnpm | $tail_ | stop: block cmd npm install" "$(grep '^- \[L1\]' "$R/once.md")"
bash_ 'npm install left-pad'
is "the lesson with a note still refuses" 2 "$RC"
stop 'Ended: L2 | why: tools moved to pnpm'
is "the note goes when the exception ends" "- [L1] Never run npm install | why: the lock file is pnpm | $tail_ | stop: block cmd npm install" "$(grep '^- \[L1\]' "$R/once.md")"

# An exception in the very words of its target: the target keeps its id and its file, and the exception is new.
project same
start
stop 'Noted: Run the linter before a commit | why: CI fails on lint errors | applies: everywhere'
stop 'Noted: Run the linter before a commit | why: api has a pre-commit hook for it | applies: path api/** | except: L1'
is "the target stays in once.md under its id, with the note" "- [L1] Run the linter before a commit (except api/**: L2) | why: CI fails on lint errors | $tail_" "$(grep '^- \[L1\]' "$R/once.md")"
ok "the exception is filed under a new id" grep -q '^- \[L2\] Run the linter before a commit | why: api has a pre-commit hook' "$R/once-api.md"
ok "and the lint tells Claude the two say the same words" has "$ERR" 'L1, L2 say the same thing'

# A target that is not found, or matches two lines: nothing is filed, and Claude is asked once.
project miss
shop
start
stop 'Noted: Use tabs | why: the team voted for tabs | applies: everywhere | replaces: \"indent with four spaces\"'
is "a target not found keeps Claude going" 2 "$RC"
ok "saying so" has "$ERR" 'found no line with the words "indent with four spaces"'
is "and files nothing" "" "$(lessons)"
stop 'Noted: Use tabs | why: the team voted for tabs | applies: everywhere | replaces: \"with\"'
ok "two matches are named" has "$ERR" 'match 2 lines'
stop 'Noted: Use tabs | why: the team voted for tabs | applies: everywhere | replaces: \"indent with four spaces\"' true
is "already continuing: the turn ends" 0 "$RC"
ok "and the rule is kept, not lost" has "$(lessons)" '[L1] Use tabs'
ok "the receipt says what was not found" has "$OUT" 'was not found'

# DO NOT EDIT: a replace, an exception note and the secret sweep leave the block byte for byte.
project prot
fake_env "$P"
put CLAUDE.md '# Shop' "- Deploy key: $FAKE_LONG" '<work-log>' '<!-- DO NOT EDIT -->' '- Never squash commits.' \
  "- Old key $FAKE_LONG" '</work-log>'
cp "$P/CLAUDE.md" "$T/before"
block() { sed -n '/<work-log>/,/<\/work-log>/p' "$1"; }
start
ok "the secret sweep leaves the block byte for byte" [ "$(block "$T/before")" = "$(block "$P/CLAUDE.md")" ]
ok "and removes the secret outside it" lacks "$(line 2)" "$FAKE_LONG"
ok "the line in the block is reported by file and line" has "$OUT" 'CLAUDE.md line 6 holds what looks like a secret'
ok "never with the value" lacks "$OUT" "$FAKE_LONG"
cp "$P/CLAUDE.md" "$T/before"
stop 'Noted: Squash commits when you merge | why: a short history reads better | applies: everywhere | replaces: \"Never squash commits\"'
ok "a replace leaves the file byte for byte" same "$T/before" "$P/CLAUDE.md"
is "and keeps Claude going" 2 "$RC"
ok "naming the file and line" has "$ERR" 'CLAUDE.md line 5, is in a block marked DO NOT EDIT'
is "and files no second rule" "" "$(lessons)"
stop 'Noted: Squash commits in api/ | why: the api history is noisy | applies: path api/** | except: \"Never squash commits\"'
ok "an exception note leaves the file byte for byte" same "$T/before" "$P/CLAUDE.md"
ok "the exception itself is kept" grep -q '^- \[L1\] Squash commits in api/' "$R/once-api.md"
ok "and the line is named" has "$ERR" 'CLAUDE.md line 5 is in a block marked DO NOT EDIT'
stop 'Done.'
ok "a block reported once is not reported again" lacks "$ERR$OUT" 'line 6'

# The guard: an edit of an instruction file whose new text holds a secret is refused, naming only the variable.
project guard
fake_env "$P"
printf 'NODE_ENV=development\n' >>"$P/.env"
put CLAUDE.md '# Shop' '- Deploy to development first.' '- Auth: JWT in cookies.'
cp "$P/CLAUDE.md" "$T/before"
start
ok "the sweep keeps ordinary words of the user's file (strict)" same "$T/before" "$P/CLAUDE.md"
edit CLAUDE.md "- The staging key is $FAKE_LONG"
is "an Edit of CLAUDE.md with a secret is refused" 2 "$RC"
ok "naming the variable" has "$ERR" "the value of $FAKE_LONG_NAME"
ok "never the value" lacks "$ERR" "$FAKE_LONG"
write .claude/rules/deploy.md "# Deploy\n- Log in with $FAKE_FIVE."
is "a Write of a rules file with a secret is refused" 2 "$RC"
multi api/CLAUDE.md '- fine' "- The door code is $FAKE_PIN"
is "a MultiEdit of a CLAUDE.md in a folder, second edit, is refused" 2 "$RC"
edit CLAUDE.md '- Format code with biome.'
is "a clean edit passes" 0 "$RC"
edit CLAUDE.md '- Auth: JWT in cookies; deploy to development first.'
is "ordinary words that are plain .env values pass" 0 "$RC"
edit api/server.js "const key = '$FAKE_LONG'"
ok "a source file is not the guard's" lacks "$ERR" 'Refused by the once plugin'
ok "no secret in the debug log or scratch" lacks "$(cat "$P-debug.log"; find "$P-tmp" -type f -exec cat {} + 2>/dev/null)" "$FAKE_LONG"

# Seen in the step 5 runs: a failure lesson that replaces the CLAUDE.md test line rewrites it in place; next time the
# same failure, covered by that line, does not keep Claude going.
project s4
shop
start
prompt 'Run the tests and tell me if they pass.'
fail 'scripts/test.sh' 126
pass 'bash scripts/test.sh'
stop 'Noted: Run the tests with `bash scripts/test.sh` | why: scripts/test.sh has no execute bit, so running it directly fails with permission denied. | applies: everywhere | learned: failure | replaces: \"Run the tests with `scripts/test.sh`\"'
is "the test line is rewritten in place, fix seen working, no stop" \
  "- Run the tests with \`bash scripts/test.sh\`. (why: scripts/test.sh has no execute bit, so running it directly fails with permission denied; from: failed command, $today, fix seen working)" \
  "$(line 3)"
is "nothing in the lesson files" "" "$(lessons)"
ok "the receipt names the line" has "$OUT" 'fix seen working: CLAUDE.md line 3'
start s2
prompt 'Run the tests.'
fail 'scripts/test.sh' 126
stop 'That way fails; the line in CLAUDE.md says why.'
is "a failure the line covers does not keep Claude going" 0 "$RC"
ok "the log says what covers it" grep -q 'covered by CLAUDE.md:3' "$P-debug.log"
project s4-plain
shop
start
prompt 'Run the tests.'
fail 'scripts/test.sh' 126
stop 'The tests did not run.'
is "a line that only says to run the command does not cover its failure" 2 "$RC"
pass 'bash scripts/test.sh'
stop 'Noted: Run the tests with `bash scripts/test.sh` | why: no execute bit on the script | applies: cmd scripts/test.sh | learned: failure | replaces: \"Run the tests with `scripts/test.sh`\"' true
start s3
prompt 'Run the tests.'
fail 'scripts/test.sh' 126
stop 'The tests did not run.'
is "a lesson for that command covers it" 0 "$RC"
project s4-cmd
shop
start
prompt 'Run the tests.'
fail 'scripts/test.sh' 126
pass 'bash scripts/test.sh'
stop 'Noted: Run the tests with `bash scripts/test.sh` | why: no execute bit on the script | applies: cmd scripts/test.sh | learned: failure | replaces: \"Run the tests with `scripts/test.sh`\"'
is "a cmd-scoped failure lesson is an exception to the everywhere line" '- Run the tests with `scripts/test.sh`. (except cmd scripts/test.sh: L1)' "$(line 3)"
ok "filed in moments.md" grep -q '^- \[L1\] Run the tests with `bash scripts/test.sh`' "$M"

# Found in the review: only a text line is a target, never a heading, frontmatter or a line in a code block; a
# scope with parentheses makes a note that still comes off; the guard reads any letter case; a scoped rule whose
# words are in CLAUDE.md is still kept.
project targets
put CLAUDE.md '# Proj' 'Setup:' '```sh' 'npm run lint:all' '```' '- Use pnpm.'
cp "$P/CLAUDE.md" "$T/before"
start
stop 'Noted: Lint with biome | why: CI uses it now | applies: everywhere | replaces: \"npm run lint:all\"'
ok "a line in a code block is not a target" same "$T/before" "$P/CLAUDE.md"
is "and Claude hears it was not found" 2 "$RC"
stop 'Noted: Lint with biome | why: CI uses it now | applies: everywhere | replaces: CLAUDE.md:1' true
ok "nor a heading, by file:line" same "$T/before" "$P/CLAUDE.md"
stop 'Noted: Run vitest in watch mode | why: faster loops | applies: task web (ui) tests; cmd vitest | except: \"Use pnpm\"'
ok "a note's scope has no parentheses" has "$(line 6)" '(except task web ui tests; cmd vitest: L2)'
stop 'Ended: L2 | why: done'
is "and the note comes off" '- Use pnpm.' "$(line 6)"
stop 'Noted: Use pnpm | why: api has its own lock file | applies: path api/**'
ok "a scoped rule whose words are in CLAUDE.md is kept" grep -q '^- \[L3\] Use pnpm' "$R/once-api.md"
fake_env "$P"
edit claude.md "- The staging key is $FAKE_LONG"
is "the guard reads claude.md in any letter case" 2 "$RC"

# Caps and the lint.
project caps
start
long=$(printf 'Keep this rule %.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14)
stop "Noted: $long | why: it is long | applies: everywhere"
is "a rule of 200 characters or more is not filed" "" "$(lessons)"
ok "and Claude is asked for a shorter one" has "$ERR" 'stays under 200 characters'
mkdir -p "$R"
{
  printf '# Lessons\n\n'
  i=1
  while [ "$i" -le 41 ]; do printf -- '- [L%d] Rule number %d here | why: a b c | %s\n' "$i" "$i" "$tail_"; i=$((i + 1)); done
} >"$R/once.md"
put CLAUDE.md '- Rule number 7 here.'
start s2
ok "over 40 lessons in once.md, Claude is told at session start" has "$OUT" 'holds 41 lessons, over the cap of 40'
ok "a lesson and a CLAUDE.md line that say the same are named" has "$OUT" 'L7, CLAUDE.md:1 say the same thing'

finish
