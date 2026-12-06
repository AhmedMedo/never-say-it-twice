# stale.awk: lists, once each, the words of the instruction files that may name a file or folder of the project,
# for the hook to look up (lib/endings.sh). Loaded after lessons.awk, with no input:
#   awk -f lessons.awk -f stale.awk </dev/null
# ONCE_SCAN names the files, one per line: "L<tab><shown name><tab><path>" for our lesson files, where only lesson
# lines are read and never their from or until field, or "F<tab><shown name><tab><path>" for another instruction
# file, where every line outside a DO NOT EDIT block is read. Output: "tok<tab><path>" lines.

BEGIN {
  nf = split(ENVIRON["ONCE_SCAN"], files, "\n")
  for (f = 1; f <= nf; f++) if (split(files[f], part, "\t") == 3) scan_file(part[1], part[3], f)
  exit
}

function scan_file(kind, path, k,   n, line, i, j) {
  n = 0
  while ((getline line < path) > 0) A[k, ++n] = line
  close(path)
  if (kind == "F") protect(A, k, n)
  for (i = 1; i <= n; i++) {
    if ((kind == "L" && !lesson_id(A[k, i])) || PROT[k, i]) continue
    path_tokens(A[k, i], kind == "L")
    for (j = 1; j <= TKN; j++) if (!(TK[j] in DONE)) { DONE[TK[j]] = 1; print "tok\t" TK[j] }
  }
}
