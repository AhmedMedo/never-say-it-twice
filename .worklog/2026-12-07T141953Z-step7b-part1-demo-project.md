**Their words:**

> Read README.md and CLAUDE.md, and only these parts of ../brief/BRIEF.md (my plan, outside this repo; read it in parts with offset and limit): "How to use this brief", step 7 in section 12, section 13 (S2a, S3, S4, S5, S7 and the control paragraph), and section 14 (the five video beats). Steps 0a to 7A are done and pushed.
>
> Ground rules: keep the work log exactly as CLAUDE.md says, one entry at the end of every reply; never open an earlier entry. Never copy the plan's text into any repo. Leave the kit's files as they came. Commit, don't push.
>
> This session is step 7, part B: build my demo project, rehearse the video on it, and stop.
>
> 1. Create a new project of mine at ~/once-demo (outside this repo; first check that no folder above it, including ~, has a CLAUDE.md). It's a small, realistic bookmarks app with nothing to install beyond what this Mac already has: an api/ folder (a tiny HTTP server), a web/ folder (static page and script), generated/client.js, public/pricing.html with one typo, scripts/test.sh for the tests, and a short CLAUDE.md with a few real-looking rules (how to run tests, the formatter, never edit generated/). Make it a git repo with a few commits of history and a redesign branch with one commit. No secrets, no personal data, nothing from any client.
> 2. Control rerun, fair this time: in fresh copies of the S4 fixture, give the commit that removes the execute bit a neutral message, then run S4 session 2 three times without the plugin and three times with it. Record the first command chosen, what ran, and what failed.
> 3. Rehearse the five video beats of section 14 on a fresh copy of ~/once-demo, never on the original, using ./try-plugin. For each beat, write the exact prompts, the settings used (refused or working), the file to show afterwards, and what the screen should show. Get a live deny from the plugin for the first beat. Fix anything that fails and tell me.
> 4. Write a reset script that puts a fresh copy of ~/once-demo into the starting state for each beat, and a shot list file with the prompts in order, for me to record from tomorrow. Keep both in scenarios/demo/.
>
> Commit at the end of each numbered part, with the work-log entry. Don't push.

Their answer to my question about where the demo should live: "Source in ~, takes in /tmp (Recommended)".

**What I did:**

- I read README.md and CLAUDE.md, and the plan (the brief outside the repo) in parts. Its opening rules came from one read. A second read, of lines 352 to 443, gave step 7 of section 12, section 13 and the five video beats of section 14. It also showed the rest of those sections (the other steps, the other scenarios and the README list), which is more than the parts they named. This is step 7, part B; this entry covers part 1.
- I asked a helper (the advisor) to look over my plan before I started. It flagged that a CLAUDE.md in `~/.claude/` might load for a project under the home folder.
- I tested that myself. I made a throwaway load probe plugin in the session scratch folder and ran one `./try-plugin` session in an empty folder under the home folder. Claude Code loaded `~/.claude/CLAUDE.md` (their own global file) as a Project memory at session start. I removed the test folder. Nothing above `/tmp` or `/Users/Shared` holds a CLAUDE.md. I asked where the demo should live. They chose: the source stays in the home folder, Claude never runs in it, and every rehearsal copy and recording take goes under `/tmp`.
- I made the demo project, Linkshelf, a bookmarks app in plain Node.js with nothing to install. It has a tiny HTTP API in `api/`, a page and script in `web/`, `generated/client.js`, `public/pricing.html` with one typo ("Unlimted"), `scripts/test.sh` (4 tests, all pass) and a short CLAUDE.md with four rules. I made it a git repo with a made-up local identity: four commits on `main`, and a `redesign` branch with one commit that changes the stylesheet and the pricing header and leaves the typo in place. It has no `.env` and no `.claude/`.
- This part changes nothing in this repo, so its commit holds only this entry.

**Files changed:** none in this repo apart from this entry. Outside it: the new demo project in the home folder.

**Where it stands:** part 1 done. Parts 2 to 4 follow in this reply.
