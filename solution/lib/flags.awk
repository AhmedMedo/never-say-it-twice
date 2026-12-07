# flags.awk: reads the user's prompt on stdin and prints what the hook needs to know about it, one per line:
#   lasting      the prompt may hold something that should outlast the session
#   repeat       the user may be saying a rule again because it was broken
#   happened     the user may be saying that something has happened, which could end a lesson
#   env <NAME>   a whole token of the prompt is the value of NAME in one of the project's .env files
# Loaded after scrub.awk, which reads the .env files: awk -f scrub.awk -f flags.awk. Words are compared whole,
# ignoring case, apostrophes and punctuation. Nothing of the prompt is printed, and no value: only names. A
# message that sets a condition ("until ... is merged") is not news that it happened.

BEGIN {
  NL = split("from now on|always|never|agreed|decided|lets use|switched to|remember|by the way|until|no longer|" \
    "going forward|for the record|next time|keep in mind|make sure|dont ever|do not ever|from today|convention|" \
    "policy|rule|rules|we use|is now|are now|instead of|stop using|prefer|dont use|do not use|avoid|we dropped|dropped|" \
    "we replaced|replaced|switching to|switch to|moving to|its now|it is now|now uses|now use", LASTING, "|")
  NREP = split("again|told you|you keep|keep doing|how many times|said before|already said|already told|i said|" \
    "asked you|once more|still doing|keeps happening", REPEAT, "|")
  NHAP = split("is merged|are merged|was merged|were merged|got merged|been merged|we merged|i merged|has merged|" \
    "is done|are done|is finished|is over|has shipped|have shipped|we shipped|is shipped|is live|went live|is released|" \
    "was released|we released|we moved to|has moved|is gone|are gone|was removed|were removed|we dropped|has landed|" \
    "is out|no longer", HAPPEN, "|")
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
  if (!index(t, " until ") && !index(t, " unless ")) for (i = 1; i <= NHAP; i++) if (index(t, " " HAPPEN[i] " ")) { print "happened"; break }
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
