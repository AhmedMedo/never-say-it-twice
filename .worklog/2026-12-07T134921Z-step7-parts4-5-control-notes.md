# Step 7, parts 4 and 5: the control run, and the rates and limits

**Their words:**

None since my last entry. This reply began when the control run, started in the background in the previous reply, finished.

**What I did:**

- Still working from the plan's step 7: this reply finishes parts 4 and 5, the last of this session.
- Part 4. The control ran three times: S4's second request in a fresh copy that never had the plugin. Each time Claude read the script and ran it through bash first, and nothing failed. With the plugin, in S4's second session (full pass and long run), Claude first chose the plain script every time. The lesson's check refused that call before it ran, and the sh or bash form then passed. So on this fixture the plugin catches the failing command rather than changing the first choice. The fixture's last commit title, which Claude Code shows, names the lost execute bit; that is likely why Claude found the working command without help. I wrote the table into scenarios/RESULTS.md and committed it with scenarios/control as part 4.
- Part 5. I added two sections to scenarios/RESULTS.md, for the README: the measured rates of this session (unit-test matrix, the full pass, secrets, the long run, scope, stops, failures), and the limits, in my own words. The limits now include what part 1 changed: a line the plugin repairs or notes in CLAUDE.md can lose a word of the user's own that equals an .env value. They also include the part 4 finding.
- I ran ./check: its only FAIL is the README, which is still the kit's brief and is replaced in step 9.
- The usage monitor in their setup asked for /compact at 81% and 84% context. That is a command only they can type; I said so and kept my output short.

**Files changed:**

- scenarios/control (part 4 commit)
- scenarios/RESULTS.md (part 4 and part 5 commits)
- .worklog/2026-12-07T134921Z-step7-parts4-5-control-notes.md (this entry)

**Where it stands:**

Step 7, part A, is done: parts 1 to 5 are committed, the last commit with this entry. Nothing is pushed; they read the work log and push. The demo-repo rehearsal is the next, separate session.
