# Step 2: path files, matching, probe evidence (S3 and S3b running)

## Their words

Read ../brief/BRIEF.md (my plan, outside this repo), README.md and CLAUDE.md. Steps 0a, 0b and 1 are done and pushed; the git log and the work log show what was built.

Ground rules for this session:
- Keep the work log exactly as CLAUDE.md says: one new entry at the end of every reply, also when a background run is still going or the reply ends with a question. Never open an earlier entry, and leave .worklog/ out of every search.
- Never copy the plan's text into the repo, a commit message or the README.
- Leave check, try-plugin, .claude/settings.json, .worklog/README.md and the work-log part of CLAUDE.md as they came.
- Tests: run the unit tests on the Mac and in the ARM Docker images only. Don't run the x86_64 images; GitHub Actions runs x86_64 on every push.
- Commit at the end of the step, don't push. I read the work log and push myself.
- If a live run fails, show me the reply and the files before you change the protocol text.

Now do step 2 of the plan, "Where it belongs", and stop when its "done when" is met.
- In step 1, lessons with a folder, command or task scope went to .claude/once/moments.md. Step 2 follows the plan: path lessons go to .claude/rules/once-<area>.md with paths: frontmatter, and moments.md keeps only cmd and task lessons. Move any existing path lessons there, keeping their ids.
- Answer two open questions of the plan with evidence: do rules files load under try-plugin, and does a path lesson arrive twice (native load plus the plugin's top-up)? Use a temporary InstructionsLoaded hook to see what loads, and don't ship it.
- S3 three times is the gate. S3b three times is a measurement: record every result, and if any try fails, write the rate in a notes file for the README's Limits section.

## What I did

- I read the plan, README.md and CLAUDE.md, and I am doing step 2 of the plan ("Where it belongs").
- I had a helper agent read the hooks, memory and permissions pages of the Claude Code docs. It reported the PreToolUse and InstructionsLoaded fields, that a `paths:` rule loads on Read, Write or Edit of a matching file, and that allow rules in a project's `.claude/settings.json` are ignored in a folder nobody has trusted. An untracked `.claude/settings.local.json` is the exception.
- I wrote a temporary probe plugin in the session scratchpad, outside the repo. It logs InstructionsLoaded and tool events, and I loaded it as a second `--plugin-dir` through try-plugin's pass-through options. Neither try-plugin nor `solution/` changed. I ran 9 probe sessions on fixture copies with a hand-made `once.md` and `once-api.md`. What they showed:
  - Rules files load under try-plugin. `once.md` loads at session start. `once-api.md` loads only after a Read, or a Write of a new file, in `api/` has run (`path_glob_match`). It loads once per session, never for work in `web/`, and never for a refused call.
  - A PreToolUse `additionalContext` reaches Claude even when the call is then refused, and it does not approve the call.
  - The "working" settings form had been acting as "refused" in every `-p` run, step 1 included, because of the trust rule. I changed the scenario harness to write the form to `.claude/settings.local.json` as well, kept out of git. I also removed the `Write(...)` allow rules, which Claude Code ignores.
- I built step 2:
  - `lib/lessons.awk` (applies parsing, glob rules, path-file naming).
  - `stop.awk` now handles any number of files. Path lessons go to `.claude/rules/once-<area>.md` with `paths:` frontmatter, and a move pass relocates misfiled lessons with their ids, at Stop and at SessionStart.
  - `lib/match.awk` shows scoped lessons at prompt time and in a new PreToolUse branch, once per session, at most 5 lessons and 1,500 characters. The shown list resets after a compaction.
  - At tool time it adds a path lesson only for a Write of a new file. For other edits it only marks the lesson as shown, because Claude Code loads the file at the Read before them.
- I fixed a parser bug: a glob's trailing `**` at the end of a line was being cut.
- I wrote `tests/scope.test.sh` (72 checks). All tests pass on the Mac (6 cells) and in the ARM Ubuntu (24 cells) and Alpine (4 cells) images. I did not run the x86_64 images.
- I wrote `scenarios/s3-scope.sh` and `scenarios/s3b-same-session.sh`, with the pass rules fixed in their headers, plus the S3 prompts in our own words. S3 and S3b (three tries each, probe attached) are running in the background; no result yet.
- I updated my saved memory: no x86_64 images at all, per this session's rule.

## Files changed

- solution/lib/lessons.awk (new), solution/lib/match.awk (new), solution/lib/stop.awk, solution/lib/base.sh, solution/lib/selfcheck.sh, solution/hooks/once.sh, solution/hooks/hooks.json
- tests/scope.test.sh (new), tests/loop.test.sh
- scenarios/lib.sh, scenarios/prompts.sh, scenarios/s7-secret.sh, scenarios/settings/working.json, scenarios/s3-scope.sh (new), scenarios/s3b-same-session.sh (new)

## Where it stands

Not finished. S3 (the gate) and S3b (the measurement) are running, and nothing is committed yet.
