# json.awk: prints the value at one path of the JSON document on stdin.
#   awk -v path=tool_input.command -f json.awk
# A path is object keys and array indexes joined by dots, such as tool_input.edits.0.new_string.
# A string is printed decoded, with no newline added. A \u escape for an ASCII character is decoded; any other
# \u escape is printed as written. A number, true or false is printed as written.
# Exit status: 0 found, 1 missing or null, 2 an object or an array.
#
# How it reads: each line is split once on the double quote. The pieces alternate between text outside strings
# and text inside them. A piece whose closing run of backslashes has an odd length stops at an escaped quote, so its
# string goes on into the next piece. A string is decoded by splitting each of its pieces once on the backslash,
# and the value is printed piece by piece. Nothing walks a long string character by character, and nothing is
# joined or copied again and again, so a message of a few hundred kilobytes takes a fraction of a second.

BEGIN { depth = 0; want = "value"; found = 0; status = 1; HEX = "0123456789abcdef" }

{
  n = split($0, p, "\"")
  outside(p[1])
  i = 2
  while (!found && i <= n) {
    j = i
    while (j < n && odd(p[j])) j++
    text(i, j)
    if (!found && j < n) outside(p[j + 1])
    i = j + 2
  }
  if (found) exit
}

END { exit status }

# odd(s): 1 when the run of backslashes closing s has an odd length.
function odd(s) { return match(s, /\\+$/) ? RLENGTH % 2 : 0 }

# here(): the path of the value that comes next.
function here(   k) {
  if (depth == 0) return ""
  k = (kind[depth] == "o") ? key[depth] : idx[depth]
  return (base[depth] == "") ? k : base[depth] "." k
}

# outside(x): text between strings: brackets, colons, commas, numbers, true, false, null.
function outside(x,   n, i, c, tok) {
  gsub(/ /, "", x); gsub(/\t/, "", x); gsub(/\r/, "", x)
  n = length(x); tok = ""
  for (i = 1; i <= n && !found; i++) {
    c = substr(x, i, 1)
    if (c == "{" || c == "[" || c == "}" || c == "]" || c == ",") {
      if (tok != "") { scalar(tok); tok = ""; if (found) return }
      if (c == "{" || c == "[") open(c)
      else if (c == ",") {
        if (depth > 0 && kind[depth] == "a") { idx[depth]++; want = "value" } else want = "key"
      } else { if (depth > 0) depth--; want = "after" }
    } else if (c == ":") want = "value"
    else tok = tok c
  }
  if (tok != "" && !found) scalar(tok)
}

function open(c,   at) {
  at = here()
  if (want == "value" && at == path) { found = 1; status = 2; return }
  depth++; kind[depth] = (c == "{") ? "o" : "a"; base[depth] = at
  if (c == "{") { want = "key"; key[depth] = "" } else { want = "value"; idx[depth] = 0 }
}

function scalar(tok) {
  if (want == "value" && here() == path) {
    found = 1
    if (tok == "null") status = 1; else { printf "%s", tok; status = 0 }
  }
  want = "after"
}

# text(i, j): the string made of pieces p[i] to p[j]: a key, or a value.
function text(i, j) {
  if (want == "key") { buf = ""; decode(i, j, 0); key[depth] = buf; want = "colon"; return }
  if (want == "value" && here() == path) { found = 1; status = 0; decode(i, j, 1) }
  want = "after"
}

# decode(i, j, out): decodes pieces p[i] to p[j]; out 1 prints them, out 0 appends them to buf.
function decode(i, j, out,   k, s) {
  for (k = i; k <= j; k++) {
    s = p[k]
    if (k < j) s = substr(s, 1, length(s) - 1)
    unescape(s, out)
    if (k < j) put("\"", out)
  }
}

# unescape(s, out): s holds no quote. Split once on the backslash: each part after the first starts with an
# escape letter, except the part that follows an escaped backslash, which is plain text.
function unescape(s, out,   q, m, k, c, code, plain) {
  m = split(s, q, "\\")
  put(q[1], out)
  plain = 0
  for (k = 2; k <= m; k++) {
    if (plain) { put(q[k], out); plain = 0; continue }
    if (q[k] == "") { put("\\", out); plain = 1; continue }
    c = substr(q[k], 1, 1)
    if (c == "u") {
      code = hexval(substr(q[k], 2, 4))
      if (code > 0 && code < 128) put(sprintf("%c", code) substr(q[k], 6), out)
      else put("\\" q[k], out)
      continue
    }
    if (c == "n") c = "\n"
    else if (c == "t") c = "\t"
    else if (c == "r") c = "\r"
    else if (c == "b") c = "\b"
    else if (c == "f") c = "\f"
    else if (c != "/") { put("\\" q[k], out); continue }
    put(c substr(q[k], 2), out)
  }
}

function hexval(h,   i, d, v) {
  if (length(h) != 4) return -1
  v = 0
  for (i = 1; i <= 4; i++) {
    d = index(HEX, tolower(substr(h, i, 1)))
    if (d == 0) return -1
    v = v * 16 + d - 1
  }
  return v
}

function put(s, out) { if (out) printf "%s", s; else buf = buf s }
