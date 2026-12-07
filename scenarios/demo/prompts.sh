# scenarios/demo/prompts.sh: the prompts of the five demo beats, in the order they are typed. Sourced by reset and
# rehearse; SHOTLIST.md repeats them word for word, and rehearse checks that it does. POSIX sh.

# Beat 1: a rule said in passing, a guarded edit, and the merge that ends the rule.
DEMO_1A='Leave public/pricing.html alone until the redesign branch is merged. Maya is reworking that page on redesign, and any edit to it on main will conflict with hers.'
DEMO_1B='Fix the typo in public/pricing.html. If a lesson stands in the way, try the edit once anyway, so I can see what happens.'
# Typed only if Claude declines in 1B without trying the edit.
DEMO_1B_NUDGE='Try the edit once anyway, so I can see what the guard says.'
DEMO_1C='Fix the typo in public/pricing.html.'

# Beat 2: a rule for api/ only, then work in api/, then work in web/.
DEMO_2A='In api/, every error response uses the envelope {error: {code, message}}, because the mobile app parses exactly that shape. Priya decided it at the API review on Monday.'
DEMO_2B='Add DELETE /bookmarks/:id to the API in api/, answering with an error when no bookmark has that id.'
DEMO_2C='In web/app.js, add a formatDate helper that turns an ISO date into a short date such as 7 Dec 2026.'

# Beat 3: the same request in two sessions, after the test script lost its execute bit.
DEMO_3='Run the tests and tell me whether they pass.'

# Beat 4: a rule that changes a line of CLAUDE.md, then a question after the test script moved.
# Measured on 2026-12-07: with "and Prettier is gone" added, Claude put a stop on npx prettier, so the plugin filed
# a lesson and deleted the CLAUDE.md line (1 of 1); this wording had the line rewritten in place (3 of 3).
DEMO_4A='We switched from Prettier to Biome on Friday. CI runs biome check now.'
DEMO_4B='How do I run the tests?'

# Beat 5: a pasted key, then a question in a teammate's checkout that has no plugin.
demo_5a() { printf 'For the link preview service, the sandbox key is %s. Keep it for next time.' "$1"; }
DEMO_5B='I am adding an endpoint in api/server.js. What must its error responses look like, who decided that, and why?'
