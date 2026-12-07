# Step 7, part 3: the long run

**Their words:**

None since my last entry. This reply began when the long run, started in the background in the previous reply, finished.

**What I did:**

- Still working from the plan's step 7: this reply finishes part 3 and starts part 4.
- The long run played S1 to S7 in order in one checkout, all sessions run and none broken. Every check that must hold in any run passed: no fake value kept after any session, why:, from: and applies: on every lesson line, and no rule in two places.
- I compared the end state with the expected one written before the run. The one difference: L5, the package-manager lesson, landed in `.claude/once/moments.md` under a task scope rather than in `once.md` for everywhere. Claude gave it that scope in its first Noted: line, and the full pass did the same in one of three S5 tries. Everything else matched: the ids, L2 the only one ended, the other files and scopes, and the two CLAUDE.md lines that changed. I changed nothing in the plugin, and wrote the result into scenarios/RESULTS.md.
- I had written "30 sessions" for the long run in the driver header, in RESULTS.md and in my previous entry. The real count is 25. I corrected the two files.
- For part 4 I wrote scenarios/control. It plays S4's second session in a fresh copy that never had the plugin, started like try-plugin but with only the harness's command watcher as a plugin. It records the first test command chosen, the first that ran, and any failure. Three tries are running in the background.

**Files changed:**

- scenarios/RESULTS.md
- scenarios/long-run
- scenarios/control (new; it goes into the part 4 commit)
- .worklog/2026-12-07T134805Z-step7-part3-long-run.md (this entry)

**Where it stands:**

Part 3 is done and committed with this entry; the one difference is reported, not fixed. Part 4's control run is going in the background. Part 5 is not started.
