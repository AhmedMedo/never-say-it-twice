#!/bin/sh
# Endings (step 4): a lesson ends when its until condition is met, and the instruction files follow the code when
# a file they name moves. Driven through the hook, on real git repos:
#   - merged: the target is stored with the lesson and the test never looks at HEAD; checking out the branch itself
#     ends nothing; a real merge into the stored target ends the lesson, deletes it, and the same file can then be
#     edited;
#   - the other conditions (a date, a file gone or there, a file holding or lacking a text) end through the sweep,
#     and anything else is kept as "said", which ends through Ended:;
#   - a path that moved is repaired in its line and reported; one with no clear new home is reported to Claude; an
#     until operand is never repaired; a line in a DO NOT EDIT block is never changed, byte for byte; .worklog/ is
#     never used;
#   - Ended: also takes words quoted from a line, or file:line, for a line of CLAUDE.md or a rules file.
. "$(dirname -- "$0")/lib.sh"
HOOK=$SOL/hooks/once.sh
HOME=$T/home
export HOME
mkdir -p "$HOME"
today=$(date +%Y-%m-%d)

# g <git args>: git in the test project, with an identity of its own and nothing signed.
g() { git -C "$P" -c user.name=Dev -c user.email=dev@fixture.invalid -c commit.gpgsign=false "$@" >/dev/null 2>&1; }
# project <name> [nogit]: a fresh project. A git one starts on main and leaves .claude/ out of git, so a checkout
# never takes the lesson files away.
project() {
  P=$T/$1
  mkdir -p "$P" "$T/$1-tmp"
  if [ "${2:-}" != nogit ]; then
    g init -q && g symbolic-ref HEAD refs/heads/main && printf '.claude/\n' >>"$P/.git/info/exclude"
  fi
  R=$P/.claude/rules
  S=$P/.claude/once/state
}
# put <path> <line>...: writes the lines to the file in the project.
put() {
  _p=$P/$1
  shift
  mkdir -p "$(dirname -- "$_p")" && printf '%s\n' "$@" >"$_p"
}
commit() { g add -A && g commit -q -m "$1"; }
# move <from> <to>: git mv, into a folder made first when it is new.
move() { mkdir -p "$(dirname -- "$P/$2")" && g mv "$1" "$2"; }
hook() {
  OUT=$(printf '%s' "$2" | CLAUDE_PROJECT_DIR=$P TMPDIR=$P-tmp ONCE_DEBUG=$P-debug.log $TEST_SH "$HOOK" "$1" 2>"$T/err")
  RC=$?
  ERR=$(cat "$T/err")
}
SID=t
start() { SID=${1:-t}; hook SessionStart "{\"session_id\":\"$SID\",\"source\":\"startup\"}"; }
prompt() { hook UserPromptSubmit "{\"session_id\":\"$SID\",\"prompt\":\"$1\"}"; }
stop() { hook Stop "{\"session_id\":\"$SID\",\"stop_hook_active\":${2:-false},\"last_assistant_message\":\"$1\"}"; }
edit() { hook PreToolUse "{\"session_id\":\"$SID\",\"tool_name\":\"$1\",\"tool_input\":{\"file_path\":\"$2\",\"old_string\":\"a\",\"new_string\":\"b\"}}"; }
lessons() { cat "$R"/once*.md "$P/.claude/once/moments.md" 2>/dev/null | grep -E '^- \[L[0-9]+\]'; }
untils() { lessons | sed -E 's/^- \[(L[0-9]+)\].*\| until: ([^|]*).*/\1 \2/; s/ +$//'; }
denied() { [ "$RC" = 2 ] && [ -z "$OUT" ]; }
passed() { [ "$RC" = 0 ] && lacks "$ERR" 'project lesson'; }
block() { sed -n '/<work-log>/,/<\/work-log>/p' "$P/CLAUDE.md"; }

# merged: the stored condition names its target; HEAD is never used; a real merge into the target ends it.
project merged
put public/pricing.html '<h1>Simple, transparant pricing</h1>'
put web/theme.css 'a { color: red }'
commit first
g checkout -q -b redesign
put web/theme.css 'a { color: purple }'
commit redesign
g checkout -q main
start
stop 'Noted.\n\nNoted: Leave public/pricing.html alone until the redesign is merged | why: the redesign rebuilds the page | applies: path public/pricing.html | until: merged redesign | stop: block path public/pricing.html'
is "the stored condition names its target branch" "L1 merged redesign into main" "$(untils)"
edit Edit "$P/public/pricing.html"
ok "before the merge, the edit is refused" denied
g checkout -q redesign
is "redesign itself is checked out" redesign "$(git -C "$P" symbolic-ref --short HEAD)"
start s2
ok "with redesign checked out, the session-start sweep keeps the lesson" has "$(untils)" 'L1 merged redesign into main'
ok "and reports no ending" lacks "$OUT" 'ended:'
edit Edit "$P/public/pricing.html"
ok "with redesign checked out, the edit is still refused" denied
stop 'Done.'
ok "the turn-end sweep keeps it too" has "$(untils)" 'L1 merged redesign into main'
g checkout -q main
put README.md 'Shop'
commit "a commit of main's own"
stop 'Done.'
ok "a commit on main that does not hold redesign ends nothing" has "$(untils)" 'L1 merged redesign into main'
g merge -q --no-edit redesign
ok "redesign is now merged into main" git -C "$P" merge-base --is-ancestor redesign main
edit Edit "$P/public/pricing.html"
ok "after the merge, the same file can be edited, even before a sweep" passed
stop 'Done.'
ok "the turn-end sweep deletes the lesson" test -z "$(lessons)"
ok "and the file that held only that lesson" test ! -e "$R/once-public.md"
ok "the receipt says it ended, and why" has "$OUT" 'L1 ended: the redesign branch is merged into main'
ok "the ending is counted in state" grep -q '^ended: 1$' "$S"
edit Edit "$P/public/pricing.html"
ok "the file can be edited after the sweep too" passed
prompt 'Fix the typo in public/pricing.html.'
ok "the next prompt tells Claude the lesson ended" has "$OUT" 'L1 ended: the redesign branch is merged into main'
ok "and that it no longer applies" has "$OUT" 'no longer'
prompt 'Thanks.'
ok "only once" lacks "$OUT" 'L1 ended'

# The same merge between two sessions: the session-start sweep ends the lesson and tells Claude.
project between
put public/pricing.html 'x'
commit first
g checkout -q -b redesign
put web/theme.css 'b'
commit redesign
g checkout -q main
start
stop 'Noted: Leave public/pricing.html alone | why: the redesign rebuilds it | until: merged redesign | stop: block path public/pricing.html'
g merge -q --no-edit redesign
start next
ok "at session start the lesson is deleted" test -z "$(lessons)"
ok "Claude is told it ended, and why" has "$OUT" 'L1 ended: the redesign branch is merged into main'
ok "and to tell the user" has "$OUT" 'Tell the user'
stop 'L1 no longer applies now that redesign is merged.\n\nEnded: L1 | why: the redesign branch is merged'
ok "an Ended: for the lesson the sweep ended is taken quietly" test "$RC" = 0
ok "with no word of a missing lesson" lacks "$ERR$OUT" 'no lesson L1'
stop 'Ended: L1 | why: said again'
ok "and again later in the session" test "$RC" = 0
start third
stop 'Ended: L1 | why: from an old reply'
ok "a new session still says the id is unknown" has "$ERR" 'no lesson L1'

# A merge commit names the branch, and the branch is gone: met. A branch deleted without a merge: not met.
project deleted
put a.txt a
commit first
g checkout -q -b redesign
put b.txt b
commit redesign
g checkout -q -b spike
put c.txt c
commit spike
g checkout -q main
put d.txt d
commit "main moves on"
start
stop 'Noted: R1 | why: a b c | until: merged redesign\nNoted: R2 | why: a b c | until: merged spike'
is "both are stored with main" "$(printf '%s\n' 'L1 merged redesign into main' 'L2 merged spike into main')" "$(untils)"
g merge -q --no-ff --no-edit redesign
g branch -D redesign
g branch -D spike
stop 'Done.'
is "the merged and deleted branch ends its lesson; the one deleted unmerged does not" "L2 merged spike into main" "$(untils)"

# Filing: a branch that does not exist, the target itself, or a branch already in the target can't show when a
# merge happens, so the condition is kept as said. The words around a branch name are tidied.
project filing
put a.txt a
commit first
g branch old
g checkout -q -b feature
put b.txt b
commit feature
g checkout -q main
start
stop 'Noted: A1 | why: a b c | until: merged nosuch\nNoted: A2 | why: a b c | until: merged main\nNoted: A3 | why: a b c | until: merged old\nNoted: A4 | why: a b c | until: merged the `feature` branch\nNoted: A5 | why: a b c | until: merged feature into release\nNoted: A6 | why: a b c | until: the feature branch is merged\nNoted: A7 | why: a b c | until: merged the new checkout flow'
is "said for a branch code can't follow; the target is always the hook's" "$(printf '%s\n' \
  'L1 said nosuch is merged' 'L2 said main is merged' 'L3 said old is merged' 'L4 merged feature into main' \
  'L5 merged feature into main' 'L6 merged feature into main' 'L7 said the new checkout flow is merged')" "$(untils)"

# The target is what origin/HEAD points at, read from the local branch of that name when there is one.
project remote
put a.txt a
commit first
first=$(git -C "$P" rev-parse main)
g checkout -q -b feature
put b.txt b
commit feature
g checkout -q main
g update-ref refs/remotes/origin/trunk "$first"
g symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/trunk
start
stop 'Noted: B1 | why: a b c | until: merged feature'
is "origin/HEAD names the target" "L1 merged feature into trunk" "$(untils)"
g merge -q --no-edit feature
stop 'Done.'
ok "a merge into main, which is not the target, ends nothing" has "$(untils)" 'L1 merged feature into trunk'
g branch trunk "$first"
g update-ref refs/remotes/origin/trunk "$(git -C "$P" rev-parse main)"
stop 'Done.'
ok "origin/trunk holds feature, but the local trunk does not: not met" has "$(untils)" 'L1 merged feature into trunk'
g branch -f trunk main
stop 'Done.'
ok "the local trunk holds feature: met" test -z "$(lessons)"
ok "the receipt names the target" has "$OUT" 'L1 ended: the feature branch is merged into trunk'

# Without origin/HEAD or main, master is the target; without git, a merged condition is kept as said.
project master
g symbolic-ref HEAD refs/heads/master
put a.txt a
commit first
g checkout -q -b f
put b.txt b
commit f
g checkout -q master
start
stop 'Noted: C1 | why: a b c | until: merged f'
is "master is the target" "L1 merged f into master" "$(untils)"
project nogit nogit
start
stop 'Noted: D1 | why: a b c | until: merged redesign'
is "without git: said" "L1 said redesign is merged" "$(untils)"

# The target stored with the lesson is the one tested, whatever HEAD holds.
project stored
put a.txt a
commit first
g branch release
g checkout -q -b redesign
put b.txt b
commit redesign
g checkout -q main
mkdir -p "$R"
printf '%s\n' '- [L1] Leave public/ alone | why: a b c | from: x, 2026-12-01 | applies: everywhere | until: merged redesign into release | stop: block path public/**' >"$R/once.md"
start
g merge -q --no-edit redesign
stop 'Done.'
ok "HEAD (main) holds redesign, the stored target release does not: kept" has "$(untils)" 'L1 merged redesign into release'
edit Edit "$P/public/index.html"
ok "and the edit is still refused" denied
g checkout -q release
g merge -q --no-edit redesign
g checkout -q main
stop 'Done.'
ok "merged into release: ended" test -z "$(lessons)"

# The other conditions: each ends through the sweep when it is met; text no code can check is kept as said.
project conds
put legacy/old.js 'x'
put config/app.ini 'mode=beta'
commit first
start
stop 'Noted: F1 | why: a b c | until: file-gone legacy/old.js\nNoted: F2 | why: a b c | until: file-exists docs/v2.md\nNoted: F3 | why: a b c | until: file-has config/app.ini :: mode=stable\nNoted: F4 | why: a b c | until: file-lacks config/app.ini :: mode=beta\nNoted: F5 | why: a b c | until: date 2020-01-01\nNoted: F6 | why: a b c | until: the audit is over\nNoted: F7 | why: a b c | until: file-gone ../outside.txt'
is "each condition is stored the standard way" "$(printf '%s\n' 'L1 file-gone legacy/old.js' 'L2 file-exists docs/v2.md' \
  'L3 file-has config/app.ini :: mode=stable' 'L4 file-lacks config/app.ini :: mode=beta' 'L5 date 2020-01-01' \
  'L6 said the audit is over' 'L7 said file-gone ../outside.txt')" "$(untils)"
stop 'Done.'
ok "a date that has passed ends at the next sweep" lacks "$(untils)" 'L5 '
ok "and says so" has "$OUT" 'L5 ended: its end date 2020-01-01 has come'
rm "$P/legacy/old.js"
stop 'Done.'
ok "file-gone: ended when the file is gone" lacks "$(untils)" 'L1 '
ok "the receipt says which file" has "$OUT" 'L1 ended: legacy/old.js is gone'
put docs/v2.md 'v2'
stop 'Done.'
ok "file-exists: ended when the file is there" lacks "$(untils)" 'L2 '
put config/app.ini 'mode=stable'
stop 'Done.'
is "file-has and file-lacks: both ended; said is kept" "$(printf '%s\n' 'L6 said the audit is over' 'L7 said file-gone ../outside.txt')" "$(untils)"
ok "the state counts every lesson that ended" grep -q '^ended: 5$' "$S"
prompt 'The audit is done.'
ok "a message that says something happened lists the lessons that end on an event" has "$OUT" 'L6 (.claude/rules/once.md): - [L6] F6'
ok "and asks Claude to end the ones it fulfils" has "$OUT" 'Ended: L<id>'
prompt 'Rename the helper in api/.'
ok "a plain task lists nothing" lacks "$OUT" 'L6'
prompt 'Leave the menu alone until the audit is done.'
# (L6 may still be shown as a line on the same subject, for a message that may hold a rule: step 6.)
ok "an until in the same message is not news that something happened" lacks "$OUT" 'These lessons end on an event'
stop 'Ended: L6 | why: the audit is over'
ok "said ends through Ended:" lacks "$(untils)" 'L6 '

# Stale paths in CLAUDE.md: a moved file is repaired in its line; a path that never existed is left alone; a gone
# path with no clear new home is reported to Claude; a DO NOT EDIT block is never changed, byte for byte.
project stale
put scripts/test.sh 'node --test'
put docs/setup.md 'setup'
put notes/a.txt 'a'
put CLAUDE.md '# Shop' '- Run the tests with `scripts/test.sh`.' '- Read docs/setup.md before you start.' \
  '- Notes are in notes/a.txt.' '- Paths such as src/example.ts are made up; see https://example.com/scripts/test.sh.' \
  '- Format code with Prettier.' '<work-log>' '<!-- DO NOT EDIT -->' '- Keep `scripts/test.sh` as it is.' \
  '- Never format docs/setup.md.' '</work-log>' '- After the block: scripts/test.sh, again.'
commit first
before=$(block)
move scripts/test.sh tools/test.sh
commit "move the test script"
g rm -q docs/setup.md
commit "drop the setup page"
g rm -q notes/a.txt
commit "drop the notes"
put misc/a.txt 'a2'
commit "notes again, elsewhere"
start
is "moved paths are repaired in their lines, and nothing else changes" "$(printf '%s\n' '# Shop' \
  '- Run the tests with `tools/test.sh`.' '- Read docs/setup.md before you start.' '- Notes are in misc/a.txt.' \
  '- Paths such as src/example.ts are made up; see https://example.com/scripts/test.sh.' '- Format code with Prettier.' \
  '<work-log>' '<!-- DO NOT EDIT -->' '- Keep `scripts/test.sh` as it is.' '- Never format docs/setup.md.' '</work-log>' \
  '- After the block: tools/test.sh, again.')" "$(cat "$P/CLAUDE.md")"
is "the DO NOT EDIT block is unchanged, byte for byte" "$before" "$(block)"
ok "the repair reaches Claude with the file, the line and its new text" has "$OUT" 'CLAUDE.md line 2 now reads: - Run the tests with `tools/test.sh`.'
ok "the line after the block too" has "$OUT" 'CLAUDE.md line 12 now reads: - After the block: tools/test.sh, again.'
ok "the one tracked file of the same name is a clear new home" has "$OUT" 'CLAUDE.md line 4 now reads: - Notes are in misc/a.txt.'
ok "Claude hears that the copy loaded earlier is out of date" has "$OUT" 'is out of date'
ok "the old path never reaches Claude" lacks "$OUT" 'scripts/test.sh'
ok "nor the old name of the other file" lacks "$OUT" 'notes/a.txt'
ok "a gone path with no new home is reported to Claude" has "$OUT" 'CLAUDE.md line 3 names docs/setup.md'
ok "with the line to write when it is obsolete" has "$OUT" 'Ended: CLAUDE.md:3 | why:'
ok "a path that never existed is not reported" lacks "$OUT" 'src/example.ts'
ok "nothing inside the block is reported" lacks "$OUT" 'line 9'
ok "nor line 10" lacks "$OUT" 'line 10'
ok "Claude is asked to tell the user" has "$OUT" 'Tell the user'
stop 'Done.'
is "reported at session start: the turn ends" 0 "$RC"
stop 'Ended: CLAUDE.md:3 | why: the setup page is gone'
ok "Ended: CLAUDE.md:3 deletes that line" lacks "$(cat "$P/CLAUDE.md")" 'Read docs/setup.md'
ok "the receipt says which line went" has "$OUT" 'removed CLAUDE.md line 3'
is "the block is unchanged after Ended:" "$before" "$(block)"
stop 'Ended: \"Keep `scripts/test.sh` as it is\" | why: x'
is "Ended: for a line inside the block keeps Claude going" 2 "$RC"
ok "and names the file and line" has "$ERR" 'CLAUDE.md line 8 is in a block marked DO NOT EDIT'
is "the block is unchanged" "$before" "$(block)"
stop 'Ended: \"format code with PRETTIER\" | why: biome now'
ok "Ended: with words quoted from a line, any letter case, deletes it" lacks "$(cat "$P/CLAUDE.md")" 'Prettier'
is "the block is unchanged" "$before" "$(block)"
stop 'Ended: \"tools/test.sh\" | why: x'
is "words that match two lines keep Claude going" 2 "$RC"
ok "and name both" has "$ERR" 'CLAUDE.md:2, CLAUDE.md:10'
stop 'Ended: \"no line says this\" | why: x'
is "words that match no line keep Claude going" 2 "$RC"
ok "and say so" has "$ERR" 'found no line'
put .claude/rules/style.md '# Style' '- Use tabs in Makefiles.'
stop 'Ended: `.claude/rules/style.md:2` | why: no Makefiles left'
is "Ended: file:line works in a rules file" "# Style" "$(cat "$R/style.md")"
is "the block is unchanged after every writer" "$before" "$(block)"

# A path that goes during a session: at turn end Claude is kept going once, and not again that session.
project lost
put docs/a.md 'a'
put CLAUDE.md '- Read docs/a.md first.'
commit first
start
g rm -q docs/a.md
commit "drop docs/a.md"
stop 'Done.'
is "a gone path keeps Claude going at turn end" 2 "$RC"
ok "naming the file, line and path" has "$ERR" 'CLAUDE.md line 1 names docs/a.md'
stop 'Done.'
is "once per session" 0 "$RC"
start other
ok "a new session hears it again" has "$OUT" 'CLAUDE.md line 1 names docs/a.md'

# Our own lessons: the globs of applies and stop follow a moved folder; an until operand is never repaired.
project ours
put scripts/test.sh 'x'
put docs/v2.md 'v2'
put docs/old.md 'old'
commit first
g mv docs/v2.md docs/v3.md
commit "v2 is v3"
start
stop 'Noted: Keep shell scripts POSIX | why: CI runs dash | applies: path scripts/** | stop: check path scripts/**\nNoted: Ship when the v2 docs are back | why: a b c | until: file-exists docs/v2.md\nNoted: Keep the old docs short | why: a b c | until: file-gone docs/old.md'
g mv scripts tools
commit "scripts are tools"
g mv docs/old.md docs/older.md
commit "old is older"
stop 'Done.'
ok "applies and stop follow the folder, under the same id" has "$(lessons)" '- [L1] Keep shell scripts POSIX | why: CI runs dash | from: the user, '"$today"' | applies: path tools/** | until: not set | stop: check path tools/**'
ok "the lesson moves to the file for its new folder" grep -q '^  - "tools/\*\*"$' "$R/once-tools.md"
ok "the old path file is gone" test ! -e "$R/once-scripts.md"
ok "the receipt says what changed" has "$OUT" 'L1: scripts is now tools'
ok "an until: file-exists operand whose path moved is not repaired" has "$(untils)" 'L2 file-exists docs/v2.md'
ok "nor reported as stale" lacks "$OUT$ERR" 'docs/v2.md'
is "and Claude is not kept going for it" 0 "$RC"
ok "file-gone ends the lesson through the sweep, not a repair" lacks "$(untils)" 'L3 '
ok "with its operand as it was" has "$OUT" 'L3 ended: docs/old.md is gone'
prompt 'Go on.'
ok "at the next prompt, Claude gets the lesson's new text" has "$OUT" 'L1 now reads: - [L1] Keep shell scripts POSIX | why: CI runs dash | from: the user, '"$today"' | applies: path tools/** | until: not set | stop: check path tools/**'
ok "and hears that what it saw earlier is out of date" has "$OUT" 'out of date'
ok "the old glob does not reach Claude" lacks "$OUT" 'scripts/**'

# .worklog/ is never used: not as a new home, and a path inside it is never looked up.
project worklog
put .worklog/2026-01-01-a.md 'x'
put .worklog/guide.md 'g'
put docs/guide.md 'g'
put CLAUDE.md '- Read docs/guide.md first.' '- An old entry: `.worklog/2026-01-01-a.md`.'
commit first
g rm -q docs/guide.md .worklog/2026-01-01-a.md
commit "drop the guide and an entry"
start
ok "the only same-named file is in .worklog/: no repair" has "$(cat "$P/CLAUDE.md")" 'docs/guide.md'
ok "it is reported as gone" has "$OUT" 'CLAUDE.md line 1 names docs/guide.md'
ok "a path in .worklog/ is never reported" lacks "$OUT" '.worklog'

# Without git nothing is repaired; a file kept by a link is written through it, with no newline added at its end.
project plain nogit
put scripts/test.sh 'x'
put CLAUDE.md '- Run `scripts/old.sh`.'
start
is "without git, CLAUDE.md is left alone" '- Run `scripts/old.sh`.' "$(cat "$P/CLAUDE.md")"
project link
printf '# A\n- Run `scripts/test.sh`.' >"$P/AGENTS.md"
ln -s AGENTS.md "$P/CLAUDE.md"
put scripts/test.sh 'x'
commit first
move scripts/test.sh tools/test.sh
commit move
start
ok "CLAUDE.md is still a link" test -h "$P/CLAUDE.md"
printf '# A\n- Run `tools/test.sh`.' >"$T/want"
ok "the file it points at is repaired, with no newline added" cmp -s "$T/want" "$P/AGENTS.md"

# DO NOT EDIT blocks of other shapes: two markers, and a marker with no end, which holds to the end of the file.
project blocks
put scripts/test.sh 'x'
put CLAUDE.md '# A' '- Run scripts/test.sh.' '<!-- DO NOT EDIT -->' '- scripts/test.sh stays.' '<!-- DO NOT EDIT -->' \
  '- Between blocks: scripts/test.sh.' '<!-- DO NOT EDIT: written by a tool -->' '- scripts/test.sh in the tail.'
commit first
move scripts/test.sh tools/test.sh
commit move
start
is "lines outside the blocks are repaired, lines inside are not" "$(printf '%s\n' '# A' '- Run tools/test.sh.' \
  '<!-- DO NOT EDIT -->' '- scripts/test.sh stays.' '<!-- DO NOT EDIT -->' '- Between blocks: tools/test.sh.' \
  '<!-- DO NOT EDIT: written by a tool -->' '- scripts/test.sh in the tail.')" "$(cat "$P/CLAUDE.md")"


# Never write through a link that leads outside the project: a CLAUDE.md that links to a team file elsewhere is left
# alone, and the file it points at is not changed.
project linkout
mkdir -p "$T/shared"
printf '# Team\n- Run `scripts/test.sh`.\n' >"$T/shared/team.md"
cp "$T/shared/team.md" "$T/team.before"
ln -s "$T/shared/team.md" "$P/CLAUDE.md"
put scripts/test.sh 'x'
commit first
move scripts/test.sh tools/test.sh
commit move
start
ok "a CLAUDE.md that links outside the project stays a link" test -h "$P/CLAUDE.md"
ok "and the file outside is not changed" cmp -s "$T/team.before" "$T/shared/team.md"
# A .claude/rules folder that links outside: once is off, and writes nothing there.
project rulesout
mkdir -p "$T/shared-rules" "$P/.claude"
ln -s "$T/shared-rules" "$P/.claude/rules"
start
ok "a .claude/rules folder that links outside: once says it is off" has "$OUT" "leads outside the project"
stop 'Done.\n\nNoted: Keep the api small | why: the team reviews every endpoint | applies: everywhere'
is "and nothing is written in the folder outside" "" "$(ls -A "$T/shared-rules")"

# A lesson file is deleted only when nothing but the plugin's own lines is left in it. An existing once.md with lines
# a person wrote keeps them, and its DO NOT EDIT block, when its last lesson ends.
project human
put .claude/rules/once.md '# Team notes' '' 'Ask Priya before touching billing.' '<!-- DO NOT EDIT -->' \
  'Release on Tuesdays only.' '<!-- DO NOT EDIT -->' '' \
  '- [L1] Use pnpm for builds | why: the monorepo needs workspaces | from: the user, 2026-12-01 | applies: everywhere | until: not set'
start
stop 'Ended: L1 | why: the team moved to bun'
is "the lines a person wrote and the block stay; the lesson goes" "$(printf '%s\n' '# Team notes' '' \
  'Ask Priya before touching billing.' '<!-- DO NOT EDIT -->' 'Release on Tuesdays only.' '<!-- DO NOT EDIT -->' '')" \
  "$(cat "$R/once.md" 2>/dev/null)"
project ownonly
start
stop 'Done.\n\nNoted: Use pnpm for builds | why: the monorepo needs workspaces | applies: everywhere'
ok "a file of the plugin's own lines is written" test -f "$R/once.md"
stop 'Ended: L1 | why: the team moved to bun'
ok "and deleted when its last lesson ends" test ! -e "$R/once.md"
stop 'Done.\n\nNoted: Format api code with dprint | why: the api team chose it | applies: path api/**'
ok "the same for a path file with its frontmatter" test -f "$R/once-api.md"
stop 'Ended: L2 | why: the api team went back'
ok "deleted when its last lesson ends" test ! -e "$R/once-api.md"

# A rewrite never copies the old text anywhere first: a cp on PATH that records its calls sees none, and the file
# keeps its mode.
project nocopy
put scripts/test.sh 'x'
put CLAUDE.md '- Run `scripts/test.sh`.'
chmod 640 "$P/CLAUDE.md"
commit first
move scripts/test.sh tools/test.sh
commit move
mkdir -p "$T/stub"
printf '#!/bin/sh\necho "cp $*" >>"%s"\nexit 1\n' "$T/cp.calls" >"$T/stub/cp"
chmod +x "$T/stub/cp"
_path=$PATH
PATH=$T/stub:$PATH
start
PATH=$_path
is "the rewrite went through" '- Run `tools/test.sh`.' "$(cat "$P/CLAUDE.md")"
is "the file keeps its mode" -rw-r----- "$(ls -l "$P/CLAUDE.md" | cut -c1-10)"
ok "and cp was never run" test ! -s "$T/cp.calls"

finish
