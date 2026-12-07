# scrub.awk: the one scrubber. Every text the plugin writes or prints goes through scrub() first.
# Load it before the program that uses it: awk -f scrub.awk -f stop.awk. Run alone with -v SCRUB_MAIN=1, it
# prints each input line scrubbed. The project's .env files are named, one per line, in ONCE_ENVFILES.
#
# Each value it removes becomes [secret removed]. It removes:
#   - values from the .env files, by four rules, and the first rule that matches wins:
#       1. a value of a variable whose name looks secret, at any length;
#       2. any value that is one of the four words after a credential word in the same sentence, or that comes
#          right after its own variable name (nothing, =, : or "is" between);
#       3. any other value, as a whole token, with four characters or more, or a capital, a symbol, or letters
#          and digits mixed; true, false, yes, no, on, off, null and numbers of up to five digits are kept;
#       4. what is left is kept: a plain-named value of up to three lowercase letters, and the words of rule 3;
#   - the secret shapes the kit's check looks for: keys of known forms, private key blocks, a password inside a
#     URL, and a bearer token;
#   - the value of an assignment whose name looks secret: NAME=value, NAME: value, and NAME is value when the
#     value is not a plain lowercase word;
#   - random-looking strings: 24 characters or more, with a part that mixes letters and digits.
# After each call, SCRUB_HITS counts the removals and SCRUB_NAMES lists the .env names whose values went.
# With SCRUB_STRICT set, it reads a line the user wrote in a file the plugin does not own (CLAUDE.md, a rules file
# of the project's), where a false hit would cut a word out of the user's own text. A line the plugin writes there
# (a path repair, a replaces: rewrite, an exception note) is scrubbed in full instead. Strict: .env rule 3 is left
# out, so an ordinary word that is also a plain-named value (development, localhost) stays, and an assignment whose
# name looks secret loses its value only when that value has a digit or a symbol, or is long ("Auth: JWT" stays).

BEGIN {
  SCRUB_MARK = "\001"
  scrub_load(ENVIRON["ONCE_ENVFILES"])
}

SCRUB_MAIN { print scrub($0) }

function scrub(s) {
  SCRUB_HITS = 0
  SCRUB_NAMES = ""
  gsub(/\[secret removed\]/, SCRUB_MARK, s)
  s = scrub_env(s)
  s = scrub_shape(s, "sk-[A-Za-z0-9_-]+", 23, 0)
  s = scrub_shape(s, "gh[opsur]_[A-Za-z0-9]+", 34, 0)
  s = scrub_shape(s, "github_pat_[A-Za-z0-9_]+", 41, 0)
  s = scrub_shape(s, "npm_[A-Za-z0-9]+", 34, 0)
  s = scrub_shape(s, "AKIA[0-9A-Z]+", 20, 0)
  s = scrub_shape(s, "xox[abprs]-[A-Za-z0-9-]+", 15, 0)
  s = scrub_shape(s, "[Bb]earer [A-Za-z0-9._~+/-]+", 27, 7)
  s = scrub_url(s)
  s = scrub_pem(s)
  s = scrub_assign(s)
  s = scrub_random(s)
  gsub(/\001/, "[secret removed]", s)
  return s
}

# scrub_load(list): reads NAME=value lines from each file in the list. Longest values come first, so a value
# that sits inside a longer one never breaks the longer one up.
function scrub_load(list,   files, n, i, j, line, p, name, v, q, t) {
  SCRUB_NV = 0
  n = split(list, files, "\n")
  for (i = 1; i <= n; i++) {
    if (files[i] == "") continue
    while ((getline line < files[i]) > 0) {
      sub(/\r$/, "", line)
      sub(/^( |\t)+/, "", line)
      if (line == "" || substr(line, 1, 1) == "#") continue
      sub(/^export( |\t)+/, "", line)
      p = index(line, "=")
      if (p < 2) continue
      name = substr(line, 1, p - 1)
      sub(/( |\t)+$/, "", name)
      if (name !~ /^[A-Za-z_][A-Za-z0-9_.-]*$/) continue
      v = substr(line, p + 1)
      sub(/^( |\t)+/, "", v)
      q = substr(v, 1, 1)
      if ((q == "\"" || q == "'") && (p = index(substr(v, 2), q)) > 0) v = substr(v, 2, p - 1)
      else {
        sub(/( |\t)+#.*$/, "", v)
        sub(/( |\t)+$/, "", v)
      }
      if (v == "") continue
      SCRUB_NV++
      SV[SCRUB_NV] = v
      SN[SCRUB_NV] = name
      SS[SCRUB_NV] = scrub_secret_name(name)
    }
    close(files[i])
  }
  for (i = 2; i <= SCRUB_NV; i++)
    for (j = i; j > 1 && length(SV[j]) > length(SV[j - 1]); j--) {
      t = SV[j]; SV[j] = SV[j - 1]; SV[j - 1] = t
      t = SN[j]; SN[j] = SN[j - 1]; SN[j - 1] = t
      t = SS[j]; SS[j] = SS[j - 1]; SS[j - 1] = t
    }
}

# scrub_secret_name(name): 1 when a variable name looks secret, judged on its parts (API_KEY, DB_PASSWORD).
function scrub_secret_name(name,   parts, n, i, p) {
  n = split(tolower(name), parts, /[^a-z0-9]+/)
  for (i = 1; i <= n; i++) {
    p = parts[i]
    if (p == "pin" || p == "pass" || p == "pwd" || p == "dsn") return 1
    if (index(p, "key") || index(p, "token") || index(p, "secret") || index(p, "passw") || index(p, "passcode") ||
      index(p, "credential") || index(p, "private") || index(p, "login") || index(p, "auth")) return 1
  }
  return 0
}

# scrub_env(s): the four rules for .env values. A long value of a secret-named variable is removed wherever it
# appears; every other value only as a whole token.
function scrub_env(s,   i, v, len, pos, at, start) {
  for (i = 1; i <= SCRUB_NV; i++) {
    v = SV[i]
    len = length(v)
    pos = 1
    while ((at = index(substr(s, pos), v)) > 0) {
      start = pos + at - 1
      if (!(SS[i] && len >= 6) && !scrub_whole(s, start, len)) { pos = start + 1; continue }
      if (SS[i] || scrub_credential(substr(s, 1, start - 1), SN[i]) || (!SCRUB_STRICT && scrub_rule3(v))) {
        s = substr(s, 1, start - 1) SCRUB_MARK substr(s, start + len)
        SCRUB_HITS++
        if (index(" " SCRUB_NAMES " ", " " SN[i] " ") == 0) SCRUB_NAMES = SCRUB_NAMES (SCRUB_NAMES == "" ? "" : " ") SN[i]
        pos = start + 1
      } else pos = start + len
    }
  }
  return s
}

function scrub_whole(s, start, len,   b, a) {
  b = (start > 1) ? substr(s, start - 1, 1) : ""
  a = substr(s, start + len, 1)
  return b !~ /[A-Za-z0-9_]/ && a !~ /[A-Za-z0-9_]/
}

# scrub_credential(before, name): 1 when the text before a value puts it in a credential context.
function scrub_credential(before, name,   t, w, n, i, seen, c) {
  t = before
  sub(/["'`]+$/, "", t)
  sub(/ +$/, "", t)
  if (t ~ /[:=]$/) {
    t = substr(t, 1, length(t) - 1)
    sub(/ +$/, "", t)
  } else if (tolower(t) ~ /(^|[^a-z0-9_])is$/) {
    t = substr(t, 1, length(t) - 2)
    sub(/ +$/, "", t)
  }
  if (length(t) >= length(name) && tolower(substr(t, length(t) - length(name) + 1)) == tolower(name)) {
    c = substr(t, length(t) - length(name), 1)
    if (length(t) == length(name) || c !~ /[A-Za-z0-9_]/) return 1
  }
  t = before
  while (match(t, /[.!?] /)) t = substr(t, RSTART + RLENGTH)
  n = split(t, w, /[^A-Za-z0-9_]+/)
  seen = 0
  for (i = n; i >= 1 && seen < 4; i--) {
    if (w[i] == "") continue
    seen++
    if (scrub_credword(w[i])) return 1
  }
  return 0
}

function scrub_credword(w,   p, n, i, x) {
  n = split(tolower(w), p, "_")
  for (i = 1; i <= n; i++) {
    x = p[i]
    if (length(x) > 3 && x ~ /s$/) x = substr(x, 1, length(x) - 1)
    if (x == "password" || x == "passcode" || x == "pin" || x == "code" || x == "key" || x == "token" ||
      x == "secret" || x == "login" || x == "passwd" || x == "pwd") return 1
  }
  return 0
}

function scrub_rule3(v,   l) {
  l = tolower(v)
  if (l == "true" || l == "false" || l == "yes" || l == "no" || l == "on" || l == "off" || l == "null") return 0
  if (v ~ /^[0-9]+$/ && length(v) <= 5) return 0
  if (length(v) >= 4 || v ~ /[A-Z]/ || v ~ /[^A-Za-z0-9]/) return 1
  return v ~ /[A-Za-z]/ && v ~ /[0-9]/
}

# scrub_shape(s, re, min, keep): removes each match of re that is at least min long and starts a word. The first
# keep characters of a match stay (the word "Bearer").
function scrub_shape(s, re, min, keep,   out, b) {
  out = ""
  while (match(s, re)) {
    b = (RSTART > 1) ? substr(s, RSTART - 1, 1) : ""
    if (RLENGTH >= min && b !~ /[A-Za-z0-9]/) {
      out = out substr(s, 1, RSTART - 1 + keep) SCRUB_MARK
      SCRUB_HITS++
    } else out = out substr(s, 1, RSTART + RLENGTH - 1)
    s = substr(s, RSTART + RLENGTH)
  }
  return out s
}

# scrub_url(s): in a URL that carries a user and a password before its host, only the scheme and the host stay.
function scrub_url(s,   out, m, p) {
  out = ""
  while (match(s, "[a-z][a-z0-9+.-]*://[^/ :@]+:[^/ @]+@")) {
    m = substr(s, RSTART, RLENGTH)
    p = index(m, "://")
    out = out substr(s, 1, RSTART - 1) substr(m, 1, p + 2) SCRUB_MARK "@"
    SCRUB_HITS++
    s = substr(s, RSTART + RLENGTH)
  }
  return out s
}

# scrub_pem(s): a private key block, from its first line to its last, or to the end of the text.
function scrub_pem(s,   head, rest, e) {
  while (match(s, "-----BEGIN [A-Z ]*PRIVATE KEY-----")) {
    head = substr(s, 1, RSTART - 1)
    rest = substr(s, RSTART + RLENGTH)
    if (match(rest, "-----END [A-Z ]*PRIVATE KEY-----")) rest = substr(rest, RSTART + RLENGTH)
    else rest = ""
    s = head SCRUB_MARK rest
    SCRUB_HITS++
  }
  return s
}

# scrub_assign(s): the value after NAME=, NAME: or NAME is, when NAME looks secret.
function scrub_assign(s,   out, m, name, isform, q, p, v, wrap) {
  out = ""
  while (match(s, "[A-Za-z_][A-Za-z0-9_.-]*( *[:=] *| +[Ii][Ss] +)")) {
    m = substr(s, RSTART, RLENGTH)
    out = out substr(s, 1, RSTART + RLENGTH - 1)
    s = substr(s, RSTART + RLENGTH)
    name = m
    sub(/( *[:=] *| +[Ii][Ss] +)$/, "", name)
    if (!scrub_secret_name(name)) continue
    isform = (m ~ /[Ii][Ss] +$/)
    q = substr(s, 1, 1)
    wrap = 0
    if (q == "\"" || q == "'" || q == "`") {
      p = index(substr(s, 2), q)
      if (p == 0) continue
      v = substr(s, 2, p - 1)
      wrap = 1
    } else if (match(s, /^[^ ,;)"'`]+/)) v = substr(s, 1, RLENGTH)
    else continue
    if (v == "" || index(v, SCRUB_MARK) || (isform && v ~ /^[a-z]+[.]?$/) || tolower(v) ~ /^(bearer|basic)$/) continue
    if (SCRUB_STRICT && v !~ /[0-9]/ && v !~ /[^A-Za-z.-]/ && length(v) < 16) continue
    out = out (wrap ? q : "") SCRUB_MARK (wrap ? q : "")
    s = substr(s, length(v) + 2 * wrap + 1)
    SCRUB_HITS++
  }
  return out s
}

# scrub_random(s): runs of 24 characters or more that look random: some part of them mixes letters and digits.
function scrub_random(s,   out, r) {
  out = ""
  while (match(s, "[A-Za-z0-9_+=-]+")) {
    r = substr(s, RSTART, RLENGTH)
    if (RLENGTH >= 24 && scrub_randomish(r)) {
      out = out substr(s, 1, RSTART - 1) SCRUB_MARK
      SCRUB_HITS++
    } else out = out substr(s, 1, RSTART + RLENGTH - 1)
    s = substr(s, RSTART + RLENGTH)
  }
  return out s
}

function scrub_randomish(r,   p, n, i) {
  if (r !~ /[A-Za-z]/ || r !~ /[0-9]/) return 0
  n = split(r, p, /[-_=]+/)
  for (i = 1; i <= n; i++) if (length(p[i]) >= 6 && p[i] ~ /[A-Za-z]/ && p[i] ~ /[0-9]/) return 1
  return 0
}
