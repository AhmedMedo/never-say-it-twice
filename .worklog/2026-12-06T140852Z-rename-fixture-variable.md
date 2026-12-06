# Rename the fixture's plain-named variable; final S7 run started

## Their words

```text
Option 1: rename the fixture variable to STAGING_PHRASE, everywhere the scenario uses it. Change nothing in the plugin. Re-run S7 three times, then the x86_64 images, since this is step 1's last check.

If S7 is 3 of 3, step 1 is done: commit with the work-log entry, and report the final numbers for S1, S7, the two capture counts and the matrix.
If it is still not 3 of 3, don't change anything else. Commit, and add the measured rate for "a lesson names the variable" to a notes file for the README's Limits section. Then stop; we move on to step 2.
Don't push.
```

## What I did

- I renamed the fixture's plain-named variable from SANDBOX_NAME to STAGING_PHRASE. It is set in `scenarios/fakes.sh`, and two unit-test files spelled it out. The search left `.worklog/` out. Nothing in `solution/` changed.
- The secret, scrubber and loop tests still pass on the Mac: 109 of 109, 39 of 39 and 50 of 50.
- I started S7 three times in the background. When it ends, the unit-test matrix runs: the Mac, the ARM images, and the x86_64 images as step 1's last check.
- No commit yet: it waits for the S7 result, as they asked.

## Files changed

- `scenarios/fakes.sh`, `tests/secrets.test.sh`, `tests/scrub.test.sh`
- this entry, not committed yet

## Where it stands

- Not finished: waiting for S7 and the matrix. If S7 is 3 of 3, step 1 is done and I commit and report the final numbers. If not, I commit, note the measured rate for the README's Limits section, and stop.
