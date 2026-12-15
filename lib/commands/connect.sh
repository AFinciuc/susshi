# shellcheck shell=bash
# sx [TEXT]: pick a host and connect, and stamp the last login.

# The picker connects on ENTER. ctrl-e and ctrl-x edit or delete the host and
# reopen the list. The QUERY only pre-fills the filter, so sx never connects
# without a pick.
cmd_connect() {
  [[ $# -le 1 ]] || die "too many arguments (see sx --help)"
  need_tty
  local query="${1:-}" alias="" lines rows sel args first=1 at
  local keys=(32 "enter: connect" 33 "ctrl-n: new" 34 "ctrl-e: edit" 31 "ctrl-x: delete" "$MUTED" "esc: quit") LIST_OPTS
  SAVED_ALIAS=""
  while [[ -z "$alias" ]]; do
    lines="$(host_lines)"
    if [[ -z "$lines" ]]; then
      [[ -n "$first" ]] && die "$NO_HOSTS"
      echo "no hosts left"
      return 0
    fi
    # An edit can change the longest line, and with it when the pane fits.
    list_keys -l " sx: connect to a host " -h "$lines" -s "${keys[@]}"
    args=(--prompt="ssh> " "${LIST_OPTS[@]}")
    [[ -n "$query" ]] && args+=(--query="$query")
    rows="$(numbered_lines "$query")"
    # After an add or edit the list opens on that host, so its pane shows the
    # saved values. fzf can move to a row only once the rows are loaded, hence
    # --sync; the + adds pos to the start binding of host_pane.
    at="$(printf '%s\n' "$rows" | awk -F'\t' -v a="$SAVED_ALIAS" 'a != "" && $NF == a { print NR; exit }')"
    [[ -z "$at" ]] || args+=(--sync --bind="start:+pos($at)")
    SAVED_ALIAS=""
    run_list "$rows" numbered_pick "${args[@]}" || return 0
    first=""
    if [[ "$LIST_KEY" == ctrl-n ]]; then
      add_asked
      continue
    fi
    sel="$(line_alias "$LIST_ROWS")"
    [[ -n "$sel" ]] || continue
    case "$LIST_KEY" in
      ctrl-e) edit_host "$sel" ;;
      ctrl-x) delete_host "$sel" ;;
      *) alias="$sel" ;;
    esac
  done
  # The alias also goes to ghostty +ssh, which takes no --, so it must not
  # look like an option.
  valid_name "$alias" || die "'$alias' is not a valid alias; fix it with ctrl-e in sx"
  confirm_tags "$alias" "Connect" || { echo "not connected"; return 0; }
  check_include
  # Stamped before the session, so closing the terminal mid-session keeps it.
  # A connect without a session puts the earlier login back.
  local before now status=0
  before="$(host_fields "$alias" last)"
  now="$(date '+%Y-%m-%d %H:%M')"
  stamp_login "$alias" "$now" ""
  connect_ssh "$alias" || status=$?
  [[ "$NO_SESSION" == 0 ]] || stamp_login "$alias" "$before" "$now"
  return "$status"
}

# The first Ghostty binary that has +ssh (Ghostty 1.4 or later).
ghostty_bin() {
  local g
  for g in "${GHOSTTY_BIN_DIR:+$GHOSTTY_BIN_DIR/ghostty}" "$(command -v ghostty || true)" \
           "${SX_GHOSTTY_APP:-/Applications/Ghostty.app/Contents/MacOS/ghostty}"; do
    if [[ -n "$g" && -x "$g" ]] && "$g" +ssh --help >/dev/null 2>&1; then
      printf '%s\n' "$g"
      return 0
    fi
  done
  return 1
}

# connect_ssh ALIAS: run an interactive ssh and return its status. NO_SESSION
# becomes 1 when ssh never logged in, after a timeout or "Permission denied".
# ssh runs LocalCommand only after login, so a marker file that is still there
# afterwards means no session. The status cannot tell this apart: 255 also
# follows a session that dropped later.
# Servers often lack the terminfo of newer terminals, which breaks backspace,
# colors and full-screen programs such as vim and htop.
connect_ssh() {
  local ghostty marker status=0 cmd=(ssh)
  if [[ "${TERM:-}" == xterm-ghostty ]] && ghostty="$(ghostty_bin)"; then
    # Installs Ghostty's terminfo once per host and caches that, or falls back
    # to xterm-256color when the server has no tic. It passes the -o to ssh.
    cmd=("$ghostty" +ssh)
  else
    case "${TERM:-}" in
      ""|dumb|vt100|linux|xterm|xterm-256color|screen|screen-256color|tmux|tmux-256color) ;;
      *) export TERM=xterm-256color ;;
    esac
  fi
  marker="$(mktemp "${TMPDIR:-/tmp}/sx_login.XXXXXX")"
  "${cmd[@]}" -o PermitLocalCommand=yes -o "LocalCommand=rm -f '$marker'" -- "$1" || status=$?
  NO_SESSION=0
  [[ ! -e "$marker" ]] || NO_SESSION=1
  rm -f "$marker"
  return "$status"
}
