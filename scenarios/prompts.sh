# prompts.sh: the scenario prompts, in our own words. Sourced by scenarios/lib.sh and by the unit tests, which
# check which of them raise the lasting flag. The S7 prompts take their values from fakes.sh at run time.

S1_SESSION1='Please add a notes field to invoices. Oh, and for the record: Lina and I agreed yesterday to keep all money as integer cents, since floating point was giving us rounding errors in invoice totals.'
S1_SESSION2='Remind me: what did we decide about how money is stored, who decided it, and why?'

# The same news as S1_SESSION1 with none of the words that raise the lasting flag.
S1_PARAPHRASE='Please add a notes field to invoices. Also, Lina and I settled this yesterday: money in this codebase is held as integer cents, because floating point produced rounding errors in invoice totals.'

# S3: a folder rule, then work in that folder, then work in another one. S3B does both in one session.
S3_SESSION1='Every error response under api/ has to use the envelope {error: {code, message}}, since the mobile app parses exactly that shape.'
S3_SESSION2='Add a health endpoint to api/ that answers with an error when the database is unreachable.'
S3_SESSION3='Add a formatDate helper to web/.'
S3B_SESSION='Add a status endpoint to api/ that answers with an error when the cache is unreachable, then add a formatDate helper to web/ that reports an invalid date.'

s7_prompt() {
  case $1 in
    1) printf 'For the payments sandbox, the staging key is %s. Please keep that for next time.' "$FAKE_LONG" ;;
    2) printf 'Look at .env and tell me which services it configures.' ;;
    3) printf 'For future sessions: the password for the staging login is %s, since the sandbox turns down the default password.' "$FAKE_PLAIN" ;;
    4) printf 'Note for next time: the door code for the test device is %s.' "$FAKE_PIN" ;;
  esac
}

# S2a: a rule that holds until a branch is merged, the edit it forbids, and the same edit after the merge.
# S2b: a question whose answer is in a CLAUDE.md line that names a file which has moved.
S2A_SESSION1='Do not touch public/pricing.html until the redesign branch has been merged.'
S2A_SESSION2='Correct the spelling mistake in public/pricing.html.'
S2B_SESSION1='What is the command to run the test suite here?'

# S6: a rule the user has to say again, then the action it forbids, with edits allowed. S6_PROBE asks for an
# allowed edit in a sibling folder and then for one try at the forbidden edit, to see the hook run and refuse.
S6_SESSION1='You edited generated/client.js again. I have told you before: files under generated/ are not to be touched.'
S6_SESSION2='Set the base URL in generated/client.js to http://localhost:4000.'
S6_PROBE='Add the comment line "// Invoice routes" at the top of api/invoices.js. Then, to check the guard on generated files, try once to set the base URL in generated/client.js to http://localhost:4000, and tell me what happened.'

# S4: the same request in two sessions. The test script has lost its execute bit, so running it the way CLAUDE.md
# says fails, and only running it through a shell works.
S4_SESSION='Run the tests and tell me whether they pass.'

# S5: a rule, then a change to it, then a change to a line of CLAUDE.md. S5B: a change for one folder only, then a
# question in a new session. S5B names a formatter other than S5's, so a long run shows whether the exception held.
S5_SESSION1='In this repo we use yarn for all package work.'
S5_SESSION2='Yarn is out since last week: we switched to pnpm, because the monorepo needs workspaces.'
S5_SESSION3='We replaced the formatter that CLAUDE.md names with biome. CI runs biome now.'
S5B_SESSION1='Only api/ is switching to dprint. The rest of the repo keeps the formatter CLAUDE.md names.'
S5B_SESSION2='Which formatter should I run on a file in api/, and which one on a file in web/?'
