# match.awk: picks the scoped lessons that belong to one moment. Loaded after scrub.awk and lessons.awk:
#   awk -f scrub.awk -f lessons.awk -f match.awk <subject
# The subject on stdin depends on ONCE_MATCH:
#   prompt  the user's message. A path lesson is shown when the message names a file or folder its globs cover
#           (api/ or api/server.js, never the bare word api: shown for the wrong folder, a rule can't be taken
#           back). A moment lesson is shown when the message holds its command or the words of its task.
#   file    the project-relative path of a file Claude is about to edit or write. ONCE_TOOL names the tool, and
#           ONCE_NEWFILE is yes when a Write makes a new file.
#   bash    a command Claude is about to run.
# Claude Code loads a path file by itself when a Read, Edit or Write of a matching file runs, and it wants a Read
# before Claude edits a file or writes over one. So at tool time a path-file lesson is added only for a Write that
# makes a new file, where no Read came first; for any other edit of a matching file it is only marked as shown.
# Lessons of once.md are never shown here: Claude Code loads them at session start.
# Each lesson is shown at most once per session; ONCE_SHOWN is the file of ids already shown. A prompt or a
# tool call gets five lessons and 1,500 characters of lesson text, no more.
# Output, one tab-separated line each:
#   show L<n>      shown now
#   seen L<n>      loaded by Claude Code: mark it as shown
#   text <line>    a line of context (prompt)
#   json <object>  the hook output (file, bash)
#   log <words>    for the debug log: ids and file names only
# Environment: ONCE_MATCH, ONCE_TOOL, ONCE_NEWFILE, ONCE_RULESDIR, ONCE_DIR, ONCE_FILES, ONCE_SHOWN, ONCE_PROJECT.

BEGIN {
  MODE = ENVIRON["ONCE_MATCH"]
  SUBJ = ""
  NSHOW = 0
  CHARS = 0
  split("a an and or of to in on for with when any all this that these those is are be it its by from at as into " \
    "before after about each every no not do does the use using run running code file files project", SW, " ")
  for (i in SW) STOP[SW[i]] = 1
}

{ SUBJ = SUBJ (NR > 1 ? "\n" : "") $0 }

END {
  read_shown(ENVIRON["ONCE_SHOWN"])
  subject()
  n = split(ENVIRON["ONCE_FILES"], names, "\n")
  for (i = 1; i <= n; i++) if (names[i] ~ /^once-[a-z0-9-]+[.]md$/) path_file(names[i])
  moments(ENVIRON["ONCE_DIR"] "/moments.md")
  output()
}

function read_shown(path,   line) {
  if (path == "") return
  while ((getline line < path) > 0) if (line ~ /^L[0-9]+$/) SHOWN[substr(line, 2) + 0] = 1
  close(path)
}

# subject(): reads the subject once: path tokens of a prompt (PT, PTF for a folder), the words (WD), the text
# for command phrases, or the parts of a command line.
function subject(   s, n, w, i, t, root, last, parts, k) {
  s = SUBJ
  if (MODE == "prompt") {
    t = s
    gsub(/\t/, " ", t)
    gsub(/[]"'`(),;<>[{}]/, " ", t)
    n = split(t, w)
    root = ENVIRON["ONCE_PROJECT"] "/"
    for (i = 1; i <= n; i++) {
      t = w[i]
      sub(/[.,:!?]+$/, "", t)
      if (index(t, "://") || substr(t, 1, 1) == "~") continue
      if (root != "/" && index(t, root) == 1) t = substr(t, length(root) + 1)
      sub(/^@/, "", t)
      while (substr(t, 1, 2) == "./") t = substr(t, 3)
      if (substr(t, 1, 1) == "/" || index(t, "/") == 0 || index(t, "..")) continue
      last = t
      while (index(last, "/")) last = substr(last, index(last, "/") + 1)
      NPT++
      PTF[NPT] = (last == "" || index(last, ".") == 0)
      PT[NPT] = (PTF[NPT] && last != "") ? t "/" : t
    }
    PHRASE = " " squeeze(tolower(s)) " "
  } else if (MODE == "bash") {
    t = s
    gsub(/&&|[|][|]|;|[|]|[(]|[)]/, "\n", t)
    NPART = split(t, parts, "\n")
    for (i = 1; i <= NPART; i++) {
      n = split(parts[i], w)
      k = 1
      while (k <= n && (w[k] ~ /^[A-Za-z_][A-Za-z0-9_]*=/ || w[k] == "env" || w[k] == "time")) k++
      PART[i] = ""
      for (; k <= n; k++) PART[i] = PART[i] (PART[i] == "" ? "" : " ") w[k]
    }
  }
  t = tolower(s)
  gsub(/[^a-z0-9]+/, " ", t)
  NWD = split(t, WD)
}

function squeeze(s) {
  gsub(/[\t\n`"']+/, " ", s)
  gsub(/  +/, " ", s)
  return s
}

# path_file(name): the lessons of one path file. Its globs are those of its frontmatter, the ones Claude Code goes by.
function path_file(name,   path, n, line, globs, i, id) {
  path = ENVIRON["ONCE_RULESDIR"] "/" name
  n = 0
  while ((getline line < path) > 0) LF[name, ++n] = line
  close(path)
  globs = frontmatter_globs(LF, name, n)
  if (globs == "") return
  for (i = 1; i <= n; i++) {
    id = lesson_id(LF[name, i])
    if (!id || (id in SHOWN)) continue
    if (MODE == "prompt") { if (names_globs(globs)) show(id, LF[name, i]) }
    else if (MODE == "file" && in_globs(SUBJ, globs)) {
      if (ENVIRON["ONCE_TOOL"] == "Write" && ENVIRON["ONCE_NEWFILE"] == "yes") show(id, LF[name, i])
      else mark_seen(id)
    }
  }
}

# moments(path): the lessons of moments.md, matched clause by clause.
function moments(path,   line, id, c, hit) {
  while ((getline line < path) > 0) {
    id = lesson_id(line)
    if (!id || (id in SHOWN)) continue
    scope(lesson_field(line, "applies"))
    hit = 0
    for (c = 1; c <= SC_N && !hit; c++) {
      if (SC_KIND[c] == "path") hit = (MODE == "prompt" && names_globs(SC_ARG[c])) || (MODE == "file" && in_globs(SUBJ, SC_ARG[c]))
      else if (SC_KIND[c] == "cmd") hit = (MODE == "prompt" && phrase_in(SC_ARG[c])) || (MODE == "bash" && starts_cmd(SC_ARG[c]))
      else hit = task_in(SC_ARG[c])
    }
    if (hit) show(id, line)
  }
  close(path)
}

# names_globs(globs): 1 when the prompt names a folder or file that one of the globs covers.
function names_globs(globs,   n, g, i, j, base) {
  n = split(globs, g, ", ")
  for (i = 1; i <= n; i++) {
    base = glob_base(g[i])
    for (j = 1; j <= NPT; j++) {
      if (PTF[j]) { if (base != "" && index(PT[j], base) == 1) return 1 }
      else if (PT[j] ~ glob_re(g[i])) return 1
    }
  }
  return 0
}

function in_globs(p, globs,   n, g, i) {
  n = split(globs, g, ", ")
  for (i = 1; i <= n; i++) if (p ~ glob_re(g[i])) return 1
  return 0
}

# phrase_in(cmd): 1 when the prompt holds the command as whole words.
function phrase_in(cmd,   c, p, at, after) {
  c = squeeze(tolower(cmd))
  p = PHRASE
  while ((at = index(p, c)) > 0) {
    after = substr(p, at + length(c), 1)
    if (substr(p, at - 1, 1) == " " && (after == " " || after ~ /[.,:;!?]/)) return 1
    p = substr(p, at + 1)
  }
  return 0
}

# starts_cmd(cmd): 1 when a part of the command line starts with the same words.
function starts_cmd(cmd,   want, n, i, got, k, j, ok) {
  n = split(cmd, want)
  if (n == 0) return 0
  for (i = 1; i <= NPART; i++) {
    k = split(PART[i], got)
    if (k < n) continue
    ok = 1
    for (j = 1; j <= n && ok; j++) if (got[j] != want[j]) ok = 0
    if (ok) return 1
  }
  return 0
}

# task_in(keywords): 1 when, for one comma-separated group of the keywords, every word that says something is among
# the subject's words. Words compare on their first five letters, so test matches tests and testing.
function task_in(keywords,   groups, ng, g, t, w, n, i, j, need, ok, found) {
  ng = split(keywords, groups, ",")
  for (g = 1; g <= ng; g++) {
    t = tolower(groups[g])
    gsub(/[^a-z0-9]+/, " ", t)
    n = split(t, w)
    need = 0
    ok = 1
    for (i = 1; i <= n && ok; i++) {
      if (w[i] in STOP || length(w[i]) < 2) continue
      need++
      found = 0
      for (j = 1; j <= NWD && !found; j++) found = same_word(w[i], WD[j])
      if (!found) ok = 0
    }
    if (need && ok) return 1
  }
  return 0
}

function same_word(a, b,   k) {
  k = length(a) < length(b) ? length(a) : length(b)
  if (k > 5) k = 5
  if (k < 3) return a == b
  return substr(a, 1, k) == substr(b, 1, k)
}

function show(id, line) {
  line = scrub(line)
  if (NSHOW >= 5 || CHARS + length(line) > 1500) { OVER = join(OVER, "L" id); return }
  NSHOW++
  CHARS += length(line)
  SHOW[NSHOW] = line
  SHOWN[id] = 1
  SHOWIDS = join(SHOWIDS, "L" id)
  print "show\tL" id
}

function mark_seen(id) {
  SHOWN[id] = 1
  SEENIDS = join(SEENIDS, "L" id)
  print "seen\tL" id
}

function output(   i, text, head) {
  if (NSHOW && MODE == "prompt") {
    print "text\tLessons from earlier sessions for what this message names (once). Each holds only where its applies field says, and nowhere else:"
    for (i = 1; i <= NSHOW; i++) print "text\t" SHOW[i]
  } else if (NSHOW) {
    head = "Lessons from earlier sessions for this " (MODE == "bash" ? "command" : "file") \
      " (once). Each holds only where its applies field says, and nowhere else:"
    text = head
    for (i = 1; i <= NSHOW; i++) text = text "\n" SHOW[i]
    print "json\t{\"hookSpecificOutput\":{\"hookEventName\":\"PreToolUse\",\"additionalContext\":" json_str(text) "}}"
  }
  printf "log\tshowed %s; loaded by Claude Code %s; over the budget %s\n", (SHOWIDS == "" ? "none" : SHOWIDS),
    (SEENIDS == "" ? "none" : SEENIDS), (OVER == "" ? "none" : OVER)
}
