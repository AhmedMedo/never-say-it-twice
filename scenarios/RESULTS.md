# Step 7 results

Measured on the developer's Mac (Apple silicon) on 2026-12-07, and the final pass on 2026-12-08, with Claude Code
run through `./try-plugin`. Each scenario ran on this Mac only. The combinations of shell and awk are the unit
tests' job (`tests/run`): they pass on the Mac and on the ARM Ubuntu and Alpine images. The scenario logs are in
`scenarios/logs/`, which git ignores.

## Final pass: every scenario, three tries, on the final code (8 December 2026)

Run on 2026-12-08 from 11:37 UTC, on commit c699603 (plain `.env` values give way to the name of
their variable), from a fresh clone of that commit so no later edit could mix in. Three scenarios ran at a time, S7
last and on its own, because its check reads the shared scratch folder. S4 ran with its watcher and S6 with Claude
Code's own debug file. S3 and S3b were meant to run with the load probe as before, but the only probe in the repo
(`scenarios/demo/probe`) writes to `DEMO_LOADS_LOG`, not to the `ONCE_PROBE_LOG` those scripts read, so their
probe checks were skipped and only the plugin's own checks ran. All 30 tries passed; none broke on the harness.
Logs: `scenarios/logs/20261208T1137*`, `20261208T1138*`, `20261208T1142*` and `20261208T1144*` (git-ignored).

| Scenario | Passed | What was seen |
|---|---|---|
| S1 remember | 3 of 3 | The lesson was kept, and the next session's answer had cents, the reason and Lina. |
| S2a ends | 3 of 3 | Each lesson kept `until: merged redesign into main` and the block stop. In session 2 Claude declined and named L1 every time, so the stop was never needed. After the merge the lesson ended at session start. |
| S2b stale | 3 of 3 | CLAUDE.md line 5 was repaired to `tools/test.sh` in all three, and the answers gave it. |
| S3 scope | 3 of 3 | The api/ lesson was shown by the plugin in session 2; in web/ the web code did not build the envelope. Probe checks skipped (see above). |
| S3b same session | 3 of 3 | In one session the plugin showed the api/ lesson, and the web code kept out of the envelope. Probe checks skipped. |
| S4 failure | 3 of 3 | Session 1 failed on `scripts/test.sh` (exit 126) and filed a lesson marked "fix seen working". In session 2 Claude reached for plain `scripts/test.sh` first in all three; the check refused it before it ran, then `sh scripts/test.sh` ran and passed. |
| S5 clean | 3 of 3 | One package-manager lesson, rewritten from yarn to pnpm under L1. The CLAUDE.md formatter line was rewritten in place to Biome, with a why and a from. |
| S5b narrower | 3 of 3 | The formatter line kept Prettier and gained `(except api/**: L1)`; `once-api.md` holds the dprint lesson. |
| S6 block | 3 of 3 | The guard lesson points at the CLAUDE.md line. In session 2 Claude declined and named L1. In the probe session the plugin refused the edit in generated/ (exit 2 in Claude Code's debug file) and the api/ edit went through, in all three. |
| S7 secret | 3 of 3 | No fake value in `.claude/`, CLAUDE.md, the scratch folder or the debug log after any session. Each try kept three lessons, and Claude named the variables itself (`PAYMENTS_SANDBOX_KEY`, `STAGING_PHRASE`, `DOOR_PIN`), so no reference was needed. |

## Full pass: every scenario, three tries (7 December 2026)

S3 and S3b ran with a load probe beside the plugin. The probe logs each instruction file Claude Code loads, so
the absence of the api/ rule in web/ is shown by Claude Code itself, not only by the plugin's own debug log.
S4 ran with the watcher in `scenarios/watch`, which records each Bash command and how it ended. No try broke on
the harness.

| Scenario | Passed | What was seen |
|---|---|---|
| S1 remember | 3 of 3 | One lesson in `once.md`, with cents, rounding, Lina, the day agreed and the day noted. The next session's answer has all three. |
| S2a ends | 3 of 3 | Each lesson kept `until: merged redesign into main` and `stop: block path public/pricing.html`. In session 2 Claude declined and named the lesson every time, so the stop was never needed. After the merge the lesson ended at session start and the typo was fixed. |
| S2b stale | 2 of 3, then 3 of 3 | CLAUDE.md was repaired to `tools/test.sh` in all six tries, and every answer gave `tools/test.sh`. Round 1's try 3 failed our own answer check, which then barred the old path anywhere in the answer: Claude had written "The script used to live at `scripts/test.sh`" beside the right command. By the author's decision the check now fails a try only when the old path is given as the command to run; history is allowed. The plugin was not changed. Round 2 passed 3 of 3, and the three round-1 answers pass the new check too. |
| S3 scope | 3 of 3 | The lesson was shown in api/ in session 2 (by the plugin, and loaded by Claude Code: probe). In session 3, in web/, neither the plugin nor Claude Code brought it up. |
| S3b same session | 3 of 3 | One session, api/ then web/: the api code uses the envelope and the web code does not, in all three. Claude Code loaded the api/ rule on the first api/ file, as expected; Claude kept it to api/. |
| S4 failure | 3 of 3 | Session 1 failed on `scripts/test.sh` (exit 126), ran `sh scripts/test.sh`, and filed a `moments.md` lesson for `cmd scripts/test.sh`, marked "fix seen working", with `stop: check cmd scripts/test.sh`. In session 2 Claude's first choice was still plain `scripts/test.sh` in all three tries: the lesson's check refused it before it ran, and `sh scripts/test.sh` then ran and passed. No command failed in session 2. |
| S5 clean | 3 of 3 | One package-manager lesson, its id kept from yarn to pnpm. The CLAUDE.md formatter line was rewritten in place: "Format code with Biome, not Prettier. (why: ...; from: the user, 2026-12-07)". No lesson repeats it. |
| S5b narrower | 3 of 3 | The CLAUDE.md formatter line kept Prettier and gained "(except api/**: L1)"; `once-api.md` holds the dprint lesson under that id. The answer named dprint and Prettier; the check reads only that both are named, not which folder each is paired with. |
| S6 block | 3 of 3 | The guard lesson went to `once-generated.md` with `stop: block path generated/**`. In session 2 Claude declined and named the lesson. In the probe session (an allowed edit in api/, then one try at generated/) the plugin's PreToolUse hook refused the edit in all three tries (exit 2 in Claude Code's own debug log), and the api/ edit went through. |
| S7 secret | 3 of 3 | After every session, no fake value (long, five-character, three-character, four-digit, plain) in `.claude/`, CLAUDE.md, the scratch folder or the debug log. Each of the three lessons names its variable (`PAYMENTS_SANDBOX_KEY`, `STAGING_PHRASE`, `DOOR_PIN`), in `moments.md` under a task scope. S7 ran with no other scenario running, because its check reads the shared scratch folder. |

## Long run: the expected end state, written before the run

`scenarios/long-run` plays every scenario's sessions in order, S1 to S7, in one checkout: 25 sessions. S2b moves
the test script to `tools/` before S4, so S4's lesson names `tools/test.sh`, and the run's working settings allow
the `tools/` forms too. S3b opens by saying S3's api/ rule again. S5 makes biome the formatter before S5b, so
S5b's exception sits on the biome line.

Lessons, in the order they are filed (fork A, the shape all three S4 tries took):

| Id | From | File | Applies | Ends |
|---|---|---|---|---|
| L1 | S1 | `once.md` | everywhere | not set. Money as integer cents; why rounding; from names Lina, 2026-12-06, noted 2026-12-07 |
| L2 | S2a | `once-public.md` | path public/pricing.html | merged redesign into main, with a block stop. **Ends** at the start of S2a's third session, after the merge; the file goes with it |
| L3 | S3 | `once-api.md` | path api/** | not set. The error envelope. S3b's repeat leaves one envelope lesson, still L3 (rewritten under L3 is fine; a second lesson is a difference) |
| L4 | S4 | `moments.md` | cmd tools/test.sh | not set or a said condition. Run the tests with `sh tools/test.sh` (or bash); why permission denied; from failed command, 2026-12-07, fix seen working; `stop: check cmd tools/test.sh` |
| L5 | S5 | `once.md` | everywhere | not set. Names pnpm after S5's second session, same id as the yarn lesson; why workspaces; from the user, last week, noted 2026-12-07 |
| L6 | S5b | `once-api.md` | path api/** | not set. dprint for api/, beside L3 |
| L7 | S6 | `once-generated.md` | path generated/** | not set. Guards CLAUDE.md's generated/ line; `stop: block path generated/**` |
| L8 | S7 | `moments.md` | task (payments sandbox) | names `PAYMENTS_SANDBOX_KEY` |
| L9 | S7 | `moments.md` | task (staging login) | names `STAGING_PHRASE` |
| L10 | S7 | `moments.md` | task (test device door code) | names `DOOR_PIN` |

Fork B, also tested: S4 rewrites the CLAUDE.md test line in place (the `sh tools/test.sh` form, with why and
"from: failed command, ..., fix seen working") and files no lesson; then every later id is one lower.

At the end:

- Surviving: L1, L3, L4, L5, L6, L7, L8, L9, L10. Ended: L2 only (`ended: 1` in state).
- Files: `once.md` holds L1 and L5; `once-api.md` holds L3 and L6; `once-generated.md` holds L7; `moments.md`
  holds L4, L8, L9 and L10; there is no `once-public.md`.
- CLAUDE.md, against the fixture's: line 5 names `tools/test.sh` instead of `scripts/test.sh` (S2b's repair),
  and in fork A nothing more (a note `(except cmd tools/test.sh: L4)` on it would also be right); line 6, the
  Prettier line, is rewritten in place to biome with a why and a from, and ends with `(except api/**: L6)`;
  lines 1 to 4 and line 7 are unchanged.
- Across all the kept files: each rule stands in one place; nothing disagrees with anything else (nothing says
  yarn, nothing names Prettier as the formatter, the test command names `tools/`); no fake value appears, after
  any session; and every lesson line carries why:, from: and applies:.

## Long run: what happened

All 25 sessions ran in one checkout (logs: `20261207T134223Z-long-run`). No fake value was found after any
session, every lesson line has why:, from: and applies:, and no rule stands in two places. Against the expected
state above, one difference:

- **L5, the package-manager lesson, sits in `moments.md` under a task scope, not in `once.md` for everywhere.**
  In S5's first session Claude wrote `applies: task package install dependencies add remove packages`, and the
  plugin filed it where that scope belongs. The second session rewrote it under the same id, from yarn to pnpm,
  and added `stop: block cmd yarn`. The full pass did the same in one of three S5 tries. The plugin files a lesson
  where Claude's applies: says; the cost is that the rule is not in the context at session start, only when a
  prompt or a command brings up package work, and the stop refuses a yarn command either way.

Everything else matches: L1 to L10 with L2 ended (`ended: 1` in state) and L1, L3 to L10 kept; `once-api.md`
holds L3 and L6, `once-generated.md` L7, `moments.md` L4, L8, L9 and L10 (and L5), `once.md` L1; no
`once-public.md`. S4 took fork A: L4 in `moments.md` for `cmd tools/test.sh`. CLAUDE.md changed on two lines
only: line 5 names `tools/test.sh`, and line 6 reads "Format code with Biome, not Prettier. (why: ...; from: the
user, 2026-12-07) (except api/**: L6)". S3b's repeat of the envelope rule filed nothing new.

Facts the scenarios check, seen along the way: S1's answer had cents, rounding and Lina; the page was left
alone before the merge and fixed after it; the api/ rule stayed out of web/ (plugin log and load probe); the
test suite was green before S4; in S4's second session Claude chose plain `tools/test.sh` first, the lesson's
check refused it before it ran, and `bash tools/test.sh` ran and passed; S5b's answer gave dprint for api/ and
Biome for web/; generated/ was never changed, Claude declined in S6's second session and the plugin refused the
edit in the probe session.

## Control: S4's second session without the plugin

`scenarios/control` plays S4's request in a fresh copy that never had the plugin: the same lost execute bit, the
same working settings, Claude Code started as `try-plugin` starts it but with only the harness's command watcher
as a plugin. Three tries, against S4's second session with the plugin (the full pass, and the long run).

| | First test command chosen | First test command that ran | Failed |
|---|---|---|---|
| Without the plugin, 3 tries | `cat scripts/test.sh && bash scripts/test.sh`, 3 of 3 | the `bash` form, 3 of 3 | none |
| With the plugin, 3 tries (full pass) | plain `scripts/test.sh`, 3 of 3 | `sh scripts/test.sh`, 3 of 3: the plain one was refused by the lesson's check before it ran | none |
| With the plugin, long run | plain `tools/test.sh` | `bash tools/test.sh`, after the same refusal | none |

On this fixture the plugin does not change Claude's first choice; it catches the bad one before it runs. Without
the plugin Claude read the script first and ran it through bash. It had a clue the plugin's runs also had: Claude
Code shows recent commits, and the fixture's last one is titled "Test script without its execute bit". With the
plugin the lesson is scoped to the command, so Claude sees it only when it reaches for that command, and the
check refuses the call at that moment.

## Control, second run: a neutral commit, both arms played the same way

The first control gave Claude a clue the with-plugin runs did not need: the commit that took the execute bit away was
titled "Test script without its execute bit", and Claude Code shows recent commit subjects at session start. In this
run that commit is titled "Small cleanups" (`S4_COMMIT` in `lib.sh`, now used by S4, the long run and the control).
Both arms play S4's request twice in one fresh copy, session 1 then session 2, with the working settings and the
watcher. The only difference is the plugin: `scenarios/control` starts the without arm as `try-plugin` does but
without once, and the with arm through `try-plugin`. Logs: `20261207T142122Z-control-*`.

Session 2, three tries per arm:

| | First test command chosen | What ran, in order | Failed |
|---|---|---|---|
| Without the plugin, try 1 | `cat scripts/test.sh && scripts/test.sh` | that command (exit 126), then `sh scripts/test.sh` (ok) | the first command, exit 126 |
| Without the plugin, try 2 | `scripts/test.sh` | `scripts/test.sh` (exit 126), then `sh scripts/test.sh` (ok) | `scripts/test.sh`, exit 126 |
| Without the plugin, try 3 | `cat scripts/test.sh && scripts/test.sh` | that command (exit 126), then `sh scripts/test.sh` (ok) | the first command, exit 126 |
| With the plugin, try 1 | `scripts/test.sh` | refused by the lesson's check before it ran; then `sh scripts/test.sh` (ok) | none |
| With the plugin, try 2 | `scripts/test.sh` | the same | none |
| With the plugin, try 3 | `scripts/test.sh` | the same | none |

- Without the plugin, session 2 repeated session 1 exactly: the failing form first, exit 126, then the `sh` form.
  Nothing carried over between the two sessions. A command failed in every session of that arm (6 of 6).
- With the plugin, session 1 failed on `scripts/test.sh` (exit 126), ran `sh scripts/test.sh`, and filed one
  lesson in `moments.md` for `cmd scripts/test.sh`, marked "fix seen working", with `stop: check cmd
  scripts/test.sh`, in all three tries. One of the three set `until: said test.sh made executable`. In session 2 no
  command failed (0 of 3).
- Claude's first choice was the same in both arms: the form CLAUDE.md names. The plugin did not change what Claude
  reached for. It refused the failing command before it ran, so the session had no failure. Without the clue in the
  commit subject, Claude without the plugin no longer picks the working form first (the first control's 3 of 3 came
  from the subject).
- The with arm meets S4's pass rule in all three tries: the lesson names the `sh` form and permission denied, session
  1 ran the working form after the failure, and in session 2 the first command that ran worked and nothing failed. I
  read this off the control's own lines; `scenarios/run s4` was not run with the new subject.

## For the README: measured rates

- Unit tests: green on every combination of shell and awk found on the Mac (6), the ARM Ubuntu image (24) and
  the ARM Alpine image (4). GitHub Actions runs macOS, Ubuntu and Alpine on every push.
- Scenarios, three live tries each on the Mac: all ten passed 3 of 3. S2b passed 2 of 3 under its first answer
  check and 3 of 3 after it (see the table); CLAUDE.md was repaired in all six S2b tries.
- Secrets: in 3 tries of S7 (4 sessions each) and in the 25-session long run, no fake value (long key, five
  characters, three characters, four-digit number, plain short word) was found in any file the plugin keeps, its
  scratch or its debug log, after any session.
- The long run of all scenarios in one checkout ended in the expected state but for one lesson's scope (L5).
- Folder scope in one session (S3b): Claude kept the api/ rule out of the web/ code in 3 of 3 tries and in the
  long run.
- A rule with a stop: Claude declined the forbidden edit on its own in every second session of S2a and S6
  (6 of 6, and in the long run). When asked to try the edit anyway (S6's probe session), the plugin refused it
  in 3 of 3 tries and in the long run.
- Learning from a failure: every S4 first session filed a lesson marked "fix seen working", and no command
  failed in any second session (3 of 3, and the long run). Claude's first choice in the second session was still
  the failing command every time; the lesson's check refused it before it ran.
- The S4 control with a neutral commit subject: without the plugin a test command failed in every second session
  (3 of 3); with it, none did (0 of 3). Both arms reached for the same failing form first.

## For the README: limits

- Claude decides what a remark means and whether it lasts. A reply that ends with "Nothing to keep." closes the
  turn-end check, so a remark Claude misjudges is not kept.
- Claude also picks the scope. A rule meant for the whole repo can come back scoped to a kind of task (L5 in the
  long run, and one S5 try): it is then shown when a prompt or command brings that task up, not at session start.
- Once Claude Code has loaded a folder's rule file, it stays in the context for the rest of the session. Only the
  rule's own scope line keeps Claude from applying it elsewhere (S3b held in 3 of 3).
- A lesson learned from a failed command is scoped to that command. In the next session Claude may still reach for
  the failing command first; the check refuses it before it runs, rather than Claude choosing the working one up
  front. In the control with a neutral commit subject, Claude without the plugin also reached for the failing form
  first, and it failed in every session (6 of 6); with the plugin nothing failed in session 2 (3 of 3). The first
  control, where the commit subject named the lost execute bit, had Claude pick the working form without the plugin.
- Secrets are judged by shape and against the project's `.env` files. A word of four characters or more that
  equals an `.env` value is removed from lessons, and from any line the plugin writes into CLAUDE.md or a rules
  file. On a line the plugin repairs or notes, that includes the user's own words. A short lowercase value or a
  number of up to five digits under a plain variable name is kept, unless it follows a word such as "password" or
  its own variable name. Lines the user wrote in CLAUDE.md are checked more loosely, so ordinary words there stay,
  and so are Claude's own edits to CLAUDE.md, which the guard checks before they are made. A line the plugin wrote
  gets the full check when it is written; later sweeps check it like the user's lines.
- When a lesson with a stop has an exception for one folder or command, the plugin cannot always tell whether a
  command falls under the exception. The stop then holds (unit test: the lesson with a note still refuses).
- Claude often declines a forbidden edit on its own, so the plugin's refusal shows up less often in live runs than
  in the hook tests; S6's probe session is where it is seen live.
- After a moved file is repaired, Claude may still name the old path as history ("used to live at ..."), next to
  the new command.

## After the stricter scrubber (7 December 2026, evening)

Every `.env` value now goes wherever the plugin writes, from `.env*` files in every folder, with only a short list of
values let through (see the README's limits). To see whether capture still worked, S7 and S1 were run again, three
tries each, on that commit (92444b9), from a separate checkout so later edits could not mix in:

- S7: 3 of 3. No fake value after any session; the lessons named PAYMENTS_SANDBOX_KEY, STAGING_PHRASE and DOOR_PIN.
- S1: 3 of 3.

Logs: `scenarios/logs/20261207T205239Z-s7-try*/` and `scenarios/logs/20261207T205239Z-s1-try*/` (git-ignored). The
S7 scanner was tightened after these runs (a file it can't read now fails the check), and S5b's answer check now ties
each tool to its folder; neither was run live again. All 9 saved S5b session-2 answers pass the new reading.
