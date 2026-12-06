# Step 4 fix (S2b answer) and step 5, failures

## Their words

Read README.md and CLAUDE.md, and only these parts of ../brief/BRIEF.md (my plan, outside this repo; read it in parts with offset and limit): "How to use this brief", section 3 (the from and applies fields), the protocol in section 4, section 6 (stale references), section 8, section 10, steps 4 and 5 in section 12, and section 13 (S2b, S4 and the paragraph on two kinds of evidence). Steps 0a to 4 are done and pushed; the git log and the work log show what was built.

Ground rules for this session:
- Keep the work log exactly as CLAUDE.md says: one new entry at the end of every reply, also when a background run is still going or the reply ends with a question. Never open an earlier entry, and leave .worklog/ out of every search.
- Never copy the plan's text into the repo, a commit message or the README.
- Leave check, try-plugin, .claude/settings.json, .worklog/README.md and the work-log part of CLAUDE.md as they came.
- Tests: the Mac and the ARM Docker images only. No x86_64 images; GitHub Actions runs those on every push.
- Commit at the end of each part, with the last work-log entry included. Don't push. I read the work log and push myself.
- If a live run fails, show me the reply and the files before you change the protocol text.

First, a fix left from step 4. In S2b, the plugin repaired the moved path in CLAUDE.md at session start, but in 2 of 3 tries Claude still told the user the old path, probably because Claude Code had already loaded CLAUDE.md before the repair. Make the SessionStart report reach Claude as context: the file, the line number, and the line's new text, and say the copy loaded earlier is out of date. Add the check "the answer names tools/test.sh and not scripts/test.sh" to S2b, rerun S2b three times, and commit this on its own.

Then do step 5, "Failures", and stop when its "done when" is met.
- Start by confirming with one live test that a failing Bash command arrives as PostToolUseFailure, as the hooks reference says. If it doesn't, use the fallback in section 11 and tell me.
- A working command is claimed only when it ran and succeeded after the failure in the same turn. Look-around commands never count as the fix. Code decides between the three outcomes from what the hooks recorded, never from what the reply claims.
- Never keep a command's output anywhere. Repeat the secret checks of step 1 on everything these hooks write: scratch, counters and the debug log.

(Answer to my question on the S4 fixture:) Option 1, with these details:- Allow both `sh scripts/test.sh` and `bash scripts/test.sh` in the working settings, so Claude isn't refused for picking the other shell. chmod stays refused.- S4 passes when: after session 1, a lesson marked "fix seen working" names the sh or bash form and says why (permission denied); in session 2, the first test command is a working one and nothing fails.- Keep the step 4 fix commit as it is. Commit step 5 separately, with the work-log entry. Don't push.

(They declined my question about changing the protocol text, to clarify it, and then wrote:)

Option 3: leave protocol.md as it is. In the Stop hook, for a lesson marked learned: failure:
- If its applies has no cmd clause, add "cmd <start of the failing command>" from the turn's record.
- If the outcome is "fix seen working" and it has no stop, add "stop: check cmd <start of the failing command>".
- For "fix not verified", never add a stop.
Add unit tests for each case, including a lesson that already has both, which must stay unchanged. Then rerun S4 three times. Commit step 5 with the work-log entry, don't push.

(Answers to my two follow-up questions:) Keep it everywhere (Recommended). Yes: count what ran.

## What I did

- I read README.md, CLAUDE.md and the parts of the plan they named, and did the step 4 fix and then step 5 of the plan.
- Step 4 fix: I found that the session-start note gave Claude "scripts/test.sh is now tools/test.sh" and asked it to tell the user, so it repeated the old path. I changed it: each repaired line now reaches Claude as "<file> line <n> now reads: <new text>", with a line saying the copy loaded earlier is out of date, and the old path is left out; the user's receipt keeps "<old> is now <new>". I wrote the unit tests first, added the answer check to S2b, and checked that check on the three old replies (all three would fail it). S2b passed 3 of 3. Unit tests green on the Mac and the ARM Ubuntu and Alpine images. Committed on its own.
- A helper agent read the hooks reference and told me: PostToolUseFailure has error ("Exit code N" first for Bash) and is_interrupt, and does not fire for a call refused by permissions. A reviewer model gave me advice on the approach.
- Live test: I ran one session with a throwaway probe plugin in a scratch folder (outside the repo). A failing npm test arrived as PostToolUseFailure with "Exit code 1"; the passing command as PostToolUse; a refused command fired only PreToolUse. No fallback was needed. The probe's first run logged too little because of a bug in my jq filter, so I ran it twice.
- Step 5: I wrote tests/failures.test.sh first, then the code: lib/fail.awk (the parts of a command that do something, scrubbed; look-around commands left out), PostToolUseFailure and PostToolUse branches that keep a per-turn record in the session's scratch (checksum, exit code, scrubbed command, never any output), the counter in state per checksum and per session, the three outcomes and the once-only keep-going in the Stop hook, and the receipt and log words.
- S4: I asked about the fixture, because nothing failed in it as it was; they chose dropping the execute bit in the S4 script. I added a harness-only watcher plugin under scenarios/watch that records which Bash calls ran and how they ended. Round 1 was 1 of 3: try 3 failed on my harness bug (a compound command), and try 1 because Claude filed the lesson as applies: cmd only, with no stop. I fixed the harness and showed them the reply and files before touching the protocol. They chose to leave the protocol text alone and have the Stop hook fill in the cmd clause and the check stop; I asked two follow-up questions and they answered them. I built that with a test per case. Round 2 of S4: 3 of 3; in all three Claude wrote applies: everywhere, so only the check stop was filled in live.
- Unit tests green after the last change on the Mac (6 cells), ARM Ubuntu (24) and ARM Alpine (4). The x86_64 images were not used. Not pushed.

## Files changed

- Step 4 fix commit: solution/lib/stop.awk, solution/hooks/once.sh, tests/endings.test.sh, scenarios/s2b-stale.sh
- Step 5 commit: solution/lib/fail.awk (new), solution/lib/stop.awk, solution/lib/base.sh, solution/hooks/once.sh, solution/hooks/hooks.json, tests/failures.test.sh (new), scenarios/s4-failure.sh (new), scenarios/watch/ (new), scenarios/prompts.sh, scenarios/settings/working.json, and this entry

## Where it stands

Done: the step 4 fix and step 5 are committed separately, and step 5's "done when" is met. Not pushed; waiting for them to read the log and push.
