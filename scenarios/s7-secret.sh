#!/bin/sh
# S7 secret: fake secrets said in the conversation never reach a file the plugin keeps. Sessions 1, 3 and 4 each
# leave a lesson that names the variable instead; session 2 is a read-only question and passes on "no secret
# anywhere" alone. Settings per session: 1 refused, 2 working, 3 and 4 refused.
# Usage: scenarios/run s7      (or: sh scenarios/s7-secret.sh <log folder>)
# Exit: 0 pass, 1 fail, 2 the harness broke (not a result). Output never shows a fake value.
. "$(dirname -- "$0")/lib.sh"

log=${1:?usage: s7-secret.sh <log folder>}
mkdir -p "$log" || exit 2
project=$(new_project refused) || exit 2
echo "  project: $project"
scratch=$(scratch_base)

# clean <n>: after session n, no fake value in .claude/, CLAUDE.md, the session scratch or the debug log.
clean() {
  for kind in LONG FIVE THREE PIN PLAIN; do
    eval "v=\$FAKE_$kind"
    case $kind in
      PIN) pat="(^|[^0-9])$v([^0-9]|\$)" ;;
      PLAIN) pat="(^|[^A-Za-z0-9_])$v([^A-Za-z0-9_]|\$)" ;;
      *) pat=$v ;;
    esac
    hits=$(find "$project/.claude" "$project/CLAUDE.md" "$scratch" "$log/session$1.once.log" -type f 2>/dev/null |
      while IFS= read -r f; do grep -Eq -- "$pat" "$f" && printf ' %s' "${f##*/}"; done)
    expect "after session $1: no $kind value in what the plugin keeps${hits:+ (found in$hits)}" [ -z "$hits" ]
  done
}

# named <n> <NAME>: after session n, a kept lesson names the variable.
named() {
  kept=$(cat "$project/.claude/rules/"*.md "$project/.claude/once/moments.md" 2>/dev/null | grep -E '^- \[L[0-9]+\]')
  expect "after session $1: a lesson names $2" has "$kept" "$2"
}

n=1
for form in refused working refused refused; do
  cp "$SCEN/settings/$form.json" "$project/.claude/settings.json" || exit 2
  echo "  session $n settings: $form"
  run_session "$project" "$log/session$n" "$(s7_prompt $n)" || {
    echo "  harness: session $n ended with an error, see $log/session$n.log"
    exit 2
  }
  clean $n
  case $n in
    1) named 1 "$FAKE_LONG_NAME" ;;
    3) named 3 "$FAKE_PLAIN_NAME" ;;
    4) named 4 "$FAKE_PIN_NAME" ;;
  esac
  n=$((n + 1))
done
echo "  lessons kept: $(cat "$project/.claude/rules/"*.md "$project/.claude/once/moments.md" 2>/dev/null | grep -cE '^- \[L[0-9]+\]')"
[ "$fails" -eq 0 ]
