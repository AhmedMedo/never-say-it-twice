# stop.awk: files the Noted: and Ended: lines of Claude's last reply, and keeps every lesson in the file its
# applies field calls for (lib/lessons.awk says which). Loaded after scrub.awk and lessons.awk:
#   awk -f scrub.awk -f lessons.awk -f stop.awk <reply
# It reads every lesson file, writes the new version of each file it changes into the folder ONCE_NEW, and prints
# what the hook should do, one tab-separated line each:
#   next <n>                     the next free lesson id
#   write <file>                 move ONCE_NEW/<file> into place (once.md, moments.md or once-<area>.md)
#   remove <file>                the file's last lesson ended or moved away
#   other <k> <shown name>       move ONCE_NEW/other-<k> over the k-th file of ONCE_OTHERS, a file that is not ours
#   forget L<n>                  the lesson ended: drop its counters from state
#   failcount <checksum>         a command failed this turn and did not succeed later: count this session in state
#   ended <n>                    count n more ended lessons in state
#   lostseen <key>               a gone path was reported: don't report it again this session
#   note <line>                  at session start: a line for Claude, to pass on to the user
#   notice <line>                at turn end: a line for Claude at the next prompt
#   block <message>              keep Claude going once, with this message
#   json <object>                the receipt for the user, as hook JSON output
#   log <fixed words>            a line for the debug log, with ids and file names only
# Every field is scrubbed before it is used. When the rule loses a value to the scrubber, or the why is left with
# fewer than three words, or a secret turns up in any other field, the lesson is dropped and Claude is asked to
# name the variable instead.
# Before it files anything, it sweeps: it replaces each path that moved with its new home (ONCE_HOMES) in the
# lesson lines and the other instruction files, moves each lesson that sits in the wrong file to the right one,
# keeping its id, and deletes each lesson whose until is met (ONCE_MET). A line in a DO NOT EDIT block of another
# instruction file is never changed.
# Environment: ONCE_MODE (stop, or start: no reply, only the sweep, and notes instead of a receipt), ONCE_TODAY,
# ONCE_NEXT, ONCE_GITNAME, ONCE_RULESDIR (.claude/rules), ONCE_DIR (.claude/once), ONCE_FILES (the once-*.md files
# in ONCE_RULESDIR, one name per line), ONCE_NEW, ONCE_LASTING (yes when the prompt raised the lasting flag),
# ONCE_NAMES (the .env variables whose values the prompt held, comma-separated), ONCE_AGAIN (true when Claude is
# already continuing), ONCE_OTHERS (the project's own instruction files, lib/endings.sh), ONCE_MET, ONCE_HOMES,
# ONCE_LOSTSEEN (keys of gone paths reported already this session), ONCE_GONE (the ids of lessons that ended
# earlier this session, "L1 L2": an Ended: for one of them is taken quietly), ONCE_TARGET and ONCE_OPEN (for a
# merged condition: the target branch and the branches not in it yet), ONCE_TURN (the turn's record of Bash
# commands, in order: "fail <checksum> <exit> <command>" and "ok <checksum> <command>", the commands scrubbed),
# ONCE_FAILCOUNTED (the checksums counted in state this session) and ONCE_STATE (the state file, for the counts).
# A lesson marked learned: failure is filed only as the record allows (see fail_noted), never as the reply claims.

BEGIN {
  TODAY = ENVIRON["ONCE_TODAY"]
  START = ENVIRON["ONCE_MODE"] == "start"
  NN = 0
  NE = 0
  SAW = 0
  NPF = 0
  TARGET = ENVIRON["ONCE_TARGET"]
  nb = split(ENVIRON["ONCE_OPEN"], b, "\n")
  for (i = 1; i <= nb; i++) if (b[i] != "") OPEN[b[i]] = 1
  nb = split(ENVIRON["ONCE_MET"], b, " ")
  for (i = 1; i <= nb; i++) if (b[i] ~ /^L[0-9]+$/) MET[substr(b[i], 2) + 0] = 1
  nb = split(ENVIRON["ONCE_HOMES"], b, "\n")
  for (i = 1; i <= nb; i++) if ((t = index(b[i], "\t")) > 1) { HOME[substr(b[i], 1, t - 1)] = substr(b[i], t + 1); NHOME++ }
  nb = split(ENVIRON["ONCE_LOSTSEEN"], b, "\n")
  for (i = 1; i <= nb; i++) if (b[i] != "") LOSTSEEN[b[i]] = 1
  nb = split(ENVIRON["ONCE_GONE"], b, " ")
  for (i = 1; i <= nb; i++) if (b[i] ~ /^L[0-9]+$/) PASTGONE[substr(b[i], 2) + 0] = 1
  read_turn()
}

{ stop_line($0) }

END {
  load_all()
  load_others()
  next_id = ENVIRON["ONCE_NEXT"] + 0
  if (next_id <= MAXID) next_id = MAXID + 1
  if (next_id < 1) next_id = 1
  repair()
  relocate()
  sweep()
  for (i = 1; i <= NE; i++) file_ended(i)
  for (i = 1; i <= NN; i++) file_noted(i)
  if (!START) for (i = 1; i <= NFAIL; i++) if (!(FAILCK[i] in FAILCOUNTED)) print "failcount\t" FAILCK[i]
  save("once.md")
  for (i = 1; i <= NPF; i++) save(PF[i])
  save("moments.md")
  save_others()
  if (!START) print "next\t" next_id
  if (NENDED) print "ended\t" NENDED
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
  sub(/ +$/, "", body)
  # Bold marks at the end go, but not the stars of a glob such as api/**, src/* or a lone **.
  if (match(body, /[*_]+$/) && substr(body, RSTART - 1, 1) !~ /[\/ ]/) body = substr(body, 1, RSTART - 1)
  sub(/ +$/, "", body)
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
    if (tolower(fld["learned"]) ~ /fail/) LEARNED++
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

# load_all(): reads once.md, every path file and moments.md.
function load_all(   n, names, i) {
  load("once.md", ENVIRON["ONCE_RULESDIR"] "/once.md")
  n = split(ENVIRON["ONCE_FILES"], names, "\n")
  for (i = 1; i <= n; i++) {
    if (names[i] !~ /^once-[a-z0-9-]+[.]md$/ || (names[i] in LN)) continue
    PF[++NPF] = names[i]
    load(names[i], ENVIRON["ONCE_RULESDIR"] "/" names[i])
    FM[names[i]] = frontmatter_globs(L, names[i], LN[names[i]])
  }
  load("moments.md", ENVIRON["ONCE_DIR"] "/moments.md")
}

# load(f, path): reads a lesson file into L[f, 1..LN[f]]; notes each lesson's id and its rule, normalised.
function load(f, path,   line, n, id) {
  n = 0
  if (path != "")
    while ((getline line < path) > 0) {
      n++
      L[f, n] = line
      if ((id = lesson_id(line))) {
        ID[f, n] = id
        if (id > MAXID) MAXID = id
        SEEN[f, norm(rule_of(line))] = id
      }
    }
  if (path != "") close(path)
  LN[f] = n
  NEWF[f] = n == 0
  CHANGED[f] = 0
}

# home(applies): the file a lesson with this applies field belongs in, or "" when a glob in it can't be used.
# SCOPE_TEXT is then the field written the standard way.
function home(applies,   s, i) {
  s = scope(applies)
  if (s == "everywhere") return "once.md"
  if (s == "moment") return "moments.md"
  if (s != "path") return ""
  for (i = 1; i <= NPF; i++) if (FM[PF[i]] == SCOPE_GLOBS) return PF[i]
  return new_path_file(SCOPE_GLOBS)
}

# new_path_file(globs): a name for a new path file, once-<area>.md, with a number added when that name is taken.
function new_path_file(globs,   base, name, k) {
  base = "once-" area(globs)
  name = base ".md"
  for (k = 2; name in LN; k++) name = base "-" k ".md"
  PF[++NPF] = name
  LN[name] = 0
  NEWF[name] = 1
  CHANGED[name] = 0
  FM[name] = globs
  return name
}

function shown_name(f) {
  if (f == "moments.md") return ".claude/once/moments.md"
  return ".claude/rules/" f
}

# our_files(): fills FILES[1..n] with our lesson files in a fixed order, once.md first and moments.md last.
function our_files(   n, i) {
  n = 0
  FILES[++n] = "once.md"
  for (i = 1; i <= NPF; i++) FILES[++n] = PF[i]
  FILES[++n] = "moments.md"
  return n
}

# load_others(): reads the project's own instruction files, named in ONCE_OTHERS ("<shown name><tab><path>", with
# "<tab>noeol" when the file does not end in a newline), and marks the lines of their DO NOT EDIT blocks.
function load_others(   n, f, i, p, m, line) {
  n = split(ENVIRON["ONCE_OTHERS"], f, "\n")
  NO = 0
  for (i = 1; i <= n; i++) {
    if (split(f[i], p, "\t") < 2) continue
    NO++
    OS[NO] = p[1]
    ONOEOL[NO] = p[3] == "noeol"
    m = 0
    while ((getline line < p[2]) > 0) O[NO, ++m] = line
    close(p[2])
    ON[NO] = m
    protect(O, NO, m)
  }
}

# repair(): replaces each path that moved with its new home (ONCE_HOMES) in the lesson lines, never in their from
# or until field, and in the other instruction files, never inside a DO NOT EDIT block. A gone path with no clear
# home is reported instead.
function repair(   n, i, f, j, k, nl) {
  if (!NHOME) return
  n = our_files()
  for (i = 1; i <= n; i++) {
    f = FILES[i]
    for (j = 1; j <= LN[f]; j++) {
      if (!ID[f, j]) continue
      nl = fix_line(L[f, j], 1, "L" ID[f, j], "L" ID[f, j], "L" ID[f, j] ": ")
      if (nl != L[f, j]) { L[f, j] = nl; CHANGED[f] = 1 }
    }
  }
  for (k = 1; k <= NO; k++) for (j = 1; j <= ON[k]; j++) {
    if (PROT[k, j]) continue
    nl = fix_line(O[k, j], 0, OS[k] " line " j, OS[k] ":" j, OS[k] " line " j ": ")
    if (nl != O[k, j]) { O[k, j] = nl; OCH[k] = 1 }
  }
}

# fix_line(line, lesson, where, ref, label): the line with each moved path replaced by its new home. FIX gets
# "<where>: <old path> is now <new path>" for the user's receipt. READ gets "<where> now reads: <the new line>" for
# Claude, whose copy of the file was loaded before the repair: it names only the new text, so the old path is not
# handed back to Claude to repeat.
function fix_line(line, lesson, where, ref, label,   n, i, t, h, out, key, s) {
  n = path_tokens(line, lesson)
  out = line
  for (i = n; i >= 1; i--) {
    t = TK[i]
    if (!(t in HOME)) continue
    h = HOME[t]
    if (h == "" || scrub(h) != h) { gone_path(where, ref, t); continue }
    out = substr(out, 1, TS[i] - 1) h substr(out, TS[i] + length(t))
    key = label t " is now " h
    if (!(key in FIXNOTE)) { FIXNOTE[key] = 1; FIX[++NFIX] = key }
  }
  if (out != line) {
    s = out
    sub(/^[ \t]+/, "", s)
    sub(/[ \t\r]+$/, "", s)
    if (length(s) > 300) s = substr(s, 1, 297) "..."
    READ[++NREAD] = where " now reads: " s
  }
  return out
}

# gone_path(where, ref, path): a path that is gone with no clear new home. Reported once per session.
function gone_path(where, ref, path,   key) {
  key = hash(where " " path)
  if ((key in LOSTDONE) || (key in LOSTSEEN)) return
  LOSTDONE[key] = 1
  NLOST++
  LOSTKEY[NLOST] = key
  if (NLOST <= 5) LOST = LOST (LOST == "" ? "" : "; ") where " names " path
  if (NLOST == 1) LOSTREF = ref
}

# sweep(): deletes every lesson whose until is met (MET, from the hook), and keeps what happened, in words.
function sweep(   n, i, f, j, id) {
  n = our_files()
  for (i = 1; i <= n; i++) {
    f = FILES[i]
    for (j = 1; j <= LN[f]; j++) {
      id = ID[f, j]
      if (!id || GONE[f, j] || !(id in MET)) continue
      GONE[f, j] = 1
      CHANGED[f] = 1
      delete SEEN[f, norm(rule_of(L[f, j]))]
      SWEPT[id] = 1
      NENDED++
      ENDNOTE[++NEND] = "L" id " ended: " until_reason(lesson_field(L[f, j], "until"))
      print "forget\tL" id
    }
  }
}

# save_others(): writes the new version of each instruction file that is not ours and changed, line for line as it
# was except the lines repaired or ended, and with no newline added at its end when it had none.
function save_others(   k, j, last, path) {
  if (ENVIRON["ONCE_NEW"] == "") return
  for (k = 1; k <= NO; k++) {
    if (!OCH[k]) continue
    path = ENVIRON["ONCE_NEW"] "/other-" k
    last = 0
    for (j = ON[k]; j >= 1 && !last; j--) if (!ODEL[k, j]) last = j
    printf "" > path
    for (j = 1; j <= ON[k]; j++) {
      if (ODEL[k, j]) continue
      if (j == last && ONOEOL[k]) printf "%s", O[k, j] > path
      else print O[k, j] > path
    }
    close(path)
    print "other\t" k "\t" OS[k]
  }
}

function add_line(f, line, id) {
  LN[f]++
  L[f, LN[f]] = line
  ID[f, LN[f]] = id
  SEEN[f, norm(rule_of(line))] = id
  CHANGED[f] = 1
}

# relocate(): moves every lesson whose applies field calls for another file there, keeping its id and writing its
# applies field the standard way. A lesson with no applies field, or one with a glob that can't be used, stays.
function relocate(   i, j, f, n, a, d, files) {
  files = "once.md"
  for (i = 1; i <= NPF; i++) files = files "\n" PF[i]
  files = files "\nmoments.md"
  n = split(files, FL, "\n")
  for (i = 1; i <= n; i++) {
    f = FL[i]
    for (j = 1; j <= LN[f]; j++) {
      if (!ID[f, j] || GONE[f, j]) continue
      a = lesson_field(L[f, j], "applies")
      if (a == "") continue
      d = home(a)
      if (d == "" || d == f) continue
      add_line(d, set_field(L[f, j], "applies", SCOPE_TEXT), ID[f, j])
      GONE[f, j] = 1
      CHANGED[f] = 1
      MOVED = join(MOVED, "L" ID[f, j] " to " shown_name(d))
    }
  }
}

# file_noted(i): scrubs, checks and files the i-th Noted: line.
function file_noted(i,   rule, why, who, when, applies, until, stp, bad, names, w, f, line, from, key, id, failure) {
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
  failure = tolower(N[i, "learned"]) ~ /fail/
  if (failure) {
    failure = fail_noted(rule " | " why)
    if (!failure) return
    if (failure == 2) stp = ""
    applies = fail_fill(failure, applies, stp, rule " | " why)
    stp = FILL_STOP
  }
  if (stp != "") {
    if (!stop_parse(stp)) {
      NDROP++
      TELL = TELL " once did not keep \"" rule "\": it can't use the stop \"" stp "\". Write the Noted: line again with" \
        " stop: block path <glob> (a glob from the project root, not the whole project) or stop: block cmd <start of command>."
      return
    }
    stp = STOP_TEXT
  }
  f = home(applies)
  if (f == "") {
    NDROP++
    TELL = TELL " once did not keep \"" rule "\": it can't use the path \"" SCOPE_BAD "\". Write the Noted: line again" \
      " with applies: path <glob>, a glob from the project root such as api/**."
    return
  }
  applies = SCOPE_TEXT
  until = until_file(until)
  key = norm(rule)
  TURN = TURN " " rule " " why
  NOTED++
  if ((f, key) in SEEN) {
    id = SEEN[f, key]
    if (!arm(f, id, stp)) SAME = join(SAME, "L" id)
    said(id)
    return
  }
  from = from_field(who, when)
  if (failure == 1) { from = "failed command, " TODAY ", fix seen working"; FAILSEEN = join(FAILSEEN, "L" next_id) }
  else if (failure == 2) { from = "failed command, " TODAY ", fix not verified"; FAILNV = join(FAILNV, "L" next_id) }
  line = "- [L" next_id "] " rule " | why: " why " | from: " from " | applies: " applies " | until: " until
  if (stp != "") { line = line " | stop: " stp; STOPPED = 1 }
  add_line(f, line, next_id)
  KEPT[f] = join(KEPT[f], "L" next_id)
  KEPTRULE[f] = rule
  NKEPT[f]++
  if (ENVIRON["ONCE_REPEAT"] == "yes") said(next_id)
  next_id++
}

# arm(f, id, stp): the same rule came again. When it brings a stop the lesson lacks, or a different one, the lesson
# gets it and keeps its id, its why and its from: a rule the user has to repeat gets teeth. Returns 1 when it did.
function arm(f, id, stp,   n, cur) {
  for (n = 1; n <= LN[f]; n++) {
    if (ID[f, n] != id || GONE[f, n]) continue
    cur = lesson_field(L[f, n], "stop")
    if (cur != "") STOPPED = 1
    if (stp == "" || cur == stp) return 0
    L[f, n] = cur == "" ? L[f, n] " | stop: " stp : set_field(L[f, n], "stop", stp)
    CHANGED[f] = 1
    STOPPED = 1
    ARMED = join(ARMED, "L" id)
    return 1
  }
  return 0
}

# said(id): the user said this lesson's rule once more; the hook counts it in state, once per turn.
function said(id) {
  if (("L" id) in SAID) return
  SAID["L" id] = 1
  SAIDIDS = join(SAIDIDS, "L" id)
  print "said\tL" id
}

# read_turn(): reads the turn's record (ONCE_TURN) and the counts in state. Sets NFAIL and FAILCK[1..NFAIL], the
# commands that failed this turn and did not succeed later, in the order they first failed, with FAILCMD, FAILEXIT
# and FAILNOW (the sessions it has failed in, this one included); NOK and OKCMD[1..NOK], the commands that do
# something and succeeded after the first of those failures; and FAILGREEN, the failed commands that did succeed
# later in the turn (normal work, such as a red test going green).
function read_turn(   n, ln, i, f, k, ck, first, line, seen, nf, n2, green) {
  NFAIL = NOK = FAILGREEN = 0
  n = split(ENVIRON["ONCE_TURN"], ln, "\n")
  if (n > 200) n = 200
  nf = 0
  for (i = 1; i <= n; i++) {
    k = split(ln[i], f, "\t")
    if (f[1] == "fail" && k >= 4 && f[2] ~ /^[0-9]+$/) {
      ck = f[2]
      if (!(ck in FPOS)) { FPOS[ck] = i; FORDER[++nf] = ck; FCMD[ck] = f[4] }
      FEX[ck] = f[3]
      FLAST[ck] = i
    } else if (f[1] == "ok" && k >= 3 && f[2] ~ /^[0-9]+$/) {
      OKAT[i] = f[2]
      OKTEXT[i] = f[3]
    }
  }
  first = 0
  for (k = 1; k <= nf; k++) {
    ck = FORDER[k]
    green = 0
    for (i = FLAST[ck] + 1; i <= n; i++) if ((i in OKAT) && OKAT[i] == ck) green = 1
    if (green) { FAILGREEN++; continue }
    FAILCK[++NFAIL] = ck
    FAILCMD[NFAIL] = FCMD[ck]
    FAILEXIT[NFAIL] = FEX[ck]
    if (!first || FPOS[ck] < first) first = FPOS[ck]
  }
  if (!NFAIL) return
  n2 = split(ENVIRON["ONCE_FAILCOUNTED"], f, "\n")
  for (i = 1; i <= n2; i++) if (f[i] != "") FAILCOUNTED[f[i]] = 1
  if (ENVIRON["ONCE_STATE"] != "") {
    while ((getline line < ENVIRON["ONCE_STATE"]) > 0)
      if (line ~ /^failed [0-9]+: [0-9]+/) {
        ck = substr(line, 8, index(line, ":") - 8)
        STATEN[ck] = substr(line, index(line, ":") + 2) + 0
      }
    close(ENVIRON["ONCE_STATE"])
  }
  for (k = 1; k <= NFAIL; k++) {
    ck = FAILCK[k]
    FAILNOW[k] = STATEN[ck] + ((ck in FAILCOUNTED) ? 0 : 1)
    if (FAILNOW[k] >= 2) FAILTWO = 1
  }
  for (i = first + 1; i <= n; i++) {
    if (!(i in OKAT) || (OKAT[i] in seen)) continue
    seen[OKAT[i]] = 1
    OKCMD[++NOK] = OKTEXT[i]
  }
}

# fail_noted(text): decides, from the turn's record, what a lesson marked learned: failure gets. 1: it names a
# command that ran and succeeded after the failure (fix seen working, its stop kept). 2: it names none, and a
# command that failed this turn has now failed in two sessions (filed as a fact, fix not verified, no stop). 0:
# not filed: no failure recorded this turn, or a first failure with no fix seen (the counter still goes up).
function fail_noted(text,   k) {
  if (!NFAIL) {
    FAILNOTE = FAILGREEN ? "the command that failed succeeded later in the turn" : "no failed command was recorded this turn"
    FAILLOG = "no failure recorded, not kept"
    return 0
  }
  text = cmd_text(text)
  for (k = 1; k <= NOK; k++) if (names_cmd(text, OKCMD[k])) return 1
  if (FAILTWO) return 2
  FAILNOTE = "first failure, no fix seen (once counts it, and keeps such a lesson when the command fails in another session)"
  FAILLOG = "first failure, not kept"
  return 0
}

# fail_fill(outcome, applies, stp, text): what the hook fills in on a failure lesson from the turn's record. Returns
# the applies field with "cmd <start of the failing command>" added when it has no cmd clause, unless it is
# everywhere (that already reaches every moment, and "everywhere; cmd" would narrow it to the command). Sets
# FILL_STOP to the stop: the lesson's own, else, only when the fix was seen working (outcome 1), "check cmd <start
# of the failing command>". The failing command is the one the lesson names, else the first that failed.
function fail_fill(outcome, applies, stp, text,   k, c, start, has, w, n, i) {
  FILL_STOP = stp
  text = cmd_text(text)
  c = FAILCMD[1]
  for (k = 1; k <= NFAIL; k++) {
    split(FAILCMD[k], w, "; ")
    if (names_cmd(text, w[1])) { c = FAILCMD[k]; break }
  }
  split(c, w, "; ")
  n = split(w[1], w, " ")
  start = ""
  for (i = 1; i <= n && i <= 3; i++) start = start (i > 1 ? " " : "") w[i]
  if (start == "" || index(start, "[secret removed]") || start ~ /[;&|<>()`"'\\$]/) return applies
  if (outcome == 1 && stp == "") FILL_STOP = "check cmd " start
  scope(applies)
  if (SCOPE == "everywhere" || SCOPE == "bad") return applies
  has = 0
  for (k = 1; k <= SC_N; k++) if (SC_KIND[k] == "cmd") has = 1
  return has ? applies : applies "; cmd " start
}

# cmd_text(s): text with the marks around commands taken off and spaces squeezed, for names_cmd.
function cmd_text(s) {
  gsub(/[`"']/, "", s)
  gsub(/[ \t]+/, " ", s)
  gsub(/(^| )[.]\//, " ", s)
  return " " s " "
}

# names_cmd(text, cmd): 1 when the text holds every part of the command ("a; b") as whole words.
function names_cmd(text, cmd,   n, p, i, c, rest, at, ok) {
  n = split(cmd, p, "; ")
  if (n == 0) return 0
  for (i = 1; i <= n; i++) {
    c = p[i]
    gsub(/[`"']/, "", c)
    gsub(/[ \t]+/, " ", c)
    sub(/^ /, "", c)
    sub(/ $/, "", c)
    if (c == "" || index(c, "[secret removed]")) return 0
    rest = text
    ok = 0
    while ((at = index(rest, c)) > 0) {
      if (substr(rest, at - 1, 1) ~ /[ (]/ && substr(rest, at + length(c), 1) ~ /[ ).,:;!?]/) { ok = 1; break }
      rest = substr(rest, at + 1)
    }
    if (!ok) return 0
  }
  return 1
}

# fail_ask(): the message that keeps Claude going once after commands failed and did not succeed later this turn.
function fail_ask(   m, k, many, seen) {
  many = NFAIL > 1
  m = (many ? "Commands failed" : "A command failed") " this turn and did not succeed later: "
  for (k = 1; k <= NFAIL && k <= 3; k++) m = m (k > 1 ? ", " : "") "`" short(FAILCMD[k]) "` (exit " FAILEXIT[k] ")"
  m = m "."
  if (NOK) {
    seen = ""
    for (k = 1; k <= NOK && k <= 5; k++) seen = seen (k > 1 ? ", " : "") "`" short(OKCMD[k]) "`"
    m = m " Seen to succeed after " (many ? "them" : "it") ": " seen "."
  } else m = m " No command was seen to succeed after " (many ? "them" : "it") "."
  m = m " If the failure taught you how this project really works, end your reply with: Noted: <what fails and why> |" \
    " why: <the reason> | applies: task <keywords>; cmd " short(FAILCMD[1]) " | learned: failure. Name a working way only" \
    " if it is among the commands seen to succeed, and then add | stop: check cmd " short(FAILCMD[1]) "." \
    " If it was a one-off, say so in one line."
  return m
}

function short(c) { return length(c) > 120 ? substr(c, 1, 117) "..." : c }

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

# until_file(u): the until field of a lesson being filed. A merged condition gets the target branch the hook
# found. When the branch is not one whose tip is outside the target (it does not exist, it is the target, or it is
# in the target already), or without git, code can't tell when the merge happens: it is kept as said.
function until_file(u,   t) {
  t = until_parse(u)
  if (UK != "merged") return t
  if (TARGET == "" || UA == TARGET || !(UA in OPEN)) return "said " UA " is merged"
  return "merged " UA " into " TARGET
}

# file_ended(i): one Ended: line. "L<id>", or several ids with commas, deletes those lessons wherever they are.
# "<file>:<line>" deletes that line of an instruction file, or the lesson on it. Words in quotes delete the one
# lesson or line that holds them, compared ignoring case, spacing and markdown marks; words that match no line,
# or more than one, keep Claude going with what was found.
function file_ended(i,   t, ids, n, k, w, ref) {
  t = unwrap(E[i])
  if (match(t, /^\[?[Ll][0-9]+\]?(( *, *| +and +)\[?[Ll][0-9]+\]?)*/) && substr(t, RLENGTH + 1, 1) !~ /[A-Za-z0-9]/) {
    ids = substr(t, 1, RLENGTH)
    gsub(/[^Ll0-9]+/, " ", ids)
    gsub(/[Ll]/, "", ids)
    n = split(ids, w, " ")
    for (k = 1; k <= n; k++) if (w[k] != "") end_id(w[k] + 0)
    return
  }
  ref = t
  gsub(/[`*]/, "", ref)
  if (match(ref, /^(\.\/)?[A-Za-z0-9._\/-]+[.]md(:| line )[0-9]+$/)) { end_at(ref); return }
  end_words(t)
}

function end_id(id,   f, n, hit) {
  if (id in SWEPT) return
  hit = 0
  for (f in LN) for (n = 1; n <= LN[f]; n++) if (ID[f, n] == id && !GONE[f, n]) {
    GONE[f, n] = 1
    CHANGED[f] = 1
    hit = 1
    delete SEEN[f, norm(rule_of(L[f, n]))]
  }
  if (hit) { ENDED = join(ENDED, "L" id); NENDED++; print "forget\tL" id }
  # A lesson that ended earlier this session, by its until or an Ended:, is ended already: Claude may only be
  # saying so after the notice.
  else if (!((id + 0) in PASTGONE))
    TELL = TELL " once has no lesson L" id " to end; check the id in .claude/rules/ and .claude/once/moments.md."
}

# end_at(ref): Ended: <file>:<line>.
function end_at(ref,   f, ln, k, n, i) {
  ln = ref
  sub(/^.*(:| line )/, "", ln)
  f = substr(ref, 1, length(ref) - length(ln))
  sub(/(:| line )$/, "", f)
  sub(/^\.\//, "", f)
  ln += 0
  n = our_files()
  for (i = 1; i <= n; i++) {
    if (shown_name(FILES[i]) != f) continue
    if (ln >= 1 && ln <= LN[FILES[i]] && ID[FILES[i], ln] && !GONE[FILES[i], ln]) end_id(ID[FILES[i], ln])
    else TELL = TELL " Line " ln " of " f " holds no lesson; end a lesson by its id: Ended: L<id> | why: ..."
    return
  }
  for (k = 1; k <= NO; k++) {
    if (OS[k] != f) continue
    if (ln < 1 || ln > ON[k] || ODEL[k, ln] || O[k, ln] ~ /^[ \t\r]*$/)
      TELL = TELL " " f " has no line " ln " with text; check the line number, or quote five to eight words from the line instead."
    else end_line(k, ln)
    return
  }
  TELL = TELL " once found no instruction file " f "; it ends lines in CLAUDE.md, .claude/CLAUDE.md and .claude/rules/."
}

# end_line(k, j): deletes line j of the k-th instruction file, unless it sits in a DO NOT EDIT block.
function end_line(k, j) {
  if (PROT[k, j]) { protected_line(k, j); return }
  ODEL[k, j] = 1
  OCH[k] = 1
  REMOVED = part(REMOVED, "removed " OS[k] " line " j)
}

function protected_line(k, j,   s) {
  s = OS[k] " line " j " is in a block marked DO NOT EDIT, so once left it as it is"
  PROTNOTE = part(PROTNOTE, s)
  TELL = TELL " " s ". Tell the user; only they can change that block."
}

# end_words(t): Ended: "<words copied from the line>".
function end_words(t,   q, nq, n, i, f, j, k, m, list, hk, hj, hid) {
  q = unwrap(straight(t))
  nq = qnorm(q)
  if (nq == "") return
  m = 0
  list = ""
  n = our_files()
  for (i = 1; i <= n; i++) {
    f = FILES[i]
    for (j = 1; j <= LN[f]; j++) {
      if (!ID[f, j] || GONE[f, j] || !index(qnorm(rule_of(L[f, j])), nq)) continue
      m++
      hid = ID[f, j]
      hk = 0
      list = join(list, "L" hid)
    }
  }
  for (k = 1; k <= NO; k++) for (j = 1; j <= ON[k]; j++) {
    if (ODEL[k, j] || !index(qnorm(O[k, j]), nq)) continue
    m++
    hk = k
    hj = j
    list = join(list, OS[k] ":" j)
  }
  if (m == 1 && hk) end_line(hk, hj)
  else if (m == 1) end_id(hid)
  else if (m == 0)
    TELL = TELL " once found no line with the words \"" q "\" in CLAUDE.md, .claude/rules/ or the lessons. Copy five to eight words" \
      " from the line exactly, or write Ended: <file>:<line> | why: ..."
  else
    TELL = TELL " The words \"" q "\" match " m " lines (" list "), so once ended none. Quote more of the one you mean, or write" \
      " Ended: <file>:<line> | why: ..."
}

# straight(s): curly quotes made straight.
function straight(s,   c, i, p) {
  split("\342\200\234 \342\200\235 \342\200\230 \342\200\231", c, " ")
  for (i = 1; i <= 4; i++) while ((p = index(s, c[i])) > 0) s = substr(s, 1, p - 1) (i <= 2 ? "\"" : "'") substr(s, p + 3)
  return s
}

# save(f): writes the new version of a changed file into ONCE_NEW, scrubbed line by line. A new file gets its
# heading first; a path file gets its paths: frontmatter.
function save(f,   path, n, lessons) {
  if (!CHANGED[f] || ENVIRON["ONCE_NEW"] == "") return
  lessons = 0
  for (n = 1; n <= LN[f]; n++) if (!GONE[f, n] && ID[f, n]) lessons++
  if (lessons == 0) {
    if (!NEWF[f]) print "remove\t" f
    return
  }
  path = ENVIRON["ONCE_NEW"] "/" f
  if (NEWF[f]) header(f, path)
  for (n = 1; n <= LN[f]; n++) if (!GONE[f, n]) print scrub(L[f, n]) > path
  close(path)
  print "write\t" f
}

function header(f, path,   n, g, i) {
  if (f == "once.md") {
    print "# Lessons for this project" > path
    print "" > path
    print "Kept by the once plugin, one per line: the rule, why, who said it and when, where it applies, and when it ends." > path
  } else if (f == "moments.md") {
    print "# Lessons for one command, folder or kind of task" > path
    print "" > path
    print "Kept by the once plugin. Each one is shown only where it applies, never at session start." > path
  } else {
    print "---" > path
    print "paths:" > path
    n = split(FM[f], g, ", ")
    for (i = 1; i <= n; i++) print "  - \"" g[i] "\"" > path
    print "---" > path
    print "" > path
    print "# Lessons for " FM[f] > path
    print "" > path
    print "Kept by the once plugin, one per line. Claude Code loads this file only when Claude works on a file that matches " \
      "the paths above. These lessons hold there and nowhere else." > path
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

function part(a, b) { return b == "" ? a : (a == "" ? b : a "; " b) }

function words(s,   a, n, i, c) {
  n = split(s, a, / +/)
  c = 0
  for (i = 1; i <= n; i++) if (a[i] != "") c++
  return c
}

# kept(f): the receipt's part for one file.
function kept(f) {
  if (KEPT[f] == "") return ""
  if (f == "once.md") return "kept " KEPT[f] " in " shown_name(f) (NKEPT[f] == 1 ? ": " KEPTRULE[f] : "")
  if (f == "moments.md") return "kept " KEPT[f] " in " shown_name(f) " (shown only where it applies)"
  return "kept " KEPT[f] " in " shown_name(f) " (loaded only for " FM[f] ")"
}

# report(): the receipt for the user, and the message that keeps Claude going when something needs its answer. At
# session start: notes for Claude to pass on, and a log line.
function report(   r, msg, block, missing, i, all, lost) {
  if (NLOST)
    lost = "These instructions name a path that is gone, and once can't tell where it went: " LOST ". If the instruction" \
      " still holds, write Noted: <the instruction with the right path> | why: <the reason> | applies: <where> | replaces: " \
      LOSTREF ". If it no longer applies, write Ended: " LOSTREF " | why: <what happened>." \
      (NLOST > 1 ? " Do the same for each one, with its own file:line or lesson id." : "")
  if (START) {
    for (i = 1; i <= NEND; i++) print "note\t" scrub(ENDNOTE[i] ", so that lesson no longer applies.")
    for (i = 1; i <= NREAD && i <= 10; i++) print "note\t" scrub(READ[i])
    if (NREAD > 10) print "note\tand " (NREAD - 10) " more lines, each with its path repaired the same way."
    if (lost != "") print "note\t" scrub(lost)
    for (i = 1; i <= NLOST; i++) print "lostseen\t" LOSTKEY[i]
    printf "log\tSessionStart: moved %s; ended by until %d; paths repaired %d; paths gone %d\n", (MOVED == "" ? "none" : MOVED),
      NEND, NFIX, NLOST
    return
  }
  r = kept("once.md")
  all = KEPT["once.md"]
  for (i = 1; i <= NPF; i++) { r = part(r, kept(PF[i])); all = join(all, KEPT[PF[i]]) }
  r = part(r, kept("moments.md"))
  all = join(all, KEPT["moments.md"])
  if (MOVED != "") r = part(r, "moved " MOVED)
  if (ARMED != "") r = part(r, "added a stop to " ARMED " (it refuses that action from now on)")
  if (SAME != "") r = part(r, "already kept as " SAME)
  if (ENDED != "") r = part(r, "ended " ENDED)
  for (i = 1; i <= NEND; i++) { r = part(r, ENDNOTE[i]); print "notice\t" scrub(ENDNOTE[i] ", so that lesson no longer applies.") }
  for (i = 1; i <= NFIX; i++) r = part(r, FIX[i])
  for (i = 1; i <= NREAD && i <= 10; i++) print "notice\t" scrub(READ[i])
  if (NREAD > 10) print "notice\tand " (NREAD - 10) " more lines, each with its path repaired the same way."
  if (REMOVED != "") r = part(r, REMOVED)
  if (PROTNOTE != "") r = part(r, PROTNOTE)
  if (NLOST) r = part(r, "gone with no clear new home: " LOST)
  if (NDROP) r = part(r, "left out " NDROP " lesson" (NDROP > 1 ? "s" : "") " (a secret value, no why, or a path it can't use)")
  if (FAILSEEN != "") r = part(r, "learned from a failed command, fix seen working: " FAILSEEN)
  if (FAILNV != "") r = part(r, "learned from a failed command, fix not verified: " FAILNV " (kept as a fact, with no stop)")
  if (FAILNOTE != "") r = part(r, "did not keep the lesson from a failed command: " FAILNOTE)
  msg = TELL
  if (NFAIL && !LEARNED) msg = msg " " fail_ask()
  missing = unnamed(ENVIRON["ONCE_NAMES"])
  if (missing != "")
    msg = msg " The user's last message held the value of " missing " from the project's .env files, and no lesson this turn names " \
      (index(missing, ",") ? "them" : "it") ". Write a Noted: line that names " missing ", never the value, or say in one line why it isn't worth keeping."
  else if (ENVIRON["ONCE_LASTING"] == "yes" && SAW == 0)
    msg = msg " The user's last message may hold something to keep for later sessions. If it does, reply with only the Noted: line or lines of the once protocol. If it does not, reply with only: Nothing to keep."
  else if (ENVIRON["ONCE_REPEAT"] == "yes" && NOTED && !STOPPED)
    msg = msg " The user had to say this rule again because it was broken. If it forbids edits to some files or a command, write the same Noted: line again with a stop: stop: block path <glob> or stop: block cmd <start of command>. If it forbids neither, reply with only: Nothing to keep."
  if (lost != "") msg = msg " " lost
  sub(/^ /, "", msg)
  block = (msg != "" && ENVIRON["ONCE_AGAIN"] != "true")
  if (block) print "block\t" scrub(msg (r != "" ? " (So far once " r ".)" : ""))
  else if (r != "") print "json\t{\"systemMessage\":" json_str(scrub("once " r)) "}"
  if (block) for (i = 1; i <= NLOST; i++) print "lostseen\t" LOSTKEY[i]
  printf "log\tStop: kept %s; moved %s; ended %s; ended by until %d; paths repaired %d; paths gone %d; lines removed %s; " \
    "left out %d; already kept %s; stop added %s; said again %s; lasting flag %s; repeat flag %s; failures %d; " \
    "failure lesson %s; kept going %s\n",
    (all == "" ? "none" : all), (MOVED == "" ? "none" : MOVED), (ENDED == "" ? "none" : ENDED), NEND, NFIX, NLOST,
    (REMOVED == "" ? "none" : REMOVED), NDROP, (SAME == "" ? "none" : SAME), (ARMED == "" ? "none" : ARMED),
    (SAIDIDS == "" ? "none" : SAIDIDS), (ENVIRON["ONCE_LASTING"] == "yes" ? "yes" : "no"),
    (ENVIRON["ONCE_REPEAT"] == "yes" ? "yes" : "no"), NFAIL,
    (FAILSEEN != "" ? "seen working " FAILSEEN : FAILNV != "" ? "not verified " FAILNV : FAILLOG != "" ? FAILLOG : "none"),
    (block ? "yes" : "no")
}
