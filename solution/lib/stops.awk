# stops.awk: decides whether a lesson's stop refuses a tool call. Loaded after scrub.awk and lessons.awk:
#   awk -f scrub.awk -f lessons.awk -f stops.awk <subject
# The subject on stdin depends on ONCE_MATCH:
#   bash  the command Claude is about to run. A cmd stop matches when one of the simple commands in it starts with
#         the stop's words (lib/lessons.awk splits the line the way the shell would). The stop of a lesson whose
#         applies names folders (path api/**) holds only when that command runs in one of them: in ONCE_CWD (the
#         hook input's cwd, from the project root; "" for the root, "-" outside the project, "?" not known), after
#         any cd that comes before it in the line. When the folder can't be told (no cwd, cd $DIR), it holds.
#   file  the project-relative path of the file Claude is about to edit or write. A path stop matches when the path
#         is under one of its globs.
# Every lesson file is read: once.md, the path files and moments.md. A lesson whose until is met stops nothing: a
# date is checked here, and the hook lists in ONCE_MET the lessons whose other conditions are met now.
# block refuses every time. check refuses once per session for the same action (the lesson's id and a checksum of
# the command or path, kept in the session's scratch file ONCE_HELD), then lets it through.
# Output, one tab-separated line each:
#   deny block|check    refuse the call
#   msg <line>          a line of the message for Claude, scrubbed
#   held <key>          add this key to ONCE_HELD (check)
#   hit L<n>            count a deny for this lesson in state
#   log <words>         for the debug log: ids only
# Environment: ONCE_MATCH, ONCE_TOOL, ONCE_TODAY, ONCE_FILES, ONCE_RULESDIR, ONCE_DIR, ONCE_HELD, ONCE_STATE, ONCE_MET,
# ONCE_CWD, ONCE_PROJECT.

BEGIN {
  MODE = ENVIRON["ONCE_MATCH"]
  TODAY = ENVIRON["ONCE_TODAY"]
  SUBJ = ""
}

{ SUBJ = SUBJ (NR > 1 ? "\n" : "") $0 }

END {
  if (MODE == "bash") cmd_split(SUBJ)
  else {
    SUBJ = norm_path(SUBJ)
    if (SUBJ == "") { print "log\tno stop; a path outside the project"; exit }
  }
  read_held(ENVIRON["ONCE_HELD"])
  read_said(ENVIRON["ONCE_STATE"])
  scan(ENVIRON["ONCE_RULESDIR"] "/once.md")
  n = split(ENVIRON["ONCE_FILES"], names, "\n")
  for (i = 1; i <= n; i++) if (names[i] ~ /^once-[a-z0-9-]+[.]md$/) scan(ENVIRON["ONCE_RULESDIR"] "/" names[i])
  scan(ENVIRON["ONCE_DIR"] "/moments.md")
  decide()
}

function read_held(path,   line) {
  if (path == "") return
  while ((getline line < path) > 0) HELD[line] = 1
  close(path)
}

# read_said(path): the times the user said each rule, from the state lines "said L<n>: <count>".
function read_said(path,   line, id) {
  if (path == "") return
  while ((getline line < path) > 0)
    if (match(line, /^said L[0-9]+: [0-9]+$/)) {
      id = substr(line, 7)
      sub(/:.*/, "", id)
      SAIDN[id + 0] = substr(line, index(line, ": ") + 2) + 0
    }
  close(path)
}

function scan(path,   line, id, stp, k, action, key) {
  while ((getline line < path) > 0) {
    if (!(id = lesson_id(line)) || (id in DONE)) continue
    stp = lesson_field(line, "stop")
    if (stp == "" || !stop_parse(stp)) continue
    if (until_met(lesson_field(line, "until"), TODAY, id)) { MET = join(MET, "L" id); continue }
    action = ""
    if (STOP_KIND == "cmd" && MODE == "bash") {
      if ((k = starts_cmd(STOP_ARG)) && cmd_in_scope(lesson_field(line, "applies"), k)) action = PART[k]
    }
    else if (STOP_KIND == "path" && MODE == "file" && in_globs(SUBJ, STOP_ARG)) action = SUBJ
    if (action == "") continue
    DONE[id] = 1
    if (STOP_MODE == "block") { BL[++NB] = line; BID[NB] = id; continue }
    key = "L" id " " hash(action)
    if (key in HELD) { LET = join(LET, "L" id); continue }
    CL[++NC] = line
    CID[NC] = id
    CKEY[NC] = key
  }
  close(path)
}

# cmd_in_scope(applies, k): 1 when the k-th simple command of the line runs where the lesson applies: always for a
# lesson with no folder in its applies, else in one of its folders, or wherever the folder can't be told.
function cmd_in_scope(applies, k,   c, dir, base, any) {
  scope(applies)
  any = 0
  for (c = 1; c <= SC_N; c++) if (SC_KIND[c] == "path") any = 1
  if (!any) return 1
  dir = cmd_dir(k)
  if (dir == "?") return 1
  if (dir == "-") return 0
  for (c = 1; c <= SC_N; c++) {
    if (SC_KIND[c] != "path") continue
    n = split(SC_ARG[c], gl, ", ")
    for (i = 1; i <= n; i++) {
      base = glob_base(gl[i])
      if (base == "" || index(dir "/", base) == 1) return 1
    }
  }
  return 0
}

# cmd_dir(k): the folder the k-th simple command runs in, from the project root: ONCE_CWD, then each cd before it.
# "-" outside the project, "?" when it can't be told.
function cmd_dir(k,   dir, i, t, root) {
  dir = ENVIRON["ONCE_CWD"]
  root = ENVIRON["ONCE_PROJECT"]
  for (i = 1; i < k; i++) {
    if (PART[i] !~ /^cd( |$)/) continue
    t = substr(PART[i], 4)
    if (t == "" || t == "-" || t ~ /[$`~*?]/ || index(t, " ")) return "?"
    if (substr(t, 1, 1) == "/") {
      if (root != "" && t == root) { dir = ""; continue }
      if (root == "" || index(t, root "/") != 1) return "?"
      t = substr(t, length(root) + 2)
      dir = ""
    }
    if (dir == "?" || dir == "-") return "?"
    dir = walk_dir(dir, t)
  }
  return dir
}

# walk_dir(dir, t): the folder that "cd t" from dir leads to, from the project root; "-" when it leaves the project.
function walk_dir(dir, t,   n, seg, i, st, k, out) {
  n = split(dir "/" t, seg, "/")
  k = 0
  for (i = 1; i <= n; i++) {
    if (seg[i] == "" || seg[i] == ".") continue
    if (seg[i] == "..") { if (k == 0) return "-"; k--; continue }
    st[++k] = seg[i]
  }
  out = ""
  for (i = 1; i <= k; i++) out = out (i > 1 ? "/" : "") st[i]
  return out
}

function decide(   i, ids) {
  if (NB) {
    print "deny\tblock"
    print "msg\tBlocked by a project lesson (once)."
    for (i = 1; i <= NB; i++) { print "msg\t" scrub(lesson_text(BL[i], BID[i])); print "hit\tL" BID[i]; ids = join(ids, "L" BID[i]) }
    print "msg\tDo what the lesson says instead. If the user wants the rule lifted, they have to say so; then end it with " \
      (NB == 1 ? "\"Ended: L" BID[1] " | why: ...\"." : "a line such as \"Ended: L" BID[1] " | why: ...\" for each one.")
    print "log\tblocked " ids
    return
  }
  if (NC) {
    print "deny\tcheck"
    print "msg\tHeld once by a project lesson (once)."
    for (i = 1; i <= NC; i++) {
      print "msg\t" scrub(lesson_text(CL[i], CID[i]))
      print "held\t" CKEY[i]
      print "hit\tL" CID[i]
      ids = join(ids, "L" CID[i])
    }
    print "msg\tIf that is done, " (MODE == "bash" ? "run the same command" : "make the same edit") " again and this lesson won't hold it."
    print "log\theld once " ids
    return
  }
  print "log\tno stop" (LET != "" ? "; let through " LET " (held once before)" : "") (MET != "" ? "; ended by until " MET : "")
}

# lesson_text(line, id): "[L<n>] <rule>. Why: <why>. From: <who and when>." and the times the user said it.
function lesson_text(line, id,   t, v) {
  t = "[L" id "] " sentence(rule_of(line))
  if ((v = lesson_field(line, "why")) != "") t = t " Why: " sentence(v)
  if ((v = lesson_field(line, "from")) != "") t = t " From: " sentence(v)
  if (SAIDN[id] >= 2) t = t " The user has said this " SAIDN[id] " times."
  return t
}

function sentence(s) {
  sub(/^ +/, "", s)
  sub(/ +$/, "", s)
  return s ~ /[.!?]$/ ? s : s "."
}
