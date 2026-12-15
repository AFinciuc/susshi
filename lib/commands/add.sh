# shellcheck shell=bash
# sx add: save a new host, from arguments or by asking each field.

# ask_new LABEL DEFAULT CHECK...: ask_valid for a field of a new host, where an
# empty answer cancels the add.
ask_new() { ask_valid "$1" "$2" "" required "${@:3}"; }

# required CHECK... VALUE: CHECK, but an empty VALUE fails without a message.
required() { [[ -n "${!#}" ]] && "$@"; }

# sx add without arguments.
add_asked() {
  local alias user host port tags="" defs
  defs="$(tag_defs)"
  # The tag list needs a terminal. Stop before the questions: a die inside
  # pick_tags would end only its subshell and save the host without tags.
  [[ -z "$defs" ]] || need_tty
  { alias="$(ask_new alias "" check_alias)" \
      && user="$(ask_new user "" check_target_user)" \
      && host="$(ask_new "ip or host name" "" check_target "")" \
      && port="$(ask_new port 22 check_target "" placeholder)"; } \
    || { echo "not added"; return 0; }
  # Without any tag there is nothing to choose, so sx does not ask.
  [[ -z "$defs" ]] || tags="$(pick_tags "")"
  save_new_host "$alias" "$user" "$host" "$port" "$tags"
}

# save_new_host ALIAS USER HOST PORT TAGS: append the block of a checked host.
save_new_host() {
  format_block "$1" "$2" "$3" "$4" "" "" "$5" | append_blocks
  echo "added $1"
  # shellcheck disable=SC2034 # cmd_connect reads it.
  SAVED_ALIAS="$1"
  check_include
}

cmd_add() {
  [[ $# -gt 0 ]] || { add_asked; return; }
  local alias="" dest="" port=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -p) [[ $# -ge 2 ]] || die "-p needs a port"; port="$2"; shift ;;
      -p*) port="${1#-p}" ;;
      -*) die "add: unknown option $1" ;;
      *) if [[ -z "$alias" ]]; then alias="$1"
         elif [[ -z "$dest" ]]; then dest="$1"
         else die "add: too many arguments"; fi ;;
    esac
    shift
  done
  [[ -n "$dest" ]] || die "usage: sx add <alias> [<user>@]<host> [-p <port>]"
  local user="" host="$dest"
  if [[ "$dest" == *@* ]]; then user="${dest%@*}"; host="${dest##*@}"; fi
  check_alias "$alias"
  check_target "$user" "$host" "$port"
  save_new_host "$alias" "$user" "$host" "$port" ""
}
