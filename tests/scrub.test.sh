#!/bin/sh
# The scrubber (solution/lib/scrub.awk) on its own: the secret shapes, assignments after a credential word,
# random-looking strings and the .env values. Every key-shaped value is built here at run time from pieces.
# A failure prints the scrubbed text with long runs and the fixture's values masked.
. "$(dirname -- "$0")/lib.sh"
. "$ROOT/scenarios/fakes.sh"
fake_env "$T"
printf 'APP_STAGE=preview\nAPP_FLAG=true\nAPP_MODE=Dev\nAPP_ZONE=e2\nAPP_BIG=123456\nAPP_TINY=ab\nAPP_ENV=staging\nDB_HOST=localhost\n' >"$T/.env.local"
# A quoted value over two lines, and a double-quoted one with \n in it.
printf 'FIXTURE_PHRASE="heron\nmaple"\nSEED_WORDS="lilac\\nquartz"\n' >"$T/.env.multi"
ONCE_ENVFILES="$T/.env
$T/.env.local
$T/.env.multi
"
export ONCE_ENVFILES
R='[secret removed]'

sc() { printf '%s\n' "$1" | $ONCE_TRY_AWK -v SCRUB_MAIN=1 -v SCRUB_STRICT="${STRICT:-0}" -f "$SOL/lib/scrub.awk"; }
# same <name> <expected> <input>: scrubs the input and compares. STRICT=1 reads it as a line the user wrote.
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
same "a plain word after a credential word and is goes too, in no .env file" "the staging password is $R for nightly builds" \
  "the staging password is violet for nightly builds"
same "a plain word after a credential word and a colon goes" "login: $R" "login: violet"
same "a word that can't be a value stays" "the key is in PAYMENTS_SANDBOX_KEY, and the password is stored in .env" \
  "the key is in PAYMENTS_SANDBOX_KEY, and the password is stored in .env"
same "a variable's name after is stays" "the key is STAGING_API_TOKEN" "the key is STAGING_API_TOKEN"
same "a code with a digit goes" "the door code is $R" "the door code is 5150"
same "a code with no digit is prose" "the code is clean" "the code is clean"
STRICT=1
same "strict: a plain word after is stays in a line the user wrote" "the key is simple" "the key is simple"
STRICT=
same "a name that does not look secret" "REGION=eu-west-1" "REGION=eu-west-1"

# Random-looking strings.
same "a long mixed run" "commit $R" "commit 9f86d081884c7d659a2feaa0c55ad015a3bf4f1b"
same "a long run of words is kept" "use eslint-plugin-react-hooks-v5 and INVOICE_TOTAL_CENTS_V2_MIGRATION" "use eslint-plugin-react-hooks-v5 and INVOICE_TOTAL_CENTS_V2_MIGRATION"

# Values of secret-named variables, at any length.
same "secret-named: the long value" "x $R y" "x $FAKE_LONG y"
same "secret-named: the long value inside another word" "x${R}y" "x${FAKE_LONG}y"
same "secret-named: the five-character value" "use $R." "use $FAKE_FIVE."
same "secret-named: the three-character value" "pw $R" "pw $FAKE_THREE"
same "secret-named: the four-digit number, far from any credential word" "the door code for the test device is $R" \
  "the door code for the test device is $FAKE_PIN"
same "secret-named: a short value inside a longer word is left (whole tokens only)" "a${FAKE_THREE}b 1${FAKE_PIN}0" "a${FAKE_THREE}b 1${FAKE_PIN}0"

# Every other value goes as a whole token, whatever its length: in a credential context it is removed, and
# anywhere else the name of its variable takes its place, with the file it is in.
same "a short plain-named value: its variable takes its place" \
  "the value of STAGING_PHRASE (.env) sandbox and the value of APP_TINY (.env.local)" "the owl sandbox and ab"
same "after a credential word it is removed" "the staging login uses the password $R" "the staging login uses the password owl"
same "quotes and punctuation" "password: '$R'" "password: 'owl'"
same "far from any credential word" "Use a password. Then the value of STAGING_PHRASE (.env) site." \
  "Use a password. Then the owl site."
same "right after its own name it is removed" "STAGING_PHRASE=$R" "STAGING_PHRASE=owl"
same "four characters or more" "deploy to the value of APP_STAGE (.env.local) first" "deploy to preview first"
same "a capital" "mode the value of APP_MODE (.env.local)" "mode Dev"
same "letters and digits mixed" "zone the value of APP_ZONE (.env.local)" "zone e2"
same "a number of six digits" "big the value of APP_BIG (.env.local)" "big 123456"
same "inside a longer word it stays (whole tokens only)" "the owlish previews" "the owlish previews"
same "an article goes into the reference, and a capital stays" \
  "The value of APP_STAGE (.env.local) runs. Use the value of APP_STAGE (.env.local) site and the value of APP_MODE (.env.local) build" \
  "The preview runs. Use a preview site and an Dev build"
STRICT=1
same "strict: a plain-named value in a line the user wrote stays, with no reference" "deploy to preview first" \
  "deploy to preview first"
STRICT=

# The only values let through, unless a credential word or their own name comes before them.
same "true, small numbers and the plain environment words stay" "flag true on port 3000, deploy to staging on localhost" \
  "flag true on port 3000, deploy to staging on localhost"
same "an allowed value after a credential word goes" "the login is just plain $R" "the login is just plain true"
same "the fifth word after a credential word is out of reach" "the login is just plain old true" "the login is just plain old true"
same "another sentence is out of reach" "Use a password. Then flag true." "Use a password. Then flag true."
same "an allowed value right after its own name goes" "APP_ENV is $R today" "APP_ENV is staging today"
same "a small number after a credential word goes" "pin code $R" "pin code 3000"

# A quoted value over two lines: folded onto one line, and each line on its own.
same "two-line value, folded" "the fixture phrase is the value of FIXTURE_PHRASE (.env.multi)" \
  "the fixture phrase is heron maple"
same "two-line value, one line of it" \
  "the value of FIXTURE_PHRASE (.env.multi) and the value of FIXTURE_PHRASE (.env.multi)" "the heron and the maple"
same "a double-quoted value with \\n in it" "seed with the value of SEED_WORDS (.env.multi) then the value of SEED_WORDS (.env.multi)" \
  "seed with lilac then quartz"
same "after a credential word, a two-line value is removed" "the seed password is $R" "the seed password is heron maple"

# The scrubber can run twice over the same text.
once=$(sc "its password is owl and $FAKE_FIVE")
same "scrubbing twice changes nothing more" "$once" "$once"
once=$(sc "Then the owl site, a preview build and the heron maple fixture in zone e2")
same "scrubbing twice changes nothing more, references included" "$once" "$once"

# A typical Laravel .env, and a .env.example beside it. A value that several variables or files hold names each of
# them; a value that a secret-looking name holds in any file is removed everywhere, under every name.
mkdir -p "$T/laravel"
pw=Tq$((5 * 7))vLm$((2 + 6))x
printf 'APP_NAME=app\nDB_CONNECTION=mysql\nCACHE_DRIVER=redis\nQUEUE_CONNECTION=sync\nDB_PASSWORD=%s\nREDIS_HOST=redis\nLOG_CHANNEL=stack\n' "$pw" >"$T/laravel/.env"
printf 'CACHE_DRIVER=redis\nDEPLOY_TOKEN=stack\n' >"$T/laravel/.env.example"
mkdir -p "$T/laravel/api" && printf 'QUEUE_CONNECTION=database\n' >"$T/laravel/api/.env"
ONCE_ENVFILES="$T/laravel/.env.example
$T/laravel/api/.env
$T/laravel/.env
"
ONCE_PROJECT=$T/laravel
export ONCE_PROJECT
same "laravel: every variable and every file that holds the value, from the project root" \
  "Use the value of CACHE_DRIVER or REDIS_HOST (.env, .env.example) for the cache" "Use redis for the cache"
same "laravel: a value only in a package's .env names that file" "queue on the value of QUEUE_CONNECTION (api/.env)" \
  "queue on database"
same "laravel: held by a secret-looking name in another file, it is removed everywhere" "log to $R" "log to stack"
same "laravel: the password goes wherever it is" "db $R and ${R}x" "db $pw and ${pw}x"
same "laravel: after a credential word, a plain value is removed" "the cache password is $R" "the cache password is redis"
same "laravel: right after its own name, a plain value is removed" "REDIS_HOST=$R" "REDIS_HOST=redis"
same "laravel: inside a path, a whole token" "keep models in the value of APP_NAME (.env)/Models" "keep models in app/Models"
once=$(sc "Use redis for the mysql queue on sync, app/Models and the stack log, password $pw")
same "laravel: scrubbing twice changes nothing more" "$once" "$once"
ok "laravel: and the password is gone" lacks "$once" "$pw"
ONCE_PROJECT=
ok "laravel: with no project root, the file is shown by its own name" has "$(sc 'queue on database')" "(.env)"

# A reference never holds a value itself. A file path that holds one is left out of it; when a value is in the words
# of the reference, or in a name, the value is removed instead.
mkdir -p "$T/refs/api" "$T/refs/apps/admin"
printf 'CACHE_DRIVER=redis\n' >"$T/refs/.env"
printf 'APP_ENV=testing\nDB_CONNECTION=sqlite\n' >"$T/refs/.env.testing"
printf 'SERVICE_NAME=api\n' >"$T/refs/api/.env"
printf 'ADMIN_PASSWORD=admin\nADMIN_HOST=adminhost\n' >"$T/refs/apps/admin/.env"
ONCE_ENVFILES="$T/refs/.env
$T/refs/.env.testing
$T/refs/api/.env
$T/refs/apps/admin/.env
"
ONCE_PROJECT=$T/refs
same "refs: a file path that holds a value is left out (.env.testing)" \
  "tests run on the value of DB_CONNECTION, the value of APP_ENV env" "tests run on sqlite, the testing env"
same "refs: and a folder that is a value (api/.env)" "Run the value of SERVICE_NAME tests" "Run api tests"
same "refs: a folder that is a secret value is never written" "$R panel uses the value of ADMIN_HOST" "admin panel uses adminhost"
same "refs: a file path that holds no value stays" "Use the value of CACHE_DRIVER (.env)" "Use redis"
printf 'CACHE_DRIVER=redis\nFILLER_WORD=of\n' >"$T/refs/.env"
same "refs: a value in the words of every reference: the values are removed instead" "Use $R $R it" "Use redis of it"
ONCE_PROJECT=

# The characters the scrubber marks with never come in: one inside a value can't hide it.
ONCE_ENVFILES="$T/laravel/.env"
c3=$(printf '\003')
same "a control character inside a value does not hide it" "pw $R and the value of CACHE_DRIVER or REDIS_HOST (.env)" \
  "pw $(printf '%s' "$pw" | cut -c1-4)$c3$(printf '%s' "$pw" | cut -c5-) and redis"

# A value that looks like a secret by its shape counts as secret, whatever its variable's name.
p=post
url="${p}gres://dbuser:$(fake_chars 12)@db.example.com:5432/shop"
p=gh
tok="${p}p_$(fake_chars 36)"
salt=$(fake_chars 21)7q4
printf 'DATABASE_URL=%s\nSIGNING=%s\nSALT_WORD=%s\n' "$url" "$tok" "$salt" >"$T/shape.env"
ONCE_ENVFILES="$T/shape.env"
same "a URL with a password, under a plain name, is removed" "connect to $R now" "connect to $url now"
same "a token, under a plain name, is removed" "sign with $R" "sign with $tok"
same "a random string, under a plain name, is removed" "salt $R" "salt $salt"

finish
