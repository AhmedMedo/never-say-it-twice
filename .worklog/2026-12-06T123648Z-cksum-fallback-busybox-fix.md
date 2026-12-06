# Step 0b fix: the cksum fallback under busybox awk

## Their words

```text
Start of a fix for step 0b. The GitHub workflow is green on macOS but red on ubuntu and alpine, and every failure is the same test: "FAIL cksum fallback: a number". It fails in every cell that uses busybox awk, and on Alpine plain awk is busybox awk, so all 4 Alpine cells fail. The JSON reader passes 41/41 everywhere.

I checked the cause on a Linux machine: busybox awk's printf "%d" can't print numbers above 2^31, and the fallback in once_cksum (solution/lib/base.sh) ends with printf "%d\n", h, where h can reach about 4.3 billion. With "%.0f" busybox prints the right number.

Fix:
1. In once_cksum, print the hash with "%.0f" instead of "%d". Change nothing else in the hash.
2. Add a test that the fallback prints the same number for the same input under every awk in the matrix, so a difference between awks fails the test.
3. Run the full matrix locally, including busybox awk in the Ubuntu and Alpine images, and show me the summary lines.

Commit, don't push. I read the work log and push myself.
```

## What I did

- I found why my local matrix had passed: this Mac and its Docker images are arm64. There, busybox awk's printf "%d" stops at 2147483647, which is still a number. On x86_64, which the GitHub runners use, it prints -2147483648. I checked both with a probe.
- I ran the fallback hash with "%.0f" under every awk on the Mac and in both images, for six inputs, and checked the results against the same hash written in Python. All matched, including non-ASCII bytes.
- I added five tests to `tests/selfcheck.test.sh` that expect those numbers, so every awk in the matrix must print the same ones. Before the fix they failed under busybox awk.
- I changed `printf "%d\n", h` to `printf "%.0f\n", h` in `once_cksum` and changed nothing else in the hash.
- I built x86_64 copies of the Ubuntu and Alpine test images, run under emulation. With the committed code they fail like the workflow did: 4 of 4 Alpine cells and the 4 Ubuntu cells with busybox awk, all on "cksum fallback: a number".
- With the fix, every cell passes: Mac 6 of 6, Ubuntu arm64 24 of 24, Alpine arm64 4 of 4, Ubuntu x86_64 24 of 24 and Alpine x86_64 4 of 4. The Mac now has gawk, so it has 6 cells instead of 3.
- `./check` gives one FAIL, because the README is still the kit's.
- My entries from the last two replies are no longer in `.worklog/`, and their step 0b entry is committed and pushed. I left `.worklog/` as I found it, apart from this entry.
- I committed the fix, the tests and this entry. I did not push.

## Files changed

- `solution/lib/base.sh`
- `tests/selfcheck.test.sh`
- this entry

## Where it stands

- Fixed and passing locally on arm64 and x86_64. The workflow should turn green on Ubuntu and Alpine once they push; step 0b closes when it is green on all three.
- Waiting for them to read the work log and push. Step 1 is not started.
