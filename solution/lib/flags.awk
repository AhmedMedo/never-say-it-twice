# flags.awk: reads the user's prompt on stdin and prints what the hook needs to know about it, one per line:
#   lasting      the prompt may hold something that should outlast the session
#   repeat       the user may be saying a rule again because it was broken
#   env <NAME>   a whole token of the prompt is the value of NAME in one of the project's .env files
# Loaded after scrub.awk, which reads the .env files: awk -f scrub.awk -f flags.awk. Words are compared whole,
# ignoring case, apostrophes and punctuation. Nothing of the prompt is printed, and no value: only names.

BEGIN {
  NL = split("from now on|always|never|agreed|decided|lets use|switched to|remember|by the way|until|no longer|" \
    "going forward|for the record|next time|keep in mind|make sure|dont ever|do not ever|from today|convention|" \
    "policy|rule|rules|we use|is now|are now|instead of|stop using|prefer|dont use|do not use|avoid", LASTING, "|")
  NREP = split("again|told you|you keep|keep doing|how many times|said before|already said|already told|i said|" \
    "asked you|once more|still doing|keeps happening", REPEAT, "|")
  t = ""
  raw = ""
}

{
  t = t " " $0
  raw = raw "\n" $0
}

END {
  t = tolower(t)
  gsub(/'|\342\200\231/, "", t)
  gsub(/[^a-z0-9]+/, " ", t)
  t = " " t " "
  for (i = 1; i <= NL; i++) if (index(t, " " LASTING[i] " ")) { print "lasting"; break }
  for (i = 1; i <= NREP; i++) if (index(t, " " REPEAT[i] " ")) { print "repeat"; break }
  for (i = 1; i <= SCRUB_NV; i++) if (!(SN[i] in NAMED) && whole_in(raw, SV[i])) { NAMED[SN[i]] = 1; print "env " SN[i] }
}

# whole_in(s, v): 1 when v appears in s as a whole token.
function whole_in(s, v,   pos, at) {
  pos = 1
  while ((at = index(substr(s, pos), v)) > 0) {
    if (scrub_whole(s, pos + at - 1, length(v))) return 1
    pos = pos + at
  }
  return 0
}
