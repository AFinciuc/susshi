# shellcheck shell=bash
# Edit or delete one host: ctrl-e and ctrl-x in the host picker, and sx remove.

# simple_host ALIAS VERB: true when ALIAS's block has one Host pattern, so sx
# can VERB it (see RECORD_FIELDS); otherwise warn that it needs a hand edit.
simple_host() {
  [[ "$(host_fields "$1" single)" == 1 ]] && return 0
  warn "$1 has several Host patterns; $2 it by hand in $SX_CONFIG"
  return 1
}

edit_host() {
  simple_host "$1" edit || return 0
  local a u h p tags last failed na nu nh np nt
  IFS='|' read -r a u h p tags last failed <<< "$(host_card "$1")"
  { na="$(ask_valid alias "$a" "$a" check_rename "$a")" \
      && nu="$(ask_valid user "$u" "$u" check_target_user)" \
      && nh="$(ask_valid host "$h" "$h" check_target "")" \
      && np="$(ask_valid port "$p" "$p" check_target "" placeholder)"; } \
    || { echo "not saved"; return 0; }
  nt="$tags"
  # Without any tag there is nothing to choose, so sx does not ask.
  if [[ -n "$tags" || -n "$(tag_defs)" ]]; then
    nt="$(pick_tags "$tags")"
  fi
  rewrite_block "$a" "$na" "$nu" "$nh" "$np" "$nt" "$last" "$failed"
  echo "saved $na"
  # shellcheck disable=SC2034 # cmd_connect reads it.
  SAVED_ALIAS="$na"
}

# check_rename OLD ALIAS: check_alias with the answer last, for ask_valid.
check_rename() { check_alias "$2" "$1"; }

delete_host() {
  simple_host "$1" delete || return 0
  if confirm "delete $1?"; then
    delete_blocks "$1"
    echo "deleted $1"
  else
    echo "kept $1"
  fi
}
