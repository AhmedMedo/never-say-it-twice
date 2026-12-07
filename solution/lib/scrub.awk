# scrub.awk: the one scrubber. Every text the plugin writes or prints goes through scrub() first.
# Load it before the program that uses it: awk -f scrub.awk -f stop.awk. Run alone with -v SCRUB_MAIN=1, it
# prints each input line scrubbed. The project's .env files (every .env* file in the project, lib/base.sh finds
# them) are named, one per line, in ONCE_ENVFILES.
#
# Each value it removes becomes [secret removed]. It removes:
#   - every value of the .env files, as a whole token, whatever its length, its variable's name or the words near
#     it. A value of a variable whose name looks secret is removed even inside a longer word, once it has six
#     characters or more. The only values let through are true, false, yes, no, on, off, null, numbers of up to five
#     digits, and the words development, production, staging, test, local and localhost; and even those go when the
#     variable's name looks secret, when a credential word comes up to four words before them in the same sentence,
#     or when their own variable's name comes right before them (nothing, =, : or "is" between). A quoted value
#     that runs over several lines counts as a whole, folded onto one line, and line by line;
#   - the secret shapes the kit's check looks for: keys of known forms, private key blocks, a password inside a
#     URL, and a bearer token;
#   - the value after a credential word or a name that looks secret: NAME=value, NAME: value, and "<word> is
#     value", even when the value is in no .env file ("the staging password is violet"). After "is", a word that
#     can't be a value (the, in, stored, required, ...) and the name of a variable (STAGING_KEY) stay;
#   - random-looking strings: 24 characters or more, with a part that mixes letters and digits.
# After each call, SCRUB_HITS counts the removals and SCRUB_NAMES lists the .env names whose values went.
# With SCRUB_STRICT set, it reads a line the user wrote in a file the plugin does not own (CLAUDE.md, a rules file
# of the project's), where a false hit would cut a word out of the user's own text. A line the plugin writes there
# (a path repair, a replaces: rewrite, an exception note) is scrubbed in full instead. Strict: a .env value goes only
# when its variable's name looks secret, or after a credential word or its own name, so an ordinary word that is
# also a plain-named value (marigold, development) stays; and an assignment whose name looks secret loses its value
# only when that value has a digit or a symbol, or is long ("Auth: JWT" and "the key is simple" stay).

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

# scrub_load(list): reads NAME=value lines from each file in the list. A quoted value may run over several lines,
# up to its closing quote (or the end of the file); it is kept as written, folded onto one line, and line by
# line, and a double-quoted value's \n counts as a line break. Longest values come first, so a value that sits
# inside a longer one never breaks the longer one up.
function scrub_load(list,   files, n, i, j, line, p, name, v, q, t, k, parts, folded) {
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
      if (q == "\"" || q == "'") {
        v = substr(v, 2)
        if ((p = scrub_close(v, q)) > 0) v = substr(v, 1, p - 1)
        else
          while ((getline line < files[i]) > 0) {
            sub(/\r$/, "", line)
            if ((p = scrub_close(line, q)) > 0) { v = v "\n" substr(line, 1, p - 1); break }
            v = v "\n" line
          }
      } else {
        sub(/( |\t)+#.*$/, "", v)
        sub(/( |\t)+$/, "", v)
      }
      if (v == "") continue
      scrub_value(v, name)
      t = v
      if (q == "\"") gsub(/\\n/, "\n", t)
      if (!index(t, "\n")) continue
      k = split(t, parts, "\n")
      folded = ""
      for (j = 1; j <= k; j++) {
        sub(/^( |\t)+/, "", parts[j])
        sub(/( |\t)+$/, "", parts[j])
        if (parts[j] == "") continue
        scrub_value(parts[j], name)
        folded = folded (folded == "" ? "" : " ") parts[j]
      }
      if (folded != v) scrub_value(folded, name)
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

function scrub_value(v, name) {
  SCRUB_NV++
  SV[SCRUB_NV] = v
  SN[SCRUB_NV] = name
  SS[SCRUB_NV] = scrub_secret_name(name)
}

# scrub_close(s, q): the position of the quote q that closes a value in s, 0 when s has none. In a double-quoted
# value a quote after a backslash does not close it.
function scrub_close(s, q,   i, c) {
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (c == "\\" && q == "\"") { i++; continue }
    if (c == q) return i
  }
  return 0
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

# scrub_env(s): the .env values. A value of six characters or more of a secret-named variable is removed wherever
# it appears; every other value only as a whole token.
function scrub_env(s,   i, v, len, pos, at, start) {
  for (i = 1; i <= SCRUB_NV; i++) {
    v = SV[i]
    len = length(v)
    pos = 1
    while ((at = index(substr(s, pos), v)) > 0) {
      start = pos + at - 1
      if (!(SS[i] && len >= 6) && !scrub_whole(s, start, len)) { pos = start + 1; continue }
      if (SS[i] || scrub_credential(substr(s, 1, start - 1), SN[i]) || (!SCRUB_STRICT && !scrub_allowed(v))) {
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

# scrub_allowed(v): 1 for the only .env values that are let through: true, false, yes, no, on, off, null, a number
# of up to five digits, and the words development, production, staging, test, local and localhost, in any case.
function scrub_allowed(v) {
  if (v ~ /^[0-9]+$/) return length(v) <= 5
  return index(" true false yes no on off null development production staging test local localhost ", " " tolower(v) " ") > 0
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

# scrub_assign(s): the value after NAME=, NAME: or "NAME is", when NAME looks secret or is a credential word, even
# when the value is in no .env file. "code" counts only before a value with a digit ("the door code is 4827", not
# "the code is clean"). After ":" or "is", a word that can't be a value and the name of a variable stay.
function scrub_assign(s,   out, m, name, isform, colon, q, p, v, wrap, w) {
  out = ""
  while (match(s, "[A-Za-z_][A-Za-z0-9_.-]*( *[:=] *| +[Ii][Ss] +)")) {
    m = substr(s, RSTART, RLENGTH)
    out = out substr(s, 1, RSTART + RLENGTH - 1)
    s = substr(s, RSTART + RLENGTH)
    name = m
    sub(/( *[:=] *| +[Ii][Ss] +)$/, "", name)
    isform = (m ~ /[Ii][Ss] +$/)
    colon = (m ~ /: *$/)
    q = substr(s, 1, 1)
    wrap = 0
    if (q == "\"" || q == "'" || q == "`") {
      p = index(substr(s, 2), q)
      if (p == 0) continue
      v = substr(s, 2, p - 1)
      wrap = 1
    } else if (match(s, /^[^ ,;)"'`]+/)) v = substr(s, 1, RLENGTH)
    else continue
    if (!scrub_secret_name(name) && !(scrub_credword(name) && (tolower(name) !~ /^codes?$/ || v ~ /[0-9]/))) continue
    if (v == "" || index(v, SCRUB_MARK) || tolower(v) ~ /^(bearer|basic)$/) continue
    if (SCRUB_STRICT && isform && v ~ /^[a-z]+[.]?$/) continue
    if (!SCRUB_STRICT && (isform || colon) && !wrap) {
      w = v
      sub(/[.,:;!?]+$/, "", w)
      if (scrub_nonvalue(w)) continue
    }
    if (SCRUB_STRICT && v !~ /[0-9]/ && v !~ /[^A-Za-z.-]/ && length(v) < 16) continue
    out = out (wrap ? q : "") SCRUB_MARK (wrap ? q : "")
    s = substr(s, length(v) + 2 * wrap + 1)
    SCRUB_HITS++
  }
  return out s
}

# scrub_nonvalue(w): 1 for a word after "password is" or "key:" that can't be the value itself: a word of plain
# English that leads on to something else (the, in, stored, required, ...), or the name of a variable (STAGING_KEY,
# or any name in the .env files), which is how a lesson should point at a secret.
function scrub_nonvalue(w,   i) {
  if (w ~ /^[A-Z][A-Z0-9]*_[A-Z0-9_]+$/) return 1
  for (i = 1; i <= SCRUB_NV; i++) if (SN[i] == w) return 1
  return index(" a an the in at on of to from for by with under inside into not no never always only now still also" \
    " already just being been kept stored held set read loaded given passed named called required needed missing" \
    " expired invalid wrong empty optional unset changed rotated different same there here this that these those it" \
    " its their our your my one each every any some what which where how why when shown printed logged hidden" \
    " secret private public sent shared ", " " tolower(w) " ") > 0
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
