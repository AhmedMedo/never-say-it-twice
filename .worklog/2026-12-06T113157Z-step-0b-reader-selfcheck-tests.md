# Step 0b: JSON reader, self-check, unit-test matrix and CI workflow

## Their words

```text
proceed
```

## What I did

- I took "proceed" as the go-ahead for step 0b of the plan (the brief, outside the repo), and did that step only. They had not pushed yet, and I left the S1 prompt as it was.
- A helper agent (web-fetch) read the SessionEnd part of the Claude Code hooks docs and told me what it found. The input has `session_id` and `reason`, and there is a 1.5 second budget. The docs say a longer `timeout` raises that budget, up to 60 seconds, which differs from the plan's note.
- I tried `brew install mawk gawk` on the Mac. The permission check refused it, so I installed nothing on the Mac. Instead I built two local Docker images, Ubuntu and Alpine, with the same packages the workflow installs, and ran the Linux tests there.
- Before writing the reader, I probed the awk features it depends on, in macOS awk, mawk, gawk --posix, original-awk and busybox awk. All passed.
- I wrote `solution/lib/json.awk`, the JSON reader, and 41 tests for it. The tests include three messages of about 210 KB each.
- I wrote `solution/lib/base.sh` (helpers) and `solution/lib/selfcheck.sh`. The self-check chooses the awk and checks git, the temp folder, `.claude/`, mktemp and cksum. It turns the plugin off for the session when no awk works or `.claude/` can't be written.
- The `doctor` command prints the self-check's result. The plugin also keeps that result as a one-line summary in `.claude/once/state`.
- The hook input stays in memory and is never written to disk. A new SessionEnd hook deletes the session's scratch folder.
- I added 49 self-check tests, the `tests/run` matrix runner, and `.github/workflows/tests.yml` for macOS, Ubuntu and Alpine.
- Results: every combination of shell and awk passes, 3 on the Mac, 24 on Ubuntu and 4 on Alpine. The 210 KB message reads in 0.00 to 0.09 s.
- One live session through try-plugin showed the protocol in Claude's context, the state line written, and SessionEnd removing the scratch folder.
- I reworded comments that repeated phrases from the plan, and checked that the commit message has none.
- `./check` gives one FAIL, because the README is still the kit's.
- I committed f18ada1 with the previous work-log entry, which I added without opening it. I did not push.

## Files changed

- `solution/lib/json.awk`, `solution/lib/base.sh`, `solution/lib/selfcheck.sh` (new)
- `solution/hooks/once.sh`, `solution/hooks/hooks.json`
- `tests/lib.sh`, `tests/run`, `tests/json.test.sh`, `tests/selfcheck.test.sh` (new)
- `.github/workflows/tests.yml` (new)
- `.worklog/2026-12-06T010019Z-git-fixed-step-0a.md` (committed, not changed)
- this entry, not committed yet

## Where it stands

- Step 0b passes locally on all three systems, but the GitHub workflow has not run yet. It runs after they push, and the step closes only when it is green on all three.
- macOS with mawk and gawk was not tested on the Mac, because the brew install was refused; the macOS job in the workflow installs them.
- Waiting for them to read the work log and push. Step 1 is not started.

Me: by "proceed" I meant step 0b of my plan only: the reader, the self-check and the test matrix.
