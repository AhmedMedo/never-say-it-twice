# until.awk: reads the until field of every lesson. Loaded after scrub.awk and lessons.awk, with no input:
#   awk -f scrub.awk -f lessons.awk -f until.awk </dev/null
# ONCE_UNTIL picks what it prints, one tab-separated line each:
#   met (the default), for the hook to work out which lessons have ended:
#     met L<n>                                          a date that has come
#     check L<n> <kind> <path or branch> <text, or the target, or ->
#                                                       a condition the hook checks (lib/endings.sh)
#     A merged condition with no target stored is never checked: the target is part of the condition.
#   list, for the prompt hook when the user may say that something happened:
#     text <line>                                       a lesson with an until, scrubbed; ten at most
#     log <ids>                                         for the debug log
# Environment: ONCE_UNTIL, ONCE_TODAY, ONCE_FILES, ONCE_RULESDIR, ONCE_DIR.

BEGIN {
  MODE = ENVIRON["ONCE_UNTIL"]
  read_until(ENVIRON["ONCE_RULESDIR"] "/once.md", ".claude/rules/once.md")
  n = split(ENVIRON["ONCE_FILES"], names, "\n")
  for (i = 1; i <= n; i++)
    if (names[i] ~ /^once-[a-z0-9-]+[.]md$/) read_until(ENVIRON["ONCE_RULESDIR"] "/" names[i], ".claude/rules/" names[i])
  read_until(ENVIRON["ONCE_DIR"] "/moments.md", ".claude/once/moments.md")
  if (MODE == "list") print "log\tlessons with an until " (IDS == "" ? "none" : IDS)
  exit
}

function read_until(path, shown,   line, id) {
  while ((getline line < path) > 0) {
    if (!(id = lesson_id(line)) || (id in DONE)) continue
    DONE[id] = 1
    until_parse(lesson_field(line, "until"))
    if (UK == "none") continue
    if (MODE == "list") {
      if (++NLIST <= 10) { print "text\tL" id " (" shown "): " scrub(line); IDS = join(IDS, "L" id) }
      continue
    }
    if (UK == "date") { if (ENVIRON["ONCE_TODAY"] != "" && ENVIRON["ONCE_TODAY"] >= UA) print "met\tL" id }
    else if (UK == "merged") { if (UB != "") print "check\tL" id "\tmerged\t" UA "\t" UB }
    else if (UK ~ /^file-/) print "check\tL" id "\t" UK "\t" UA "\t" (UB == "" ? "-" : UB)
  }
  close(path)
}
