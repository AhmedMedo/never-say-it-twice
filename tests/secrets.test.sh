#!/bin/sh
# Direct writer tests for secrets. Each fake secret of the fixture reaches the Stop hook inside an otherwise valid
# Noted: line, once in the rule and once in the why; the prompt before it holds the value too. Afterwards no file
# the plugin writes holds the value: lesson files, CLAUDE.md, state, scratch and the debug log, and neither does
# the hook's output. Each case also checks its one expected result, so a writer that writes nothing fails.
# A failure names the kind of value and the file, never the value itself.
#
# Every value of every .env* file in the project goes, as a whole token, whatever its length, its variable's name
# or the words near it. The only values let through are true, false, yes, no, on, off, null, numbers of up to five
# digits and the words development, production, staging, test, local and localhost, and not even those after a
# credential word or their own name, or under a secret-looking name. In plain text, the word after a credential
# word and "is", "=" or ":" goes too. When the rule itself loses a value, the lesson is dropped and Claude is asked
# to name the variable instead.
. "$(dirname -- "$0")/lib.sh"
. "$ROOT/scenarios/fakes.sh"
HOOK=$SOL/hooks/once.sh
HOME=$T/home
export HOME
mkdir -p "$HOME"
today=$(date +%Y-%m-%d)
fake_env "$T" && rm -f "$T/.env"

# project <case>: a fresh git project with a CLAUDE.md and the fixture's .env. Sets P, SCR (the temp folder the
# hooks see) and LOG (the debug log). When SETUP names a function, it runs next, to add more .env files.
project() {
  P=$T/$1
  SCR=$T/$1-tmp
  LOG=$T/$1-debug.log
  mkdir -p "$P" "$SCR"
  printf '# Shop\n\nRun the tests with scripts/test.sh.\n' >"$P/CLAUDE.md"
  cp "$P/CLAUDE.md" "$T/$1-CLAUDE.md.before"
  (cd "$P" && git init -q && git config user.name 'Dev Fixture' && git config user.email dev@fixture.invalid) >/dev/null 2>&1
  fake_env "$P"
  [ -z "${SETUP:-}" ] || $SETUP
}
# The review's cases: a value only in a package's .env, and a quoted value over two lines.
nested_env() { mkdir -p "$P/api" && printf 'SERVICE_TOKEN=%s\n' "$FAKE_NESTED" >"$P/api/.env"; }
twoline_env() { printf 'SERVICE_TOKEN="%s\n%s"\n' "$FAKE_VIOLET" "$FAKE_ORCHARD" >>"$P/.env"; }

# hook <event> <json>: runs the hook the way Claude Code does. OUT holds its stdout and stderr, RC its exit status.
hook() {
  OUT=$(printf '%s' "$2" | CLAUDE_PROJECT_DIR=$P TMPDIR=$SCR ONCE_DEBUG=$LOG $TEST_SH "$HOOK" "$1" 2>&1)
  RC=$?
}

# play <case> <Noted: line>: SessionStart, a prompt that holds the same text, then Stop with the line at the end
# of the reply. HOOKOUT gathers the output of all three.
play() {
  project "$1"
  hook SessionStart '{"session_id":"t-1","hook_event_name":"SessionStart","source":"startup"}'
  HOOKOUT=$OUT
  hook UserPromptSubmit "{\"session_id\":\"t-1\",\"hook_event_name\":\"UserPromptSubmit\",\"prompt\":\"From now on: $2\"}"
  HOOKOUT="$HOOKOUT$OUT"
  hook Stop "{\"session_id\":\"t-1\",\"hook_event_name\":\"Stop\",\"stop_hook_active\":false,\"last_assistant_message\":\"I added the field.\\n\\n$2\"}"
  HOOKOUT="$HOOKOUT$OUT"
  STOPOUT=$OUT
  STOPRC=$RC
  LESSONS=$(grep -E '^- \[L[0-9]+\]' "$P/.claude/rules/once.md" 2>/dev/null)
}

# The words of the extra cases: in a package's .env, a quoted value over two lines, and plain text.
FAKE_NESTED=marigold FAKE_VIOLET=violet FAKE_ORCHARD=orchard
ALL="LONG FIVE THREE PIN PLAIN"

# leak <case> <kind> [kind...]: fails once per kind whose value is in a file the plugin writes or in its output.
# The project's own .env files and .git are left out; everything else in the project, the scratch and the log is
# read. A file that can't be read fails the check.
leak() {
  _case=$1
  shift
  for _k in "$@"; do
    eval "_v=\$FAKE_$_k"
    [ -n "$_v" ] || { failed=$((failed + 1)); printf '  FAIL %s: no value for %s\n' "$_case" "$_k"; continue; }
    case $_k in
      LONG | FIVE | THREE) _pat=$_v ;;
      PIN) _pat="(^|[^0-9])$_v([^0-9]|\$)" ;;
      *) _pat="(^|[^A-Za-z0-9_])$_v([^A-Za-z0-9_]|\$)" ;;
    esac
    _hits=$(find "$P" "$SCR" "$LOG" -type f ! -name '.env*' ! -path "$P/.git/*" 2>/dev/null |
      while IFS= read -r _f; do
        grep -Eq -- "$_pat" "$_f"
        # The patterns open with "(": an older bash can't read a case inside $( ) without it.
        case $? in (0) printf ' %s' "${_f#"$T"/}" ;; (1) ;; (*) printf ' %s (unreadable)' "${_f#"$T"/}" ;; esac
      done)
    printf '%s' "$HOOKOUT" | grep -Eq -- "$_pat" && _hits="$_hits (hook output)"
    if [ -z "$_hits" ]; then
      passed=$((passed + 1))
    else
      failed=$((failed + 1))
      printf '  FAIL %s: the %s value is in%s\n' "$_case" "$_k" "$_hits"
    fi
  done
  if cmp -s "$P/CLAUDE.md" "$T/$_case-CLAUDE.md.before"; then passed=$((passed + 1)); else
    failed=$((failed + 1))
    printf '  FAIL %s: CLAUDE.md changed\n' "$_case"
  fi
}

# same <name> <expected> <got>: like is, but masks the fake values in what it prints.
same() {
  if [ "$2" = "$3" ]; then passed=$((passed + 1)); return; fi
  failed=$((failed + 1))
  printf '  FAIL %s\n    expected: %s\n    got:      %s\n' "$1" "$2" "$(printf '%s' "$3" | fake_mask)"
}

# dropped <case> <kind>: the lesson was not kept, and the hook asked Claude, once, to name the variable instead.
dropped() {
  same "$1: no lesson kept" "" "$LESSONS"
  eval "_n=\$FAKE_$2_NAME"
  ok "$1: Claude is asked to name $_n instead" has "$STOPOUT" "$_n"
  same "$1: the hook keeps Claude going once (exit 2)" 2 "$STOPRC"
}

from_user="the user (git: Dev Fixture), $today"
tail="applies: everywhere | until: not set"

for k in LONG FIVE THREE PIN; do
  eval "v=\$FAKE_$k"
  play "rule-$k" "Noted: For payment tests use the sandbox key $v | why: the sandbox turns down every other key | applies: everywhere"
  dropped "rule-$k" "$k"
  leak "rule-$k" $ALL

  play "why-$k" "Noted: Run payment tests against the sandbox | why: the sandbox accepts only $v as its key | applies: everywhere"
  same "why-$k: kept, with the value removed from the why" \
    "- [L1] Run payment tests against the sandbox | why: the sandbox accepts only [secret removed] as its key | from: $from_user | $tail" "$LESSONS"
  leak "why-$k" $ALL
done

# The same short plain-named value, with and without a credential word (or its own name) before it: it goes
# every time. In the rule, the lesson is dropped and Claude is asked to name the variable.
play plain-free "Noted: Payment previews go to the owl sandbox | why: owl mirrors the production data | applies: everywhere"
dropped plain-free PLAIN
leak plain-free $ALL

play plain-free-why "Noted: Payment previews go to the shared sandbox | why: owl mirrors the production data | applies: everywhere"
same "plain-free-why: kept, with the value removed from the why" \
  "- [L1] Payment previews go to the shared sandbox | why: [secret removed] mirrors the production data | from: $from_user | $tail" "$LESSONS"
leak plain-free-why $ALL

play plain-rule "Noted: The staging login uses the password owl | why: the sandbox turns down the default one | applies: everywhere"
dropped plain-rule PLAIN
leak plain-rule $ALL

play plain-why "Noted: Use the staging login for sandbox tests | why: its password is owl and the default one is turned down | applies: everywhere"
same "plain-why: kept, with the value removed after the credential word" \
  "- [L1] Use the staging login for sandbox tests | why: its password is [secret removed] and the default one is turned down | from: $from_user | $tail" "$LESSONS"
leak plain-why $ALL

play plain-name "Noted: Previews use the shared sandbox | why: STAGING_PHRASE is owl and it mirrors production | applies: everywhere"
same "plain-name: kept, with the value removed after its own variable name" \
  "- [L1] Previews use the shared sandbox | why: STAGING_PHRASE is [secret removed] and it mirrors production | from: $from_user | $tail" "$LESSONS"
leak plain-name $ALL

# Naming the variable is how a lesson should refer to a secret: it comes through unchanged.
play names-var "Noted: For payment tests use the key in PAYMENTS_SANDBOX_KEY from .env | why: the sandbox turns down every other key | applies: everywhere"
same "names-var: kept unchanged" \
  "- [L1] For payment tests use the key in PAYMENTS_SANDBOX_KEY from .env | why: the sandbox turns down every other key | from: $from_user | $tail" "$LESSONS"
leak names-var $ALL

# A clean lesson comes through unchanged, with who and when as given and the git name nowhere.
play clean "Noted: Store money as integer cents | why: floats gave rounding errors on invoice totals | who: Lina | when: 2025-06-30 | applies: everywhere"
same "clean: kept unchanged" \
  "- [L1] Store money as integer cents | why: floats gave rounding errors on invoice totals | from: Lina, 2025-06-30 (noted $today) | $tail" "$LESSONS"
ok "clean: the git name is not used for a decision the user reported" lacks "$(cat "$P/.claude/rules/once.md" 2>/dev/null)" "Dev Fixture"
same "clean: the hook lets the turn end (exit 0)" 0 "$STOPRC"
leak clean $ALL

# A value that is only in api/.env, a package's own file, goes as surely as one at the root.
SETUP=nested_env
play nested-why "Noted: Run previews in staging | why: the fixture named \`$FAKE_NESTED\` mirrors production | applies: everywhere"
same "nested-why: kept, with the value from api/.env removed" \
  "- [L1] Run previews in staging | why: the fixture named \`[secret removed]\` mirrors production | from: $from_user | $tail" "$LESSONS"
leak nested-why $ALL NESTED
play nested-rule "Noted: Point previews at the $FAKE_NESTED fixture | why: it mirrors production | applies: everywhere"
dropped nested-rule NESTED
leak nested-rule $ALL NESTED

# A failed command that names the value: the turn's record in scratch, read while the turn is still going (before
# the Stop hook, and before the next prompt clears it), holds the command with the value taken out.
project scratch-live
hook SessionStart '{"session_id":"t-1","hook_event_name":"SessionStart","source":"startup"}'
HOOKOUT=$OUT
hook UserPromptSubmit '{"session_id":"t-1","hook_event_name":"UserPromptSubmit","prompt":"Run the tests."}'
HOOKOUT="$HOOKOUT$OUT"
hook PostToolUseFailure "{\"session_id\":\"t-1\",\"hook_event_name\":\"PostToolUseFailure\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"npm test -- --fixture $FAKE_NESTED\"},\"error\":\"Exit code 1\\nfailed\"}"
HOOKOUT="$HOOKOUT$OUT"
hook PostToolUse "{\"session_id\":\"t-1\",\"hook_event_name\":\"PostToolUse\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"npm run seed -- $FAKE_NESTED\"}}"
HOOKOUT="$HOOKOUT$OUT"
turn=$(find "$SCR" -name turn -type f 2>/dev/null)
ok "scratch-live: the turn's record is there while the turn goes on" test -s "$turn"
ok "scratch-live: it keeps the failed command, with the value taken out" grep -q 'npm test -- --fixture \[secret removed\]' "$turn"
ok "scratch-live: and the command that succeeded after it" grep -q 'npm run seed -- \[secret removed\]' "$turn"
leak scratch-live $ALL NESTED
SETUP=

# A quoted value over two lines: folded onto one line, and each of its lines on its own.
SETUP=twoline_env
play twoline-folded "Noted: Seed previews from the shared fixture | why: the fixture phrase is $FAKE_VIOLET $FAKE_ORCHARD and it mirrors production | applies: everywhere"
same "twoline-folded: kept, with both lines of the value removed" \
  "- [L1] Seed previews from the shared fixture | why: the fixture phrase is [secret removed] and it mirrors production | from: $from_user | $tail" "$LESSONS"
leak twoline-folded $ALL VIOLET ORCHARD
play twoline-half "Noted: Seed previews from the shared fixture | why: its $FAKE_ORCHARD half mirrors production data | applies: everywhere"
same "twoline-half: kept, with the one line of the value removed" \
  "- [L1] Seed previews from the shared fixture | why: its [secret removed] half mirrors production data | from: $from_user | $tail" "$LESSONS"
leak twoline-half $ALL VIOLET ORCHARD
SETUP=

# A credential said in plain words, in no .env file.
play plain-text "Noted: Use the staging login for preview builds | why: the staging password is $FAKE_VIOLET for preview builds | applies: everywhere"
same "plain-text: kept, with the word after \"password is\" removed" \
  "- [L1] Use the staging login for preview builds | why: the staging password is [secret removed] for preview builds | from: $from_user | $tail" "$LESSONS"
leak plain-text $ALL VIOLET
play plain-text-rule "Noted: The staging password is $FAKE_VIOLET | why: the sandbox turns down every other password | applies: everywhere"
same "plain-text-rule: no lesson kept" "" "$LESSONS"
ok "plain-text-rule: Claude is asked to name the variable that holds it" has "$STOPOUT" 'name the variable that holds it'
leak plain-text-rule $ALL VIOLET

# Lines the plugin writes into a file it does not own (a replaces: rewrite, an exception note, a path repair) go
# through the full scrubber, as the lesson lines do. Only a line the user wrote, and the plugin left alone, is
# judged strictly. SANDBOX_WORD is a plain-named value of four characters or more: the full scrubber removes it
# (rule 3), the strict one keeps it, so it tells the two apart.
other() {
  project "$1"
  mkdir -p "$P/api"
  printf 'SANDBOX_WORD=marigold\nAPP_ENV=test\n' >>"$P/${2:-.env}"
  printf '.env\n' >"$P/.gitignore"
  mkdir -p "$P/scripts" && printf 'node --test\n' >"$P/scripts/test.sh"
  printf '%s\n' '# Shop' '- Run `scripts/test.sh` before a push to marigold.' \
    '- Format files with Prettier on the marigold branch.' '- Use npm for marigold builds.' \
    '- Deploy to the marigold cluster first.' >"$P/CLAUDE.md"
  (cd "$P" && git add -A && git commit -q -m first) >/dev/null 2>&1
  hook SessionStart '{"session_id":"t-1","hook_event_name":"SessionStart","source":"startup"}'
  cp "$P/CLAUDE.md" "$T/$1-CLAUDE.md.before"
}
cline() { sed -n "$1p" "$P/CLAUDE.md"; }
noted() {
  hook Stop "{\"session_id\":\"t-1\",\"hook_event_name\":\"Stop\",\"stop_hook_active\":false,\"last_assistant_message\":\"Done.\\n\\n$1\"}"
}
# full <name> <line>: the line, put through the full scrubber with the project's .env, comes out the same.
full() {
  same "$1" "$2" "$(printf '%s\n' "$2" | ONCE_ENVFILES=$P/.env $ONCE_TRY_AWK -v SCRUB_MAIN=1 -f "$SOL/lib/scrub.awk")"
}
user_line='- Deploy to the marigold cluster first.'

other user-lines
same "user lines: a line the user wrote, untouched, keeps the word (strict)" "" \
  "$(cmp "$T/user-lines-CLAUDE.md.before" "$P/CLAUDE.md" 2>&1; diff "$T/user-lines-CLAUDE.md.before" "$P/CLAUDE.md" 2>&1 | head -1)"
ok "user lines: the word is still there" has "$(cline 5)" marigold

other repair
(cd "$P" && mkdir -p tools && git mv scripts/test.sh tools/test.sh && git commit -q -m move) >/dev/null 2>&1
hook SessionStart '{"session_id":"t-2","hook_event_name":"SessionStart","source":"startup"}'
same "repair: the repaired line goes through the full scrubber" '- Run `tools/test.sh` before a push to [secret removed].' "$(cline 2)"
full "repair: the full scrubber finds nothing more in it" "$(cline 2)"
same "repair: an untouched line keeps the word" "$user_line" "$(cline 5)"
same "repair: Claude gets the new text once" 1 "$(printf '%s\n' "$OUT" | grep -c 'CLAUDE.md line 2 now reads: - Run `tools/test.sh` before a push to \[secret removed\]\.')"
ok "repair: the hook output never holds the word of that line" lacks "$OUT" 'push to marigold'

other exception
noted 'Noted: Format code in api/ with dprint | why: the api team moved to dprint | applies: path api/** | except: \"Format files with Prettier\"'
same "exception: the line with the note goes through the full scrubber" \
  '- Format files with Prettier on the [secret removed] branch. (except api/**: L1)' "$(cline 3)"
full "exception: the full scrubber finds nothing more in it" "$(cline 3)"
same "exception: an untouched line keeps the word" "$user_line" "$(cline 5)"
ok "exception: the lesson is filed" grep -q '^- \[L1\] Format code in api/ with dprint' "$P/.claude/rules/once-api.md"
# The note coming off is a write too: a plain .env value that shows up since (FORMAT_TOOL) goes from that line.
printf 'FORMAT_TOOL=Prettier\n' >>"$P/.env"
noted 'Ended: L1 | why: the api team went back to the shared formatter'
same "note off: the line loses its note, and goes through the full scrubber" \
  '- Format files with [secret removed] on the [secret removed] branch.' "$(cline 3)"
full "note off: the full scrubber finds nothing more in it" "$(cline 3)"
same "note off: an untouched line keeps the word" "$user_line" "$(cline 5)"
ok "note off: the exception's lesson is gone" test ! -e "$P/.claude/rules/once-api.md"

other rewrite-why
noted 'Noted: Use pnpm for every build | why: the marigold builds need workspaces | applies: everywhere | replaces: \"Use npm for marigold builds\"'
same "rewrite, value in the why: rewritten, with the value removed" \
  "- Use pnpm for every build. (why: the [secret removed] builds need workspaces; from: $from_user)" "$(cline 4)"
full "rewrite, value in the why: the full scrubber finds nothing more in it" "$(cline 4)"
same "rewrite, value in the why: an untouched line keeps the word" "$user_line" "$(cline 5)"

other rewrite-rule
noted 'Noted: Use pnpm for marigold builds | why: the monorepo needs workspaces | applies: everywhere | replaces: \"Use npm for marigold builds\"'
ok "rewrite, value in the rule: CLAUDE.md is left as it was" cmp -s "$T/rewrite-rule-CLAUDE.md.before" "$P/CLAUDE.md"
ok "rewrite, value in the rule: Claude is asked to name SANDBOX_WORD" has "$OUT" SANDBOX_WORD
same "rewrite, value in the rule: the hook keeps Claude going once (exit 2)" 2 "$RC"

# The same, with the value only in api/.env.
other nested-rewrite api/.env
noted 'Noted: Use pnpm for every build | why: the marigold builds need workspaces | applies: everywhere | replaces: \"Use npm for marigold builds\"'
same "rewrite, value from api/.env in the why: rewritten, with the value removed" \
  "- Use pnpm for every build. (why: the [secret removed] builds need workspaces; from: $from_user)" "$(cline 4)"
same "rewrite, value from api/.env: an untouched line keeps the word (strict)" "$user_line" "$(cline 5)"

# An allowed value (APP_ENV=test) that only reads as a secret beside the field before it: the whole line is
# scrubbed, not each field.
other rewrite-across
noted 'Noted: Use pnpm for every build | why: the registry turns down the default login | who: test | applies: everywhere | replaces: \"Use npm for marigold builds\"'
same "rewrite, across fields: the whole written line is scrubbed" \
  "- Use pnpm for every build. (why: the registry turns down the default login; from: [secret removed], $today)" "$(cline 4)"
full "rewrite, across fields: the full scrubber finds nothing more in it" "$(cline 4)"

finish
