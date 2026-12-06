# x86_64 images only at the end of a step

## Their words

```text
From now on, run the x86_64 images only at the end of a step, before the commit. While working, the ARM images and the Mac are enough. GitHub Actions also runs x86_64 on every push.
```

## What I did

- I took it on as a working rule: while working, the unit tests run on the Mac and in the two ARM Docker images. The two x86_64 images run once at the end of a step, before its commit.
- I saved this rule as a note for later sessions.
- The run that is going now (S7 three times, S1 three times, and the matrix including x86_64) started before this message. It is the last check before step 1's commit, so it already fits the rule. I left it running.
- I changed no code and made no commit.

## Files changed

- this entry, not committed yet

## Where it stands

- Step 1 is not finished: waiting for S7, S1 and the matrix to finish. Then I commit the last S7 fix with the open work-log entries and report.
