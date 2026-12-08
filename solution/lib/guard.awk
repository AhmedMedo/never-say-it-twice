# guard.awk: reads the new text Claude is about to put in an instruction file and says whether it holds a secret
# or, in a file of the plugin's own, any value of the project's .env files.
# Loaded after scrub.awk: awk -f scrub.awk -f guard.awk <new text
# ONCE_STRICT=yes for a file the plugin does not own (see SCRUB_STRICT in scrub.awk). Nothing of the text is
# printed, only how many values the scrubber would remove or put a reference in place of, and the names of the .env
# variables they belong to:
#   hits <n>
#   names <NAME>, <NAME>
BEGIN { SCRUB_STRICT = ENVIRON["ONCE_STRICT"] == "yes" }

{
  scrub($0)
  if (!SCRUB_HITS && !SCRUB_REFS) next
  H += SCRUB_HITS + SCRUB_REFS
  n = split(scrub_add(SCRUB_NAMES, SCRUB_REFNAMES), a, " ")
  for (i = 1; i <= n; i++) if (a[i] != "" && !(a[i] in NM)) { NM[a[i]] = 1; NAMES = NAMES (NAMES == "" ? "" : ", ") a[i] }
}

END {
  print "hits\t" (H + 0)
  if (NAMES != "") print "names\t" NAMES
}
