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
# Every field is scrubbed before it is used. A plain .env value in the rule, the why, who or when gives way to a
# reference to its variable (scrub.awk), and the lesson is kept. When the rule loses a value to the scrubber, or the
# why is left with fewer than three words, or a secret turns up in any other field, the lesson is dropped and Claude
# is asked to name the variable instead. A plain .env value in applies, until or stop, which the code reads as a
# path, a command or a condition, drops the lesson too, and Claude is asked to write them without it.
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
#
# One rule lives in one place. A Noted: line that names what it changes, with replaces: or except: (a lesson id, a
# file:line, or words copied from the line), is settled first, in resolve(), and only then can an id move:
#   - a scoped rule (path, cmd or task) whose target holds everywhere (a lesson of once.md, a line of CLAUDE.md or
#     of a rules file with no paths:) is an exception, whichever word was used: the old line stays where it is and
#     gains "(except <scope>: L<new id>)", and the new rule is filed under an id of its own. The note goes when that
#     lesson ends, and the exception stays when the old rule ends;
#   - otherwise it replaces: a lesson is rewritten under its id, and moves to the file its new applies calls for
#     (several ids: the lowest stays, the others merge into it); a line of another file is rewritten where it
#     stands, as "<rule> (why: ...; from: ...)", when the rule is plain (no until, no stop of Claude's own) and holds
#     where that file does, else the line goes and the lesson is filed.
# A target that is not found, or matches more than one line, files nothing and keeps Claude going once; when Claude
# is already continuing, the rule is filed as a new lesson so it is not lost. A rule written already in another
# instruction file is not filed again. A rule of 200 characters or more is not filed.
# After filing: the notes of lessons that ended come off; the secret sweep scrubs every line of our files and every
# line of the other instruction files outside a DO NOT EDIT block, where a secret is only reported: in full each line
# once wrote, strictly (see scrub.awk) each line only the user wrote; and the lint reports duplicate lines and
# lessons over the caps. Lint findings made this turn keep Claude
# going; at session start they are passed on.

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
  # What each Noted: line replaces, or makes an exception to, is found before any Ended: or Noted: changes a line.
  for (i = 1; i <= NN; i++) resolve(i)
  for (i = 1; i <= NE; i++) file_ended(i)
  for (i = 1; i <= NN; i++) file_noted(i)
  drop_notes()
  secrets()
  lint()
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

# load(f, path): reads a lesson file into L[f, 1..LN[f]]; notes each lesson's id and its rule, normalised, the
# lines of its DO NOT EDIT blocks (PROT) and where its frontmatter ends (FMEND).
function load(f, path,   line, n, id, t) {
  n = 0
  if (path != "")
    while ((getline line < path) > 0) {
      n++
      L[f, n] = line
      if ((id = lesson_id(line))) {
        ID[f, n] = id
        if (id > MAXID) MAXID = id
        SEEN[f, rule_key(rule_of(line))] = id
        if (f == "once.md") ONCE_AT_LOAD++
      }
      t = line
      sub(/\r$/, "", t)
      if (t == "---" && n > 1 && FMEND[f] == "" && FMOPEN[f]) FMEND[f] = n
      if (t == "---" && n == 1) FMOPEN[f] = 1
    }
  if (path != "") close(path)
  protect(L, f, n)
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
# A file with no paths: frontmatter holds everywhere (OEVERY); OGLOBS has the globs of one that has. OKEY maps the
# rule each text line states (other_rule, normalised) to its file:line, for the rule that is written already.
function load_others(   n, f, i, p, m, line, j, fm, code, s) {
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
    OGLOBS[NO] = frontmatter_globs(O, NO, m)
    OEVERY[NO] = OGLOBS[NO] == ""
    fm = code = 0
    for (j = 1; j <= m; j++) {
      line = O[NO, j]
      sub(/\r$/, "", line)
      if (j == 1 && line == "---") { fm = 1; continue }
      if (fm) { if (line == "---") fm = 0; continue }
      if (line ~ /^[ \t]*(```|~~~)/) { code = !code; continue }
      if (code || line ~ /^[ \t]*(#|<|$)/) continue
      OTEXT[NO, j] = 1
      s = norm(other_rule(line))
      if (s != "" && !(s in OKEY)) OKEY[s] = OS[NO] ":" j
    }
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
    if (nl != O[k, j]) { O[k, j] = nl; OCH[k] = 1; OPLUG[k, j] = 1 }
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
      delete SEEN[f, rule_key(rule_of(L[f, j]))]
      SWEPT[id] = 1
      ENDSET[id] = 1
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
  SEEN[f, rule_key(rule_of(line))] = id
  CHANGED[f] = 1
  NEWID[id] = 1
}

# find_id(id): 1 when lesson L<id> is in one of our files and has not ended; FID_F and FID_N say where.
function find_id(id,   n, i, f, j) {
  n = our_files()
  for (i = 1; i <= n; i++) {
    f = FILES[i]
    for (j = 1; j <= LN[f]; j++) if (ID[f, j] == id && !GONE[f, j]) { FID_F = f; FID_N = j; return 1 }
  }
  return 0
}

# kill(f, n): the lesson on line n of f goes.
function kill(f, n) {
  GONE[f, n] = 1
  CHANGED[f] = 1
  delete SEEN[f, rule_key(rule_of(L[f, n]))]
}

# resolve(i): finds what the replaces: or except: field of the i-th Noted: line names, before any line changes.
# Sets TK[i]: "" (none given), "ids" (TIDS[i], " 3 5"), "line" (TOK[i] and TOJ[i], a line of another instruction
# file), "none" or "many" (TMSG[i] says what was found). TEXC[i] is 1 for an exception: the rule Claude wrote has a
# path, cmd or task scope, and the target holds everywhere. The target of a replace is claimed, so an Ended: for
# the same lesson or line in this reply leaves it to the replace; the target of an exception is not.
function resolve(i,   t, u, ids, n, w, k, list, miss, id, ref, q, nq, m, f, j, hk, hj, hid, sc, every) {
  TK[i] = ""
  t = N[i, "except"]
  TWORD[i] = "except"
  if (t == "") { t = N[i, "replaces"]; TWORD[i] = "replaces" }
  if (t == "") return
  t = straight(t)
  u = unwrap(t)
  if (match(u, /^\[?[Ll][0-9]+\]?(( *, *| +and +)\[?[Ll][0-9]+\]?)*/) && substr(u, RLENGTH + 1, 1) !~ /[A-Za-z0-9]/) {
    ids = substr(u, 1, RLENGTH)
    gsub(/[^Ll0-9]+/, " ", ids)
    gsub(/[Ll]/, "", ids)
    n = split(ids, w, " ")
    list = miss = ""
    for (k = 1; k <= n; k++) {
      if (w[k] == "") continue
      id = w[k] + 0
      if (index(list " ", " " id " ")) continue
      if (find_id(id)) list = list " " id
      else miss = join(miss, "L" id)
    }
    if (miss != "" || list == "") {
      TK[i] = "none"
      TMSG[i] = "once has no lesson " miss " to " (TWORD[i] == "except" ? "make an exception to" : "replace") \
        "; check the id in .claude/rules/ and .claude/once/moments.md."
      return
    }
    TK[i] = "ids"
    TIDS[i] = list
  } else {
    ref = u
    gsub(/[`*]/, "", ref)
    if (match(ref, /(\.\/)?[A-Za-z0-9._\/-]+[.]md(:| line )[0-9]+/)) resolve_ref(i, substr(ref, RSTART, RLENGTH))
    else {
      q = match(t, /"[^"]+"/) ? substr(t, RSTART + 1, RLENGTH - 2) : u
      nq = qnorm(q)
      m = 0
      list = ""
      n = our_files()
      for (k = 1; k <= n && nq != ""; k++) {
        f = FILES[k]
        for (j = 1; j <= LN[f]; j++) {
          if (!ID[f, j] || GONE[f, j] || !index(qnorm(rule_of(L[f, j])), nq)) continue
          m++
          hid = ID[f, j]
          hk = 0
          list = join(list, "L" hid)
        }
      }
      for (k = 1; k <= NO && nq != ""; k++) for (j = 1; j <= ON[k]; j++) {
        if (ODEL[k, j] || !OTEXT[k, j] || !index(qnorm(O[k, j]), nq)) continue
        m++
        hk = k
        hj = j
        list = join(list, OS[k] ":" j)
      }
      if (m == 1 && hk) { TK[i] = "line"; TOK[i] = hk; TOJ[i] = hj }
      else if (m == 1) { TK[i] = "ids"; TIDS[i] = " " hid }
      else if (m == 0) {
        TK[i] = "none"
        TMSG[i] = "once found no line with the words \"" q "\" in CLAUDE.md, .claude/rules/ or the lessons."
      } else {
        TK[i] = "many"
        TMSG[i] = "The words \"" q "\" match " m " lines (" list ")."
      }
    }
  }
  if (TK[i] != "ids" && TK[i] != "line") return
  sc = scope(N[i, "applies"])
  every = 1
  if (TK[i] == "line") every = OEVERY[TOK[i]]
  else {
    n = split(TIDS[i], w, " ")
    for (k = 1; k <= n; k++) if (w[k] != "" && find_id(w[k] + 0) && FID_F != "once.md") every = 0
  }
  TEXC[i] = (sc == "path" || sc == "moment") && every
  if (TEXC[i]) return
  if (TK[i] == "line") CLAIMLINE[TOK[i], TOJ[i]] = 1
  else {
    n = split(TIDS[i], w, " ")
    for (k = 1; k <= n; k++) if (w[k] != "") CLAIMID[w[k] + 0] = 1
  }
}

# resolve_ref(i, ref): a replaces: or except: given as <file>:<line> or "<file> line <n>".
function resolve_ref(i, ref,   ln, f, n, k) {
  ln = ref
  sub(/^.*(:| line )/, "", ln)
  f = substr(ref, 1, length(ref) - length(ln))
  sub(/(:| line )$/, "", f)
  sub(/^\.\//, "", f)
  ln += 0
  TK[i] = "none"
  n = our_files()
  for (k = 1; k <= n; k++) {
    if (shown_name(FILES[k]) != f) continue
    if (ln >= 1 && ln <= LN[FILES[k]] && ID[FILES[k], ln] && !GONE[FILES[k], ln]) { TK[i] = "ids"; TIDS[i] = " " ID[FILES[k], ln] }
    else TMSG[i] = "Line " ln " of " f " holds no lesson; name a lesson by its id (L<id>)."
    return
  }
  for (k = 1; k <= NO; k++) {
    if (OS[k] != f) continue
    if (ln < 1 || ln > ON[k] || ODEL[k, ln] || !OTEXT[k, ln])
      TMSG[i] = f " has no line " ln " with text; check the line number, or quote five to eight words from the line instead."
    else { TK[i] = "line"; TOK[i] = k; TOJ[i] = ln }
    return
  }
  TMSG[i] = "once found no instruction file " f "; it changes lines in CLAUDE.md, .claude/CLAUDE.md and .claude/rules/."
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
function file_noted(i,   rule, why, who, when, applies, until, stp, bad, names, w, f, from, key, id, failure, tk, exc, own,
  sc, globs, inplace, k, j, note, tail, refs) {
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
  # The code reads applies, until and stop as a path, a command or a condition, where a reference to a variable
  # can't stand in for its value: a plain .env value there keeps the lesson out too, and so does a reference.
  applies = scrub(N[i, "applies"]); if (SCRUB_HITS) { bad = 1; names = join(names, SCRUB_NAMES) }
  refs = scrub_add(SCRUB_REFNAMES, SCRUB_KEPTNAMES)
  until = scrub(N[i, "until"]); if (SCRUB_HITS) { bad = 1; names = join(names, SCRUB_NAMES) }
  refs = scrub_add(scrub_add(refs, SCRUB_REFNAMES), SCRUB_KEPTNAMES)
  stp = scrub(N[i, "stop"]); if (SCRUB_HITS) { bad = 1; names = join(names, SCRUB_NAMES) }
  refs = scrub_add(scrub_add(refs, SCRUB_REFNAMES), SCRUB_KEPTNAMES)
  if (bad) {
    NDROP++
    TELL = TELL " once did not keep \"" rule "\": it held a secret value" \
      (names != "" ? " (the value of " names ")" : "") \
      ". Write the Noted: line again and name the variable" (names != "" ? " (" names ")" : " that holds it") \
      ", never the value."
    return
  }
  if (refs != "") {
    NDROP++
    gsub(/ /, ", ", refs)
    TELL = TELL " once did not keep \"" rule "\": its applies, until or stop held the value of " refs " from the project's" \
      " .env files, or a reference to it. once never writes a .env value there, and the name of the variable can't" \
      " stand in for it in a path, a command or a condition. Write the Noted: line again with a path, command or" \
      " condition that holds neither."
    return
  }
  if (why == "") {
    NDROP++
    TELL = TELL " once did not keep \"" rule "\": a lesson needs a why. Write the Noted: line again with why: <the reason>."
    return
  }
  if (length(rule) >= 200) {
    NDROP++
    TELL = TELL " once did not keep \"" substr(rule, 1, 60) "...\": a lesson's rule stays under 200 characters. Write the" \
      " Noted: line again with the rule in one shorter sentence, and the reason in its why."
    return
  }
  tk = TK[i]
  exc = TEXC[i]
  if (tk == "none" || tk == "many") {
    if (ENVIRON["ONCE_AGAIN"] != "true") {
      NDROP++
      TELL = TELL " " TMSG[i] " So once kept nothing for \"" rule "\", rather than leave the old line beside it. Write the" \
        " Noted: line again with " TWORD[i] ": <the lesson id, or file:line, or five to eight words copied from the one line" \
        " it changes>; if it changes nothing written, leave " TWORD[i] ": out."
      return
    }
    # Already continuing: kept as a new lesson rather than lost, and the receipt says what was not found.
    UNFOUND = join(UNFOUND, "\"" substr(rule, 1, 60) "\"")
    tk = ""
    exc = 0
  }
  own = stp
  sc = scope(applies)
  globs = SCOPE_GLOBS
  until_parse(until)
  inplace = 0
  k = TOK[i]
  j = TOJ[i]
  if (tk == "line" && !exc) {
    if (PROT[k, j]) {
      NDROP++
      PROTNOTE = part(PROTNOTE, OS[k] " line " j " is in a block marked DO NOT EDIT, so once left it as it is")
      TELL = TELL " once did not keep \"" rule "\": the line it replaces, " OS[k] " line " j ", is in a block marked DO NOT" \
        " EDIT, so once left it, and kept no second rule beside it. Tell the user; only they can change that block."
      return
    }
    inplace = UK == "none" && own == "" && (OEVERY[k] ? sc == "everywhere" : (sc == "path" && globs == OGLOBS[k]))
  }
  failure = tolower(N[i, "learned"]) ~ /fail/
  if (failure) {
    failure = fail_noted(rule " | " why)
    if (!failure) return
    if (failure == 2) stp = ""
    # A rule that takes the place of a line of another file is written there, and a line there holds no stop, so
    # the hook adds none of its own.
    if (inplace) stp = ""
    else {
      applies = fail_fill(failure, applies, stp, rule " | " why)
      stp = FILL_STOP
    }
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
  note = SCOPE == "path" ? SCOPE_GLOBS : SCOPE_TEXT
  gsub(/[()]/, "", note)
  until = until_file(until)
  key = rule_key(rule)
  TURN = TURN " " rule " " why
  NOTED++
  from = from_field(who, when)
  if (failure == 1) from = "failed command, " TODAY ", fix seen working"
  else if (failure == 2) from = "failed command, " TODAY ", fix not verified"
  if (inplace) {
    rewrite_other(k, j, rule, why, from)
    fail_mark(failure, OS[k] " line " j)
    return
  }
  if (tk == "line" && !exc) {
    # The rule needs an end or a stop, or holds elsewhere than that file: the old line goes, the lesson is filed.
    ODEL[k, j] = 1
    OCH[k] = 1
    REMOVED = part(REMOVED, "removed " OS[k] " line " j " (replaced)")
    tk = ""
  }
  tail = " | why: " why " | from: " from " | applies: " applies " | until: " until (stp != "" ? " | stop: " stp : "")
  if (stp != "") STOPPED = 1
  if (tk == "ids" && !exc) {
    id = replace_ids(TIDS[i], f, rule, tail)
    fail_mark(failure, "L" id)
    if (ENVIRON["ONCE_REPEAT"] == "yes") said(id)
    return
  }
  if ((f, key) in SEEN) {
    id = SEEN[f, key]
    if (!arm(f, id, stp)) SAME = join(SAME, "L" id)
    said(id)
    if (exc) exc_note(i, note, id)
    return
  }
  # The same words in another of our files are another scope's rule (the same rule in a sibling package): they
  # stay where they are, and this one is filed on its own. A lesson changes scope only through replaces:.
  # Written already in another instruction file, and nothing to add to it: not kept twice.
  if (tk == "" && stp == "" && until == "not set" && applies == "everywhere" && (key in OKEY)) {
    ALREADY = join(ALREADY, OKEY[key])
    return
  }
  id = next_id++
  add_line(f, "- [L" id "] " rule tail, id)
  KEPT[f] = join(KEPT[f], "L" id)
  KEPTRULE[f] = rule
  NKEPT[f]++
  fail_mark(failure, "L" id)
  if (ENVIRON["ONCE_REPEAT"] == "yes") said(id)
  if (exc) exc_note(i, note, id)
}

# fail_mark(outcome, label): the receipt's note for a rule learned from a failed command.
function fail_mark(outcome, label) {
  if (outcome == 1) FAILSEEN = join(FAILSEEN, label)
  else if (outcome == 2) FAILNV = join(FAILNV, label)
}

# replace_ids(ids, f, rule, tail): rewrites the lowest of the lessons " <id> <id>" as "- [L<id>] <rule><tail>", keeping
# its exception notes, in file f: where it stands when it is in f already, else moved there. The others merge into
# it: they go, and their notes are moved to it. Returns the id kept.
function replace_ids(ids, f, rule, tail,   n, w, k, keep, id, ff, nn, line, moved) {
  n = split(ids, w, " ")
  keep = 0
  for (k = 1; k <= n; k++) if (w[k] != "" && (keep == 0 || w[k] + 0 < keep)) keep = w[k] + 0
  moved = 0
  for (k = 1; k <= n; k++) {
    if (w[k] == "") continue
    id = w[k] + 0
    if (!find_id(id)) continue
    ff = FID_F
    nn = FID_N
    if (id != keep) {
      kill(ff, nn)
      MERGED = join(MERGED, "L" id)
      MERGEDTO[id] = keep
      ENDSET[id] = 1
      print "forget\tL" id
      continue
    }
    line = "- [L" keep "] " rule notes_of(rule_of(L[ff, nn])) tail
    if (ff == f) {
      delete SEEN[ff, rule_key(rule_of(L[ff, nn]))]
      L[ff, nn] = line
      CHANGED[ff] = 1
      SEEN[ff, rule_key(rule)] = keep
      NEWID[keep] = 1
    } else {
      kill(ff, nn)
      add_line(f, line, keep)
      moved = 1
    }
  }
  REPLACED = join(REPLACED, "L" keep (moved ? " (moved to " shown_name(f) ")" : " in " shown_name(f)))
  return keep
}

# rewrite_other(k, j, rule, why, from): line j of the k-th instruction file becomes the new rule, where it stands,
# with its list marker and indent, then "(why: ...; from: ...)", then the exception notes it had.
function rewrite_other(k, j, rule, why, from,   line, cr, pre, r, w) {
  line = O[k, j]
  cr = line ~ /\r$/
  sub(/\r$/, "", line)
  match(line, /^[ \t]*(([-*+]|[0-9]+[.)])[ \t]+)?/)
  pre = substr(line, 1, RLENGTH)
  r = rule
  if (r !~ /[.!?]$/) r = r "."
  w = why
  sub(/[ .]+$/, "", w)
  O[k, j] = pre r " (why: " w "; from: " from ")" notes_of(line) (cr ? "\r" : "")
  OCH[k] = 1
  OWRITTEN[k, j] = 1
  OPLUG[k, j] = 1
  REWROTE = part(REWROTE, "rewrote " OS[k] " line " j)
}

# exc_note(i, sc, id): the target of the i-th Noted: line, which still holds outside that scope, gains the note
# "(except <sc>: L<id>)". A target that ended in this reply gets none: the exception is then an ordinary lesson.
function exc_note(i, sc, id,   note, n, w, k, t, line, cr, p) {
  note = "(except " sc ": L" id ")"
  if (TK[i] == "line") {
    k = TOK[i]
    t = TOJ[i]
    if (ODEL[k, t] || index(O[k, t], ": L" id ")")) return
    if (PROT[k, t]) { protected_line(k, t); return }
    line = O[k, t]
    cr = line ~ /\r$/
    sub(/\r$/, "", line)
    sub(/[ \t]+$/, "", line)
    O[k, t] = line " " note (cr ? "\r" : "")
    OCH[k] = 1
    OWRITTEN[k, t] = 1
    OPLUG[k, t] = 1
    EXCNOTE = part(EXCNOTE, "noted the exception L" id " on " OS[k] " line " t)
    return
  }
  n = split(TIDS[i], w, " ")
  for (k = 1; k <= n; k++) {
    if (w[k] == "" || w[k] + 0 == id || !find_id(w[k] + 0)) continue
    line = L[FID_F, FID_N]
    if (index(line, ": L" id ")")) continue
    p = index(line, " | why: ")
    L[FID_F, FID_N] = p ? substr(line, 1, p - 1) " " note substr(line, p) : line " " note
    CHANGED[FID_F] = 1
    EXCNOTE = part(EXCNOTE, "noted the exception L" id " on L" (w[k] + 0))
  }
}

# drop_notes(): the exception notes of the lessons that ended in this run come off every line that has them, outside
# DO NOT EDIT blocks. The note of a lesson that merged into another names the one it merged into instead. A line of
# another file that changed reaches Claude with its new text.
function drop_notes(   id, n, i, f, j, k, nl, s) {
  for (id in ENDSET) {
    n = our_files()
    for (i = 1; i <= n; i++) {
      f = FILES[i]
      for (j = 1; j <= LN[f]; j++) {
        if (!ID[f, j] || GONE[f, j] || !index(L[f, j], ": L" id ")")) continue
        nl = (id in MERGEDTO) ? move_note(L[f, j], id, MERGEDTO[id]) : drop_note(L[f, j], id)
        if (nl != L[f, j]) { L[f, j] = nl; CHANGED[f] = 1; NOTEOFF = part(NOTEOFF, "L" id " from L" ID[f, j]) }
      }
    }
    for (k = 1; k <= NO; k++) for (j = 1; j <= ON[k]; j++) {
      if (ODEL[k, j] || PROT[k, j] || !index(O[k, j], ": L" id ")")) continue
      nl = (id in MERGEDTO) ? move_note(O[k, j], id, MERGEDTO[id]) : drop_note(O[k, j], id)
      if (nl == O[k, j]) continue
      O[k, j] = nl
      OCH[k] = 1
      OPLUG[k, j] = 1
      NOTEOFF = part(NOTEOFF, "L" id " from " OS[k] " line " j)
      s = nl
      sub(/^[ \t]+/, "", s)
      sub(/[ \t\r]+$/, "", s)
      READ[++NREAD] = OS[k] " line " j " now reads: " s
    }
  }
}

# move_note(s, from, to): s with the note for L<from> naming L<to>.
function move_note(s, from, to,   out, m) {
  out = ""
  while (match(s, "\\(except [^()]*: L" from "\\)")) {
    m = substr(s, RSTART, RLENGTH)
    sub(": L" from "\\)$", ": L" to ")", m)
    out = out substr(s, 1, RSTART - 1) m
    s = substr(s, RSTART + RLENGTH)
  }
  return out s
}

# secrets(): the secret sweep. Every line of our files that the scrubber would change is written again, scrubbed
# (save does it). A line of another instruction file that once wrote in this run (OPLUG: a path repair, a replaces:
# rewrite, an exception note put on or taken off) is scrubbed in full, as a lesson line is; a line only the user
# wrote is scrubbed strictly where it stands. Inside a DO NOT EDIT block a line is left as it is, and its file and
# line are reported once a session, never the value. Claude gets the new text of a line once, in place of any
# earlier "now reads" for it.
function secrets(   n, i, f, j, k, s, key, pre, r) {
  n = our_files()
  for (i = 1; i <= n; i++) {
    f = FILES[i]
    for (j = 1; j <= LN[f]; j++) if (!GONE[f, j] && scrub(L[f, j]) != L[f, j]) {
      if (PROT[f, j]) {
        key = hash("secret " shown_name(f) " " j)
        if ((key in LOSTSEEN) || (key in LOSTDONE)) continue
        LOSTDONE[key] = 1
        SECKEY[++NSECP] = key
        SECPROT = part(SECPROT, shown_name(f) " line " j)
        continue
      }
      CHANGED[f] = 1
      REDACT = part(REDACT, shown_name(f) " line " j)
    }
  }
  for (k = 1; k <= NO; k++) for (j = 1; j <= ON[k]; j++) {
    if (ODEL[k, j]) continue
    SCRUB_STRICT = !((k, j) in OPLUG)
    s = scrub(O[k, j])
    SCRUB_STRICT = 0
    if (s == O[k, j]) continue
    if (PROT[k, j]) {
      key = hash("secret " OS[k] " " j)
      if ((key in LOSTSEEN) || (key in LOSTDONE)) continue
      LOSTDONE[key] = 1
      SECKEY[++NSECP] = key
      SECPROT = part(SECPROT, OS[k] " line " j)
      continue
    }
    O[k, j] = s
    OCH[k] = 1
    REDACT = part(REDACT, OS[k] " line " j)
    sub(/^[ \t]+/, "", s)
    sub(/[ \t\r]+$/, "", s)
    pre = OS[k] " line " j " now reads: "
    r = 1
    while (r <= NREAD && index(READ[r], pre) != 1) r++
    if (r > NREAD) NREAD++
    READ[r] = pre s
  }
}

# lint(): duplicate rules (our lessons, and the text lines of the other instruction files outside DO NOT EDIT
# blocks), rules of 200 characters or more, and once.md over 40 lessons. LINTS[1..NLINT] says what was found;
# LINTNEW[i] is 1 when it comes from a line written in this run.
function lint(   n, i, f, j, k, s, cnt, key) {
  n = our_files()
  cnt = 0
  for (i = 1; i <= n; i++) {
    f = FILES[i]
    for (j = 1; j <= LN[f]; j++) {
      if (!ID[f, j] || GONE[f, j]) continue
      if (f == "once.md") cnt++
      s = strip_notes(rule_of(L[f, j]))
      if (length(s) >= 200) lint_add("L" ID[f, j] " has a rule of 200 characters or more", ID[f, j] in NEWID)
      lint_scoped(norm(s), f == "once.md" ? "everywhere" : f == "moments.md" ? norm(lesson_field(L[f, j], "applies")) : \
        FM[f], "L" ID[f, j], ID[f, j] in NEWID)
    }
  }
  for (k = 1; k <= NO; k++) for (j = 1; j <= ON[k]; j++) {
    if (!OTEXT[k, j] || ODEL[k, j] || PROT[k, j]) continue
    s = other_rule(O[k, j])
    if (words(s) >= 3) lint_scoped(norm(s), OEVERY[k] ? "everywhere" : OGLOBS[k], OS[k] ":" j, (k, j) in OWRITTEN)
  }
  for (i = 1; i <= NLP; i++) if ((LPK[i] "@everywhere") in DUPN) lint_key(LPK[i] "@everywhere", LPL[i], LPN[i])
  for (key in DUPN) if (DUPN[key] > 1) lint_add(DUPL[key] " say the same thing", key in DUPNEW)
  if (cnt > 40) {
    lint_add(".claude/rules/once.md holds " cnt " lessons, over the cap of 40", ONCE_AT_LOAD <= 40)
    OVERCAP = 1
  }
}

# lint_scoped(key, sc, label, new): the same words say the same thing where they hold alike, and a rule for some
# places says the same as one for everywhere; the same words in api/ and in web/ are two rules (sibling packages).
function lint_scoped(key, sc, label, new) {
  if (key == "") return
  lint_key(key "@" sc, label, new)
  if (sc != "everywhere") { LPK[++NLP] = key; LPL[NLP] = label; LPN[NLP] = new }
}

function lint_key(key, label, new) {
  if (key == "") return
  DUPN[key]++
  DUPL[key] = join(DUPL[key], label)
  if (new) DUPNEW[key] = 1
}

function lint_add(text, new) {
  LINTS[++NLINT] = text
  LINTNEW[NLINT] = new
}

# lint_ask(all): what the lint found, for Claude: all of it, or only what this run made.
function lint_ask(all,   i, t, n) {
  t = ""
  n = 0
  for (i = 1; i <= NLINT; i++) if (all || LINTNEW[i]) { t = part(t, LINTS[i]); n++ }
  if (n == 0) return ""
  return "once found this in the instruction files: " t ". Settle it: end the extra one with Ended: <its id or file:line>," \
    " merge lessons into one with a Noted: line and replaces: <their ids>, and shorten a long rule with replaces: its id" \
    (OVERCAP ? "; merge overlapping lessons of once.md the same way" : "") "."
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
  for (i = 1; i <= n && i <= 3; i++) {
    # A value the scrubber named in place of itself can't start a command scope ("the value of DB_CONNECTION").
    if (tolower(w[i]) == "the" && w[i + 1] == "value" && w[i + 2] == "of") return applies
    start = start (i > 1 ? " " : "") w[i]
  }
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
    if (c == "" || index(c, "[secret removed]") || index(tolower(c), "the value of ")) return 0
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
function fail_ask(   m, k, many, seen, n, c, first) {
  n = first = 0
  for (k = 1; k <= NFAIL; k++) if (FOPEN[k]) { n++; if (!first) first = k }
  many = n > 1
  m = (many ? "Commands failed" : "A command failed") " this turn and did not succeed later: "
  c = 0
  for (k = 1; k <= NFAIL; k++) if (FOPEN[k] && ++c <= 3) m = m (c > 1 ? ", " : "") "`" short(FAILCMD[k]) "` (exit " FAILEXIT[k] ")"
  m = m "."
  if (NOK) {
    seen = ""
    for (k = 1; k <= NOK && k <= 5; k++) seen = seen (k > 1 ? ", " : "") "`" short(OKCMD[k]) "`"
    m = m " Seen to succeed after " (many ? "them" : "it") ": " seen "."
  } else m = m " No command was seen to succeed after " (many ? "them" : "it") "."
  c = cmd_clean(short(FAILCMD[first]))
  m = m " If the failure taught you how this project really works, end your reply with: Noted: <what fails and why> |" \
    " why: <the reason> | applies: task <keywords>" (c != "" ? "; cmd " c : "") " | learned: failure. Name a working way" \
    " only if it is among the commands seen to succeed" (c != "" ? ", and then add | stop: check cmd " c : "") "." \
    " If it was a one-off, say so in one line."
  return m
}

# cmd_clean(c): the command up to the first value the scrubber took out or named, which a scope can't hold, with
# the spaces before it.
function cmd_clean(c,   at, a) {
  at = index(c, "[secret removed]")
  a = index(tolower(c), "the value of ")
  if (a && (!at || a < at)) at = a
  if (at) c = substr(c, 1, at - 1)
  sub(/ +$/, "", c)
  return c
}

function short(c) { return length(c) > 120 ? substr(c, 1, 117) "..." : c }

# fail_open(): marks FOPEN[k] for each command that failed this turn and that nothing written covers yet, and
# returns how many are left. A lesson covers it when it was learned from a failed command and names the command, or
# when its applies or its stop names the start of the command; a line of another instruction file covers it when
# once wrote it from a failed command ("from: failed command") and it names the command. A line that only says to
# run the command does not. FAILCOVER gets what covered the others.
function fail_open(   k, n, i, f, j, c, w, open, hit, line) {
  open = 0
  for (k = 1; k <= NFAIL; k++) {
    c = FAILCMD[k]
    split(c, w, "; ")
    hit = ""
    n = our_files()
    for (i = 1; i <= n && hit == ""; i++) {
      f = FILES[i]
      for (j = 1; j <= LN[f] && hit == ""; j++) {
        if (!ID[f, j] || GONE[f, j]) continue
        line = L[f, j]
        if (covers(lesson_field(line, "from"), rule_of(line) " " lesson_field(line, "why"), lesson_field(line, "applies"),
          lesson_field(line, "stop"), c, w[1])) hit = "L" ID[f, j]
      }
    }
    for (i = 1; i <= NO && hit == ""; i++) for (j = 1; j <= ON[i] && hit == ""; j++)
      if (!ODEL[i, j] && index(O[i, j], "from: failed command") && names_cmd(cmd_text(O[i, j]), c)) hit = OS[i] ":" j
    if (hit == "") { FOPEN[k] = 1; open++ }
    else FAILCOVER = join(FAILCOVER, hit)
  }
  return open
}

function covers(from, text, applies, stp, c, first,   a) {
  if (index(from, "failed command") && names_cmd(cmd_text(text), c)) return 1
  scope(applies)
  for (a = 1; a <= SC_N; a++) if (SC_KIND[a] == "cmd" && cmd_starts(first, SC_ARG[a])) return 1
  return stp != "" && stop_parse(stp) && STOP_KIND == "cmd" && cmd_starts(first, STOP_ARG)
}

# from_field(who, when): who said it and when, with the day it was noted when that differs. Without a who, the
# person typing, named by git when git has a name. Never a git name for a decision the user reported.
function from_field(who, when,   g) {
  if (who == "") {
    g = ENVIRON["ONCE_GITNAME"]
    gsub(/[|()]/, "", g)
    who = (g != "" && scrub(g) == g) ? "the user (git: " g ")" : "the user"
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
  if ((id in SWEPT) || (id in CLAIMID)) return
  hit = 0
  for (f in LN) for (n = 1; n <= LN[f]; n++) if (ID[f, n] == id && !GONE[f, n]) {
    kill(f, n)
    hit = 1
  }
  if (hit) { ENDED = join(ENDED, "L" id); NENDED++; ENDSET[id] = 1; print "forget\tL" id }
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
    if (ln < 1 || ln > ON[k] || ODEL[k, ln] || !OTEXT[k, ln])
      TELL = TELL " " f " has no line " ln " with text; check the line number, or quote five to eight words from the line instead."
    else end_line(k, ln)
    return
  }
  TELL = TELL " once found no instruction file " f "; it ends lines in CLAUDE.md, .claude/CLAUDE.md and .claude/rules/."
}

# end_line(k, j): deletes line j of the k-th instruction file, unless it sits in a DO NOT EDIT block.
function end_line(k, j) {
  if ((k, j) in CLAIMLINE) return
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
    if (ODEL[k, j] || !OTEXT[k, j] || !index(qnorm(O[k, j]), nq)) continue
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

# save(f): writes the new version of a changed file into ONCE_NEW, scrubbed line by line, except a line in a DO NOT
# EDIT block, which is written as it was. A new file gets its heading first; a path file gets its paths:
# frontmatter. A file is deleted only when nothing is left in it but the plugin's own lines (its heading, its
# frontmatter, blank lines): a line a person wrote there keeps the file, without its lessons.
function save(f,   path, n, lessons, human) {
  if (!CHANGED[f] || ENVIRON["ONCE_NEW"] == "") return
  lessons = human = 0
  for (n = 1; n <= LN[f]; n++) {
    if (GONE[f, n]) continue
    if (ID[f, n]) lessons++
    else if (!own_line(f, n)) human++
  }
  if (lessons == 0 && (human == 0 || NEWF[f])) {
    if (!NEWF[f]) print "remove\t" f
    return
  }
  path = ENVIRON["ONCE_NEW"] "/" f
  if (NEWF[f]) header(f, path)
  for (n = 1; n <= LN[f]; n++) if (!GONE[f, n]) print (PROT[f, n] ? L[f, n] : scrub(L[f, n])) > path
  close(path)
  print "write\t" f
}

# own_line(f, n): 1 when line n of our file f is one the plugin writes there besides lessons: a blank line, the
# heading and its note, or the paths: frontmatter of a path file. A line in a DO NOT EDIT block is never ours.
function own_line(f, n,   line) {
  if (PROT[f, n]) return 0
  line = L[f, n]
  sub(/\r$/, "", line)
  if (line ~ /^[ \t]*$/ || index(line, "Kept by the once plugin") == 1) return 1
  if (f == "once.md") return line == "# Lessons for this project"
  if (f == "moments.md") return line == "# Lessons for one command, folder or kind of task"
  if (index(line, "# Lessons for ") == 1) return 1
  return FMEND[f] && n <= FMEND[f] && (line == "---" || line ~ /^paths *:/ || line ~ /^ *- /)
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
function report(   r, msg, block, missing, i, all, lost, t, sec) {
  if (NLOST)
    lost = "These instructions name a path that is gone, and once can't tell where it went: " LOST ". If the instruction" \
      " still holds, write Noted: <the instruction with the right path> | why: <the reason> | applies: <where> | replaces: " \
      LOSTREF ". If it no longer applies, write Ended: " LOSTREF " | why: <what happened>." \
      (NLOST > 1 ? " Do the same for each one, with its own file:line or lesson id." : "")
  if (SECPROT != "")
    sec = SECPROT " holds what looks like a secret, inside a block marked DO NOT EDIT, so once left it as it is. Tell the" \
      " user the file and line, never the value; only they can change that block."
  for (i = 1; i <= NSECP; i++) print "lostseen\t" SECKEY[i]
  if (START) {
    for (i = 1; i <= NEND; i++) print "note\t" scrub(ENDNOTE[i] ", so that lesson no longer applies.")
    for (i = 1; i <= NREAD && i <= 10; i++) print "note\t" scrub(READ[i])
    if (NREAD > 10) print "note\tand " (NREAD - 10) " more lines, each changed the same way."
    if (NOTEOFF != "") print "note\t" scrub("The exception notes of lessons that ended came off: " NOTEOFF ".")
    if (REDACT != "") print "note\t" scrub("once took what looked like a secret, or a .env value, out of " REDACT ".")
    if (lost != "") print "note\t" scrub(lost)
    if (sec != "") print "note\t" scrub(sec)
    if ((t = lint_ask(1)) != "") print "note\t" scrub(t)
    for (i = 1; i <= NLOST; i++) print "lostseen\t" LOSTKEY[i]
    printf "log\tSessionStart: moved %s; ended by until %d; paths repaired %d; paths gone %d; notes taken off %s; " \
      "secrets removed %s; lint %d\n", (MOVED == "" ? "none" : MOVED), NEND, NFIX, NLOST, (NOTEOFF == "" ? "none" : NOTEOFF),
      (REDACT == "" ? "none" : REDACT), NLINT
    return
  }
  r = kept("once.md")
  all = KEPT["once.md"]
  for (i = 1; i <= NPF; i++) { r = part(r, kept(PF[i])); all = join(all, KEPT[PF[i]]) }
  r = part(r, kept("moments.md"))
  all = join(all, KEPT["moments.md"])
  if (REPLACED != "") r = part(r, "replaced " REPLACED)
  if (MERGED != "") r = part(r, "merged " MERGED " into the lesson that replaced " (index(MERGED, ",") ? "them" : "it"))
  if (REWROTE != "") r = part(r, REWROTE)
  if (EXCNOTE != "") r = part(r, EXCNOTE)
  if (MOVED != "") r = part(r, "moved " MOVED)
  if (ARMED != "") r = part(r, "added a stop to " ARMED " (it refuses that action from now on)")
  if (SAME != "") r = part(r, "already kept as " SAME)
  if (ALREADY != "") {
    r = part(r, "kept nothing new: the rule is written already in " ALREADY)
    print "notice\t" scrub("The rule you noted last is written already in " ALREADY ", so once did not keep it a second time.")
  }
  if (UNFOUND != "") r = part(r, "kept " UNFOUND " as a new lesson: the line it changes was not found, so check for an old line that says otherwise")
  if (ENDED != "") r = part(r, "ended " ENDED)
  for (i = 1; i <= NEND; i++) { r = part(r, ENDNOTE[i]); print "notice\t" scrub(ENDNOTE[i] ", so that lesson no longer applies.") }
  if (NOTEOFF != "") r = part(r, "took off the exception note of " NOTEOFF)
  for (i = 1; i <= NFIX; i++) r = part(r, FIX[i])
  for (i = 1; i <= NREAD && i <= 10; i++) print "notice\t" scrub(READ[i])
  if (NREAD > 10) print "notice\tand " (NREAD - 10) " more lines, each changed the same way."
  if (REMOVED != "") r = part(r, REMOVED)
  if (PROTNOTE != "") r = part(r, PROTNOTE)
  if (REDACT != "") r = part(r, "took a secret or a .env value out of " REDACT)
  if (SECPROT != "") r = part(r, SECPROT " holds what looks like a secret in a DO NOT EDIT block; once left it")
  if (NLOST) r = part(r, "gone with no clear new home: " LOST)
  if (NDROP) r = part(r, "left out " NDROP " lesson" (NDROP > 1 ? "s" : "") " (a secret value, no why, a path it can't use, or a line it can't place)")
  if (FAILSEEN != "") r = part(r, "learned from a failed command, fix seen working: " FAILSEEN)
  if (FAILNV != "") r = part(r, "learned from a failed command, fix not verified: " FAILNV " (kept as a fact, with no stop)")
  if (FAILNOTE != "") r = part(r, "did not keep the lesson from a failed command: " FAILNOTE)
  msg = TELL
  if (NFAIL && !LEARNED && fail_open()) msg = msg " " fail_ask()
  missing = unnamed(ENVIRON["ONCE_NAMES"])
  if (missing != "")
    msg = msg " The user's last message held the value of " missing " from the project's .env files, and no lesson this turn names " \
      (index(missing, ",") ? "them" : "it") ". Write a Noted: line that names " missing ", never the value, or say in one line why it isn't worth keeping."
  else if (ENVIRON["ONCE_LASTING"] == "yes" && SAW == 0)
    msg = msg " The user's last message may hold something to keep for later sessions. If it does, reply with only the Noted: line or lines of the once protocol. If it does not, reply with only: Nothing to keep."
  else if (ENVIRON["ONCE_REPEAT"] == "yes" && NOTED && !STOPPED)
    msg = msg " The user had to say this rule again because it was broken. If it forbids edits to some files or a command, write the same Noted: line again with a stop: stop: block path <glob> or stop: block cmd <start of command>. If it forbids neither, reply with only: Nothing to keep."
  if ((t = lint_ask(0)) != "") msg = msg " " t
  if (sec != "") msg = msg " " sec
  if (lost != "") msg = msg " " lost
  sub(/^ /, "", msg)
  block = (msg != "" && ENVIRON["ONCE_AGAIN"] != "true")
  if (block) print "block\t" scrub(msg (r != "" ? " (So far once " r ".)" : ""))
  else if (r != "") print "json\t{\"systemMessage\":" json_str(scrub("once " r)) "}"
  if (block) for (i = 1; i <= NLOST; i++) print "lostseen\t" LOSTKEY[i]
  printf "log\tStop: kept %s; moved %s; ended %s; ended by until %d; paths repaired %d; paths gone %d; lines removed %s; " \
    "replaced %s; lines rewritten %s; exception notes %s; notes taken off %s; secrets removed %s; lint %d; " \
    "left out %d; already kept %s; stop added %s; said again %s; lasting flag %s; repeat flag %s; failures %d; " \
    "failure lesson %s; kept going %s\n",
    (all == "" ? "none" : all), (MOVED == "" ? "none" : MOVED), (ENDED == "" ? "none" : ENDED), NEND, NFIX, NLOST,
    (REMOVED == "" ? "none" : REMOVED), (REPLACED == "" ? "none" : REPLACED), (REWROTE == "" ? "none" : REWROTE),
    (EXCNOTE == "" ? "none" : EXCNOTE), (NOTEOFF == "" ? "none" : NOTEOFF), (REDACT == "" ? "none" : REDACT), NLINT,
    NDROP, (SAME == "" ? (ALREADY == "" ? "none" : ALREADY) : SAME), (ARMED == "" ? "none" : ARMED),
    (SAIDIDS == "" ? "none" : SAIDIDS), (ENVIRON["ONCE_LASTING"] == "yes" ? "yes" : "no"),
    (ENVIRON["ONCE_REPEAT"] == "yes" ? "yes" : "no"), NFAIL,
    (FAILSEEN != "" ? "seen working " FAILSEEN : FAILNV != "" ? "not verified " FAILNV : FAILLOG != "" ? FAILLOG : \
      FAILCOVER != "" ? "none, covered by " FAILCOVER : "none"),
    (block ? "yes" : "no")
}
