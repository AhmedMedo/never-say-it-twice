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
# on its own becomes <folder>/**. "BAD" for a glob that can't be used, "" for nothing.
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
  else if (g !~ /[*?{]/ && index(last, ".") == 0) g = g "/**"
  if (g == "**/*" || g == "**/**") g = "**"
  return g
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
  if (n < 1 || lines[name, 1] != "---") return ""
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
