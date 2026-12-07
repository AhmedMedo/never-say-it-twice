# related.awk: finds what is written already on the subject of the user's message: up to three lessons, each with
# its id, or lines of the project's instruction files, each with its file:line. Loaded after scrub.awk and
# lessons.awk: awk -f scrub.awk -f lessons.awk -f related.awk <prompt
# ONCE_RELFILES lists the files to read, one per line: "L<tab><shown name><tab><path>" for a lesson file (only its
# lesson lines count), "F<tab><shown name><tab><path>" for an instruction file (every line of text counts, but not
# headings, frontmatter or code blocks; with ONCE_RELMODE=lasting, only its list items). A line scores one point
# for each word of the message it shares; words that only say the rule is being repeated don't count. Nothing of the
# message is printed.
# Output: "text <line>" lines for the context, scrubbed, and one "log <labels>" line.

BEGIN {
  stop_words()
  split("again told tell keep keeps kept said say saying times many how already once more still asked ask you your " \
    "me my we our please have has had did just want were was off limits limit", rw, " ")
  for (i in rw) STOP[rw[i]] = 1
  T = ""
}

{ T = T " " $0 }

END {
  T = tolower(T)
  gsub(/[^a-z0-9]+/, " ", T)
  n = split(T, w)
  for (i = 1; i <= n; i++) if (length(w[i]) >= 3 && !(w[i] in STOP) && !(w[i] in HAVE)) { HAVE[w[i]] = 1; SW[++NS] = w[i] }
  if (NS == 0) exit
  nf = split(ENVIRON["ONCE_RELFILES"], files, "\n")
  for (i = 1; i <= nf; i++) {
    if (split(files[i], part, "\t") != 3) continue
    read_file(part[1], part[2], part[3])
  }
  pick()
}

function read_file(kind, shown, path,   line, n, fm, code, id) {
  n = 0
  fm = 0
  code = 0
  while ((getline line < path) > 0) {
    n++
    sub(/\r$/, "", line)
    if (kind == "L") {
      if ((id = lesson_id(line))) consider(line, "L" id " (" shown "): " line, "L" id)
      continue
    }
    if (n == 1 && line == "---") { fm = 1; continue }
    if (fm) { if (line == "---") fm = 0; continue }
    if (line ~ /^ *(```|~~~)/) { code = !code; continue }
    if (code || line ~ /^ *#/ || line ~ /^ *$/) continue
    # For a message that may hold a new rule, only the list items of an instruction file: its prose describes the
    # project, and a new rule takes the place of a rule, never of a description.
    if (ENVIRON["ONCE_RELMODE"] == "lasting" && line !~ /^[ \t]*([-*+]|[0-9]+[.)])[ \t]/) continue
    consider(line, shown ":" n ": " line, shown ":" n)
  }
  close(path)
}

function consider(line, label, short,   t, n, w, i, j, s, got) {
  t = tolower(line)
  gsub(/[^a-z0-9]+/, " ", t)
  n = split(t, w)
  if (n < 3) return
  s = 0
  for (i = 1; i <= NS; i++) {
    got = 0
    for (j = 1; j <= n && !got; j++) got = same_word(SW[i], w[j])
    s += got
  }
  if (s == 0) return
  NC++
  CS[NC] = s
  CT[NC] = label
  CL[NC] = short
}

# pick(): the three best, in the order they were read when they score the same.
function pick(   k, i, best, out, shown) {
  for (k = 1; k <= 3; k++) {
    best = 0
    for (i = 1; i <= NC; i++) if (!(i in USED) && (best == 0 || CS[i] > CS[best])) best = i
    if (best == 0) break
    USED[best] = 1
    out = scrub(CT[best])
    if (length(out) > 300) out = substr(out, 1, 297) "..."
    if (!shown) print "text\tWritten already on the same subject:"
    shown = 1
    print "text\t" out
    LABELS = join(LABELS, CL[best])
  }
  print "log\trelated " (LABELS == "" ? "none" : LABELS)
}
