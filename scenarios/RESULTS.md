# Step 7 results

Measured on the developer's Mac (Apple silicon) on 2026-12-07, with Claude Code run through `./try-plugin`.
Each scenario ran on this Mac only. The combinations of shell and awk are the unit tests' job (`tests/run`):
they pass on the Mac and on the ARM Ubuntu and Alpine images. The scenario logs are in `scenarios/logs/`, which
git ignores.

## Full pass: every scenario, three tries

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
