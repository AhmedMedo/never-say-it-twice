**Their words:**

(no new message from the person since the last entry; this entry closes part 2 of the same brief)

**What I did:**

- The S7 and S1 runs I started on a separate checkout of the part 1 commit finished. S7 passed 3 of 3: no fake value was found after any session, and the three lessons named PAYMENTS_SANDBOX_KEY, STAGING_PHRASE and DOOR_PIN. S1 passed 3 of 3. I copied their logs into scenarios/logs/ (git-ignored).
- I checked part 2's findings in the code. They held:
  - save() in stop.awk removed a lesson file once it held no lesson, whatever else a person had written in it.
  - once_rewrite wrote through any link, even one leading outside the project.
  - It also copied the old file into its temp file before writing the new text.
- stop.awk now deletes a lesson file only when nothing but the plugin's own lines (its heading and note, its paths: frontmatter, blank lines) is left. Otherwise it keeps the file without the lesson. Lines in a DO NOT EDIT block of a lesson file are written back as they were; a secret found there is reported, not removed.
- endings.sh has a new once_inside check, which follows links to see whether a path stays inside the project.
  - An instruction file that leads outside is left out altogether, and once_rewrite refuses to write one.
  - A lesson file is not written or removed when its folder leads outside.
  - The self-check turns once off for the session when .claude, .claude/once or .claude/rules leads outside.
- once_rewrite no longer copies the old text: it makes an empty private sibling file, writes the new text, sets the old file's mode (stat, GNU or BSD form), and renames it over.
- My first run of the tests broke almost everything: the new check reused the variable names _d and _n of the code that calls it. I renamed them, and the tests passed.
- New tests in tests/endings.test.sh:
  - a CLAUDE.md linking to a file outside stays untouched;
  - a .claude/rules folder linking outside turns once off and gets nothing;
  - a once.md with a person's lines and a DO NOT EDIT block keeps them when its last lesson ends;
  - plugin-only files are still deleted;
  - a rewrite keeps mode 640 and never runs cp: a cp on PATH that records its calls saw none.
- The matrix passed on the Mac (6 cells), the ARM Ubuntu image (24) and the ARM Alpine image (4). I commit this part now.

**Files changed:**

- solution/lib/stop.awk
- solution/lib/endings.sh
- solution/lib/base.sh
- solution/lib/selfcheck.sh
- tests/endings.test.sh
- .worklog/2026-12-07T210440Z-part2-keep-what-people-wrote.md

**Where it stands:** not finished. Parts 1 and 2 are committed; parts 3 and 4 come next in this reply.
