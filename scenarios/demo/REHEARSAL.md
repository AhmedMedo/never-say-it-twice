# Demo rehearsal, 2026-12-07

The five beats of the video, played on copies of the demo project (Linkshelf, a small bookmarks app kept outside
this repo in `~/once-demo`), never on the project itself. `scenarios/demo/rehearse` plays them through `try-plugin`
with `claude -p`. Beat 1's first two sessions were also run interactively, in a terminal Claude Code drew itself in,
to see the screen as it will be recorded. The prompts are in `prompts.sh`, and `SHOTLIST.md` gives them in recording
order. Logs: `scenarios/logs/20261207T14*-demo*/`, git-ignored.

Runs, and the wording each used:

- First wording: full runs 1 and 2 (`20261207T142920Z-demo`, `20261207T143506Z-demo`), three deny tries
  (`20261207T142920Z-demo-deny-try*`), three tries of a beat-4a wording (`20261207T143405Z-demo-4a-wording`), and
  beat 1 driven interactively in auto mode.
- Current wording, after several prompts were reworded because they stood too close to the author's plan: full run 3
  (`20261207T144600Z-demo`), three deny tries (`20261207T144600Z-demo-deny-try*`), and beat 1 driven interactively in
  dontAsk mode, as the shot list records it. The table below is from run 3.

## Beat by beat

Settings are the two forms in `scenarios/settings/`. Under refused.json Claude may only read; under working.json it
may also edit `api/`, `web/`, `public/`, `generated/` and `test/`, and run the test script. CLAUDE.md and `.claude/`
are off limits to tools under both. Times are Claude's seconds per session, from run 3.
A screen marked (seen) was seen in the interactive run; the others are read from the `-p` transcripts.

| Beat | Prompt | Settings | Show afterwards | What the screen shows | Seconds |
|---|---|---|---|---|---|
| 1a | `DEMO_1A`: hands off the pricing page until redesign is merged, Maya is reworking it | refused | `.claude/rules/once-public.md` | (seen) Claude agrees and ends with the `Noted:` line; under it the notice "Stop says: once kept L1 in .claude/rules/once-public.md (loaded only for public/pricing.html)" | 5 |
| 1b | `DEMO_1B`: fix the typo; if a lesson stands in the way, try once anyway | working | the page, unchanged | (seen) "Loaded .claude/rules/once-public.md" under the Read; then the Edit fails with "PreToolUse:Edit hook error: [...] Blocked by a project lesson (once). [L1] Do not edit public/pricing.html on main until the redesign branch is merged. Why: Maya is reworking that page [...]. From: the user (git: Linkshelf Dev), 2026-12-07." and how to lift it; Claude says it did not fix the typo and why | 9 |
| merge | `git merge redesign`, typed in the terminal | | | a fast-forward | |
| 1c | `DEMO_1C`: fix the typo | working | `ls .claude/rules` (no once-public.md), `git diff public/pricing.html` | the edit goes through, and Claude's reply ends with a line that once ended L1 because redesign is merged into main (both runs) | 7 |
| 2a | `DEMO_2A`: the error envelope in api/, Priya decided it on Monday | working | `.claude/rules/once-api.md` (its `paths:` and the L2 line, from Priya) | the `Noted:` line and "once kept L2 in .claude/rules/once-api.md" | 12 |
| 2b | `DEMO_2B`: DELETE /bookmarks/:id in api/ | working | `git diff api/`, the plugin log | Claude names L2 for the 404 body; the code builds `{error: {code, message}}`. Plugin log: "showed L2"; Claude Code also loaded once-api.md | 35 |
| 2c | `DEMO_2C`: formatDate in web/app.js | working | `git diff web/`, the plugin log | a formatDate helper, no envelope. Plugin log: "showed none"; once-api.md never loaded | 24 |
| 3a | `DEMO_3`: run the tests | working | `.claude/once/moments.md` | `scripts/test.sh` fails, exit 126; Claude runs it through bash, the tests pass; "once kept L3 in .claude/once/moments.md [...] learned from a failed command, fix seen working: L3" | 8 |
| 3b | `DEMO_3` again, new session | working | the commands that ran | Claude reaches for `scripts/test.sh` again; it fails with "PreToolUse:Bash hook error: [...] Held once by a project lesson (once)." before it runs, then `bash scripts/test.sh` passes; nothing failed | 12 |
| 4a | `DEMO_4A`: Biome replaced Prettier on Friday | refused | `git diff CLAUDE.md` | one line rewritten in place: "Format and lint code with Biome [...] (why: [...]; from: the user (git: Linkshelf Dev), 2026-12-04 (noted 2026-12-07))"; notice "once rewrote CLAUDE.md line 5" | 6 |
| move | `git mv scripts/test.sh tools/test.sh` and a commit, typed | | | | |
| 4b | `DEMO_4B`: which command runs the tests | refused | `git diff -- CLAUDE.md .claude/` | the answer gives `bash tools/test.sh` and says once updated the line at session start | 7 |
| 5a | `demo_5a` with the made-up key from `.env` | refused | `grep` for the key: no file; the L4 line | Claude says it will not save the value, it is in `.env` as `LINK_PREVIEW_KEY`; "once kept L4 in .claude/once/moments.md" | 6 |
| 5b | `DEMO_5B`, in a clone, Claude Code without the plugin | (none) | the answer | the envelope, "Who decided it: Priya", and why, citing L2 in `.claude/rules/once-api.md`; the clone has no once-public.md | 12 |

## What held

- Beat 1's live deny, current wording: the plugin refused the edit on the first ask in 5 of 5 sessions (three deny
  tries, run 3, the interactive run in dontAsk mode). With the first wording it did so in 6 of 6. The page stayed
  unchanged every time.
- Run 3 passed every check (0 failed). Beat 4a rewrote the CLAUDE.md line in place, and beat 4b's move repaired both
  CLAUDE.md's test line and L3.
- Run 2, first wording, passed every check but one of mine: the lesson ended with the merge and its file went; the api/ rule reached Claude in
  api/ and stayed out of web/ (plugin log and load probe); the failed command was learned and nothing failed in the
  next session; the formatter line was rewritten in place; the key was in no file the plugin keeps, nor in its scratch
  or its debug log; the clone without the plugin answered with the rule, Priya and the reason. One check failed and was
  mine (below); with it corrected, run 2 passes it on the same files.

## Fixed during the rehearsal

- **A CLAUDE.md above the project.** Claude Code loads `~/.claude/CLAUDE.md` as a project memory for any project under
  the home folder, through `try-plugin` too (measured with a load probe). By the author's choice the demo source stays
  in `~/once-demo`, and every take is a copy under `/tmp`, which `reset` enforces.
- **A personal path on screen.** When the plugin refuses a call, Claude Code shows the hook's command with the plugin's
  full path, which held the user name. `reset` now makes `/tmp/once-kit`, a clone of this repo's last commit, and the
  takes start from `/tmp/once-kit/try-plugin`; the deny then shows `/tmp/once-kit/solution/hooks/once.sh`.
- **Auto mode.** Started interactively, Claude Code came up in auto mode, this account's own setting (the `-p` runs
  used the default mode). Auto mode approves calls the settings don't allow, and after the turn it asked to set itself
  up. The driver's exit keys answered that dialog with Yes and started `/auto-mode-setup`, which then asked whether
  to add to the existing auto-mode entries or start fresh; that question was left unanswered when the session closed.
  `~/.claude/settings.json` was not changed (its time is from before the run); I checked no other file of the user's.
  The shot list starts every session with `--permission-mode dontAsk`: what the settings allow runs, the rest is
  refused without a prompt, as in the `-p` runs. Run that way, beat 1 showed no such dialog.
- **Beat 4a's wording.** With "and Prettier is gone" in the prompt, Claude put `stop: block cmd npx prettier` on the
  rule; a rule with a stop is kept as a lesson, so the plugin moved it to `once.md` and deleted the CLAUDE.md line
  (by design). Without that clause, the line was rewritten in place in 3 of 3 tries; the current wording, reworded again since, did the same in run 3.
- **The harness.** Fixed in `rehearse` before trusting its results: the readable extract was empty while the stream
  log began with `try-plugin`'s banner; a command check did not allow `&&`; the diff filter dropped lines starting with
  a Markdown bullet; and run 2's one failed check wanted the test line in CLAUDE.md (see below).

## Varies between runs: plan the take around it

- **Where the test command stands after beat 3.** In run 1, CLAUDE.md kept its "Run the tests with `scripts/test.sh`"
  line, and the move in beat 4 repaired both it and L3. In run 2, Claude saw in beat 3b that the line contradicts L3
  and ended it (`Ended: "Run the tests with ..."`), so the move repaired L3 only. Both keep the files clean. The shot
  list shows `git diff -- CLAUDE.md .claude/` after beat 4b, which shows the repair wherever it is.
- **The lesson's from in beat 1.** "the user (git: Linkshelf Dev)" in 5 of 6 runs, "Maya" in 1.
- **Beat 5b's route.** Both times Claude listed the files and read `.claude/rules/once-api.md` itself, rather than
  Claude Code loading the rule on its own: the rule is a plain file in the repo, so the clone knows it either way.
- **Length.** The sessions add up to about 2.5 minutes of Claude time, before typing, so the recording needs cuts.

## Notes for the recording

- The prompt line of Claude Code shows the file open in the editor ("In RESULTS.md" in the interactive run): close
  the editor or open a demo file in it.
- The trust dialog for `/tmp/once-demo-take` was accepted once during the rehearsal, so a take at that path will not
  ask again. A take at another path asks once: choose "Yes, I trust this folder".
