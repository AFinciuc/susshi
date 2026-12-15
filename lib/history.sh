# shellcheck shell=bash
# The ssh and scp calls in the zsh history, for import.

# Every ssh call in the history, as line|user|host|port|identity|jump. Lines
# that are not an ssh call are dropped. zsh stores some bytes metafied, which
# is not valid UTF-8, and macOS awk dies on that outside the C locale.
history_calls() {
  LC_ALL=C awk -v name_re="$NAME_RE" '
    # Takes an argument; attached ("-p22") or separate ("-p 22").
    function optarg(tok, flag) {
      if (tok == flag) { i += 2; return t[i - 1] }
      i++; return substr(tok, 3)
    }
    # Like ssh itself, the first value of an option wins.
    function first(cur, tok, flag,   v) { v = optarg(tok, flag); return cur == "" ? v : cur }
    {
      line = $0
      # A multi-line entry ends its lines with a backslash; skip all of them.
      if (cont) { cont = (line ~ /\\$/); next }
      if (line ~ /\\$/) { cont = 1; next }
      sub(/^: [0-9]+:[0-9]+;/, "", line)
      sub(/^[ \t]+/, "", line)
      n = split(line, t, /[ \t]+/)
      i = 1
      if (t[i] == "sudo") i++
      if (t[i] != "ssh") next
      i++
      user = host = port = ident = jump = ""
      # OpenSSH also takes options after the destination: ssh host -p 2222.
      # The first word that is not an option is the destination, the next
      # one starts the remote command.
      while (i <= n) {
        tok = t[i]
        if (tok ~ /^-p/) port = first(port, tok, "-p")
        else if (tok ~ /^-l/) user = first(user, tok, "-l")
        else if (tok ~ /^-i/) ident = first(ident, tok, "-i")
        else if (tok ~ /^-J/) jump = first(jump, tok, "-J")
        else if (tok ~ /^-[bcDEeFLmOoQRSWw]$/) i += 2
        else if (tok ~ /^-/) i++
        else if (host == "") { host = tok; i++ }
        else break
      }
      if (host == "") next
      gsub(/["\047]/, "", host)
      if (host ~ /^ssh:\/\//) {
        host = substr(host, 7); sub(/\/.*/, "", host)
        if (host ~ /:[0-9]+$/) { port = host; sub(/.*:/, "", port); sub(/:[0-9]+$/, "", host) }
      }
      if (host ~ /@/) { user = host; sub(/@[^@]*$/, "", user); sub(/.*@/, "", host) }
      sub(/:$/, "", host)
      if (host !~ name_re) next
      if (user != "" && user !~ name_re) next
      if (port !~ /^[0-9]*$/ || (port != "" && (port + 0 < 1 || port + 0 > 65535))) next
      # These end up verbatim in the config, so anything odd is dropped.
      gsub(/"/, "", ident); if (ident ~ /[^A-Za-z0-9._\/~-]/) ident = ""
      gsub(/"/, "", jump);  if (jump ~ /[^A-Za-z0-9._@:-]/) jump = ""
      print NR "|" user "|" host "|" port "|" ident "|" jump
    }
  ' "${1:-$SX_HISTFILE}"
}

# Destinations in the history, newest first, one user|host|port|identity|jump
# per user+host+port.
history_destinations() {
  [[ -f "$SX_HISTFILE" ]] || die "no history file at $SX_HISTFILE"
  history_calls | awk -F'|' '
    { rec[$2 "|" $3 "|" $4] = $0 }
    END { for (k in rec) print rec[k] }
  ' | sort -t'|' -k1,1nr | cut -d'|' -f2-
}

# forget_history KEYS: drop every history line with an ssh call to one of the
# user|host|port KEYS, one per line. The old file stays in .bak. The line
# numbers and the new file both come from that .bak, so a zsh that rewrites
# the history meanwhile cannot shift them. The caller runs this behind ||,
# which turns off set -e here, so every step checks its own failure.
forget_history() {
  local bak="$SX_HISTFILE.bak" lines tmp
  cp -p "$SX_HISTFILE" "$bak" || return 1
  lines="$(history_calls "$bak" | awk -F'|' 'NR == FNR { k[$0]; next } ($2 "|" $3 "|" $4) in k { print $1 }' \
           <(printf '%s\n' "$1") -)" || return 1
  if [[ -z "$lines" ]]; then
    echo "found nothing to delete in $SX_HISTFILE"
    return 0
  fi
  # mv would replace a symlink with a file, so a link gets the new content
  # written through it, and only once that content is complete.
  if [[ -L "$SX_HISTFILE" ]]; then
    tmp="$(mktemp "${TMPDIR:-/tmp}/sx_history.XXXXXX")" || return 1
  else
    tmp="$(mktemp "$(dirname "$SX_HISTFILE")/.sx_history.XXXXXX")" || return 1
    # Only for the mode; awk overwrites the content.
    cp -p "$SX_HISTFILE" "$tmp" || { rm -f "$tmp"; return 1; }
  fi
  awk 'NR == FNR { d[$0]; next } !(FNR in d)' <(printf '%s\n' "$lines") "$bak" > "$tmp" \
    || { rm -f "$tmp"; return 1; }
  if [[ -L "$SX_HISTFILE" ]]; then
    cat "$tmp" > "$SX_HISTFILE" || return 1
    rm -f "$tmp"
  else
    mv -f "$tmp" "$SX_HISTFILE" || { rm -f "$tmp"; return 1; }
  fi
  echo "deleted $(printf '%s\n' "$lines" | wc -l | tr -d ' ') line(s) from $SX_HISTFILE, the old file is in $bak"
}
