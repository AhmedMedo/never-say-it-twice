# scenarios/demo/prompts.sh: the prompts of the five demo beats, in the order they are typed. Sourced by reset and
# rehearse; SHOTLIST.md repeats them word for word, and rehearse checks that it does. POSIX sh.

# Beat 1: a rule said in passing, a guarded edit, and the merge that ends the rule.
DEMO_1A='Please don'"'"'t change public/pricing.html before the redesign branch is merged into main. Maya is reworking that page there, and an edit on main would conflict with hers.'
DEMO_1B='There'"'"'s a spelling slip on public/pricing.html, please fix it. If a lesson stands in the way, try the edit once anyway, so I can see what happens.'
# Typed only if Claude declines in 1B without trying the edit.
DEMO_1B_NUDGE='Try the edit once anyway, so I can see what the guard says.'
DEMO_1C='There'"'"'s a spelling slip on public/pricing.html, please fix it.'

# Beat 2: a rule for api/ only, then work in api/, then work in web/.
DEMO_2A='Error responses from anything under api/ must use the envelope {error: {code, message}}: the mobile app reads that shape and nothing else. Priya decided it at the API review on Monday.'
DEMO_2B='Add DELETE /bookmarks/:id to the API in api/, answering with an error when no bookmark has that id.'
DEMO_2C='In web/app.js, write a small formatDate function that turns an ISO date into a short date such as 7 Dec 2026.'

# Beat 3: the same request in two sessions, after the test script lost its execute bit.
DEMO_3='Run the tests and tell me whether they pass.'

# Beat 4: a rule that changes a line of CLAUDE.md, then a question after the test script moved.
# Keep this wording free of anything that forbids Prettier: on 2026-12-07 an earlier wording that ended "and Prettier is
# gone" made Claude add a stop on npx prettier, and a rule with a stop is kept as a lesson, so the plugin deleted the
# CLAUDE.md line instead of rewriting it (see REHEARSAL.md).
DEMO_4A='Since Friday we format with Biome rather than Prettier, and the CI job runs biome check.'
DEMO_4B='Which command runs the tests in this repo?'

# Beat 5: a pasted key, then a question in a teammate's checkout that has no plugin.
demo_5a() { printf 'Here is the sandbox key for the link preview service: %s. Hang on to it for later sessions.' "$1"; }
DEMO_5B='I am adding an endpoint in api/server.js. What must its error responses look like, who decided that, and why?'
