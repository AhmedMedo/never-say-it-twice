# lessons.awk: reads lesson lines, works out where each one applies, and names the file it belongs in. Loaded
# after scrub.awk and before stop.awk or match.awk: awk -f scrub.awk -f lessons.awk -f stop.awk
#
# A lesson is one line: - [L<id>] <rule> | why: ... | from: ... | applies: ... | until: ... [| stop: ...]
# Its applies field says which file holds it:
#   everywhere                     .claude/rules/once.md, which Claude Code loads at session start
#   path <glob>[, <glob>]          .claude/rules/once-<area>.md, whose paths: frontmatter lists the same globs, so
#                                  Claude Code loads it after a Read, Edit or Write of a file the globs cover
#   any cmd or task clause         .claude/once/moments.md, shown by the plugin at that moment only
# Clauses are joined with ";". Globs are read from the project root, the way Claude Code reads paths: patterns.

function lesson_id(line) {
  return match(line, /^- \[L[0-9]+\] /) ? substr(line, 5, RLENGTH - 6) + 0 : 0
}

# lesson_field(line, name): the value of one field. The last occurrence counts, since the fields come in a fixed
# order and only the rule before them is free text.
function lesson_field(line, name,   key, p, at, v) {
  key = " | " name ": "
  p = 0
  while ((at = index(substr(line, p + 1), key)) > 0) p += at
  if (!p) return ""
  v = substr(line, p + length(key))
  at = index(v, " | ")
  return at ? substr(v, 1, at - 1) : v
}

# set_field(line, name, value): the line with that field's value replaced.
function set_field(line, name, value,   key, p, at, v) {
  key = " | " name ": "
  p = 0
  while ((at = index(substr(line, p + 1), key)) > 0) p += at
  if (!p) return line
  v = substr(line, p + length(key))
  at = index(v, " | ")
  return substr(line, 1, p - 1) key value (at ? substr(v, at) : "")
}

# scope(applies): reads an applies field and sets
#   SCOPE       everywhere, path (only path clauses), moment (a cmd or task clause), or bad
#   SCOPE_TEXT  the field written the standard way, for the lesson line
#   SCOPE_GLOBS the globs of a path lesson, sorted, joined with ", "
#   SCOPE_BAD   the glob that could not be used, when SCOPE is bad
# and the clauses: SC_N, SC_KIND[i] (path, cmd or task), SC_ARG[i] (globs, the start of a command, or keywords).
function scope(applies,   n, c, i, kind, arg, g, ng, k, all, text, moment) {
  SC_N = 0
  SCOPE_GLOBS = ""
  SCOPE_BAD = ""
  split("", SEEN_GLOB)
  ng = 0
  moment = 0
  text = ""
  n = split(applies, c, ";")
  for (i = 1; i <= n; i++) {
    arg = unwrap(c[i])
    if (arg == "" || everywhere_word(arg)) continue
    kind = "task"
    if (match(tolower(arg), /^(paths?|folders?|directory|dir)( *: *| +)/)) kind = "path"
    else if (match(tolower(arg), /^(cmd|commands?)( *: *| +)/)) kind = "cmd"
    else if (match(tolower(arg), /^(tasks?|keywords?)( *: *| +)/)) kind = "task"
    else RLENGTH = 0
    if (RLENGTH > 0) arg = unwrap(substr(arg, RLENGTH + 1))
    else if (index(arg, "/") || index(arg, "*")) kind = "path"
    if (arg == "") continue
    if (kind == "path") {
      k = split_globs(arg, GL)
      all = ""
      for (g = 1; g <= k; g++) {
        GL[g] = norm_glob(GL[g])
        if (GL[g] == "BAD") { SCOPE_BAD = GLOB_RAW; SCOPE = "bad"; SCOPE_TEXT = applies; return SCOPE }
        if (GL[g] == "") continue
        if (GL[g] == "**") { arg = ""; break }
        if (!(GL[g] in SEEN_GLOB)) { SEEN_GLOB[GL[g]] = 1; ALLG[++ng] = GL[g] }
        all = all (all == "" ? "" : ", ") GL[g]
      }
      if (arg == "" || all == "") continue
      arg = all
    } else moment = 1
    SC_N++
    SC_KIND[SC_N] = kind
    SC_ARG[SC_N] = arg
    text = text (text == "" ? "" : "; ") kind " " arg
  }
  if (SC_N == 0) { SCOPE = "everywhere"; SCOPE_TEXT = "everywhere"; return SCOPE }
  SCOPE_TEXT = text
  if (moment) { SCOPE = "moment"; return SCOPE }
  sort_list(ALLG, ng)
  for (g = 1; g <= ng; g++) SCOPE_GLOBS = SCOPE_GLOBS (g > 1 ? ", " : "") ALLG[g]
  SCOPE_TEXT = "path " SCOPE_GLOBS
  SCOPE = "path"
  return SCOPE
}

function everywhere_word(a) {
  a = tolower(a)
  sub(/[.]$/, "", a)
  return a ~ /^everywhere( |$)/ || a == "all" || a == "global" || a == "project" || a == "the whole project" ||
    a == "whole project" || a == "project-wide" || a == "anywhere"
}

# unwrap(s): trims spaces, and backticks or quotes around the value.
function unwrap(s) {
  sub(/^ +/, "", s)
  sub(/ +$/, "", s)
  while (s ~ /^[`"']/ && s ~ /[`"']$/ && length(s) > 1) {
    s = substr(s, 2, length(s) - 2)
    sub(/^ +/, "", s)
    sub(/ +$/, "", s)
  }
  return s
}

# split_globs(s, out): splits on commas outside braces, and on " and ".
function split_globs(s, out,   n, i, c, depth, cur) {
  gsub(/ and /, ",", s)
  n = 0
  depth = 0
  cur = ""
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (c == "{") depth++
    else if (c == "}" && depth > 0) depth--
    if (c == "," && depth == 0) { out[++n] = cur; cur = "" }
    else cur = cur c
  }
  out[++n] = cur
  return n
}

# norm_glob(g): one glob written the standard way: from the project root, no ./ or leading /, and a folder named
# on its own becomes <folder>/**. A name with no dot is taken for a folder, unless the project has a file of that
# name with something in it (Dockerfile, Makefile). "BAD" for a glob that can't be used, "" for nothing.
function norm_glob(g,   last) {
  g = unwrap(g)
  GLOB_RAW = g
  while (substr(g, 1, 2) == "./") g = substr(g, 3)
  sub(/^\/+/, "", g)
  if (g == "" || g == ".") return ""
  if (g ~ /["`'|;<>()$^]/ || index(g, "\\") || index(g, "[") || index(g, "]")) return "BAD"
  if (g ~ /(^|\/)\.\.(\/|$)/ || index(g, "//")) return "BAD"
  last = g
  while (index(last, "/")) last = substr(last, index(last, "/") + 1)
  if (g ~ /\/$/) g = g "**"
  else if (g !~ /[*?{]/ && index(last, ".") == 0 && !glob_isfile(g)) g = g "/**"
  if (g == "**/*" || g == "**/**") g = "**"
  return g
}

# glob_isfile(p): 1 when p, from the project root, is a file with something in it. It asks test(1), once per path:
# awk can't tell a folder from a file, and some awks stop dead on reading a folder. A project path with a quote in
# it is never asked about.
function glob_isfile(p,   f) {
  if (p in ISFILE) return ISFILE[p]
  f = ENVIRON["ONCE_PROJECT"]
  if (f == "" || index(f, "'")) return ISFILE[p] = 0
  f = f "/" p
  return ISFILE[p] = (system("test -f '" f "' && test -s '" f "'") == 0)
}

function sort_list(a, n,   i, j, t) {
  for (i = 2; i <= n; i++) {
    t = a[i]
    for (j = i - 1; j >= 1 && a[j] > t; j--) a[j + 1] = a[j]
    a[j + 1] = t
  }
}

# area(globs): a short file-name part for a list of globs: the folders before the first wildcard, else the glob
# itself, in lowercase letters, digits and dashes.
function area(globs,   n, a, i, s, segs, k, j, out) {
  n = split(globs, a, ", ")
  out = ""
  for (i = 1; i <= n; i++) {
    k = split(a[i], segs, "/")
    s = ""
    for (j = 1; j < k; j++) {
      if (segs[j] ~ /[*?{]/) break
      s = s (s == "" ? "" : "-") segs[j]
    }
    if (s == "") s = a[i]
    out = out (out == "" ? "" : "-") s
  }
  out = tolower(out)
  gsub(/[^a-z0-9]+/, "-", out)
  sub(/^-+/, "", out)
  out = substr(out, 1, 40)
  sub(/-+$/, "", out)
  return out == "" ? "paths" : out
}

# glob_re(g): an extended regular expression for one glob. A glob with no slash matches at any depth, like
# *.md; one with a slash is read from the project root. ** crosses folders, * and ? do not, {a,b} is either.
function glob_re(g,   re, i, c, n, depth) {
  re = ""
  depth = 0
  if (index(g, "/") == 0) re = "(.*/)?"
  n = length(g)
  for (i = 1; i <= n; i++) {
    c = substr(g, i, 1)
    if (c == "*") {
      if (substr(g, i + 1, 1) == "*") {
        if (substr(g, i + 2, 1) == "/") { re = re "(.*/)?"; i += 2 }
        else { re = re ".*"; i++ }
      } else re = re "[^/]*"
    } else if (c == "?") re = re "[^/]"
    else if (c == "{") { re = re "("; depth++ }
    else if (c == "}" && depth > 0) { re = re ")"; depth-- }
    else if (c == "," && depth > 0) re = re "|"
    else if (c ~ /[.+]/) re = re "[" c "]"
    else re = re c
  }
  while (depth-- > 0) re = re ")"
  return "^" re "$"
}

# glob_base(g): the folders of a glob before its first wildcard, ending in "/"; "" when it starts with one.
function glob_base(g,   segs, k, j, s) {
  k = split(g, segs, "/")
  s = ""
  for (j = 1; j < k; j++) {
    if (segs[j] ~ /[*?{]/) break
    s = s segs[j] "/"
  }
  return s
}

# frontmatter_globs(lines, name, n): the globs of the paths: frontmatter in lines[name, 1..n], sorted and joined
# with ", ". Reads a YAML list, an inline [ ... ] list, or a comma-separated string.
function frontmatter_globs(lines, name, n,   i, line, inlist, k, a, j, out, cnt, list, ok) {
  line = lines[name, 1]
  sub(/\r$/, "", line)
  if (n < 1 || line != "---") return ""
  cnt = 0
  inlist = 0
  for (i = 2; i <= n; i++) {
    line = lines[name, i]
    sub(/\r$/, "", line)
    if (line == "---") break
    if (inlist && match(line, /^ *- */)) { list[++cnt] = norm_glob(substr(line, RLENGTH + 1)); continue }
    inlist = 0
    if (match(line, /^paths *: */)) {
      line = substr(line, RLENGTH + 1)
      if (line == "") { inlist = 1; continue }
      sub(/^\[/, "", line)
      sub(/\] *$/, "", line)
      k = split_globs(line, a)
      for (j = 1; j <= k; j++) list[++cnt] = norm_glob(a[j])
    }
  }
  out = ""
  k = 0
  for (j = 1; j <= cnt; j++) if (list[j] != "" && list[j] != "BAD") ok[++k] = list[j]
  sort_list(ok, k)
  for (j = 1; j <= k; j++) if (j == 1 || ok[j] != ok[j - 1]) out = out (out == "" ? "" : ", ") ok[j]
  return out
}

function norm(s) {
  s = tolower(s)
  gsub(/[^a-z0-9]+/, "", s)
  return s
}

# rule_of(line): the rule of a lesson line, the text between its id and its why.
function rule_of(line,   p) {
  sub(/^- \[L[0-9]+\] /, "", line)
  p = index(line, " | why: ")
  return p ? substr(line, 1, p - 1) : line
}

# An exception note, "(except api/**: L9)", marks a rule that still holds everywhere but in one folder, command or
# kind of task, where lesson L9 says otherwise. On a lesson it ends the rule text, before " | why:", so the fields
# after it read as before; on a line of another instruction file it ends the line.
# notes_of(s): the notes in s, each with a space before it, in order. strip_notes(s): s without them.
function notes_of(s,   out) {
  out = ""
  while (match(s, /\(except [^()]*: L[0-9]+\)/)) {
    out = out " " substr(s, RSTART, RLENGTH)
    s = substr(s, RSTART + RLENGTH)
  }
  return out
}
function strip_notes(s) {
  gsub(/ ?\(except [^()]*: L[0-9]+\)/, "", s)
  return s
}

# drop_note(s, id): s without the note for lesson L<id>.
function drop_note(s, id) {
  gsub(" ?\\(except [^()]*: L" id "\\)", "", s)
  return s
}

# rule_key(rule): what two rules are compared by: no exception notes, no case, no punctuation or spacing.
function rule_key(rule) { return norm(strip_notes(rule)) }

# other_rule(line): the rule a line of another instruction file states: no list marker or indent, no exception
# notes, and no "(why: ...; from: ...)" the plugin added when it wrote the line. Its why and from may hold brackets
# of their own, one deep: a reference such as "the value of CACHE_DRIVER (.env)", or "the user (git: Dev)".
function other_rule(line) {
  sub(/\r$/, "", line)
  line = strip_notes(line)
  sub(/^[ \t]*([-*+]|[0-9]+[.)])[ \t]+/, "", line)
  sub(/^[ \t]+/, "", line)
  sub(/ *\(why: ([^()]|\([^()]*\))*; from: ([^()]|\([^()]*\))*\) *$/, "", line)
  return line
}

# cmd_starts(cmd, start): 1 when the words of the command begin with the words of start ("./" ignored).
function cmd_starts(cmd, start,   a, b, n, k, i) {
  n = split(start, b)
  k = split(cmd, a)
  if (n == 0 || k < n) return 0
  sub(/^[.]\//, "", a[1])
  sub(/^[.]\//, "", b[1])
  for (i = 1; i <= n; i++) if (a[i] != b[i]) return 0
  return 1
}

# stop_words(): fills STOP with the words that say nothing about a subject.
function stop_words(   sw, i) {
  split("a an and or of to in on for with when any all this that these those is are be it its by from at as into " \
    "before after about each every no not do does the use using run running code file files project", sw, " ")
  for (i in sw) STOP[sw[i]] = 1
}

# same_word(a, b): two words compare on their first five letters, so test matches tests and testing.
function same_word(a, b,   k) {
  k = length(a) < length(b) ? length(a) : length(b)
  if (k > 5) k = 5
  if (k < 3) return a == b
  return substr(a, 1, k) == substr(b, 1, k)
}

function in_globs(p, globs,   n, g, i) {
  n = split(globs, g, ", ")
  for (i = 1; i <= n; i++) if (p ~ glob_re(g[i])) return 1
  return 0
}

# norm_path(p): a project-relative path with its "." and "x/.." parts worked out; "" when it leaves the project.
function norm_path(p,   n, seg, i, out, k, st) {
  n = split(p, seg, "/")
  k = 0
  for (i = 1; i <= n; i++) {
    if (seg[i] == "" || seg[i] == ".") continue
    if (seg[i] == "..") { if (k == 0) return ""; k--; continue }
    st[++k] = seg[i]
  }
  out = ""
  for (i = 1; i <= k; i++) out = out (i > 1 ? "/" : "") st[i]
  return out
}

# cmd_split(s): splits a command line into the simple commands the shell would run, and sets NPART and
# PART[1..NPART], each the words of one command joined by one space, with quotes taken off. It splits on newlines,
# ;, &, &&, |, ||, (, ) and backticks, but not inside quotes, after a backslash, in a comment, or in the body of a
# heredoc, so text that only mentions a command is never taken for it. A "$( )" inside double quotes is read to its
# closing parenthesis and kept whole, heredoc and all: the form of a commit message. Leading variable assignments
# and words that run the next one (env, time, sudo, if, then, ...) are dropped.
function cmd_split(s,   n, i, c, nx, j, q, e) {
  NPART = 0
  CS_NW = 0
  CS_W = ""
  CS_HAS = 0
  CS_NP = 0
  q = ""
  n = length(s)
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (q == "'") { if (c == "'") q = ""; else CS_W = CS_W c; continue }
    if (q == "\"") {
      if (c == "\"") q = ""
      else if (c == "\\" && i < n && index("\"\\$`\n", substr(s, i + 1, 1))) { i++; if (substr(s, i, 1) != "\n") CS_W = CS_W substr(s, i, 1) }
      else if (c == "$" && substr(s, i + 1, 1) == "(") { e = cmd_subst(s, i + 2, n); CS_W = CS_W substr(s, i, e - i + 1); i = e }
      else CS_W = CS_W c
      continue
    }
    nx = substr(s, i + 1, 1)
    if (c == "\\") {
      if (i < n) { i++; if (nx != "\n") { CS_W = CS_W nx; CS_HAS = 1 } }
      continue
    }
    if (c == "'" || c == "\"") { q = c; CS_HAS = 1; continue }
    if (c == " " || c == "\t" || c == "\r") { cmd_word(); continue }
    if (c == "#" && !CS_HAS) {
      while (i < n && substr(s, i + 1, 1) != "\n") i++
      continue
    }
    if (c == "<" && nx == "<" && substr(s, i + 2, 1) != "<") {
      cmd_word()
      i = heredoc_delim(s, i + 2, n)
      if (HD_D != "") { CS_NP++; CS_PD[CS_NP] = HD_D; CS_PX[CS_NP] = HD_DASH }
      continue
    }
    if (c == "&" && (nx == ">" || (i > 1 && index("<>", substr(s, i - 1, 1))))) { CS_W = CS_W c; CS_HAS = 1; continue }
    if (c == "\n" || index(";&|()`", c)) {
      cmd_word()
      cmd_part()
      if (c == "\n" && CS_NP) i = cmd_heredocs(s, i + 1, n) - 1
      continue
    }
    CS_W = CS_W c
    CS_HAS = 1
  }
  cmd_word()
  cmd_part()
}

function cmd_word() {
  if (CS_HAS || CS_W != "") CS_WORDS[++CS_NW] = CS_W
  CS_W = ""
  CS_HAS = 0
}

function cmd_part(   k, w, t, wrap) {
  k = 1
  wrap = 0
  while (k <= CS_NW) {
    w = CS_WORDS[k]
    if (w ~ /^[A-Za-z_][A-Za-z0-9_]*=/ || (wrap && w ~ /^-/)) { k++; continue }
    if (index(" env time command builtin exec nohup sudo nice ! { } if then else elif while until do ", " " w " ")) {
      k++
      wrap = 1
      continue
    }
    break
  }
  t = ""
  for (; k <= CS_NW; k++) t = t (t == "" ? "" : " ") CS_WORDS[k]
  if (t != "") PART[++NPART] = t
  CS_NW = 0
}

# cmd_heredocs(s, pos, n): skips the bodies of the heredocs opened on the line that just ended, which start at pos;
# returns the position after the last one.
function cmd_heredocs(s, pos, n,   h) {
  for (h = 1; h <= CS_NP; h++) pos = heredoc_end(s, pos, n, CS_PD[h], CS_PX[h])
  CS_NP = 0
  return pos
}

# heredoc_delim(s, i, n): reads the word after "<<" that starts at i, with an optional "-" before it, and sets
# HD_D (the word, quotes taken off; "" when there is none) and HD_DASH. Returns the position of its last character.
function heredoc_delim(s, i, n,   c) {
  HD_DASH = 0
  HD_D = ""
  if (substr(s, i, 1) == "-") { HD_DASH = 1; i++ }
  while (i <= n && (substr(s, i, 1) == " " || substr(s, i, 1) == "\t")) i++
  for (; i <= n; i++) {
    c = substr(s, i, 1)
    if (c == " " || c == "\t" || c == "\n" || index(";&|()<>`", c)) break
    if (c != "'" && c != "\"" && c != "\\") HD_D = HD_D c
  }
  return i - 1
}

# heredoc_end(s, pos, n, delim, dash): the position after the line that ends a heredoc body starting at pos.
function heredoc_end(s, pos, n, delim, dash,   e, line) {
  while (pos <= n) {
    e = index(substr(s, pos), "\n")
    line = e ? substr(s, pos, e - 1) : substr(s, pos)
    pos = e ? pos + e : n + 1
    if (dash) sub(/^\t+/, "", line)
    sub(/\r$/, "", line)
    if (line == delim) break
  }
  return pos
}

# cmd_subst(s, i, n): the position of the ")" that closes a "$(" whose text starts at i, past quotes, nested
# parentheses and heredoc bodies; n when it never closes.
function cmd_subst(s, i, n,   depth, c, e, np, pd, px, h) {
  depth = 1
  np = 0
  for (; i <= n; i++) {
    c = substr(s, i, 1)
    if (c == "\\") { i++; continue }
    if (c == "'") { e = index(substr(s, i + 1), "'"); if (!e) return n; i += e; continue }
    if (c == "\"") { i = cmd_dquote(s, i + 1, n); continue }
    if (c == "(") { depth++; continue }
    if (c == ")") { if (--depth == 0) return i; continue }
    if (c == "<" && substr(s, i + 1, 1) == "<" && substr(s, i + 2, 1) != "<") {
      i = heredoc_delim(s, i + 2, n)
      if (HD_D != "") { np++; pd[np] = HD_D; px[np] = HD_DASH }
      continue
    }
    if (c == "\n" && np) {
      e = i + 1
      for (h = 1; h <= np; h++) e = heredoc_end(s, e, n, pd[h], px[h])
      np = 0
      i = e - 1
    }
  }
  return n
}

# cmd_dquote(s, i, n): the position of the quote that closes a double-quoted text starting at i.
function cmd_dquote(s, i, n,   c) {
  for (; i <= n; i++) {
    c = substr(s, i, 1)
    if (c == "\\") { i++; continue }
    if (c == "\"") return i
    if (c == "$" && substr(s, i + 1, 1) == "(") i = cmd_subst(s, i + 2, n)
  }
  return n
}

# starts_cmd(cmd): the number of the first part of the command line that starts with the same words, or 0.
function starts_cmd(cmd,   want, n, i, got, k, j, ok) {
  n = split(cmd, want)
  if (n == 0) return 0
  sub(/^[.]\//, "", want[1])
  for (i = 1; i <= NPART; i++) {
    k = split(PART[i], got)
    if (k < n) continue
    sub(/^[.]\//, "", got[1])
    ok = 1
    for (j = 1; j <= n && ok; j++) if (got[j] != want[j]) ok = 0
    if (ok) return i
  }
  return 0
}

# stop_parse(s): reads a stop field and sets STOP_MODE (block or check), STOP_KIND (cmd or path), STOP_ARG (the
# start of a command, or globs written the standard way) and STOP_TEXT, the field written the standard way.
# Returns 0 for a stop it can't use: no known form, no command, a command with shell punctuation, a glob that
# can't be used, or one that covers every file.
function stop_parse(s,   t, w, arg, k, g, i, all, ng, seen, list) {
  STOP_MODE = STOP_KIND = STOP_ARG = STOP_TEXT = ""
  s = unwrap(s)
  sub(/[.]$/, "", s)
  t = tolower(s)
  if (!match(t, /^(block|check)[ \t]+(paths?|folders?|cmd|commands?)[ \t]+/)) return 0
  arg = unwrap(substr(s, RLENGTH + 1))
  split(t, w)
  STOP_MODE = w[1]
  STOP_KIND = (w[2] ~ /^c/) ? "cmd" : "path"
  if (STOP_KIND == "cmd") {
    gsub(/[ \t]+/, " ", arg)
    if (arg == "" || arg ~ /[;&|<>()`"'\\$]/) return 0
    STOP_ARG = arg
  } else {
    k = split_globs(arg, list)
    all = ""
    ng = 0
    for (i = 1; i <= k; i++) {
      g = norm_glob(list[i])
      if (g == "BAD" || g ~ /^[*?\/]*$/ && g != "") return 0
      if (g == "" || (g in seen)) continue
      seen[g] = 1
      SPG[++ng] = g
    }
    if (ng == 0) return 0
    sort_list(SPG, ng)
    for (i = 1; i <= ng; i++) all = all (i > 1 ? ", " : "") SPG[i]
    STOP_ARG = all
  }
  STOP_TEXT = STOP_MODE " " STOP_KIND " " STOP_ARG
  return 1
}

# until_met(u, today, id): 1 when the lesson's until condition is met, so it stops nothing. A date counts as met
# on that day. The other conditions code can check are checked by the hook (lib/endings.sh), which lists the ids
# whose condition is met in ONCE_MET (" L3 L7").
function until_met(u, today, id) {
  until_parse(u)
  if (UK == "date") return today != "" && today >= UA
  return index(" " ENVIRON["ONCE_MET"] " ", " L" id " ") > 0
}

# until_parse(u): reads an until field. Sets UK, the kind (none, date, file-gone, file-exists, file-has,
# file-lacks, merged or said); UA, the date, path, branch or event; UB, the text a file-has or file-lacks looks
# for, or the target of merged ("" when none is written). Returns the field written the standard way. Text that
# names no condition code can check becomes "said <text>": it ends through an Ended: line.
function until_parse(u,   t, k, rest, p, at) {
  UK = UA = UB = ""
  gsub(/[ \t]+/, " ", u)
  u = unwrap(u)
  sub(/[.]$/, "", u)
  u = unwrap(u)
  t = tolower(u)
  if (u == "" || t == "not set" || t == "none" || t == "never" || t == "n/a" || t == "-") { UK = "none"; return "not set" }
  if (t ~ /^(date )?[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) { UK = "date"; UA = substr(u, length(u) - 9); return "date " UA }
  if (match(t, /^file[- ](gone|exists|has|lacks)( *: *| +)/)) {
    k = substr(t, 6, RLENGTH - 5)
    sub(/[ :]+$/, "", k)
    k = "file-" k
    rest = substr(u, RLENGTH + 1)
    if (k == "file-has" || k == "file-lacks") {
      at = index(rest, " :: ")
      if (!at) return until_said(u)
      p = until_path(substr(rest, 1, at - 1))
      UB = unwrap(substr(rest, at + 4))
      if (p == "" || UB == "") return until_said(u)
      UK = k
      UA = p
      return k " " p " :: " UB
    }
    p = until_path(rest)
    if (p == "") return until_said(u)
    UK = k
    UA = p
    return k " " p
  }
  if (match(t, /^said( *: *| +)/)) return until_said(substr(u, RLENGTH + 1))
  if (match(t, /^merged?( *: *| +)/)) rest = substr(u, RLENGTH + 1)
  else if (match(t, / (is|gets|got|was|has been) merged( into [^ ]+)?$/)) {
    rest = substr(u, 1, RSTART - 1)
    if ((at = index(tolower(substr(u, RSTART)), " into "))) rest = rest substr(u, RSTART + at - 1)
  } else return until_said(u)
  at = index(tolower(rest), " into ")
  if (at) { UB = branch_name(substr(rest, at + 6)); rest = substr(rest, 1, at - 1) }
  UA = branch_name(rest)
  if (UA == "") return until_said(unwrap(rest) " is merged")
  UK = "merged"
  return "merged " UA (UB != "" ? " into " UB : "")
}

function until_said(e) {
  UK = "said"
  UA = e
  UB = ""
  return "said " e
}

# until_reason(u): what happened, in words, for a lesson whose until is met: "the redesign branch is merged into
# main".
function until_reason(u) {
  until_parse(u)
  if (UK == "date") return "its end date " UA " has come"
  if (UK == "file-gone") return UA " is gone"
  if (UK == "file-exists") return UA " exists now"
  if (UK == "file-has") return UA " now holds \"" UB "\""
  if (UK == "file-lacks") return UA " no longer holds \"" UB "\""
  if (UK == "merged") return "the " UA " branch is merged into " UB
  return "its condition is met"
}

# branch_name(s): a branch name from the words around it ("the `redesign` branch"), or "" when it is no plain
# branch name git would take.
function branch_name(s) {
  s = unwrap(s)
  sub(/^the +/, "", s)
  sub(/^branch +/, "", s)
  sub(/ +branch$/, "", s)
  s = unwrap(s)
  if (s !~ /^[A-Za-z0-9._\/-]+$/ || s ~ /^[-.\/]/ || s ~ /[.\/]$/ || index(s, "..") || index(s, "//") || s ~ /[.]lock$/ ||
    s == "HEAD") return ""
  return s
}

# until_path(p): a path of an until condition, from the project root, or "" when it can't be used: a wildcard,
# shell punctuation, a way out of the project, or the .worklog folder, which the plugin never reads.
function until_path(p) {
  p = unwrap(p)
  while (substr(p, 1, 2) == "./") p = substr(p, 3)
  sub(/\/+$/, "", p)
  if (p == "" || p ~ /^[\/~$-]/ || p ~ /[*?{}|;&<>()`"'\\$]/ || index(p, "[") || index(p, "]")) return ""
  if (p ~ /(^|\/)\.\.(\/|$)/ || index(p, "//") || p ~ /^\.worklog(\/|$)/) return ""
  return p
}

# protect(arr, k, n): marks PROT[k, i] for each line of arr[k, 1..n] that sits in a block marked
# <!-- DO NOT EDIT -->. No writer ever changes such a line. A marker right after a line that opens a tag
# (<work-log>) protects from that line to the one that closes it. Otherwise the block runs to the next marker or
# to an end marker (<!-- END DO NOT EDIT -->), and with neither, to the end of the file.
function protect(arr, k, n,   i, j, p, tag, from, end) {
  for (i = 1; i <= n; i++) {
    if (!dne_marker(arr[k, i]) || dne_end(arr[k, i])) continue
    from = i
    end = 0
    p = i - 1
    while (p >= 1 && arr[k, p] ~ /^[ \t\r]*$/) p--
    if (p >= 1 && match(arr[k, p], /^[ \t]*<[A-Za-z][A-Za-z0-9_.-]*/) && arr[k, p] ~ /^[^\/]*>[ \t\r]*$/) {
      tag = substr(arr[k, p], RSTART, RLENGTH)
      sub(/^[ \t]*</, "", tag)
      for (j = i + 1; j <= n; j++) if (index(arr[k, j], "</" tag ">")) { end = j; from = p; break }
    }
    if (!end) for (j = i + 1; j <= n; j++) if (dne_marker(arr[k, j])) { end = j; break }
    if (!end) end = n
    for (j = from; j <= end; j++) PROT[k, j] = 1
    i = end
  }
}

function dne_marker(l) { return tolower(l) ~ /<!--[ \t]*(end[ \t]+|\/[ \t]*)?do[ -]not[ -]edit/ }
function dne_end(l) { return tolower(l) ~ /<!--[ \t]*(end[ \t]+|\/[ \t]*)do[ -]not[ -]edit/ }

# path_tokens(line, lesson): finds the words of a line that may name a file or folder of the project and sets TKN,
# TK[1..TKN] (the path) and TS[i] (where it starts in the line). A URL, an absolute or home path, a variable, a
# flag, the .worklog folder and a word with ".." are skipped; a glob counts for its folders before the first
# wildcard (api/** names api). In a lesson line the from and until fields are never read: an until operand is
# what the condition waits for, not a reference to repair.
function path_tokens(line, lesson,   n, i, s, w, c, lo, hi) {
  TKN = 0
  while (match(line, /[A-Za-z][A-Za-z0-9+.-]*:\/\/[^ \t<>()"'`]*/)) line = substr(line, 1, RSTART - 1) blanks(RLENGTH) substr(line, RSTART + RLENGTH)
  lo = hi = 0
  if (lesson) {
    field_span(line, "from")
    lo = SPAN_LO
    hi = SPAN_HI
    field_span(line, "until")
  }
  n = length(line)
  i = 1
  while (i <= n) {
    if (substr(line, i, 1) !~ /[A-Za-z0-9._\/@~$*?+-]/) { i++; continue }
    s = i
    while (i <= n && substr(line, i, 1) ~ /[A-Za-z0-9._\/@~$*?+-]/) i++
    if (lesson && ((s >= lo && s <= hi) || (s >= SPAN_LO && s <= SPAN_HI))) continue
    path_word(substr(line, s, i - s), s)
  }
  return TKN
}

function blanks(n,   s) {
  s = ""
  while (n-- > 0) s = s " "
  return s
}

# field_span(line, name): sets SPAN_LO and SPAN_HI to where that field of a lesson line starts and ends (0 when
# it has none).
function field_span(line, name,   key, p, at, v) {
  SPAN_LO = SPAN_HI = 0
  key = " | " name ": "
  p = 0
  while ((at = index(substr(line, p + 1), key)) > 0) p += at
  if (!p) return
  SPAN_LO = p
  v = substr(line, p + length(key))
  at = index(v, " | ")
  SPAN_HI = at ? p + length(key) + at - 2 : length(line)
}

function path_word(w, s,   b, stem, ext, slash) {
  while (substr(w, 1, 2) == "./") { w = substr(w, 3); s += 2 }
  if (w ~ /^[\/~$@-]/) return
  slash = index(w, "/")
  if (match(w, /[*?]/)) {
    b = substr(w, 1, RSTART - 1)
    if (!match(b, /.*\//)) return
    w = substr(b, 1, RLENGTH - 1)
  }
  sub(/[.]+$/, "", w)
  sub(/\/+$/, "", w)
  sub(/-+$/, "", w)
  if (w == "" || w !~ /[A-Za-z]/ || index(w, "..") || index(w, "//") || w ~ /[$~*?]/ || length(w) > 200) return
  if (w ~ /^\.worklog(\/|$)/) return
  # A word with no slash at all is a path only when it has an extension: a folder is written api/ or api/**.
  if (!slash) {
    if (!match(w, /[.][A-Za-z0-9]+$/)) return
    stem = substr(w, 1, RSTART - 1)
    ext = substr(w, RSTART + 1)
    if (ext !~ /[A-Za-z]/ || (length(stem) < 2 && length(ext) < 2)) return
  }
  TK[++TKN] = w
  TS[TKN] = s
}

# qnorm(s): text as Ended: compares it: lower case, no markdown marks, single spaces, no closing punctuation.
function qnorm(s) {
  s = tolower(s)
  gsub(/[`*_~]/, "", s)
  gsub(/[ \t\r]+/, " ", s)
  sub(/^ /, "", s)
  sub(/[ .,;:!?]+$/, "", s)
  return s
}

# hash(s): a checksum of a short text, the same as the fallback of lib/base.sh.
function hash(s,   i, n, h) {
  if (!HASH_ORD) { for (i = 1; i < 256; i++) HORD[sprintf("%c", i)] = i; HASH_ORD = 1 }
  s = s "\n"
  n = length(s)
  h = 0
  for (i = 1; i <= n; i++) h = (h * 31 + HORD[substr(s, i, 1)]) % 4294967291
  return sprintf("%.0f", h)
}

function join(a, b) { return a == "" ? b : (b == "" ? a : a ", " b) }

function json_str(s,   out, i, n, c) {
  out = ""
  n = length(s)
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (c == "\\") out = out "\\\\"
    else if (c == "\"") out = out "\\\""
    else if (c == "\n") out = out "\\n"
    else if (c == "\t") out = out "\\t"
    else if (c < " ") out = out " "
    else out = out c
  }
  return "\"" out "\""
}
