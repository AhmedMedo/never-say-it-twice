**Their words:**

(no new message from the person since the last entry; this entry closes part 3 of the same brief)

**What I did:**

- I checked each part 3 finding in the code, and each held:
  - lessons.awk compared a rules file's first line with "---" before taking off a CR, so a path file with CRLF line ends had no paths. The session-start sweep then moved its lesson into a second file.
  - A name with no dot, such as Dockerfile, became the folder glob Dockerfile/**.
  - S5b's answer check passed an answer with the two tools swapped.
  - S7's scanner took a file grep could not read for a clean one.
- The CR is now taken off first. A name with no dot stays a file when the project has a file of that name with something in it. I asked test(1) once per path, because mawk stops dead when awk reads a folder; I tried it under awk, mawk, original-awk, gawk and busybox awk.
- S5b now reads each answer line for the first folder and the first tool it names: api/ must give dprint, web/ Prettier, never the other way. The 9 saved session-2 answers all pass this reading; two swapped answers I made up fail it. I did not run S5b live again.
- S7 now requires .claude/, CLAUDE.md and the session's debug log to be readable and each fake value to be known. A grep error counts as a failure. I did not run S7 again after this change.
- The time allowed for the last item, so a cmd stop of a lesson whose applies names folders now holds only where the command runs in one of them. The folder comes from the hook input's cwd, after any cd before the command in the line. It still holds when the folder can't be told (no cwd, cd to a variable).
- The review's sibling case also showed that the same rule text noted for web/ moved the api/ lesson out of once-api.md. I removed that move: a lesson changes scope only through replaces:. The lint now flags the same words only where they hold alike, or when one of them holds everywhere, so two sibling packages are not called duplicates. I updated the one test in tests/clean.test.sh that expected the old move.
- New tests:
  - a CRLF path file, in tests/scope.test.sh; it fails on the old lessons.awk;
  - the Dockerfile stop, and the sibling packages (npm install in api/, web/, the root, after cd api or cd web, with no cwd, after cd $PKG, and the same rule text in both folders), in tests/teeth.test.sh.
- The matrix passed on the Mac (6 cells), the ARM Ubuntu image (24) and the ARM Alpine image (4). I commit this part now.

**Files changed:**

- solution/lib/lessons.awk
- solution/lib/base.sh
- solution/lib/stops.awk
- solution/lib/stop.awk
- scenarios/s5b-narrower.sh
- scenarios/s7-secret.sh
- tests/clean.test.sh
- tests/scope.test.sh
- tests/teeth.test.sh
- .worklog/2026-12-07T211804Z-part3-small-fixes-and-scoped-stops.md

**Where it stands:** not finished. Parts 1 to 3 are committed; part 4 (the README, the shot list and ./check) comes next in this reply.
