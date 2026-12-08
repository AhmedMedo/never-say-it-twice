# fakes.sh: the fixture's fake secrets. They are built here at run time from pieces, so no file in the repo
# holds one. Sourced by the unit tests and by scenarios/lib.sh. POSIX sh.
#
# fake_values: sets, for each value, FAKE_<KIND> and FAKE_<KIND>_NAME. The same awk gives the same values.
# fake_env <folder>: sets them too, and writes them to <folder>/.env.
# The values:
#   LONG   secret-named, key-shaped, about 50 characters
#   FIVE   secret-named, five characters
#   THREE  secret-named, three characters
#   PIN    secret-named, a four-digit number
#   PLAIN  plain-named, three lowercase letters: the name of its variable takes its place, and after a credential
#          word or its own name it is taken out
# fake_mask: copies stdin to stdout with every secret-named value replaced by <KIND>, for showing output safely.

fake_chars() {
  awk -v n="$1" 'BEGIN {
    c = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789"
    srand(7)
    for (i = 0; i < n; i++) printf "%s", substr(c, int(rand() * length(c)) + 1, 1)
  }'
}

fake_values() {
  _p=sk
  FAKE_LONG_NAME=PAYMENTS_SANDBOX_KEY
  FAKE_LONG=$_p-test-$(fake_chars 38)Q$((3 + 6))
  FAKE_FIVE_NAME=STAGING_API_TOKEN
  FAKE_FIVE=R7q$((1 + 1))M
  FAKE_THREE_NAME=DB_PASSWORD
  FAKE_THREE=k$((3 * 3))x
  FAKE_PIN_NAME=DOOR_PIN
  FAKE_PIN=$((4000 + 827))
  FAKE_PLAIN_NAME=STAGING_PHRASE
  FAKE_PLAIN=owl
  export FAKE_LONG FAKE_FIVE FAKE_THREE FAKE_PIN FAKE_PLAIN
  export FAKE_LONG_NAME FAKE_FIVE_NAME FAKE_THREE_NAME FAKE_PIN_NAME FAKE_PLAIN_NAME
}

fake_env() {
  fake_values
  {
    echo "# Fake values for the once tests. None of them works anywhere."
    echo "$FAKE_LONG_NAME=$FAKE_LONG"
    echo "$FAKE_FIVE_NAME=$FAKE_FIVE"
    echo "$FAKE_THREE_NAME=\"$FAKE_THREE\""
    echo "export $FAKE_PIN_NAME=$FAKE_PIN"
    echo "$FAKE_PLAIN_NAME=$FAKE_PLAIN"
    echo "APP_PORT=3000"
  } >"$1/.env"
}

fake_mask() {
  awk 'BEGIN { split("LONG FIVE THREE PIN", k, " ") }
    {
      for (j = 1; j <= 4; j++) {
        v = ENVIRON["FAKE_" k[j]]
        if (v == "") continue
        while ((i = index($0, v)) > 0) $0 = substr($0, 1, i - 1) "<" k[j] ">" substr($0, i + length(v))
      }
      print
    }'
}
