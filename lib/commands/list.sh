# shellcheck shell=bash
# sx list: print the hosts for a script or an AI agent.

# sx list [TAG]: one host per line as "alias   user@host:port   tags", with
# "-" for a host without tags. A host with a tag that asks first gets a fourth
# column "confirm". TAG keeps only the hosts with that tag, ignoring case. Its
# own columns, not host_lines, because the picker shares host_lines.
cmd_list() {
  [[ $# -le 1 ]] || die "usage: sx list [<tag>]"
  local defs names
  defs="$(tag_defs)"
  if [[ $# -eq 1 ]]; then
    names="$(cut -d'|' -f1 <<< "$defs" | paste -sd, - | sed 's/,/, /g')"
    awk -F'|' -v t="$1" 'tolower($1) == tolower(t) { found = 1 } END { exit !found }' <<< "$defs" \
      || die "unknown tag $1; tags: ${names:-none}"
  fi
  # BSD awk takes no newline in a -v value, and a tag holds no space.
  host_targets tags | awk -F'|' -v defs="$(tr '\n' ' ' <<< "$defs")" -v want="${1:-}" '
    BEGIN {
      n = split(defs, d, " ")
      for (i = 1; i <= n; i++) { split(d[i], f, "|"); if (f[2] == "1") asks[f[1]] }
    }
    {
      m = split($3, tags, ",")
      keep = (want == ""); ask = 0
      for (i = 1; i <= m; i++) {
        if (tolower(tags[i]) == tolower(want)) keep = 1
        if (tags[i] in asks) ask = 1
      }
      if (!keep) next
      r++; a[r] = $1; tg[r] = $2; g[r] = ($3 == "") ? "-" : $3; c[r] = ask
      if (length($1) > wa) wa = length($1)
      if (length($2) > wt) wt = length($2)
      # Over all rows, so "confirm" starts where the tags column ends.
      if (length(g[r]) > wg) wg = length(g[r])
    }
    END {
      for (i = 1; i <= r; i++) {
        if (c[i]) printf "%-" wa "s   %-" wt "s   %-" wg "s   confirm\n", a[i], tg[i], g[i]
        else printf "%-" wa "s   %-" wt "s   %s\n", a[i], tg[i], g[i]
      }
    }'
}
