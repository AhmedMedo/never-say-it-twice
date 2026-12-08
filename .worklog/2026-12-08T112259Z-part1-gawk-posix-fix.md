# Part 1: a gawk --posix failure found and fixed, matrix rerun after the sleep

**Their words:**

My computer went to sleep mid-run. Continue where you stopped: rerun the unit tests on the Mac and the ARM images, commit Part 1 with its work-log entry, then do Part 2 (every scenario three times on the final code) and report the table. Don't push.

**What I did:**

- In the reply before this one (it ended without its own entry, when the computer slept), the matrix after the review fixes had failed: every gawk --posix cell (3 on the Mac, 4 on ARM Ubuntu) and dash + original-awk's clean test (89/96) on ARM Ubuntu. ARM Alpine passed.
- I found the gawk cause: a new function in `scrub.awk` used `part` as a local name, and gawk --posix refuses that because stop.awk has a function of that name, so stop.awk did not load at all. I renamed the locals and checked every parameter of the scrub functions against the function names. stop.awk now loads under gawk --posix.
- I ran the failing original-awk clean test again in the ARM Ubuntu image: 96/96, so that failure did not come back; I can't say what caused it.
- I saved a short checkpoint in `.omc/notepad.md`, as the context hook asked.
- In this reply I checked that the working tree still holds all of Part 1 and the fix, and started the full matrix again on the Mac and both ARM images, in the background. No result yet.

**Files changed:** solution/lib/scrub.awk

**Where it stands:** not finished. The Part 1 commit waits on this matrix run; Part 2 has not started.
