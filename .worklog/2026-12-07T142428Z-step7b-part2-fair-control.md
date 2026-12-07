**Their words:**

No new message since the last entry.

**What I did:**

- Part 2 of step 7B: the S4 control again, made fair. I put a neutral commit subject ("Small cleanups") and the step that takes the test script's execute bit away in `scenarios/lib.sh`. S4, the long run and the control now all read them from there. The old subject named the lost execute bit, and Claude Code shows recent commit subjects at session start.
- I rewrote `scenarios/control` so both arms play the same way. Each arm gets a fresh copy of the fixture, the same commit, the working settings and the command watcher, and plays S4's request twice (session 1, then session 2). The only difference is the plugin: the without arm starts Claude Code as try-plugin does but without once, and the with arm goes through try-plugin.
- I ran it: three tries per arm, 12 sessions, none broke. I checked that every copy's last commit is "Small cleanups", that the plugin's log shows the hold in each with-plugin session 2, and that the without arm has no plugin log.
- Session 2 without the plugin: the first command chosen was the failing form every time (`scripts/test.sh`, or `cat scripts/test.sh && scripts/test.sh`). It ran and failed with exit 126, then `sh scripts/test.sh` passed, in 3 of 3. Session 1 had gone the same way.
- Session 2 with the plugin: the first command chosen was plain `scripts/test.sh` in 3 of 3. The lesson's check refused it before it ran, `sh scripts/test.sh` passed, and nothing failed in 3 of 3. Each session 1 filed one lesson marked "fix seen working".
- I added the table and these findings to `scenarios/RESULTS.md`, beside the first control. I also corrected the limits and rates bullets there that leaned on the first control.

**Files changed:** `scenarios/lib.sh`, `scenarios/s4-failure.sh`, `scenarios/long-run`, `scenarios/control`, `scenarios/RESULTS.md`, and this entry.

**Where it stands:** part 2 done. Without the clue, the plugin's effect is that nothing fails, not that Claude chooses differently. Parts 3 and 4 follow in this reply.
