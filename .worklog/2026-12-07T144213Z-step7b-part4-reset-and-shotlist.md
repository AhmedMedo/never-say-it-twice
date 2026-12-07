**Their words:**

No new message since the last entry.

**What I did:**

- Part 4 of step 7B: the reset script and the shot list, both in `scenarios/demo/`.
- `scenarios/demo/reset <1-5> [folder]` makes a fresh copy of the demo project under `/tmp` (it refuses other places) in the starting state of a beat. It also has `settings <refused|working>` to switch a copy's settings between sessions, and `key` to print beat 5's prompt with the copy's made-up key. Every reset also refreshes `/tmp/once-kit`, the clone of this repo the takes start from.
- Beats 1 to 4 start from steps a person could do by hand. Beat 5 needs the api/ rule, so its reset plays beat 2's first prompt once through the plugin and commits the result.
- I tested the reset for all five beats. For beats 1 to 4 I checked the branch state, the execute bit, the settings, that `.env` is ignored and that the work tree is clean. For beat 5 the plugin filed the api/ rule and the copy was committed. I added a guard so the reset can run from inside the kit clone, as the shot list does, and tested that the clone is left intact. I checked that the refusals work (a folder outside `/tmp`, a folder it didn't make) and that the source project is never changed.
- `scenarios/demo/SHOTLIST.md` covers setup, then each beat's label line, the prompts word for word in order, the commands and settings between sessions, what to show and what the screen should show, a fallback prompt for the deny, and how to retake one beat. I checked that all 12 prompts match `prompts.sh` word for word. The made-up key is never written in it: the reset prints it at recording time.
- I removed my throwaway test copies from `/tmp`. Run 2's rehearsal copy, its teammate clone, `/tmp/once-demo-take` and `/tmp/once-kit` remain.

**Files changed:** `scenarios/demo/reset`, `scenarios/demo/SHOTLIST.md`, and this entry.

**Where it stands:** part 4 done, and step 7 part B with it, unless the final review turns something up. Nothing pushed. Recording, step 8, is theirs to start.
