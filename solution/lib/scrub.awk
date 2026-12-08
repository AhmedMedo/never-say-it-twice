# scrub.awk: the one scrubber. Every text the plugin writes or prints goes through scrub() first.
# Load it before the program that uses it: awk -f scrub.awk -f stop.awk. Run alone with -v SCRUB_MAIN=1, it
# prints each input line scrubbed. The project's .env files (every .env* file in the project, lib/base.sh finds
# them) are named, one per line, in ONCE_ENVFILES.
#
# No value of the .env files comes out of it. A value is either removed, and becomes [secret removed], or, when
# nothing about it says secret, replaced by the name of the variable that holds it.
#
# It removes:
#   - a value of a variable whose name looks secret, as a whole token, and even inside a longer word once it has
#     six characters or more;
#   - any other .env value in a credential context: a credential word up to four words before it in the same
#     sentence, or its own variable's name right before it (nothing, =, : or "is" between);
#   - the secret shapes the kit's check looks for: keys of known forms, private key blocks, a password inside a
#     URL, and a bearer token;
#   - the value after a credential word or a name that looks secret: NAME=value, NAME: value, and "<word> is
#     value", even when the value is in no .env file ("the staging password is violet"). After "is", a word that
#     can't be a value (the, in, stored, required, ...) and the name of a variable (STAGING_KEY) stay;
#   - random-looking strings: 24 characters or more, with a part that mixes letters and digits.
# It replaces every other .env value, as a whole token, with a reference to its variable: "the value of
# CACHE_DRIVER (.env)", naming each variable that holds that value and each file it is in (a path from the project
# root); an article right before the value (a, an, the) becomes the reference's own "the". A value held by a
# secret-looking name anywhere counts as secret everywhere. The only values let through
# are true, false, yes, no, on, off, null, numbers of up to five digits, and the words development, production,
# staging, test, local and localhost. A quoted value that runs over several lines counts as a whole, folded onto one
# line, and line by line. A reference it wrote is left as it is when the text is scrubbed again.
# After each call, SCRUB_HITS counts the removals and SCRUB_NAMES lists the .env names whose values were removed;
# SCRUB_REFS counts the references and SCRUB_REFNAMES lists the names they give; SCRUB_KEPTNAMES lists the names of
# the references the text held already. A reference never holds a value itself: a file path that would is left out
# of it, and a value whose reference would still hold one is removed instead. A value that looks like a secret by
# its shape counts as secret whatever its name. The control characters the scrubber marks with (\001 to \004) are
# taken out of the text first.
# With SCRUB_STRICT set, it reads a line the user wrote in a file the plugin does not own (CLAUDE.md, a rules file
# of the project's), where a false hit would cut a word out of the user's own text. A line the plugin writes there
# (a path repair, a replaces: rewrite, an exception note) is scrubbed in full instead. Strict: a .env value goes only
# when its variable's name looks secret, or after a credential word or its own name, so an ordinary word that is
# also a plain-named value (marigold, development) stays, with no reference in its place; and an assignment whose
# name looks secret loses its value only when that value has a digit or a symbol, or is long ("Auth: JWT" and "the
# key is simple" stay).

BEGIN {
  SCRUB_MARK = "\001"
  scrub_load(ENVIRON["ONCE_ENVFILES"])
}

SCRUB_MAIN { print scrub($0) }

# While a text is scrubbed, each reference stands in it as a placeholder of control characters (\002, k times \004,
# \003), so no later step can find a value inside it; the placeholders become the references at the end.
function scrub(s) {
  SCRUB_HITS = 0
  SCRUB_NAMES = ""
  SCRUB_REFS = 0
  SCRUB_REFNAMES = ""
  SCRUB_KEPTNAMES = ""
  SCRUB_NPH = 0
  split("", SCRUB_PHK)
  # The characters the marks and placeholders are made of never come in: one inside a value would hide it.
  gsub("[\001\002\003\004]", "", s)
  gsub(/\[secret removed\]/, SCRUB_MARK, s)
  if (SCRUB_NRV && index(tolower(s), "the value of ")) s = scrub_keep_refs(s)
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
  if (SCRUB_NPH) s = scrub_put_refs(s)
  return s
}

# scrub_load(list): reads NAME=value lines from each file in the list, the files in order of their paths. A quoted
# value may run over several lines, up to its closing quote (or the end of the file); it is kept as written, folded
# onto one line, and line by line, and a double-quoted value's \n counts as a line break. Longest values come first,
# so a value that sits inside a longer one never breaks the longer one up. Then, for each distinct value: whether any
# name that holds it looks secret (SCRUB_VSEC), the names that hold it (SCRUB_VNAMES, space-separated), and the
# reference that stands for it (SCRUB_VREF); SCRUB_FIRST is the first entry of that value, the only one scrub_env
# looks for.
function scrub_load(list,   files, n, i, j, line, p, name, v, q, t, k, parts, folded, root, vf, again, frame, bad, nspan) {
  SCRUB_NV = 0
  SCRUB_NRV = 0
  n = split(list, files, "\n")
  for (i = 2; i <= n; i++)
    for (j = i; j > 1 && files[j] < files[j - 1]; j--) { t = files[j]; files[j] = files[j - 1]; files[j - 1] = t }
  root = ENVIRON["ONCE_PROJECT"]
  for (i = 1; i <= n; i++) {
    if (files[i] == "") continue
    # The file as the reference shows it: its path from the project root, else its own name, never a home folder.
    SCRUB_FILE = files[i]
    if (root != "" && index(SCRUB_FILE, root "/") == 1) SCRUB_FILE = substr(SCRUB_FILE, length(root) + 2)
    else sub(/^.*\//, "", SCRUB_FILE)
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
      t = SF[j]; SF[j] = SF[j - 1]; SF[j - 1] = t
    }
  # The sort moves a value only past a shorter one, so the entries of one value keep the order of the files. A value
  # counts as secret when a name that holds it looks secret, or when it looks like a secret itself (a key, a URL
  # with a password, a random string).
  for (i = 1; i <= SCRUB_NV; i++) {
    v = SV[i]
    if (!(v in SCRUB_FIRST)) { SCRUB_FIRST[v] = i; SCRUB_VSEC[v] = scrub_looks_secret(v); SCRUB_VNAMES[v] = ""; vf[v] = "" }
    if (SS[i]) SCRUB_VSEC[v] = 1
    if (index(" " SCRUB_VNAMES[v] " ", " " SN[i] " ") == 0) SCRUB_VNAMES[v] = SCRUB_VNAMES[v] (SCRUB_VNAMES[v] == "" ? "" : " ") SN[i]
    if (index(", " vf[v] ", ", ", " SF[i] ", ") == 0) vf[v] = vf[v] (vf[v] == "" ? "" : ", ") SF[i]
  }
  # A reference never holds a value itself: a file path that holds one is left out of it (.env.testing, when a
  # variable is testing), and a reference that still holds one is not used: its value is removed instead, and counts
  # as secret from then on, so the references are made again until none changes.
  # A reference is checked by its pieces, so a long .env costs little: its fixed words, each file path, each name
  # (only a whole name, or a part of it between dots and dashes, can be a value there), and, against the whole
  # reference, the few values with a space, a bracket or a comma in them, the only ones that could span two pieces.
  for (v in SCRUB_FIRST) if (v ~ /[ (),]/) SCRUB_SPAN[++nspan] = v
  again = 1
  while (again) {
    again = 0
    split("", SCRUB_HOLDC)
    frame = scrub_holds("the value of or The")
    for (v in SCRUB_FIRST) {
      if (SCRUB_VSEC[v]) continue
      k = split(vf[v], parts, ", ")
      t = ""
      for (j = 1; j <= k; j++) if (!scrub_holds(parts[j])) t = t (t == "" ? "" : ", ") parts[j]
      bad = frame
      k = split(SCRUB_VNAMES[v], parts, " ")
      for (j = 1; j <= k && !bad; j++) bad = scrub_name_holds(parts[j])
      name = SCRUB_VNAMES[v]
      gsub(/ /, " or ", name)
      SCRUB_VREF[v] = "the value of " name (t == "" ? "" : " (" t ")")
      for (j = 1; j <= nspan && !bad; j++)
        bad = scrub_holds_one(SCRUB_VREF[v], SCRUB_SPAN[j]) || scrub_holds_one("T" substr(SCRUB_VREF[v], 2), SCRUB_SPAN[j])
      if (bad) { SCRUB_VSEC[v] = 1; again = 1 }
    }
  }
  # A reference that ends with its files sits inside no other one, so their order does not matter. One with no file
  # can sit inside a longer one ("the value of A" in "the value of AB"): those come last, longest first.
  k = 0
  for (v in SCRUB_FIRST) {
    if (SCRUB_VSEC[v]) continue
    if (SCRUB_VREF[v] !~ /\)$/) { parts[++k] = v; continue }
    scrub_ref_add(v)
  }
  for (i = 2; i <= k; i++)
    for (j = i; j > 1 && length(SCRUB_VREF[parts[j]]) > length(SCRUB_VREF[parts[j - 1]]); j--) {
      t = parts[j]; parts[j] = parts[j - 1]; parts[j - 1] = t
    }
  for (i = 1; i <= k; i++) scrub_ref_add(parts[i])
}

function scrub_ref_add(v) {
  SCRUB_RV[++SCRUB_NRV] = SCRUB_VREF[v]
  SCRUB_RN[SCRUB_NRV] = SCRUB_VNAMES[v]
  SCRUB_RV[++SCRUB_NRV] = "T" substr(SCRUB_VREF[v], 2)
  SCRUB_RN[SCRUB_NRV] = SCRUB_VNAMES[v]
}

# scrub_looks_secret(v): 1 when the value itself has the shape of a secret: the shapes, the URL with a password, the
# private key block, an assignment of a secret and the random string that scrub() removes in any text.
function scrub_looks_secret(v,   t) {
  SCRUB_HITS = 0
  t = v
  t = scrub_shape(t, "sk-[A-Za-z0-9_-]+", 23, 0)
  t = scrub_shape(t, "gh[opsur]_[A-Za-z0-9]+", 34, 0)
  t = scrub_shape(t, "github_pat_[A-Za-z0-9_]+", 41, 0)
  t = scrub_shape(t, "npm_[A-Za-z0-9]+", 34, 0)
  t = scrub_shape(t, "AKIA[0-9A-Z]+", 20, 0)
  t = scrub_shape(t, "xox[abprs]-[A-Za-z0-9-]+", 15, 0)
  t = scrub_shape(t, "[Bb]earer [A-Za-z0-9._~+/-]+", 27, 7)
  t = scrub_url(t)
  t = scrub_pem(t)
  t = scrub_assign(t)
  t = scrub_random(t)
  t = SCRUB_HITS > 0
  SCRUB_HITS = 0
  return t
}

# scrub_holds(t): 1 when the text holds a value that may not be written (scrub_holds_one), remembered per text.
function scrub_holds(t,   w) {
  if (t in SCRUB_HOLDC) return SCRUB_HOLDC[t]
  SCRUB_HOLDC[t] = 0
  for (w in SCRUB_FIRST) if (scrub_holds_one(t, w)) { SCRUB_HOLDC[t] = 1; break }
  return SCRUB_HOLDC[t]
}

# scrub_holds_one(t, w): 1 when the text holds the value w where it may not be written: a secret one of six
# characters or more anywhere, any other one that is not on the allowed list as a whole token.
function scrub_holds_one(t, w,   pos, at) {
  if (SCRUB_VSEC[w] && length(w) >= 6) return index(t, w) > 0
  if (!SCRUB_VSEC[w] && scrub_allowed(w)) return 0
  pos = 1
  while ((at = index(substr(t, pos), w)) > 0) {
    if (scrub_whole(t, pos + at - 1, length(w))) return 1
    pos += at
  }
  return 0
}

# scrub_name_holds(nm): 1 when a variable's name is, or has between dots and dashes, a value that may not be written.
function scrub_name_holds(nm,   pc, sp, n, rest, i, j, run) {
  n = 0
  rest = nm
  while (match(rest, /[.-]/)) {
    pc[++n] = substr(rest, 1, RSTART - 1)
    sp[n] = substr(rest, RSTART, 1)
    rest = substr(rest, RSTART + 1)
  }
  pc[++n] = rest
  for (i = 1; i <= n; i++) {
    run = ""
    for (j = i; j <= n; j++) {
      run = run (j > i ? sp[j - 1] : "") pc[j]
      if ((run in SCRUB_FIRST) && (SCRUB_VSEC[run] || !scrub_allowed(run))) return 1
    }
  }
  return 0
}

function scrub_value(v, name) {
  SCRUB_NV++
  SV[SCRUB_NV] = v
  SN[SCRUB_NV] = name
  SS[SCRUB_NV] = scrub_secret_name(name)
  SF[SCRUB_NV] = SCRUB_FILE
}

# scrub_ph(ref): the placeholder for a reference in this call; the same reference gets the same placeholder.
function scrub_ph(ref,   k, p, i) {
  if (ref in SCRUB_PHK) k = SCRUB_PHK[ref]
  else { k = ++SCRUB_NPH; SCRUB_PHK[ref] = k; SCRUB_PHT[k] = ref }
  p = "\002"
  for (i = 1; i <= k; i++) p = p "\004"
  return p "\003"
}

# scrub_keep_refs(s): each reference already in the text, one this scrubber writes, becomes a placeholder.
# SCRUB_KEPTNAMES gets the names they give.
function scrub_keep_refs(s,   r, at, ref) {
  for (r = 1; r <= SCRUB_NRV; r++) {
    ref = SCRUB_RV[r]
    while ((at = index(s, ref)) > 0) {
      s = substr(s, 1, at - 1) scrub_ph(ref) substr(s, at + length(ref))
      SCRUB_KEPTNAMES = scrub_add(SCRUB_KEPTNAMES, SCRUB_RN[r])
    }
  }
  return s
}

# scrub_put_refs(s): each placeholder becomes its reference. A placeholder a later step removed is gone already.
function scrub_put_refs(s,   k, p, i, at) {
  for (k = 1; k <= SCRUB_NPH; k++) {
    p = "\002"
    for (i = 1; i <= k; i++) p = p "\004"
    p = p "\003"
    while ((at = index(s, p)) > 0) s = substr(s, 1, at - 1) SCRUB_PHT[k] substr(s, at + length(p))
  }
  gsub("[\002\003\004]", "", s)
  return s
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
# it appears; every other value only as a whole token. A secret one, or one in a credential context, is removed; a
# plain one, outside strict mode and not on the allowed list, gives way to its reference.
function scrub_env(s,   i, v, len, pos, at, start, sec, names, ph, ref, cut, before, t) {
  for (i = 1; i <= SCRUB_NV; i++) {
    v = SV[i]
    if (SCRUB_FIRST[v] != i) continue
    sec = SCRUB_VSEC[v]
    names = SCRUB_VNAMES[v]
    len = length(v)
    pos = 1
    while ((at = index(substr(s, pos), v)) > 0) {
      start = pos + at - 1
      if (!(sec && len >= 6) && !scrub_whole(s, start, len)) { pos = start + 1; continue }
      if (sec || scrub_credential(substr(s, 1, start - 1), names)) {
        s = substr(s, 1, start - 1) SCRUB_MARK substr(s, start + len)
        SCRUB_HITS++
        SCRUB_NAMES = scrub_add(SCRUB_NAMES, names)
        pos = start + 1
      } else if (!SCRUB_STRICT && !scrub_allowed(v)) {
        # An article right before the value goes into the reference's own "the" ("the redis cache" reads "the value
        # of CACHE_DRIVER (.env) cache"), and a capital stays a capital.
        ref = SCRUB_VREF[v]
        cut = 0
        before = substr(s, 1, start - 1)
        if (match(before, /([Tt]he|[Aa]n?) $/) && (RSTART == 1 || substr(before, RSTART - 1, 1) !~ /[A-Za-z0-9_]/)) {
          cut = RLENGTH
          if (substr(before, RSTART, 1) ~ /[TA]/) {
            # A capital article folds only where a sentence starts ("Plan A redis" keeps its A).
            t = substr(before, 1, RSTART - 1)
            if (t ~ /(^|[.!?:|] *)$/ || t ~ /] *$/) ref = "T" substr(ref, 2)
            else cut = 0
          }
        }
        ph = scrub_ph(ref)
        s = substr(s, 1, start - 1 - cut) ph substr(s, start + len)
        start -= cut
        SCRUB_REFS++
        SCRUB_REFNAMES = scrub_add(SCRUB_REFNAMES, names)
        pos = start + length(ph)
      } else pos = start + len
    }
  }
  return s
}

# scrub_add(list, names): the space-separated list with each of the names that is not in it yet.
function scrub_add(list, names,   a, n, i) {
  n = split(names, a, " ")
  for (i = 1; i <= n; i++) if (index(" " list " ", " " a[i] " ") == 0) list = list (list == "" ? "" : " ") a[i]
  return list
}

function scrub_whole(s, start, len,   b, a) {
  b = (start > 1) ? substr(s, start - 1, 1) : ""
  a = substr(s, start + len, 1)
  return b !~ /[A-Za-z0-9_]/ && a !~ /[A-Za-z0-9_]/
}

# scrub_credential(before, names): 1 when the text before a value puts it in a credential context: one of the
# names that hold it (space-separated) right before it, or a credential word up to four words before it.
function scrub_credential(before, names,   t, w, n, i, seen, c, nm, k, name) {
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
  k = split(names, nm, " ")
  for (i = 1; i <= k; i++) {
    name = nm[i]
    if (length(t) >= length(name) && tolower(substr(t, length(t) - length(name) + 1)) == tolower(name)) {
      c = substr(t, length(t) - length(name), 1)
      if (length(t) == length(name) || c !~ /[A-Za-z0-9_]/) return 1
    }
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
