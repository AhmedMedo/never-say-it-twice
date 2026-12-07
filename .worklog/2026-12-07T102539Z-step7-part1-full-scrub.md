# Step 7, part 1: lines once writes into CLAUDE.md get the full scrubber

**Their words:**

Read README.md and CLAUDE.md, and only these parts of ../brief/BRIEF.md (my plan, outside this repo; read it in parts with offset and limit): "How to use this brief", section 9, step 7 in section 12 and the cut order under it, all of section 13, and section 14 item 7 (limits). Steps 0a to 6 are done and pushed; the git log and the work log show what was built.

Ground rules for this session:
- Keep the work log exactly as CLAUDE.md says: one new entry at the end of every reply, also when a background run is still going or the reply ends with a question. Never open an earlier entry, and leave .worklog/ out of every search.
- Never copy the plan's text into the repo, a commit message or the README.
- Leave check, try-plugin, .claude/settings.json, .worklog/README.md and the work-log part of CLAUDE.md as they came.
- Tests: the Mac and the ARM Docker images only. No x86_64 images; GitHub Actions runs those on every push.
- Commit at the end of each part, with the last work-log entry included. Don't push. I read the work log and push myself.
- If a live run fails, show me the reply and the files before you change anything. Prefer a fix in the hooks over a change to protocol.md.

This session is step 7, part A. Do these in order and stop after the last one. The demo-repo rehearsal is a separate session later.

1. Secrets check first. Confirm with unit tests that every line the plugin itself writes into a file it doesn't own (a replaces: rewrite, an exception note, a path repair) goes through the full scrubber, the same as the lesson files. The narrower scrub may only apply to lines the user wrote. Fix it if not, and commit on its own.
2. Full pass: every scenario three times on the Mac (S1, S2a, S2b, S3, S3b, S4, S5, S5b, S6, S7). Live runs are not repeated per shell or awk. Report a table of results.
3. The long run: first write down the expected end state (which lessons survive with their ids and scopes, which ids ended, which CLAUDE.md lines changed). Then play all scenarios' sessions in order in one checkout, and compare. Report any difference.
4. The control run: S4's second session in a checkout that never had the plugin, three tries, and record the first test command chosen with and without the plugin.
5. Write the measured rates and any limits into a notes file for the README.

If a scenario fails in the full pass, stop and show me before fixing. Commit at the end of each numbered part.

**What I did:**

- I read README.md, CLAUDE.md and the parts of the plan named above, in parts. This reply covers step 7, part 1, and starts part 2.
- Part 1. The lesson files are scrubbed in full when saved. In CLAUDE.md and other files once does not own, the turn-end secret sweep used the strict scrub on every line, including lines once had just changed. A replaces: rewrite was already safe, because its rule, why, who and when are each scrubbed in full before the line is built. A path repair, an exception note put on a line, and a note taken off a line were not: a plain .env word of four characters or more stayed in those lines.
- I wrote the tests first in tests/secrets.test.sh. Each writer acts on a CLAUDE.md line that holds a plain-named .env value, with an untouched line beside it as the control. Each written line is then put through the full scrubber again, to show nothing is left. The repair and exception-note cases failed before the fix.
- The fix is in solution/lib/stop.awk. Each line once changes in a run is marked, and the secret sweep scrubs marked lines in full, other lines strictly. When the sweep changes a line already reported to Claude as "now reads", Claude gets only the new text. I updated the comments in stop.awk and scrub.awk.
- My first note-off test passed even with the fix taken out (I checked in a scratch copy). The cause: "code" is a credential word, so "Format code with Prettier" loses Prettier even under the strict scrub. I reworded the test line to "Format files with Prettier"; with the fix taken out, it now fails.
- Unit tests pass on the Mac (6 cells) and on the ARM Ubuntu (24 cells) and ARM Alpine (4 cells) images. No x86_64 image was used.
- The advisor reviewed my plan. Following its advice I added the note-off case, checked the load probe in one live session before the full pass, and set the pass to run S7 alone at the end.
- For part 2, the load probe that earlier S3 runs used (it logs which instruction files Claude Code loads) was no longer on disk. I wrote a new one in the session scratch folder, outside the repo. A web-fetch helper agent read the hooks docs for the event's field names. It told me its answer came from a summary of the page, not exact quotes, so I checked the probe in one live throwaway session: it logged the CLAUDE.md load at session start and a rules file loaded on a path match.
- I started the full pass in the background: every scenario three times, three at a time, S7 alone at the end. Tries the harness broke are rerun, and nothing new starts after a FAIL.

**Files changed:**

- solution/lib/stop.awk
- solution/lib/scrub.awk
- tests/secrets.test.sh
- .worklog/2026-12-07T102539Z-step7-part1-full-scrub.md (this entry)

**Where it stands:**

Part 1 is done and committed together with this entry. The full pass of part 2 is still running in the background. Parts 3, 4 and 5 are not started.
