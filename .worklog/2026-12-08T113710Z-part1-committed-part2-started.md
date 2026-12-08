# Part 1 committed; Part 2's live pass started

**Their words:**

none since the last entry (this reply started when the matrix run finished)

**What I did:**

- I read the matrix run: all 6 cells passed on the Mac, all 24 on the ARM Ubuntu image and all 4 on the ARM Alpine image.
- I ran `./check`: no FAIL. Two WARNs: the Part 1 work-log entries were not committed yet (they went into the commit right after), and a personal path in an earlier entry, which I did not open.
- I committed Part 1 as c699603, with the four work-log entries written for it. No push.
- I removed `solution/.omc/` and `solution/lib/.omc/`: git-ignored state folders that the oh-my-claudecode hooks of this session left there while my shell was in those folders. They were not part of the plugin or of any commit.
- I made a fresh clone of the repo at c699603 in the session's scratch folder and started the final pass there, in the background: every scenario three tries, three scenarios at a time and S7 last on its own; S3 and S3b with the load probe, S4 with its watcher, S6 with Claude Code's debug file, as in the last full pass. No result yet.

**Files changed:** none in the repo besides the commit (the removed folders were ignored files)

**Where it stands:** not finished. Part 2's runs are going; the table and RESULTS.md come when they finish.
