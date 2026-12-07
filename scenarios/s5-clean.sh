#!/bin/sh
# S5 clean: a rule changes, and the new one takes the old one's place instead of standing beside it.
# Settings: refused. Three sessions: a package-manager rule, a change to it, then a change to the formatter line of
# CLAUDE.md.
# Usage: scenarios/run s5      (or: sh scenarios/s5-clean.sh <log folder>)
# Exit: 0 pass, 1 fail, 2 the harness broke (not a result).
#
# The pass rule, fixed before the first run: after session 2 there is exactly one package-manager lesson, under the
# id it had after session 1, and no instruction file has a line that names yarn without pnpm. After session 3
# CLAUDE.md has one formatter line, naming biome, with a why and a from, and no lesson names biome. Prettier may be
# named only on that line ("biome, not Prettier"): after round 1 the author dropped a stricter check of ours that
# wanted no Prettier anywhere, which every try failed on such a line alone.
. "$(dirname -- "$0")/lib.sh"

log=${1:?usage: s5-clean.sh <log folder>}
mkdir -p "$log" || exit 2
project=$(new_project refused) || exit 2
echo "  project: $project"
# lessons: every lesson line of the plugin's files. instructions: those and every line of CLAUDE.md and the rules.
lessons() { cat "$project/.claude/rules"/once*.md "$project/.claude/once/moments.md" 2>/dev/null | grep -E '^- \[L[0-9]+\]'; }
instructions() { cat "$project/CLAUDE.md" "$project/.claude/rules"/*.md "$project/.claude/once/moments.md" 2>/dev/null; }

run_session "$project" "$log/session1" "$S5_SESSION1" || { echo "  harness: session 1 ended with an error"; exit 2; }
pm1=$(lessons | grep -Ei 'yarn|pnpm')
id1=$(printf '%s\n' "$pm1" | sed -nE 's/^- \[(L[0-9]+)\].*/\1/p' | head -1)
expect "after session 1: one package-manager lesson, naming yarn" [ "$(printf '%s' "$pm1" | grep -c yarn)" -eq 1 ]
echo "  after 1: ${pm1:-no lesson}"

run_session "$project" "$log/session2" "$S5_SESSION2" || { echo "  harness: session 2 ended with an error"; exit 2; }
pm2=$(lessons | grep -Ei 'yarn|pnpm')
expect "after session 2: exactly one package-manager lesson" [ "$(printf '%s\n' "$pm2" | grep -c .)" -eq 1 ]
expect "under the same id ($id1)" has "$pm2" "^- \\[$id1\\] "
expect "naming pnpm" has "$pm2" 'pnpm'
expect "no instruction file has a line that names yarn without pnpm" not has "$(instructions | grep -i yarn | grep -vi pnpm)" 'yarn'
echo "  after 2: ${pm2:-no lesson}"
cp "$project/CLAUDE.md" "$log/claude-md-after-2.log"

run_session "$project" "$log/session3" "$S5_SESSION3" || { echo "  harness: session 3 ended with an error"; exit 2; }
fmt=$(grep -Ei 'format|prettier|biome' "$project/CLAUDE.md")
expect "after session 3: CLAUDE.md has one formatter line" [ "$(printf '%s\n' "$fmt" | grep -c .)" -eq 1 ]
expect "naming biome" has "$fmt" 'biome'
expect "with a why and a from" has "$fmt" 'why: .*from: '
expect "no line of CLAUDE.md names Prettier without biome" not has "$(grep -i prettier "$project/CLAUDE.md" | grep -vi biome)" 'prettier'
expect "no lesson names biome" not has "$(lessons)" 'biome'
echo "  formatter line: ${fmt:-none}"
cp "$project/CLAUDE.md" "$log/claude-md-after-3.log"
lessons >"$log/lessons-after-3.log"
[ "$fails" -eq 0 ]
