**Their words:**

No new message since the last entry.

**What I did:**

- Part 3 of step 7B: I rehearsed the five video beats on copies of the demo project under `/tmp`, never on the project itself, through `try-plugin`.
- I wrote the beat prompts (`scenarios/demo/prompts.sh`) and a first version of the reset script, which the rehearsal uses to make its copies. I also wrote `scenarios/demo/rehearse`, which plays the beats with `claude -p` and checks what each leaves behind, and a small load probe beside it that records which instruction files Claude Code loads. The probe is not part of the plugin.
- Beat 1's live deny: the plugin refused the edit on the first ask in 6 of 6 sessions (three tries for the count, two full runs, one interactive run).
- I drove beat 1's first two sessions in a real terminal session with `expect`, to see the screen. The receipt and the deny message show as the video needs them.
- Things that failed, and what I changed:
  - The deny message showed the plugin's full path, which holds the user name. The reset script now makes a clone of this repo at `/tmp/once-kit`, and the takes start from its `try-plugin`. The kit's own `try-plugin` is unchanged.
  - Started in a terminal, Claude Code came up in auto mode, the account's own setting. The recording will pass `--permission-mode dontAsk`. When the turn ended, an auto-mode setup dialog opened and my exit keys went into it; I checked that their own settings file was not changed.
  - Beat 4a's first wording ("and Prettier is gone") led Claude to add a stop, so the plugin kept a lesson and deleted the CLAUDE.md line, which is by design. A plainer wording had the line rewritten in place in 3 of 3 tries, and the prompt now uses it.
  - Four bugs in my own harness: an empty transcript extract, a command check that missed `&&`, a diff filter that dropped Markdown bullets, and a beat-4b check that wanted the test line in CLAUDE.md. In run 2, Claude had rightly ended that line in beat 3 as contradicting the lesson.
- Run 2 passed every check but that last one of mine, and passes it once corrected, read off the same files. I did not run the whole rehearsal a third time.
- I wrote the beat-by-beat notes, with prompts, settings, the file to show, what the screen shows and seconds, in `scenarios/demo/REHEARSAL.md`. No change to the plugin was needed.

**Files changed:** `scenarios/demo/prompts.sh`, `scenarios/demo/reset`, `scenarios/demo/rehearse`, `scenarios/demo/probe/` (three files), `scenarios/demo/REHEARSAL.md`, and this entry.

**Where it stands:** part 3 done. Part 4 (the shot list, and a test of the reset for every beat) follows in this reply.
