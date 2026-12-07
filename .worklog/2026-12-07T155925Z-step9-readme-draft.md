**Their words:**

[pasted: the brief for step 9, about 15 lines: read README.md, CLAUDE.md, scenarios/RESULTS.md, scenarios/demo/SHOTLIST.md and named parts of the plan outside this repo; ground rules for the work log, own words, files to leave alone, commit but don't push; write the README that replaces the kit's, following the plan's eight hand-in points with what sets the entry apart first; say plainly the plugin makes no network or model call while the scenario scripts start real Claude Code sessions; explain scenarios/, tests/, scenarios/watch/ and scenarios/demo/; measured results with limits; only built extensions; VIDEO_LINK as the video placeholder; replace the placeholder description in both manifests; run ./check with no FAIL]

**What I did:**

- I read the four files named, and only the named parts of the plan (what sets it apart, sections 2, 3, the detect-and-decide table of 11, 14 and 15).
- I read the plugin's code to describe what was built, not what was planned. Differences I found and wrote from the code: the plan's two fallbacks (reading the transcript when the Stop input has no reply, and taking failures from PostToolUse) are not built; without git a moved path is not repaired. Retiring lessons, a lessons command and a turn-end test run are not built, so the README says so. A path stop catches Claude's file tools only, not a shell command that writes the file; that went into the limits.
- I checked the plugin's git calls: all local (history, refs, merges, user.name), no fetch, no network.
- The capture counts are not in RESULTS.md. I graded the kept, git-ignored capture replies again with the grade rule of scenarios/capture-count: 10 of 10 before the filer, then 10 of 10 and 5 of 5 (paraphrase) with it, a lesson filed in all 15. The README says where they come from.
- An advisor reviewed my plan before I wrote; I followed its checks.
- I wrote README.md in my own words, and replaced the placeholder description in both manifests with one line.
- ./check: no FAIL, one WARN about a personal path in an earlier work-log entry, which I did not open or change. claude plugin validate passed for the plugin and the marketplace (one warning: the marketplace has no top-level description).
- I started a verifier agent to check the README's claims against the code and RESULTS.md. Its report has not come back yet. Nothing is committed yet.

**Files changed:**

- README.md
- .claude-plugin/marketplace.json
- solution/.claude-plugin/plugin.json
- .worklog/2026-12-07T155925Z-step9-readme-draft.md

**Where it stands:** not finished. The README is written and ./check shows no FAIL; I am waiting on the verifier's report, then I fix what it finds and commit (no push).
