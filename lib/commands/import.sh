# shellcheck shell=bash
# sx import: add hosts from the ssh config and the zsh history.

# The names on stdin that are a Host in one of the files ssh reads, such as
# OrbStack's include: ssh resolves those to another hostname. Runs ssh -G in
# parallel, because one call per name made import take seconds. A failing
# ssh -G counts as no.
ssh_aliases() {
  # shellcheck disable=SC2016  # the inner script expands $1 and $2 itself
  sort -u | xargs -n 1 -P 8 sh -c '
    ssh -G -F "$1" -- "$2" </dev/null 2>/dev/null \
      | awk -v n="$2" '\''$1 == "hostname" { if (tolower($2) != tolower(n)) print n; exit }'\''
    true' sh "$(ssh_config_or_null)"
}

# The ssh config for ssh -G -F, or /dev/null when there is none, because -F
# fails on a missing file.
ssh_config_or_null() {
  if [[ -f "$SX_SSH_CONFIG" ]]; then printf '%s\n' "$SX_SSH_CONFIG"; else echo /dev/null; fi
}

# The names import_rows asks ssh about: each host without a user, and each
# base alias.
import_names() {
  awk -F'|' -v generic=" $GENERIC_USERS " '{
    if ($1 == "") print $2
    print ($1 == "" || index(generic, " " $1 " ")) ? $2 : $1
  }'
}

# import_rows DESTS ALIASES: one row per destination in DESTS (the output of
# history_destinations), new ones first and the ones sx already has at the
# bottom, each group sorted by alias. ALIASES is ssh_aliases of import_names.
# A row is "LABEL<tab>DATA", where DATA is alias|user|host|port|ident|jump.
# A destination sx already has gets an empty alias.
import_rows() {
  { record_cols alias user hostname port | sed 's/^/R|/'
    printf '%s\n' "$2" | sed 's/^/A|/'
    printf '%s\n' "$1" | sed 's/^/D|/'
  } | SX_CFG="$(ssh_config_or_null)" awk -F'|' -v subs=" $COMMAND_NAMES " -v generic=" $GENERIC_USERS " '
    function port(x) { return x == "" ? "22" : x }
    function word(w, list) { return index(list, " " w " ") > 0 }
    # Only base-2 and later are not in ALIASES; those are rare, so ask ssh here.
    function shadowed(a,   cmd, l, f, r) {
      if (a in known) return 1
      if (!checkme) return 0
      cmd = "ssh -G -F \"$SX_CFG\" -- " a " </dev/null 2>/dev/null"
      while ((cmd | getline l) > 0) {
        split(l, f, " ")
        if (f[1] == "hostname" && tolower(f[2]) != tolower(a)) r = 1
      }
      close(cmd)
      return r
    }
    $1 == "R" { n_rec++; ra[n_rec] = $2; ru[n_rec] = $3; rh[n_rec] = $4; rp[n_rec] = $5; taken[$2] = 1; next }
    $1 == "A" { if ($2 != "") known[$2] = 1; next }
    $1 != "D" || $3 == "" { next }
    {
      user = $2; host = $3; p = $4
      target = host
      if (user != "") target = user "@" target
      if (p != "") target = target ":" p
      # Already saved: same user, host and port, or the host is a saved alias.
      # No port and port 22 are the same destination.
      saved = ""
      for (i = 1; i <= n_rec && saved == ""; i++)
        if (((rh[i] == host || (rh[i] == "" && ra[i] == host)) && ru[i] == user && port(rp[i]) == port(p)) \
            || (user == "" && ra[i] == host)) saved = ra[i]
      if (saved != "") { done_rows[++n_done] = "✓ \t" saved "\t" target "\t|" user "|" host "|" p "||"; next }
      if (user == "" && (host in known)) next
      base = (user == "" || word(user, generic)) ? host : user
      alias = base; n = 1; checkme = 0
      # A Host elsewhere in the ssh config would shadow the new alias.
      while (word(alias, subs) || (alias in taken) || shadowed(alias)) {
        n++; alias = base "-" n; checkme = 1
      }
      taken[alias] = 1
      new_rows[++n_new] = sprintf("  \t%s\t%s\t%s|%s|%s|%s|%s|%s", alias, target, alias, user, host, p, $5, $6)
    }
    # The newest destination still gets the plain alias; only the display is sorted.
    END {
      for (i = 1; i <= n_new; i++) print new_rows[i] | "sort -f"
      close("sort -f")
      for (i = 1; i <= n_done; i++) print done_rows[i] | "sort -f"
      close("sort -f")
    }
  ' | align_cols "$ALIAS_WIDTH"
}

# The list stays open after each import, like the sx picker, until ESC. fzf
# --no-clear keeps its screen between two lists, so ENTER does not flash the
# shell; the import messages wait in notes until sx is back in the shell.
cmd_import() {
  [[ $# -eq 0 ]] || die "import takes no arguments"
  need_tty
  [[ -f "$SX_HISTFILE" ]] || die "no history file at $SX_HISTFILE"
  local dests="" aliases rows picked line blocks count alias user host port ident jump tags as notes=""
  local LIST_OPTS
  # ctrl-t is rare, so only the ? key list names it.
  list_keys -l " sx import: add hosts from history " -m -s 32 "enter: import selected" +33 "ctrl-t: import with tags" 31 "ctrl-x: delete from history" \
    "$MUTED" "esc: quit" 0 "✓ is already in sx"
  while true; do
    # The other ssh config files do not change while the list is open, so ask
    # ssh again only after the history changed.
    if [[ -z "$dests" ]]; then
      dests="$(history_destinations)"
      aliases="$(printf '%s\n' "$dests" | import_names | ssh_aliases)"
    fi
    rows="$(import_rows "$dests" "$aliases")"
    if [[ -z "$rows" ]]; then
      echo "no ssh destinations in $SX_HISTFILE"
      return 0
    fi
    if ! run_list "$rows" multi_pick --prompt="import> " --no-clear "${LIST_OPTS[@]}"; then
      leave_screen "$notes"
      return 0
    fi
    picked="$LIST_ROWS"
    # A key on a filter that matches nothing picks no row.
    [[ -n "$picked" ]] || continue
    # ctrl-x and ctrl-t ask a question, which needs the shell.
    if [[ -n "$LIST_KEY" ]]; then
      leave_screen "$notes"
      notes=""
    fi
    if [[ "$LIST_KEY" == ctrl-x ]]; then
      confirm "delete $(printf '%s\n' "$picked" | wc -l | tr -d ' ') destination(s) from $SX_HISTFILE?" \
        || { echo "kept the history"; continue; }
      forget_history "$(printf '%s\n' "$picked" | cut -f2 | cut -d'|' -f2-4)" \
        || warn "could not update $SX_HISTFILE"
      dests=""
      continue
    fi
    blocks="" count=0 tags="" as=""
    if [[ "$LIST_KEY" == ctrl-t ]]; then
      if [[ -z "$(tag_defs)" ]]; then
        warn "no tags yet, create one with sx tags"
        continue
      fi
      tags="$(ask "tags (space separated)" "")"
      tags="$(tag_list "$tags")" || continue
      [[ -z "$tags" ]] || as=" with tags ${tags//,/, }"
    fi
    while IFS= read -r line; do
      IFS='|' read -r alias user host port ident jump <<< "${line#*$'\t'}"
      [[ -n "$alias" ]] || continue
      [[ -n "$blocks" ]] && blocks="$blocks"$'\n\n'
      blocks="$blocks$(format_block "$alias" "$user" "$host" "$port" "$ident" "$jump" "$tags")"
      count=$((count + 1))
    done <<< "$picked"
    if [[ "$count" -eq 0 ]]; then
      notes="${notes}already imported"$'\n'
      continue
    fi
    printf '%s\n' "$blocks" | append_blocks
    notes="${notes}imported $count host(s)$as; rename or remove them with ctrl-e or ctrl-x in sx"$'\n'
  done
}
