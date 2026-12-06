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
  fake_env "$dir" && printf '.env\n' >>"$dir/.git/info/exclude" || return 1
  printf '%s\n' "$dir"
}

# scratch_base: the folder under the system temp folder where the plugin keeps session scratch.
scratch_base() { printf '%s/once-%s\n' "${TMPDIR:-/tmp}" "$(id -u)" | sed 's#//*#/#g'; }

# run_session <project> <log stem> <prompt>: one Claude session with only the plugin loaded.
# The reply goes to <stem>.log and the plugin's debug lines to <stem>.once.log. Stdin is empty, so claude -p
# doesn't wait for piped input.
run_session() {
  ONCE_DEBUG="$2.once.log" "$REPO/try-plugin" "$1" -p "$3" >"$2.log" 2>&1 </dev/null
}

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
