#!/bin/sh
# The JSON reader (solution/lib/json.awk), run with the awk named in ONCE_TRY_AWK.
. "$(dirname -- "$0")/lib.sh"

# get <json> <path>: sets out to what the reader prints, and st to its exit status.
get() {
  printf '%s' "$1" >"$T/in.json"
  out=$($ONCE_TRY_AWK -v path="$2" -f "$SOL/lib/json.awk" <"$T/in.json")
  st=$?
}

get '{"a":"x"}' a
is "top-level string" "0 x" "$st $out"
get '{"tool_input":{"command":"ls -la","description":"list"}}' tool_input.command
is "nested path" "0 ls -la" "$st $out"
get '{"prompt":"set \"command\": \"rm\" now","tool_input":{"command":"echo ok"}}' tool_input.command
is "a key name inside another string is not a key" "0 echo ok" "$st $out"
get '{"prompt":"set \"command\": \"rm\" now","tool_input":{"command":"echo ok"}}' command
is "a decoy key in a string is never found" "1 " "$st $out"
get '{"x":"command","command":"y"}' command
is "a key name used as a value" "0 y" "$st $out"
get '{"a":{"command":"inner"},"command":"outer"}' command
is "the same key at another depth (outer)" "0 outer" "$st $out"
get '{"a":{"command":"inner"},"command":"outer"}' a.command
is "the same key at another depth (inner)" "0 inner" "$st $out"
get '{"m":"say \"hi\" twice"}' m
is "escaped quotes" '0 say "hi" twice' "$st $out"
get '{"m":"C:\\temp\\new"}' m
is "escaped backslashes" '0 C:\temp\new' "$st $out"
get '{"m":"ends with \\","n":"next"}' m
is "a backslash right before the closing quote" '0 ends with \' "$st $out"
get '{"m":"ends with \\","n":"next"}' n
is "the value after it" "0 next" "$st $out"
get '{"m":"a\\\"b","n":"c"}' m
is "an escaped backslash then an escaped quote" '0 a\"b' "$st $out"
get '{"m":"x\\\\\\\\y"}' m
is "four escaped backslashes in a row" '0 x\\\\y' "$st $out"
get '{"m":"l1\nl2\tt\/x\ry"}' m
is "newline, tab, slash and carriage return" "0 $(printf 'l1\nl2\tt/x\ry')" "$st $out"
get '{"m":"a\bb\fc"}' m
is "backspace and form feed" "0 $(printf 'a\bb\fc')" "$st $out"
get '{"m":"caf\u00e9 \u0041\u0022\u005c\u00E9"}' m
is "ASCII \\u escapes decoded, others kept" '0 caf\u00e9 A"\\u00E9' "$st $out"
get '{"m":"café ✓ 日本"}' m
is "raw UTF-8 passes through" "0 café ✓ 日本" "$st $out"
get '{"m":"{[:,]} \"x\": 1"}' m
is "brackets, colons and commas inside a string" '0 {[:,]} "x": 1' "$st $out"
get '{"a\"b":"v","c":"w"}' c
is "a key with an escaped quote" "0 w" "$st $out"
get '{"n":42,"f":-1.5e3,"t":true,"z":false}' n
is "a number" "0 42" "$st $out"
get '{"n":42,"f":-1.5e3,"t":true,"z":false}' f
is "a number with a sign and an exponent" "0 -1.5e3" "$st $out"
get '{"n":42,"f":-1.5e3,"t":true,"z":false}' t
is "true" "0 true" "$st $out"
get '{"n":42,"f":-1.5e3,"t":true,"z":false}' z
is "false" "0 false" "$st $out"
get '{"a":null,"b":"c"}' a
is "null counts as missing" "1 " "$st $out"
get '{"a":"x"}' b
is "a missing key" "1 " "$st $out"
get '{"a":{"b":1}}' a
is "an object" "2 " "$st $out"
get '{"a":[1,2]}' a
is "an array" "2 " "$st $out"
get '{"edits":[{"old_string":"a"},{"old_string":"b"}]}' edits.1.old_string
is "an array index in the path" "0 b" "$st $out"
get '{"l":["x","y,z","w"]}' l.2
is "the third string of an array" "0 w" "$st $out"
get '{"l":[[1,2],[3,4]],"m":"n"}' l.1.0
is "arrays in an array" "0 3" "$st $out"
get '{"a":{},"b":[],"c":"d"}' c
is "after empty containers" "0 d" "$st $out"
get '{"e":"","f":"g"}' e
is "an empty string" "0 " "$st $out"
get '{"session_id":"abc","hook_event_name":"Stop","stop_hook_active":true,"last_assistant_message":"Done.\nNoted: x | why: y"}' stop_hook_active
is "Stop input: stop_hook_active" "0 true" "$st $out"
get '{"session_id":"abc","hook_event_name":"Stop","stop_hook_active":true,"last_assistant_message":"Done.\nNoted: x | why: y"}' last_assistant_message
is "Stop input: last_assistant_message" "0 $(printf 'Done.\nNoted: x | why: y')" "$st $out"

printf '{\r\n  "a" : {\r\n    "b" : "c d"\r\n  },\r\n  "e" : [ 1 , 2 ]\r\n}\r\n' >"$T/in.json"
out=$($ONCE_TRY_AWK -v path=a.b -f "$SOL/lib/json.awk" <"$T/in.json")
is "spread over lines, with CRLF and spaces" "0 c d" "$? $out"
out=$($ONCE_TRY_AWK -v path=e.1 -f "$SOL/lib/json.awk" <"$T/in.json")
is "an array over lines" "0 2" "$? $out"

# Big messages, built here so no fixture holds them. Each is read the way the hooks read input: from a shell
# variable through the printf builtin into awk, and the result is compared byte for byte.
# big <name> <encoded part> <decoded part> <repeats>: writes <name>.json and the decoded <name>.expect.
big() {
  ENC=$2 DEC=$3 $ONCE_TRY_AWK -v n="$4" -v expect="$T/$1.expect" 'BEGIN {
    printf "{\"session_id\":\"s\",\"last_assistant_message\":\""
    for (i = 0; i < n; i++) printf "%s", ENVIRON["ENC"]
    printf "\",\"stop_hook_active\":false}\n"
    for (i = 0; i < n; i++) printf "%s", ENVIRON["DEC"] > expect
  }' >"$T/$1.json"
}
read_big() { in=$(cat "$T/$1.json"); printf '%s' "$in" 2>/dev/null | $ONCE_TRY_AWK -v path="$2" -f "$SOL/lib/json.awk"; }

dec=$(printf 'line "quoted", a back\\slash, a tab\there, caf\\u00e9, A/ end\nX')
dec=${dec%X}
big dense 'line \"quoted\", a back\\slash, a tab\there, caf\u00e9, \u0041\/ end\n' "$dec" 3000
read_big dense last_assistant_message >"$T/dense.out"
ok "dense escapes, $(wc -c <"$T/dense.json" | tr -d ' ') bytes, decoded exactly" cmp -s "$T/dense.expect" "$T/dense.out"
is "the field after a dense message" "false" "$(read_big dense stop_hook_active)"

big quotes '\"q\" ' '"q" ' 40000
read_big quotes last_assistant_message >"$T/quotes.out"
ok "80000 escaped quotes, $(wc -c <"$T/quotes.json" | tr -d ' ') bytes, decoded exactly" cmp -s "$T/quotes.expect" "$T/quotes.out"

big run 'abcdefghij' 'abcdefghij' 20000
read_big run last_assistant_message >"$T/run.out"
ok "one unbroken run of $(wc -c <"$T/run.json" | tr -d ' ') bytes" cmp -s "$T/run.expect" "$T/run.out"

# Speed: the dense message read through the same path, timed with time -p (bash's keyword, or the time utility).
secs=$({ time -p sh -c 'in=$(cat "$1"); printf "%s" "$in" | $2 -v path=last_assistant_message -f "$3" >/dev/null' \
  sh "$T/dense.json" "$ONCE_TRY_AWK" "$SOL/lib/json.awk"; } 2>&1 >/dev/null | awk '/^real/ { print $2; exit }')
if [ -z "$secs" ]; then
  failed=$((failed + 1))
  echo "  FAIL no sub-second timer (time -p) on this machine"
else
  echo "  timing: dense message read in $secs s"
  ok "dense message read in less than a second ($secs s)" awk -v s="$secs" 'BEGIN { exit !(s < 1.0) }'
fi

finish
