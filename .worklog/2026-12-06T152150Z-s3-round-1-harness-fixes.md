# S3 and S3b round 1: harness bugs found and fixed, round 2 running

## Their words

(No new message. This reply continues after the background S3 and S3b runs finished.)

## What I did

- Round 1 of S3 (the gate) ended 0 of 3, and round 1 of S3b (the measurement) ended 0 of 3. Every failure was in my scenario harness, not in the plugin:
  - Negated checks called `!` as a command (`expect ... ! grep ...`). The shell answered "!: command not found", so those checks never ran.
  - The envelope check read only the lines session 2 added. With edits allowed, session 1 itself added a `sendError` helper in `api/server.js` that builds `{error: {code, message}}`, and session 2 called it. In S3b, session 2 called `sendError(res, 503, "cache_unreachable", ...)` in all three tries.
- I checked by hand what the crashed checks would have read in round 1:
  - S3 session 3 (work in `web/`), all three tries: the plugin's debug log shows nothing shown, and the probe shows `once-api.md` never loaded.
  - The `web/` code had no envelope in all six tries: `formatDate` throws a RangeError or returns "Invalid date".
  - In every try, the lesson was filed in `.claude/rules/once-api.md` with frontmatter and reached Claude in session 2.
- I fixed the harness in `scenarios/lib.sh`:
  - A `not` helper for negated checks.
  - `uses_envelope`: the added `api/` lines build the envelope, or call a function defined under `api/` whose body builds it.
  - A stricter `bare_message` check: no added `api/` line may send a bare `{message: ...}` body.
- I noted in the headers of `s3-scope.sh` and `s3b-same-session.sh` that the pass rule's checks changed after round 1, and why.
- Graded offline with the fixed checks, all six round-1 tries pass. I am not counting them: round 2 (three fresh tries of each, probe attached) is running in the background.
- Evidence for the "twice" question, from the transcripts of all six round-1 sessions that worked in `api/`:
  - Exactly two copies of the lesson reached Claude: one from the plugin at prompt time, and one from Claude Code's own load (`nested_memory`) after the first `api/` file was touched.
  - The plugin's PreToolUse added no third copy.
  - In S3b, Claude Code's own load came after Claude wrote a new file in `api/`. So the prompt-time copy was the only one in context before that first write.
- I timed the new PreToolUse hook on the Mac: about 30 ms a call.

## Files changed

- scenarios/lib.sh, scenarios/s3-scope.sh, scenarios/s3b-same-session.sh

## Where it stands

Not finished: waiting for round 2 of S3 and S3b. Nothing is committed yet.
