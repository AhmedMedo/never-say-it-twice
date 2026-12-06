## Their words

Read README.md and CLAUDE.md, and only these parts of ../brief/BRIEF.md (my plan, outside this repo; read it in parts with offset and limit): "How to use this brief", section 3 (the lesson line and the stop field), section 4 "When the prompt arrives", section 7, section 10, step 3 in section 12, and section 13 (S6 and the paragraph on two kinds of evidence). Steps 0a to 2 are done and pushed; the git log and the work log show what was built.

Ground rules for this session:
- Keep the work log exactly as CLAUDE.md says: one new entry at the end of every reply, also when a background run is still going or the reply ends with a question. Never open an earlier entry, and leave .worklog/ out of every search.
- Never copy the plan's text into the repo, a commit message or the README.
- Leave check, try-plugin, .claude/settings.json, .worklog/README.md and the work-log part of CLAUDE.md as they came.
- Tests: the Mac and the ARM Docker images only. No x86_64 images; GitHub Actions runs those on every push.
- Commit at the end of the step, with the last work-log entry included. Don't push. I read the work log and push myself.
- If a live run fails, show me the reply and the files before you change the protocol text.

Now do step 3, "Teeth", and stop when its "done when" is met.
- A block must never stop a legitimate action: hook tests prove each deny and, as its control, that the same action in a sibling folder passes, and that a command only containing the blocked one inside a longer word passes.
- The deny message must name the rule, why, who set it and when, and how to lift it.
- From real sessions with edits allowed, record separately that the plugin's PreToolUse hook ran and that a deny from it was seen.

## What I did

- I read README.md, CLAUDE.md and the parts of the plan you named, then started step 3 (Teeth).
- I wrote the hook tests first (tests/teeth.test.sh). They cover each deny with its controls: a sibling folder, a longer word such as pnpm install, quotes, a comment, a heredoc, and a commit message in a heredoc inside "$( )". They also cover a date that has passed, an ended lesson, check stops, the repeat flag and the counters.
- I built the PreToolUse stop check (new lib/stops.awk). It reads stops from every lesson file and runs before the scoped-lesson context. A block refuses every time, and a check refuses once per session for the same action. It exits 2 with a message that names the rule, why, who and when, and how to lift it. Every call now gets a line in the debug log.
- I added a quote- and heredoc-aware command splitter, stop-field parsing and an until-date check to lib/lessons.awk. Conditions other than a date still hold, as a later step will add them.
- I added the repeat flag to the prompt hook. It asks for a stop and lists up to three related lessons or CLAUDE.md lines by id or file:line (new lib/related.awk). The same rule said again with a stop gets the stop under its old id. Repeats and denies are counted in .claude/once/state. Full replaces: and exceptions are left for later steps.
- I changed the protocol text twice, both before any S6 run: I added "check path", and I added one line asking Claude to name a lesson's id when a lesson is why it declines. The second came from a smoke session in which Claude declined without naming the id.
- A web-fetch helper agent read the hooks reference for PreToolUse. It reported that exit 2 blocks the call and that stderr goes to Claude, but it did not reach the debug-log section. I took the debug-log pattern from a real --debug-file of one smoke session instead.
- The advisor reviewed the plan twice. On its points I fixed a false deny for a quote inside a quoted "$( )" heredoc. I also reworded test lessons that echoed the plan's examples, including one in the step-1 loop test.
- I wrote scenarios/s6-block.sh with its pass rule fixed in its header, plus a probe session. It records "the hook ran" and "a deny was seen" separately, from Claude Code's debug file and from the plugin's log. Scenario logs are now git-ignored as a folder, because the debug file leaves a "latest" link.
- Unit tests: before the last changes, the Mac and both ARM images passed every cell. The rerun on the final tree and the three S6 tries are still running in the background.

## Files changed

.gitignore, scenarios/lib.sh, scenarios/prompts.sh, scenarios/s6-block.sh (new), solution/hooks/once.sh, solution/lib/base.sh, solution/lib/flags.awk, solution/lib/lessons.awk, solution/lib/match.awk, solution/lib/protocol.md, solution/lib/stop.awk, solution/lib/stops.awk (new), solution/lib/related.awk (new), tests/teeth.test.sh (new), tests/loop.test.sh, tests/scope.test.sh

## Where it stands

Not finished. The three S6 tries and the final matrix run are still running. No commit yet; I commit when S6 and the matrix are green.
