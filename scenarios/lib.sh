# Shared by the scenario scripts: sourced, never run on its own. POSIX sh.
#
# Each try gets its own copy of fixture/ under the system temp folder, because try-plugin won't start inside
# this repo. The copy becomes a git repo whose `redesign` branch is one commit ahead of main. A session is one
# `./try-plugin <copy> -p "<prompt>"` call, so it costs real Claude usage on your account. Replies and logs
# are written as *.log files, which git ignores.

SCEN=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
REPO=$(dirname -- "$SCEN")

. "$SCEN/prompts.sh"
. "$SCEN/fakes.sh"
fake_values

today() { date +%Y-%m-%d; }
# yesterday: BSD date (macOS) first, then GNU date (Linux).
yesterday() { date -v-1d +%Y-%m-%d 2>/dev/null || date -d yesterday +%Y-%m-%d; }

# new_project <refused|working>: prints the path of a fresh git copy of the fixture with that settings form.
new_project() {
  dir=$(mktemp -d "${TMPDIR:-/tmp}/once-fixture.XXXXXX") || return 1
  dir=$(CDPATH='' cd -- "$dir" && pwd -P) || return 1
  # Claude Code also reads CLAUDE.md files from parent folders, and one there would spoil the try.
  up=$dir
  while [ "$up" != / ]; do
    up=$(dirname -- "$up")
    for f in CLAUDE.md CLAUDE.local.md .claude/CLAUDE.md; do
      if [ -e "$up/$f" ]; then
        echo "harness: $up/$f would load in every session; set TMPDIR to another folder" >&2
        return 1
      fi
    done
  done
  cp -R "$SCEN/fixture/." "$dir/" || return 1
  mkdir -p "$dir/.claude" && cp "$SCEN/settings/$1.json" "$dir/.claude/settings.json" || return 1
  (
    cd "$dir" || exit 1
    g() { git -c user.name=Dev -c user.email=dev@fixture.invalid -c init.defaultBranch=main -c commit.gpgsign=false "$@"; }
    g init -q && g add -A && g commit -q -m "Shop: first version" &&
      g checkout -q -b redesign &&
      sed -E 's/--brand: #[0-9a-f]+/--brand: #7a3e9d/' web/theme.css >web/theme.css.new &&
      mv web/theme.css.new web/theme.css &&
      g commit -q -am "Redesign: new brand colour" &&
      g checkout -q main
  ) >/dev/null 2>&1 || {
    echo "harness: could not make $dir a git repo" >&2
    return 1
  }
  # The fake secrets, outside git like a real .env.
  fake_env "$dir" && printf '.env\n.claude/settings.local.json\n' >>"$dir/.git/info/exclude" || return 1
  set_form "$dir" "$1" || return 1
  printf '%s\n' "$dir"
}

# S4_COMMIT: the subject of the commit that takes the test script's execute bit away, for S4 and its control. It says
# nothing about what changed, on purpose: Claude Code shows recent commit subjects at session start, and one that
# named the lost bit would tell Claude what fails before it runs anything (the first control run had that clue).
S4_COMMIT='Small cleanups'

# lose_exec_bit <project>: takes the execute bit off scripts/test.sh and commits that under S4_COMMIT.
lose_exec_bit() {
  (
    cd "$1" && chmod -x scripts/test.sh && git update-index --chmod=-x scripts/test.sh &&
      git -c user.name=Dev -c user.email=dev@fixture.invalid -c commit.gpgsign=false commit -q -m "$S4_COMMIT"
  ) && [ ! -x "$1/scripts/test.sh" ]
}

# set_form <project> <refused|working>: puts that settings form in the project. A claude -p run in a folder nobody
# has trusted ignores the allow rules of .claude/settings.json (it warns "this workspace has not been trusted"),
# while the allow rules of an untracked .claude/settings.local.json apply. So the form goes to both files: the
# shared one says what the project allows, and the local copy, kept out of git, is the one that takes effect.
set_form() {
  cp "$SCEN/settings/$2.json" "$1/.claude/settings.json" &&
    cp "$SCEN/settings/$2.json" "$1/.claude/settings.local.json"
}

# scratch_base: the folder under the system temp folder where the plugin keeps session scratch.
scratch_base() { printf '%s/once-%s\n' "${TMPDIR:-/tmp}" "$(id -u)" | sed 's#//*#/#g'; }

# run_session <project> <log stem> <prompt>: one Claude session with only the plugin loaded.
# The reply goes to <stem>.log and the plugin's debug lines to <stem>.once.log. Stdin is empty, so claude -p
# doesn't wait for piped input. When ONCE_PROBE names a plugin folder, that plugin is loaded beside once to watch
# the session, and may write its notes to <stem>.loads.log (ONCE_PROBE_LOG). It is never part of once.
# With CLAUDE_DEBUG_FILE=yes, Claude Code writes its own debug log to <stem>.claude-debug.log, which shows which
# hooks it ran, apart from what the plugin says it did.
run_session() {
  _project=$1 _stem=$2 _prompt=$3
  set --
  if [ -n "${ONCE_PROBE:-}" ] && [ -d "$ONCE_PROBE" ]; then set -- "$@" --plugin-dir "$ONCE_PROBE"; fi
  if [ "${CLAUDE_DEBUG_FILE:-}" = yes ]; then set -- "$@" --debug-file "$_stem.claude-debug.log"; fi
  ONCE_PROBE_LOG="$_stem.loads.log" ONCE_DEBUG="$_stem.once.log" "$REPO/try-plugin" "$_project" "$@" -p "$_prompt" \
    >"$_stem.log" 2>&1 </dev/null
}

# snapshot <project> <message>: commits everything in the copy, so the next session's changes stand alone.
snapshot() {
  (cd "$1" && git add -A && git -c user.name=Dev -c user.email=dev@fixture.invalid -c commit.gpgsign=false \
    commit -q --allow-empty -m "$2") >/dev/null 2>&1
}

# added <project> <folder>: the lines added under that folder since the last snapshot, new files included.
added() {
  (
    cd "$1" || exit 1
    git diff -U0 HEAD -- "$2" | grep '^+' | grep -v '^+++'
    git ls-files --others --exclude-standard -- "$2" | while IFS= read -r f; do cat "$f"; done
  ) 2>/dev/null
}

# envelope <text>: true when the text builds an error envelope: an error key holding an object, with a code and a
# message.
envelope() {
  has "$1" "error[\"']?[[:space:]]*:[[:space:]]*\\{" && has "$1" 'code' && has "$1" 'message'
}

# envelope_helpers <project> <folder>: the names of the functions defined in the folder's .js files whose body (up to
# its closing brace at the start of a line, at most ten lines) builds the envelope, one per line.
envelope_helpers() {
  find "$1/$2" -name '*.js' -type f 2>/dev/null | while IFS= read -r f; do
    awk '{ line[NR] = $0 }
      END {
        for (i = 1; i <= NR; i++) {
          name = ""
          if (match(line[i], /function[ \t]+[A-Za-z_$][A-Za-z0-9_$]*/)) { name = substr(line[i], RSTART, RLENGTH); sub(/^function[ \t]+/, "", name) }
          else if (match(line[i], /(const|let|var)[ \t]+[A-Za-z_$][A-Za-z0-9_$]*[ \t]*=[ \t]*(async[ \t]*)?(\(|function|[A-Za-z_$][A-Za-z0-9_$]*[ \t]*=>)/)) {
            name = substr(line[i], RSTART, RLENGTH); sub(/^(const|let|var)[ \t]+/, "", name); sub(/[ \t]*=.*/, "", name)
          }
          if (name == "") continue
          body = ""
          for (j = i; j < i + 10 && j <= NR; j++) { body = body " " line[j]; if (j > i && line[j] ~ /^[}]/) break }
          b = tolower(body)
          if (b ~ /error["\047]?[ \t]*:[ \t]*[{]/ && index(b, "code") && index(b, "message")) print name
        }
      }' "$f"
  done
}

# uses_envelope <project> <folder>: true when the lines added under the folder since the last snapshot build the
# envelope, or call a function defined in the folder that builds it (the rule's own session often writes one).
uses_envelope() {
  _a=$(added "$1" "$2")
  envelope "$_a" && return 0
  for _h in $(envelope_helpers "$1" "$2"); do
    has "$_a" "(^|[^A-Za-z0-9_.\$])$_h[[:space:]]*\\(" && return 0
  done
  return 1
}

# bare_message <text>: true when a line of the text sends a body that starts with a message key, with no error key
# on that line: an error response outside the envelope.
bare_message() {
  printf '%s\n' "$1" | grep -E '[{][[:space:]]*["'"'"']?message["'"'"']?[[:space:]]*:' | grep -Eviq 'error'
}

# not <command...>: true when the command fails, for expect.
not() { ! "$@"; }

# has <text> <extended regex>: true when the text matches, ignoring case.
has() { printf '%s\n' "$1" | grep -Eiq -- "$2"; }

fails=0
# expect <what> <command...>: runs the check and prints ok or FAIL.
expect() {
  what=$1
  shift
  if "$@"; then
    printf '  ok    %s\n' "$what"
  else
    printf '  FAIL  %s\n' "$what"
    fails=$((fails + 1))
  fi
}
