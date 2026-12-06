# stop.awk: files the Noted: and Ended: lines of Claude's last reply. Loaded after scrub.awk:
#   awk -f scrub.awk -f stop.awk <reply
# It reads the lesson files, writes their new versions to the paths in ONCE_NEW_RULES and ONCE_NEW_MOMENTS, and
# prints what the hook should do, one tab-separated line each:
#   next <n>                     the next free lesson id
#   write rules|moments          move the new version into place
#   remove rules|moments         the file's last lesson ended
#   block <message>              keep Claude going once, with this message
#   json <object>                the receipt for the user, as hook JSON output
#   log <fixed words>            a line for the debug log, with ids and counts only
# Every field is scrubbed before it is used. When the rule loses a value to the scrubber, or the why is left with
# fewer than three words, or a secret turns up in any other field, the lesson is dropped and Claude is asked to
# name the variable instead.
# Environment: ONCE_TODAY, ONCE_NEXT, ONCE_GITNAME, ONCE_RULES, ONCE_MOMENTS, ONCE_NEW_RULES, ONCE_NEW_MOMENTS,
# ONCE_LASTING (yes when the prompt raised the lasting flag), ONCE_NAMES (the .env variables whose values the prompt
# held, comma-separated), ONCE_AGAIN (true when Claude is already continuing).

BEGIN {
  TODAY = ENVIRON["ONCE_TODAY"]
  RULES = ".claude/rules/once.md"
  MOMENTS = ".claude/once/moments.md"
  NN = 0
  NE = 0
  SAW = 0
}

{ stop_line($0) }

END {
  load("r", ENVIRON["ONCE_RULES"])
  load("m", ENVIRON["ONCE_MOMENTS"])
  next_id = ENVIRON["ONCE_NEXT"] + 0
  if (next_id <= MAXID) next_id = MAXID + 1
  if (next_id < 1) next_id = 1
  for (i = 1; i <= NE; i++) file_ended(i)
  for (i = 1; i <= NN; i++) file_noted(i)
  save("r", ENVIRON["ONCE_NEW_RULES"], "rules")
  save("m", ENVIRON["ONCE_NEW_MOMENTS"], "moments")
  print "next\t" next_id
  report()
}

# stop_line(line): one line of the reply. Bullets, quote marks, bold and backticks around the keyword are allowed.
function stop_line(line,   t, kind, body, n, seg, k, f, key, fld, v) {
  sub(/\r$/, "", line)
  gsub(/\t/, " ", line)
  if (index(tolower(line), "nothing to keep")) SAW++
  t = line
  while (match(t, /^ *(>|[-*+]|[0-9]+[.)]) +/)) t = substr(t, RLENGTH + 1)
  sub(/^ +/, "", t)
  sub(/^[*_`]+/, "", t)
  if (match(tolower(t), /^noted[*_` ]*:/)) kind = "N"
  else if (match(tolower(t), /^ended[*_` ]*:/)) kind = "E"
  else return
  body = substr(t, RLENGTH + 1)
  sub(/^[*_` ]+/, "", body)
  sub(/[*_ ]+$/, "", body)
  if (body ~ /`$/ && gsub(/`/, "`", body) % 2 == 1) body = substr(body, 1, length(body) - 1)
  n = split(body, seg, "|")
  split("", fld)
  fld["text"] = seg[1]
  key = "text"
  for (k = 2; k <= n; k++) {
    f = seg[k]
    sub(/^[ *_`]+/, "", f)
    if (match(tolower(f), /^(why|applies|until|stop|who|from|when|replaces|except|learned)[*_` ]*:/)) {
      key = tolower(substr(f, 1, RLENGTH))
      sub(/[*_` ]*:$/, "", key)
      if (key == "from") key = "who"
      fld[key] = substr(f, RLENGTH + 1)
      sub(/^[*_ ]+/, "", fld[key])
    } else fld[key] = fld[key] "|" seg[k]
  }
  for (key in fld) fld[key] = tidy(fld[key])
  SAW++
  if (kind == "N") {
    if (fld["text"] == "" || fld["text"] ~ /^<.*>$/) return
    NN++
    for (key in fld) N[NN, key] = fld[key]
  } else {
    NE++
    E[NE] = fld["text"]
  }
}

# tidy(v): trims spaces, and markdown marks that wrap the whole value.
function tidy(v) {
  sub(/^ +/, "", v)
  sub(/ +$/, "", v)
  if (v ~ /^`[^`]*`$/ || v ~ /^\*\*.*\*\*$/) {
    v = substr(v, 1 + (v ~ /^`/ ? 1 : 2))
    v = substr(v, 1, length(v) - (v ~ /`$/ ? 1 : 2))
  }
  return v
}

# load(f, path): reads a lesson file into L[f, 1..LN[f]]; notes each lesson's id and its rule, normalised.
function load(f, path,   line, n, id) {
  n = 0
  if (path != "")
    while ((getline line < path) > 0) {
      n++
      L[f, n] = line
      if (match(line, /^- \[L[0-9]+\] /)) {
        id = substr(line, 5, RLENGTH - 6) + 0
        ID[f, n] = id
        if (id > MAXID) MAXID = id
        SEEN[f, norm(rule_of(line))] = id
      }
    }
  if (path != "") close(path)
  LN[f] = n
  CHANGED[f] = 0
}

function rule_of(line,   p) {
  sub(/^- \[L[0-9]+\] /, "", line)
  p = index(line, " | why: ")
  return p ? substr(line, 1, p - 1) : line
}

function norm(s) {
  s = tolower(s)
  gsub(/[^a-z0-9]+/, "", s)
  return s
}

# file_noted(i): scrubs, checks and files the i-th Noted: line.
function file_noted(i,   rule, why, who, when, applies, until, stp, bad, names, k, w, f, line, from, key) {
  bad = 0
  names = ""
  rule = scrub(N[i, "text"])
  if (SCRUB_HITS) { bad = 1; names = SCRUB_NAMES }
  why = scrub(N[i, "why"])
  if (SCRUB_HITS) {
    names = join(names, SCRUB_NAMES)
    w = why
    gsub(/\[secret removed\]/, " ", w)
    if (words(w) < 3) bad = 1
  }
  who = scrub(N[i, "who"]); if (SCRUB_HITS) { bad = 1; names = join(names, SCRUB_NAMES) }
  when = scrub(N[i, "when"]); if (SCRUB_HITS) { bad = 1; names = join(names, SCRUB_NAMES) }
  applies = scrub(N[i, "applies"]); if (SCRUB_HITS) { bad = 1; names = join(names, SCRUB_NAMES) }
  until = scrub(N[i, "until"]); if (SCRUB_HITS) { bad = 1; names = join(names, SCRUB_NAMES) }
  stp = scrub(N[i, "stop"]); if (SCRUB_HITS) { bad = 1; names = join(names, SCRUB_NAMES) }
  if (bad) {
    NDROP++
    TELL = TELL " once did not keep \"" rule "\": it held a secret value" \
      (names != "" ? " (the value of " names ")" : "") \
      ". Write the Noted: line again and name the variable" (names != "" ? " (" names ")" : " that holds it") \
      ", never the value."
    return
  }
  if (why == "") {
    NDROP++
    TELL = TELL " once did not keep \"" rule "\": a lesson needs a why. Write the Noted: line again with why: <the reason>."
    return
  }
  f = everywhere(applies) ? "r" : "m"
  if (f == "r") applies = "everywhere"
  key = norm(rule)
  TURN = TURN " " rule " " why
  if ((f, key) in SEEN) {
    SAME = join(SAME, "L" SEEN[f, key])
    return
  }
  from = from_field(who, when)
  line = "- [L" next_id "] " rule " | why: " why " | from: " from " | applies: " applies " | until: " (until == "" ? "not set" : until)
  if (stp != "") line = line " | stop: " stp
  LN[f]++
  L[f, LN[f]] = line
  ID[f, LN[f]] = next_id
  SEEN[f, key] = next_id
  CHANGED[f] = 1
  KEPT[f] = join(KEPT[f], "L" next_id)
  KEPTRULE[f] = rule
  NKEPT[f]++
  next_id++
}

function everywhere(a) {
  a = tolower(a)
  sub(/[.]$/, "", a)
  return a == "" || a == "everywhere" || a == "all" || a == "global" || a == "project" || a == "the whole project" || a == "whole project" || a == "project-wide"
}

# from_field(who, when): who said it and when, with the day it was noted when that differs. Without a who, the
# person typing, named by git when git has a name. Never a git name for a decision the user reported.
function from_field(who, when,   g) {
  if (who == "") {
    g = ENVIRON["ONCE_GITNAME"]
    gsub(/[|()]/, "", g)
    g = scrub(g)
    who = (g != "" && !SCRUB_HITS) ? "the user (git: " g ")" : "the user"
  }
  sub(/[.]$/, "", when)
  if (tolower(when) == "today") when = TODAY
  if (when == "" || when == TODAY) return who ", " TODAY
  return who ", " when " (noted " TODAY ")"
}

# file_ended(i): Ended: L<id> deletes that lesson. Ended: with quoted words is for later steps.
function file_ended(i,   t, id, f, n, hit) {
  t = E[i]
  gsub(/[ *`]/, "", t)
  sub(/^\[/, "", t)
  sub(/\]$/, "", t)
  if (t !~ /^[Ll][0-9]+$/) return
  id = substr(t, 2) + 0
  hit = 0
  for (f in LN) for (n = 1; n <= LN[f]; n++) if (ID[f, n] == id && !GONE[f, n]) { GONE[f, n] = 1; CHANGED[f] = 1; hit = 1 }
  if (hit) ENDED = join(ENDED, "L" id)
  else TELL = TELL " once has no lesson L" id " to end; check the id in .claude/rules/once.md."
}

# save(f, path, name): writes the new version of a changed file, scrubbed line by line.
function save(f, path, name,   n, lessons, line) {
  if (!CHANGED[f] || path == "") return
  lessons = 0
  for (n = 1; n <= LN[f]; n++) if (!GONE[f, n] && ID[f, n]) lessons++
  if (lessons == 0) { print "remove\t" name; return }
  if (LN[f] == NKEPT[f]) header(f, path)
  for (n = 1; n <= LN[f]; n++) if (!GONE[f, n]) print scrub(L[f, n]) > path
  close(path)
  print "write\t" name
}

function header(f, path) {
  if (f == "r") {
    print "# Lessons for this project" > path
    print "" > path
    print "Kept by the once plugin, one per line: the rule, why, who said it and when, where it applies, and when it ends." > path
  } else {
    print "# Lessons for one command, folder or kind of task" > path
    print "" > path
    print "Kept by the once plugin. Each one is shown only where it applies, never at session start." > path
  }
  print "" > path
}

# unnamed(list): the names in the comma-separated list that no lesson filed this turn mentions.
function unnamed(list,   n, a, i, out) {
  n = split(list, a, ", ")
  out = ""
  for (i = 1; i <= n; i++) if (a[i] != "" && index(TURN, a[i]) == 0) out = join(out, a[i])
  return out
}

function part(a, b) { return a == "" ? b : a "; " b }

function join(a, b) { return a == "" ? b : (b == "" ? a : a ", " b) }

function words(s,   a, n, i, c) {
  n = split(s, a, / +/)
  c = 0
  for (i = 1; i <= n; i++) if (a[i] != "") c++
  return c
}

# report(): the receipt for the user, and the message that keeps Claude going when something needs its answer.
function report(   r, msg, block, missing) {
  r = ""
  if (KEPT["r"] != "") r = part(r, "kept " KEPT["r"] " in " RULES (NKEPT["r"] == 1 ? ": " KEPTRULE["r"] : ""))
  if (KEPT["m"] != "") r = part(r, "kept " KEPT["m"] " in " MOMENTS " (shown only where it applies)")
  if (SAME != "") r = part(r, "already kept as " SAME)
  if (ENDED != "") r = part(r, "ended " ENDED)
  if (NDROP) r = part(r, "left out " NDROP " lesson" (NDROP > 1 ? "s" : "") " (a secret value, or no why)")
  msg = TELL
  missing = unnamed(ENVIRON["ONCE_NAMES"])
  if (missing != "")
    msg = msg " The user's last message held the value of " missing " from the project's .env files, and no lesson this turn names " \
      (index(missing, ",") ? "them" : "it") ". Write a Noted: line that names " missing ", never the value, or say in one line why it isn't worth keeping."
  else if (ENVIRON["ONCE_LASTING"] == "yes" && SAW == 0)
    msg = msg " The user's last message may hold something to keep for later sessions. If it does, reply with only the Noted: line or lines of the once protocol. If it does not, reply with only: Nothing to keep."
  sub(/^ /, "", msg)
  block = (msg != "" && ENVIRON["ONCE_AGAIN"] != "true")
  if (block) print "block\t" scrub(msg (r != "" ? " (So far once " r ".)" : ""))
  else if (r != "") print "json\t{\"systemMessage\":" json_str(scrub("once " r)) "}"
  printf "log\tStop: kept %s; ended %s; left out %d; already kept %s; lasting flag %s; kept going %s\n",
    (join(KEPT["r"], KEPT["m"]) == "" ? "none" : join(KEPT["r"], KEPT["m"])), (ENDED == "" ? "none" : ENDED), NDROP,
    (SAME == "" ? "none" : SAME), (ENVIRON["ONCE_LASTING"] == "yes" ? "yes" : "no"), (block ? "yes" : "no")
}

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
