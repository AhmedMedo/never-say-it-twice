# fail.awk: reads a Bash command and says what the failure record keeps of it. Loaded after scrub.awk and
# lessons.awk (for cmd_split):
#   awk -f scrub.awk -f lessons.awk -f fail.awk <command
# It prints one line:
#   look            the command only looks around (ls, cat, grep, git status, a --version, ...): a failure of it is
#                   not one to learn from, and a success of it is never the fix
#   cmd <text>      the simple commands that do something, the way the shell would run them, joined with "; ",
#                   scrubbed: the text the record keeps, and the text its checksum is made from
# Look-around parts are left out, so "cd /some/where && npm test" is kept as "npm test". Nothing the command printed
# ever reaches this program.

{ CMD = CMD (NR > 1 ? "\n" : "") $0 }

END {
  if (CMD ~ /^[ \t]*command[ \t]+-[vV]([ \t]|$)/) { print "look"; exit }
  cmd_split(CMD)
  out = ""
  for (i = 1; i <= NPART; i++) {
    if (look_part(PART[i])) continue
    p = PART[i]
    sub(/^[.]\//, "", p)
    out = out (out == "" ? "" : "; ") p
  }
  if (out == "") { print "look"; exit }
  gsub(/[\t\r\n]+/, " ", out)
  out = scrub(out)
  if (length(out) > 200) out = substr(out, 1, 197) "..."
  print "cmd\t" out
}

# look_part(p): 1 when the simple command only looks around: it reads, lists, searches, moves the shell's folder or
# asks a tool for its version or help.
function look_part(p,   w, n, first) {
  n = split(p, w, " ")
  if (n == 0) return 1
  first = w[1]
  sub(/^.*\//, "", first)
  if (index(" ls cat pwd cd echo printf grep egrep fgrep rg ag find fd head tail less more wc which whereis type file " \
    "stat tree du df env printenv true false test [ [[ sleep date whoami id uname hostname man help realpath readlink " \
    "basename dirname sort uniq cut tr diff cmp column nl od xxd hexdump strings jq ps pgrep lsof history export set " \
    "unset alias pushd popd dirs clear ", " " first " ")) return 1
  if (n >= 2 && index(" --version -v -V --help -h ", " " w[2] " ")) return 1
  if (first == "git" && n >= 2 && index(" status log diff show branch remote rev-parse ls-files ls-tree blame describe " \
    "reflog shortlog cat-file grep whatchanged ", " " w[2] " ")) return 1
  if (index(" npm pnpm yarn ", " " first " ") && n >= 2 && index(" ls list view info outdated why ", " " w[2] " ")) return 1
  if (index(" pip pip3 ", " " first " ") && n >= 2 && index(" list show freeze ", " " w[2] " ")) return 1
  return 0
}
