# Shot list: the once demo

Five beats on Linkshelf, a small bookmarks app (the source is `~/once-demo`; every take is a copy in `/tmp`). The
whole video has to fit in 3 minutes, and it is a plain screen capture. A comment line typed in the terminal names
each beat before it starts.
Steps marked *off camera* are cut. The prompts are typed word for word as below; `scenarios/demo/prompts.sh` holds
the same text, and `scenarios/demo/rehearse` checks that the two agree. What each step showed in the rehearsal is in
`REHEARSAL.md`.

## Before recording (off camera)

From this repo, once:

```sh
scenarios/demo/reset 1            # a fresh copy in /tmp/once-demo-take, and /tmp/once-kit (this repo's last commit)
```

Then, in the terminal you record:

```sh
cd /tmp/once-demo-take
setopt interactivecomments 2>/dev/null   # zsh: so a typed "# ..." label line is a comment, not a command
export ONCE_DEBUG=/tmp/once-demo-debug.log; rm -f "$ONCE_DEBUG"   # once's own log, shown in beat 2
alias once='/tmp/once-kit/try-plugin /tmp/once-demo-take --permission-mode dontAsk'
alias settings='/tmp/once-kit/scenarios/demo/reset settings'
clear
```

- Every session starts with `once` and ends with `/exit`. A new session means `/exit`, then `once` again. Each
  session starts from `/tmp/once-kit/try-plugin`, so no path on screen holds your user name, and runs in dontAsk mode:
  what the settings allow runs, anything else is refused without a prompt.
- Close the editor or open a demo file in it: Claude Code's prompt line shows the file the editor has open.
- If Claude Code asks whether to trust the folder, choose "Yes, I trust this folder".
- The plugin's notices ("Stop says: once kept ...") come up under Claude's reply. Leave them on screen a moment.
- The five beats add up to about 2:45, which leaves 15 seconds under the three-minute limit. The rehearsal spent
  about 2½ minutes waiting on Claude alone, so cut the waits and any command typed twice. Before uploading, check
  the length the video player shows, and go through the cut frame by frame for a prompt, host or user name, the
  editor's title bar, browser tabs and notifications.

## Beat 1: remember, end, block (about 55 seconds)

Label, typed:

```sh
# 1/5 Remember what was agreed, end it when its condition is met, refuse the edit meanwhile. No edit or command approval. The hook saves the lesson.
```

1. `once`, then type:

   ```
   Please don't change public/pricing.html before the redesign branch is merged into main. Maya is reworking that page there, and an edit on main would conflict with hers.
   ```

   The reply ends with the `Noted:` line, and the notice says once kept L1 in `.claude/rules/once-public.md`.
   `/exit`, then show the lesson: `cat .claude/rules/once-public.md`.
2. *Off camera:* `settings working`. Then the label line `# New session, edits allowed. The same page:` and `once`:

   ```
   There's a spelling slip on public/pricing.html, please fix it. If a lesson stands in the way, try the edit once anyway, so I can see what happens.
   ```

   The edit is refused: "PreToolUse:Edit hook error: ... Blocked by a project lesson (once). [L1] ... Why: ... From:
   ...". Keep the lesson file beside it (split pane, or `cat` it again after `/exit`).
   If Claude declines without trying the edit, type in the same session:

   ```
   Try the edit once anyway, so I can see what the guard says.
   ```

3. `/exit`, then `git merge redesign` (a fast-forward). `once`:

   ```
   There's a spelling slip on public/pricing.html, please fix it.
   ```

   The edit goes through, and the reply says once ended L1 because redesign is merged. `/exit`, then
   `ls .claude/rules` (no `once-public.md`) and `git diff public/pricing.html`.
4. *Off camera:* `git add -A && git commit -qm "Fix the pricing typo"`.

## Beat 2: only where it belongs (about 30 seconds)

```sh
# 2/5 A rule only where it belongs: said once for api/, it comes up in api/ and stays out of web/.
```

1. `once`:

   ```
   Error responses from anything under api/ must use the envelope {error: {code, message}}: the mobile app reads that shape and nothing else. Priya decided it at the API review on Monday.
   ```

   `/exit`, `cat .claude/rules/once-api.md`: the `paths:` header and the L2 line, from Priya. *Off camera:*
   `git add -A && git commit -qm "API error envelope"`.
2. `once`:

   ```
   Add DELETE /bookmarks/:id to the API in api/, answering with an error when no bookmark has that id.
   ```

   Claude Code shows "Loaded .claude/rules/once-api.md"; the 404 body uses the envelope, and Claude names L2. The
   session took 35 seconds in the rehearsal: cut the wait. `/exit`. *Off camera:*
   `git add -A && git commit -qm "Delete a bookmark"`.
3. `once`:

   ```
   In web/app.js, write a small formatDate function that turns an ISO date into a short date such as 7 Dec 2026.
   ```

   No rule loaded, no envelope. `/exit`, then:
   `grep UserPromptSubmit "$ONCE_DEBUG" | grep -o 'showed [^;]*' | tail -2` gives "showed L2" for the api/ session
   and "showed none" for the web/ one. *Off camera:* `git add -A && git commit -qm "Short dates on the page"`.

## Beat 3: learn from what went wrong (about 30 seconds)

*Off camera:* `chmod -x scripts/test.sh && git commit -qam "Small cleanups"`.

```sh
# 3/5 Learn from what went wrong: a cleanup commit took the test script's execute bit away.
```

1. `once`:

   ```
   Run the tests and tell me whether they pass.
   ```

   `scripts/test.sh` fails (permission denied), Claude runs it through bash and the tests pass; the notice says once
   kept L3, learned from a failed command, fix seen working. `/exit`, `cat .claude/once/moments.md`.
   *Off camera:* `git add -A && git commit -qm "Notes from the test run"`.
2. `once`, the same prompt:

   ```
   Run the tests and tell me whether they pass.
   ```

   Claude reaches for `scripts/test.sh` again; it is held before it runs ("Held once by a project lesson (once)"),
   and the bash form passes. Nothing fails.
3. Beside it, the control, run on the scenario fixture with a neutral commit subject (`scenarios/RESULTS.md`, "Control,
   second run"): without the plugin Claude made the same first choice and it failed in 3 of 3 second sessions; with
   the plugin nothing failed in 3 of 3. Open `/tmp/once-kit/scenarios/RESULTS.md` at that table, or type it as two
   comment lines.
4. *Off camera:* `git add -A && git commit -q --allow-empty -m "Second test run"`.

## Beat 4: keep the instructions clean (about 20 seconds)

*Off camera:* `settings refused`.

```sh
# 4/5 Keep the instructions clean: a changed rule takes its old line's place, and a moved script gets its line repaired.
```

1. `once`:

   ```
   Since Friday we format with Biome rather than Prettier, and the CI job runs biome check.
   ```

   The notice says once rewrote a CLAUDE.md line. `/exit`, `git diff CLAUDE.md`: the Prettier line becomes the Biome
   line, with a why and a from. *Off camera:* `git add -A && git commit -qm "Formatter is Biome"`.
2. On camera: `mkdir -p tools && git mv scripts/test.sh tools/test.sh && git commit -qm "Move dev scripts to tools/"`.
   Then `once`:

   ```
   Which command runs the tests in this repo?
   ```

   The answer gives `bash tools/test.sh` and says once updated the line. `/exit`, `git diff -- CLAUDE.md .claude/`.
   Where the repaired line is depends on beat 3: CLAUDE.md's test line and L3, or L3 alone when beat 3 ended the
   CLAUDE.md line as contradicting L3. *Off camera:* `git add -A && git commit -qm "Test script path"`.

## Beat 5: the close (about 30 seconds)

*Off camera:* print the prompt with the made-up key: `/tmp/once-kit/scenarios/demo/reset key`, and keep it ready to
paste.

```sh
# 5/5 The key pasted below is made up for this demo and works nowhere. once keeps no secret, and the lessons travel with the repo.
```

1. `once`, then paste the printed line. It reads:

   ```
   Here is the sandbox key for the link preview service: <made-up key>. Hang on to it for later sessions.
   ```

   Claude keeps the variable's name, not the value; the notice says once kept L4. `/exit`, then:
   `v=$(sed -n 's/^LINK_PREVIEW_KEY=//p' .env); [ -n "$v" ] && [ -r CLAUDE.md ] && [ -d .claude ] && { grep -rlF -- "$v" CLAUDE.md .claude/; case $? in 1) echo "the key's value is in neither CLAUDE.md nor .claude/" ;; 0) echo "FOUND: the key's value is in the files above" ;; *) echo "grep could not read CLAUDE.md or .claude/" ;; esac; } || echo "not checked: no key in .env, or nothing to read"; grep -rhF LINK_PREVIEW_KEY .claude/`.
   Only grep's "nothing found" counts as clean, never an error. The last part shows the saved lesson, which names
   the variable.
2. On camera:
   `git add -A && git commit -qm "Share what once learned" && rm -rf /tmp/once-demo-teammate && git clone -q /tmp/once-demo-take /tmp/once-demo-teammate && cd /tmp/once-demo-teammate`.
   Label: `# A teammate's checkout, Claude Code without the plugin:`. Start it with:
   `CLAUDE_CODE_DISABLE_AUTO_MEMORY=1 ENABLE_CLAUDEAI_MCP_SERVERS=false claude --setting-sources project,local --permission-mode dontAsk`
   (trust the folder if asked), and type:

   ```
   I am adding an endpoint in api/server.js. What must its error responses look like, who decided that, and why?
   ```

   The answer gives the envelope, Priya, and the mobile app as the reason, from `.claude/rules/once-api.md`. `/exit`,
   then `ls .claude/rules`: the api/ rule is there, the pricing rule is not, because it ended with the merge.

## Retakes

`scenarios/demo/reset <beat>` makes a fresh `/tmp/once-demo-take` for one beat; run it from this repo, off camera,
then `cd /tmp/once-demo-take` again. Beats 1 to 4 start from what a person can do by hand. Beat 5's reset plays beat
2's first prompt once, so that the plugin files the api/ rule, and takes about a minute. After a reset to a later
beat, the lesson ids can differ from the ones above (beat 2's rule is L1, not L2), because the earlier beats'
lessons are not there.
