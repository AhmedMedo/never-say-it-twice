**Their words:**

No new message since the last entry.

**What I did:**

- I asked a helper (the advisor) to review the finished parts. It found that several demo prompts I had written repeated sentences from the plan nearly word for word: the first sentences of beat 1's prompts, the beat 1 retry and the beat 4 question in full, and most of beat 2's rule. So did a sentence about the settings in `REHEARSAL.md` and one about the video's length in the shot list. That breaks their rule never to copy the plan's text into the repo.
- I reworded all of them in my own words, in `prompts.sh`, `SHOTLIST.md` and `REHEARSAL.md`. Beat 3's prompt stays as it was, because it is the repo's own wording of S4, which the control used. I fixed this forward in a new commit. The two commits before it (parts 3 and 4, not pushed) still hold the old wording; what to do about that history is theirs to decide.
- Because a wording change had changed an outcome before, I rehearsed again on the new prompts. The full run passed every check (0 failed). The deny count got the plugin's refusal on the first ask in 3 of 3 tries. Beat 1 driven interactively in dontAsk mode, as the shot list records it, showed the refusal on screen with no auto-mode dialog. That makes 5 of 5 on the new wording. All 12 prompts still match the shot list word for word.
- Also from the review: I added `setopt interactivecomments` to the shot list's setup, because in zsh a typed `# ...` label line is a command unless that option is set. I corrected `REHEARSAL.md` where it said the auto-mode dialog was left unanswered. My driver's keys answered it Yes and started its setup, which stopped at a follow-up question. I checked only their `~/.claude/settings.json` (unchanged); the trust for `/tmp/once-demo-take` is recorded in `~/.claude.json`.
- `scenarios/run s4` was not run again under the new commit subject; the control's with-plugin arm stands in for it.

**Files changed:** `scenarios/demo/prompts.sh`, `scenarios/demo/SHOTLIST.md`, `scenarios/demo/REHEARSAL.md`, and this entry.

**Where it stands:** step 7 part B done and committed, nothing pushed. Waiting for them: to read the log before pushing, to decide about the old wording in the two earlier commits, and to record from the shot list.
