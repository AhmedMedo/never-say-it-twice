# once

A Claude Code plugin that remembers what a project agreed and why, shows each rule where it applies, ends it when
it stops being true, and refuses an action a rule forbids. It is plain `sh` and `awk`.

[![unit tests](https://github.com/AhmedMedo/never-say-it-twice/actions/workflows/tests.yml/badge.svg)](https://github.com/AhmedMedo/never-say-it-twice/actions/workflows/tests.yml)

Demo video (3 minutes): https://youtu.be/54FMncGDMwU

## What sets it apart

1. **It keeps lessons in a session where every permission prompt is refused.** Claude only writes a line of text at
   the end of its reply, and a hook writes the file. Nothing waits on an approval. The capture counts below were all
   measured in sessions whose settings grant no permission, so every tool call that needs approval is refused.
2. **The filing is plain code.** Claude decides what a remark means. From its `Noted:` line on, plain code
   files, scopes, ends and enforces the lesson: given the same reply, the same files, the same day, the same git
   facts and the same record of the turn's commands, it files it the same way every time. There is no extra model call: when the plugin needs Claude's answer, it keeps the same session going
   for one more turn. Capture itself still depends on Claude, so it is measured below, not promised.
3. **Nothing to install, nothing sent anywhere.** `sh`, `awk`, and git when the project has it. No library, no
   extra runtime, no model call, no network call. The unit tests run on macOS, Ubuntu and Alpine, once for each
   pair of shell and awk the test runner finds there.
4. **Every lesson explains itself.** Each line carries the reason, who it is recorded as coming from, and when. When a lesson refuses an
   edit, the refusal shows all of that, so you can see which rule fired and lift it if it is wrong.

## 1. What it does

1. You say something that should last, Claude ends its reply with a `Noted:` line, and a hook files it as a lesson.
2. A lesson for the whole project goes where Claude Code loads it every session; one for a folder, where Claude Code loads it only there.
3. A lesson for a command or a kind of task is shown by a hook when that comes up, not at session start (at most
   five scoped lessons for one prompt or tool call).
4. A lesson ends on its own condition (a date, a file, a merged branch, an event), and a path that moved is repaired.
5. A lesson can refuse an edit or a command; a failed command teaches one; a changed rule replaces its old line; no
   value of the project's `.env` files is kept: a secret is taken out, and any other value gives way to the name of
   its variable (see the limits for what that covers).

## 2. Install, and what it needs

In Claude Code:

```
/plugin install once --marketplace AhmedMedo/never-say-it-twice
```

From a terminal it is the same: `claude plugin install once --marketplace AhmedMedo/never-say-it-twice`. Or in two
steps: `/plugin marketplace add AhmedMedo/never-say-it-twice`, then `/plugin install once@never-say-it-twice`. The
plugin starts working in the next session you open.

Only `solution/` is installed. The other folders hold tests and the demo, and none of them is part of the plugin
(see [What else is in this repo](#what-else-is-in-this-repo)).

**What it needs.** macOS or Linux, a POSIX `sh`, one working `awk` (`awk`, `gawk`, `mawk`, `nawk` or `busybox awk`),
and the usual system tools such as `grep`, `find` and `date`. git is used when the project is a git work tree.
There is nothing to install: no Node, no Python, no jq.

**What it checks when a session starts.** It tries what the tools on the machine actually do, and never goes by the
name of the system. Then it decides:

| What it finds | What it does |
|---|---|
| no awk reads its three JSON test cases correctly | off for this session: Claude is asked to tell you once why, and no lesson is written (a set `ONCE_DEBUG` still gets one line) |
| the project's `.claude/` folder can't be written, or it, `.claude/once/` or `.claude/rules/` is a link that leads outside the project | the same |
| no scratch folder can be written anywhere | the same |
| git is missing, or the project is not a git work tree | on, but a moved path is not repaired, a `merged` condition is kept as `said` (it ends when you say the merge happened), and a lesson with no named speaker says "the user"; Claude is asked to tell you this once |
| the system temp folder can't be used | scratch goes to `.claude/once/tmp/`, which is git-ignored |
| `mktemp` or `cksum` is missing | a built-in fallback |

To see what it found on your machine, run `sh <plugin folder>/hooks/once.sh doctor` from the project's folder.

The badge at the top shows the GitHub Actions run of `tests/run` for the latest push: one job each on macOS, Ubuntu
and Alpine, each running the unit tests once per shell and awk pair it finds.

## 3. No model call, no network call, no library, no approval

- **The plugin itself makes no network call and no model call.** Its hooks run `sh` and `awk` over the hook's input
  and the project's files. Besides the usual system tools, the only program it runs is git, and only to read this
  project: whether it is a work tree, its tracked files and history (to find where a file moved), the branches and
  merges git already has (for a `merged` condition), and `user.name`. It never fetches, pulls or pushes. (In a
  partial clone, one made with `--filter`, git itself may download a missing object when history is read.)
- **No extra model call.** When the plugin needs Claude's answer (a remark with no `Noted:` line, a failed command
  with no lesson, a duplicate to settle), it does not call a model: its turn-end hook keeps the same session going
  for one more turn, once.
- **No library, no server, no extra runtime.** Every script it runs is in `solution/`.
- **No tool call has to be approved.** Claude writes plain text and the hook writes the lesson file, so a lesson is
  kept even when every permission prompt is turned down.
- **The scenario scripts are a different matter.** The scripts in `scenarios/` test the plugin by starting real
  Claude Code sessions (`claude -p`, started the way `try-plugin` starts it), and those sessions do reach Anthropic's API, on the
  account of whoever runs them. They are not installed with the plugin. The unit tests in `tests/` start no Claude
  session and make no network call.
- **Around the plugin, not in it.** Installing it from the marketplace downloads this repository from GitHub (that
  is Claude Code's doing), and the badge above is an image served by GitHub. The CI workflow in
  `.github/workflows/tests.yml` runs on GitHub's machines: it checks out the repository, pulls the `alpine:3.20`
  image, and installs shells, awks and git with Homebrew, apt and apk before it runs the unit tests.

## 4. What it writes, and where

The shared project memory it keeps is plain text inside the project.

| File | Holds | How it reaches Claude | Commit it |
|---|---|---|---|
| `.claude/rules/once.md` | lessons that hold everywhere | Claude Code loads it at session start | yes |
| `.claude/rules/once-<area>.md` | lessons for one area, under `paths:` frontmatter that lists its globs (such as `"api/**"`) | Claude Code loads it when Claude reads or edits a file there; the hook shows it when your prompt names a path there, or when Claude creates a new file there | yes |
| `.claude/once/moments.md` | lessons for a command or a kind of task | the hook shows a lesson when your prompt, a command Claude runs or a file it edits brings it up; once per session, and again after the context is compacted | yes |
| `.claude/once/state` | `key: value` lines: the next id, the self-check result, and counts (a rule said again, a stop that refused, the sessions a command failed in, kept by checksum) | never shown to Claude, and holds no text from the conversation | no |
| `.claude/once/.gitignore` | keeps `state`, scratch and the lock out of commits | not shown | yes |

It also changes lines in the project's own instruction files, `CLAUDE.md`, `.claude/CLAUDE.md` and the other files
in `.claude/rules/` (not a package's own `api/CLAUDE.md`): a path that moved, a line that a new rule replaces, a
line that ended, an `(except ...)` note when a narrower rule is added, and a secret taken out. A replaced line is
rewritten where it stands, with its why and from, when the new rule is plain and holds where that file does; when
the new rule has an end or a stop, or holds somewhere else, the old line goes and the rule is filed as a lesson. A
rule for one folder against a line that holds everywhere is an exception, not a replacement: the line stays and
gets the note (S5b: Prettier stays for the repo, `(except api/**: L1)`, dprint for `api/`). A block between
`<!-- DO NOT EDIT -->` markers is never changed. A file that is a link leading outside the project is never
written, and a rewrite never copies the old text into a temp file first: the new text goes into an empty file
beside the old one, which then takes its place. A lesson file is deleted only when nothing but the plugin's own
lines is left in it; a line a person wrote there keeps the file.

Outside the project it uses one private scratch folder per session under the system temp folder
(`$TMPDIR/once-<uid>/`, readable only by you). It holds the turn's flags, the ids of lessons already shown and the
turn's failed commands with secrets scrubbed out. It is deleted when the session ends, and a folder left behind is
swept at a later session start. It is not memory. If you set `ONCE_DEBUG` to a file path, the hooks also append a
debug log there, scrubbed, with lesson ids, file names and counts rather than what was said.

**Commit** the lesson files and `.claude/once/.gitignore`. A teammate who pulls the repo then gets the everywhere and
folder lessons from Claude Code itself, even without the plugin. Command and task lessons, and the stops, need the
plugin.

## 5. The six jobs

| Job | How once does it |
|---|---|
| Remember what was agreed, and why | Claude's `Noted:` line becomes a lesson with `why:` and `from:` (who said it, the day it was agreed, and the day it was noted when they differ). Claude Code loads it in later sessions. |
| Know when a rule stops applying | `until:` is checked by code at session start, at each turn end, and before a stop refuses anything: a date, a file gone or present, a file holding or lacking a text, a branch merged into its target. `said <event>` ends when you report the event. A path that moved in git is repaired in the lessons and the instruction files. |
| Apply a rule only where it belongs | Folder lessons sit in rules files with `paths:`, which Claude Code loads only for that folder. Command and task lessons are shown by a hook only when that command or task comes up. |
| Learn from what went wrong | A failed Bash command is recorded: its exit code and the command, never its output. Claude is asked what it taught, and the hook keeps the lesson only as far as the record supports it: "fix seen working", with a check on the failing command, when the working command ran in the same turn; "fix not verified", with no check, once the same command has failed in two sessions. |
| Keep the instructions clean | `replaces:` rewrites the old lesson under its id, or rewrites the old `CLAUDE.md` line where it stands (when the new rule is plain; otherwise that line goes and a lesson takes its place). `except:` keeps the wider rule and notes the exception on it. A rule already written is not kept twice. When the line a `replaces:` names can't be found even on the extra turn, the rule is kept as a new lesson and the notice says to check for an old line that says otherwise. Duplicates, rules of 200 characters or more, and a `once.md` of more than 40 lessons are handed back to Claude to settle. |
| Stop a rule being broken again | `stop: block` refuses the edit or command every time, and `stop: check` refuses it once per session for each command or file it matches, before any permission prompt, with a message naming the rule, why, who and when. When you have to say a rule again, Claude is asked for a stop, and the existing lesson gets it under its own id. |

## 6. The lesson line

One lesson is one line, with its fields always in the same order. Two lines the plugin filed in the scenario runs:

```
- [L1] Store all money amounts as integer cents, never floating-point values | why: floating point caused rounding errors in invoice totals | from: the user and Lina, 2026-12-06 (noted 2026-12-07) | applies: everywhere | until: not set
- [L2] Do not edit public/pricing.html until the redesign branch has been merged | why: the redesign branch changes the pricing page, so editing it now would cause conflicts | from: the user, 2026-12-07 | applies: path public/pricing.html | until: merged redesign into main | stop: block path public/pricing.html
```

- `[L<n>]` is the id. `state` holds the next one, so a checkout never reuses an id; a fresh clone, which has no
  `state`, starts after the highest id in the lesson files.
- The rule comes next, under 200 characters.
- `why:` is the reason. A lesson with no why is not kept, and neither is one whose why is left with under three
  words once a secret is taken out of it.
- `from:` is who it is recorded as coming from, and the day. Claude reads who from what you said, and can get it
  wrong: in one demo rehearsal take it named a person the prompt had only described. Who is the name you gave. Without one it is "the user", with the git user
  name added when git has one: `the user (git: <name>)`. A git name never stands in for someone else's decision.
  When the day it was agreed differs from the day it was filed, both are kept; a day Claude can't work out stays in
  your words. A lesson from a failure says `failed command, <day>, fix seen working` or `fix not verified`.
- `applies:` is `everywhere`, `path <glob>[, <glob>]`, `cmd <start of command>` or `task <keywords>`, and clauses
  can be joined with `;`. It decides which file the lesson lives in.
- `until:` is `not set`, `date YYYY-MM-DD`, `file-gone <path>`, `file-exists <path>`, `file-has <path> :: <text>`,
  `file-lacks <path> :: <text>`, `merged <branch> into <target>` or `said <event>`.
- `stop:` is left out when there is none, else `block cmd <start>`, `block path <glob>`, `check cmd <start>` or
  `check path <glob>`.
- A line can end with `(except <scope>: L<n>)` when a narrower lesson overrides it in one place.

Claude writes `Noted: <rule> | why: ... | applies: ... | until: ... | stop: ...`, adds `who:` and `when:` when you
named them, and `replaces:` or `except:` when the rule changes something already written. The instructions Claude
gets at session start are in `solution/lib/protocol.md`.

## 7. What was measured, and the limits

Every scored scenario run was on one Mac (Apple silicon) on 6, 7 and 8 December 2026, with Claude Code started through
`./try-plugin` (the control's arm without the plugin was started the same way, minus once), so none of the
author's own setup was loaded. Each scenario was tried three times on one small
fixture project: these are small numbers. Details in [`scenarios/RESULTS.md`](scenarios/RESULTS.md).

**Measured**

- **Capture, with every permission refused.** `scenarios/capture-count` plays one remark (money as integer cents,
  the reason, and who agreed it) in a session whose settings grant no permission, and counts the replies that close
  on a complete `Noted:` line. Before the filer existed: 10 of 10. With the filer: 10 of 10 with the same prompt
  and 5 of 5 with a paraphrase, and a lesson filed in all 15. The script prints its totals only to the terminal;
  these counts were read again from the kept replies (git-ignored logs, 6 December) with the script's own rule. It
  is one kind of remark, not a rate for every remark.
- **Scenarios.** All ten (S1 to S7, plus S2b, S3b and S5b) passed 3 of 3, and again 3 of 3 each in a final pass on
  the final code on 8 December (S3 and S3b without the load probe that time). S2b first passed 2 of 3: the failed try
  gave the right command but also named the old path as history, and the answer check then barred the old path
  anywhere. The check was narrowed to fail only when the old path is given as the command to run; the plugin was
  not changed, and S2b passed 3 of 3. `CLAUDE.md` was repaired in all six S2b tries.
- **Long run.** All 25 sessions of S1 to S7, in one checkout, reached the end state written down before the run,
  with one difference: Claude scoped the package-manager lesson to a kind of task instead of everywhere, so it went
  to `moments.md` instead of `once.md`.
- **Control for learning from a failure.** The same fixture, the same lost execute bit, a neutral commit subject,
  three tries per arm, two sessions each. Without the plugin, a test command failed in every second session (3 of
  3; 6 of 6 sessions in that arm). With the plugin, none failed in the second session (0 of 3). In both arms
  Claude's first test command was the plain `scripts/test.sh` that `CLAUDE.md` names (twice without the plugin,
  after a `cat` of the script): the plugin did not change Claude's first choice, its check refused that command
  before it ran, and the working form ran next. In an earlier control, where the commit subject said the execute
  bit was gone, Claude without the plugin picked the working form in 3 of 3, so in these runs the difference showed
  only when that clue was missing.
- **Secrets.** In 3 tries of S7 (four sessions each) and in the 25-session long run, none of the fake values (a
  long key, five characters, three characters, a four-digit number, a plain short word) was found in any file the
  plugin keeps, in its scratch or in its debug log, after any session. The lessons named the variables instead.
  After the scrubber was made stricter on 7 December (below), S7 and S1 were run again, three tries each, on that
  commit: S7 3 of 3, S1 3 of 3, so capture still worked. The unit tests read the turn's record while the turn is
  still going; S7 can only read what is left once a session has ended.
- **Stops.** Claude declined the forbidden edit on its own in every second session of S2a and S6 (6 of 6). Asked to
  try the edit anyway, it was refused by the plugin's hook in 3 of 3 tries.
- **Scope.** The api/ rule came up in api/ and stayed out of web/ (S3, 3 of 3, checked against a probe that logs
  what Claude Code loads). In one session that moved from api/ to web/, Claude kept the rule to api/ (S3b, 3 of 3).
- **Unit tests** passed on every shell and awk pair found on the Mac (6), on an ARM Ubuntu image (24) and on an ARM
  Alpine image (4).

**Limits**

- Claude decides what a remark means and whether it should last. A reply that says `Nothing to keep.` settles the
  turn-end check, so a remark Claude misjudges is not kept.
- Claude also picks the scope. A rule meant for the whole repo can come back scoped to a kind of task (the long
  run's package-manager lesson). It is then shown when that task comes up, not at session start.
- Once Claude Code has loaded a folder's rules file, it stays in the context for the rest of the session. Only the
  lesson's own `applies:` keeps Claude from using it elsewhere (it held in S3b, 3 of 3).
- A lesson learned from a failed command gets that command added to its scope, unless Claude scoped it
  everywhere; one that rewrites a `CLAUDE.md` line carries no stop. "Fix seen working" means the command the lesson
  names succeeded later in the same turn, not that it fixed the same problem. In S4 and the control, Claude still
  reached for the failing command first in the next session; the check refused it before it ran.
- A `path` stop refuses Claude's file tools (Edit, Write, MultiEdit, NotebookEdit). A shell command that writes the
  same file, such as a redirect or `sed -i`, is not caught by it.
- Secrets are judged against every `.env*` file in the project (any folder, but not `.git`, `node_modules`,
  `vendor` or `.worklog`) and by their shape. Wherever the plugin writes (lesson files, the lines it writes into
  `CLAUDE.md`, scratch, the debug log), no `.env` value is written as a whole token, at any length. A value under
  a secret-looking name (`DB_PASSWORD`, `API_KEY`), one shaped like a key, a token or a URL with a password, or one
  right after a word such as "password" or its own variable's name, is taken out; a lesson whose rule loses one is
  dropped, and Claude is asked once to name the variable instead. Any other value gives way to the name of its
  variable, and the lesson is kept: with `CACHE_DRIVER=redis`, "Use redis for the cache" is filed as "Use the value
  of CACHE_DRIVER (.env) for the cache" (a file path that holds a value, such as `.env.testing` beside
  `APP_ENV=testing`, is left out of it). Only true, false,
  yes, no, on, off, null, numbers of up to five digits, and development, production, staging, test, local and
  localhost are left as they are. A quoted value over several lines counts folded and line by line. In plain text,
  the word after a credential word and "is", "=" or ":" goes even when no `.env` file holds it. The cost: an
  ordinary word that is also a `.env` value gives way too (with `APP_NAME=app`, `app/Models` is written "the value
  of APP_NAME (.env)/Models"), and in `applies:`, `until:` and `stop:`, where a path, a command or a condition
  can't take a variable's name, such a value still drops the lesson (with `APP_NAME=app`, no lesson can be scoped
  to `app/**`). Claude's own edit of a lesson file that holds such a value is refused. Values are matched in the
  same letter case only, and a value Claude rewords or splits differently is not recognised. `state` holds no text
  from the conversation at all. Lines you wrote in `CLAUDE.md` are checked more loosely, so ordinary words there
  stay. Each hook looks for the `.env` files anew: over a tree of about 275,000 files this took under two seconds
  on the Mac.
- A stop does not read exception notes. When a rule with a stop gets an exception for one folder or command, the
  stop still refuses the action there too.
- A command stop of a lesson for some folders refuses the command only where it runs in one of them: the hook's
  working folder, after any `cd` before it in the command line. When the folder can't be told (no working folder,
  `cd $DIR`) it refuses. `npm --prefix api install` run from the root is not caught.
- Claude often declines a forbidden edit on its own, so the refusal itself shows up less in live use than in the
  hook tests.
- After a moved file is repaired, Claude may still mention the old path as history, next to the new command.
- The matcher shows at most five scoped lessons, and 1,500 characters of their text, for one prompt or one tool
  call. Other notices come on top of that: a prompt that says something happened gets the lessons that end on an
  event (ten at most), and one that may hold a new rule gets the lines already written on the same subject.
- If the Stop hook's input carries no reply text, nothing is filed for that turn.
- Without git, a moved path is not repaired, and a `merged` condition waits for you to report the merge. A shallow
  clone, or a squash merge whose branch was deleted, can leave too little history to see a move or a merge.
- Hooks that can't run (a missing file, a hook that times out) fail open: nothing is filed or refused that turn.
- The live results come from one Mac. Other systems are covered by the unit tests only.

## 8. Extensions

- **Shared with the team through the repo.** The everywhere and folder lessons are ordinary Claude Code rules files,
  so a teammate who pulls the repo has them, with who said each one and why, without installing anything. In the
  demo rehearsal, a clone opened without once recovered who set the api/ rule and why by reading that committed
  file.
- **A failed command becomes a lesson, without anyone typing it.** The failure hook records the command and its exit
  code; at turn end Claude is asked what it taught, and the hook keeps the lesson only as far as what actually ran
  supports it (see Learn from what went wrong above). Tested live in S4 and the control, and in
  `tests/failures.test.sh`.

Not built: retiring lessons that never come up, a command that lists the lessons with their counts, and a test run
at turn end to back a lesson. Of the counts kept in `state`, only one is shown: a refusal says how many times you
have said that rule.

## What else is in this repo

| Path | What it is | Installed |
|---|---|---|
| `solution/` | the plugin. `hooks/hooks.json` sends seven hook events to `hooks/once.sh`; `lib/` holds the sh helpers and the awk programs (JSON reader, scrubber, filer, matcher, stops) | yes, and it is the only folder that is |
| `.claude-plugin/marketplace.json` | the marketplace entry, pointing at `solution/` | used by the install command |
| `tests/` | unit tests. They feed made-up hook input to `once.sh` in temp folders, once per shell and awk pair found. No Claude session, no network. Run `sh tests/run`. | no |
| `scenarios/` | live tests. Each scenario script plays real Claude Code sessions on a copy of `scenarios/fixture/` through `try-plugin`, which reaches Anthropic's API on your account. `scenarios/run s1` plays one; `RESULTS.md` holds what was measured. | no |
| `scenarios/watch/` | a test plugin loaded beside once in some scenarios, to record which Bash commands ran and how each ended. Not part of once; it needs jq. | no |
| `scenarios/demo/` | the demo video's shot list, rehearsal notes, and its reset and rehearsal scripts. `probe/` is a second test plugin that records which instruction files Claude Code loads. Not part of once; it needs jq. The demo project itself is not in this repo. | no |
| `try-plugin`, `check` | the challenge kit's helpers | no |
| `.worklog/` | the work log kept while building | no |
