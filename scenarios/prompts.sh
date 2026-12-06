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
