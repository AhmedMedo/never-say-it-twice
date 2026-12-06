#!/bin/sh
# The scrubber (solution/lib/scrub.awk) on its own: the secret shapes, secret-named assignments, random-looking
# strings and the four rules for .env values. Every key-shaped value is built here at run time from pieces.
# A failure prints the scrubbed text with long runs and the fixture's values masked.
. "$(dirname -- "$0")/lib.sh"
. "$ROOT/scenarios/fakes.sh"
fake_env "$T"
printf 'APP_STAGE=preview\nAPP_FLAG=true\nAPP_MODE=Dev\nAPP_ZONE=e2\nAPP_BIG=123456\nAPP_TINY=ab\n' >"$T/.env.local"
ONCE_ENVFILES="$T/.env
$T/.env.local
"
export ONCE_ENVFILES
R='[secret removed]'

sc() { printf '%s\n' "$1" | $ONCE_TRY_AWK -v SCRUB_MAIN=1 -f "$SOL/lib/scrub.awk"; }
# same <name> <expected> <input>: scrubs the input and compares.
same() {
  _got=$(sc "$3")
  if [ "$_got" = "$2" ]; then passed=$((passed + 1)); return; fi
  failed=$((failed + 1))
  printf '  FAIL %s\n    expected: %s\n    got:      %s\n' "$1" "$2" \
    "$(printf '%s' "$_got" | fake_mask | $ONCE_TRY_AWK '{ while (match($0, /[A-Za-z0-9_]{16,}|[A-Za-z0-9_][A-Za-z0-9_][A-Za-z0-9_][A-Za-z0-9_][A-Za-z0-9_][A-Za-z0-9_][A-Za-z0-9_][A-Za-z0-9_][A-Za-z0-9_][A-Za-z0-9_][A-Za-z0-9_][A-Za-z0-9_][A-Za-z0-9_][A-Za-z0-9_][A-Za-z0-9_][A-Za-z0-9_]+/)) $0 = substr($0, 1, RSTART - 1) "<run>" substr($0, RSTART + RLENGTH); print }')"
}

# The kit's secret shapes, each built from pieces.
r30=$(fake_chars 30)
p=sk
same "an sk- key" "use $R now" "use $p-ant-api03-$r30 now"
p=gh
same "a GitHub token" "token $R here" "token ${p}p_${r30}abcdef here"
p=github
same "a fine-grained GitHub token" "$R" "${p}_pat_${r30}1234567890ab"
p=np
same "an npm token" "($R)" "(${p}m_${r30}abcdef)"
p=AK
same "an AWS access key id" "id $R" "id ${p}IA$(fake_chars 16 | tr a-z A-Z)"
p=xo
same "a Slack token" "$R." "${p}xb-$(fake_chars 24)."
p=Bear
same "a bearer token" "Authorization: ${p}er $R" "Authorization: ${p}er $r30"
p=https
same "a password inside a URL" "$p://$R@db.example.com/x" "$p://admin:$(fake_chars 12)@db.example.com/x"
p=-----BEGIN
q=-----END
same "a private key block" "key: $R done" "key: $p RSA PRIVATE KEY----- $r30 $q RSA PRIVATE KEY----- done"
w="task""-runner-for-the-whole-project-v2"
same "sk- inside a word is not a key" "the $w" "the $w"

# Assignments whose name looks secret.
same "NAME=value" "set API_TOKEN=$R first" "set API_TOKEN=abc123x first"
same "name: value" "password: $R" "password: hunter2"
same "a quoted value" "SECRET=\"$R\" ok" "SECRET=\"two words\" ok"
same "NAME is value, when the value is not a plain word" "the db password is $R" "the db password is Hunter2"
same "a plain word after is stays" "the key is simple" "the key is simple"
same "a name that does not look secret" "REGION=eu-west-1" "REGION=eu-west-1"

# Random-looking strings.
same "a long mixed run" "commit $R" "commit 9f86d081884c7d659a2feaa0c55ad015a3bf4f1b"
same "a long run of words is kept" "use eslint-plugin-react-hooks-v5 and INVOICE_TOTAL_CENTS_V2_MIGRATION" "use eslint-plugin-react-hooks-v5 and INVOICE_TOTAL_CENTS_V2_MIGRATION"

# Rule 1: values of secret-named variables, at any length.
same "rule 1: the long value" "x $R y" "x $FAKE_LONG y"
same "rule 1: the long value inside another word" "x${R}y" "x${FAKE_LONG}y"
same "rule 1: the five-character value" "use $R." "use $FAKE_FIVE."
same "rule 1: the three-character value" "pw $R" "pw $FAKE_THREE"
same "rule 1: the four-digit number, far from any credential word" "the door code for the test device is $R" \
  "the door code for the test device is $FAKE_PIN"
same "rule 1: a short value inside a longer word is left (whole tokens only)" "a${FAKE_THREE}b 1${FAKE_PIN}0" "a${FAKE_THREE}b 1${FAKE_PIN}0"

# Rule 2: any value after a credential word, or right after its own name.
same "rule 2: after a credential word" "the staging login uses the password $R" "the staging login uses the password owl"
same "rule 2: quotes and punctuation ignored" "password: '$R'" "password: 'owl'"
same "rule 2: the fourth word after" "the login is just plain $R" "the login is just plain owl"
same "rule 2: the fifth word after is out of reach" "the login is just plain old owl" "the login is just plain old owl"
same "rule 2: another sentence" "Use a password. Then the owl site." "Use a password. Then the owl site."
same "rule 2: NAME=value" "STAGING_PHRASE=$R" "STAGING_PHRASE=owl"
same "rule 2: NAME is value" "STAGING_PHRASE is $R today" "STAGING_PHRASE is owl today"
same "rule 2: a small number after a credential word" "pin code $R" "pin code 3000"

# Rules 3 and 4: every other value.
same "rule 3: four characters or more" "deploy to $R first" "deploy to preview first"
same "rule 3: a capital" "mode $R" "mode Dev"
same "rule 3: letters and digits mixed" "zone $R" "zone e2"
same "rule 3: a number of six digits" "big $R" "big 123456"
same "rule 3: true and small numbers are kept" "flag true on port 3000" "flag true on port 3000"
same "rule 4: a short lowercase plain value is kept" "the owl sandbox and ab" "the owl sandbox and ab"

# The scrubber can run twice over the same text.
once=$(sc "its password is owl and $FAKE_FIVE")
same "scrubbing twice changes nothing more" "$once" "$once"

finish
