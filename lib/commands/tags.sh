# shellcheck shell=bash
# sx tags: add, edit and delete tags, and pick the hosts of a tag.

# tag_rows [TAGS]: "<tab>NAME<tab>N host(s)[, asks ...]<tab>NAME" per tag, for
# the list of sx tags and the tags of ctrl-e, aligned like host_lines. A tag of
# the comma-separated TAGS without a definition gets a row at the end.
tag_rows() {
  local defs
  defs="$(tag_defs)"
  [[ -n "$defs" || -n "${1:-}" ]] || return 0
  { printf '%s\n' "$defs" | sed 's/^/D|/'; record_cols tags | sed 's/^/H|/'; } \
    | awk -F'|' -v extra="${1:-}" '
    $1 == "D" { n++; name[n] = $2; asks[n] = $3; known[$2] = 1; next }
    $1 == "H" { m = split($2, t, ","); for (i = 1; i <= m; i++) c[t[i]]++ }
    END {
      for (i = 1; i <= n; i++) {
        d = (c[name[i]] + 0) " host(s)"
        if (asks[i] == 1) d = d ", asks before connect or upload"
        print "\t" name[i] "\t" d "\t" name[i]
      }
      m = split(extra, t, ",")
      for (i = 1; i <= m; i++) if (!(t[i] in known)) print "\t" t[i] "\tno longer defined\t" t[i]
    }' | align_cols 0
}

# pick_tags TAGS: the list of all tags with the comma-separated TAGS of a host
# selected. It prints the selected tags as a comma list, or TAGS on ESC.
pick_tags() {
  local LIST_OPTS out
  list_keys -l " tags of the host " -m 32 "enter: save" "$MUTED" "esc: keep the tags"
  # Plain accept prints the current row when none is selected, so ENTER prints
  # the selection itself; that way deselecting all tags clears them.
  # shellcheck disable=SC2016 # fzf expands FZF_SELECT_COUNT and {+2}.
  out="$(tag_rows "$1" | PICKED="${1//,/$'\n'}" multi_pick --prompt="tags> " \
         --bind='enter:become(if [ "$FZF_SELECT_COUNT" -gt 0 ]; then printf "%s\n" {+}; fi)' \
         "${LIST_OPTS[@]}")" \
    || { printf '%s\n' "$1"; return 0; }
  printf '%s\n' "$out" | cut -f2 | paste -sd, -
}

# The list stays open after each change, like the sx picker, until ESC.
# Without any tag it asks for a new one straight away.
cmd_tags() {
  [[ $# -eq 0 ]] || die "tags takes no arguments"
  need_tty
  local rows sel
  local LIST_OPTS
  list_keys -l " sx tags: manage tags " -s 34 "enter, ctrl-e: edit" 33 "ctrl-n: new" 33 "ctrl-t: pick hosts" 31 "ctrl-x: delete" "$MUTED" "esc: quit"
  while true; do
    rows="$(tag_rows)"
    if [[ -z "$rows" ]]; then
      echo "no tags yet, enter a name for a new one or leave it empty to quit"
      edit_tag
      [[ -n "$(tag_defs)" ]] || return 0
      continue
    fi
    run_list "$rows" single_pick --prompt="tags> " "${LIST_OPTS[@]}" || return 0
    if [[ "$LIST_KEY" == ctrl-n ]]; then
      edit_tag
      continue
    fi
    sel="$(line_alias "$LIST_ROWS")"
    case "$LIST_KEY" in
      ctrl-t) [[ -z "$sel" ]] || tag_hosts "$sel" ;;
      ctrl-x) [[ -z "$sel" ]] || delete_tag "$sel" ;;
      *) [[ -z "$sel" ]] || edit_tag "$sel" ;;
    esac
  done
}

# edit_tag [OLD]: ask the name and the confirm setting of a new tag, or of
# OLD. A rename reaches every host with the tag in the same write.
edit_tag() {
  local old="${1:-}" name answer confirm_on=0 others
  name="$(ask "tag name" "$old")"
  [[ -n "$name" ]] || return 0
  if ! valid_tag "$name"; then
    warn "a tag has 1 to 10 letters, digits or symbols, without spaces, commas, | or \\, not '$name'"
    return 0
  fi
  if [[ "$name" != "$old" ]] && has_line "$(tag_names)" "$name"; then
    warn "the tag $name already exists"
    return 0
  fi
  # A tag that asks starts with y filled in. An empty answer is the default no.
  answer="$(ask "confirm before connect or upload (y/N)" "$(has_line "$(tag_defs)" "$old|1" && echo y)")"
  case "$answer" in
    ""|n|N|no) confirm_on=0 ;;
    y|Y|yes) confirm_on=1 ;;
    *) warn "answer y or n, not '$answer'"; return 0 ;;
  esac
  others="$(other_tag_defs "$old")"
  save_tags "$others $name|$confirm_on" "$old" "$name"
  echo "saved tag $name"
}

# tag_hosts TAG: the list of all hosts with the hosts that have TAG selected.
# ENTER gives TAG to the selected hosts and takes it off the others, in one
# write. ESC changes nothing.
tag_hosts() {
  local rows picked out changes LIST_OPTS
  rows="$(host_lines)"
  [[ -n "$rows" ]] || { warn "$NO_HOSTS"; return 0; }
  list_keys -l " hosts with tag $1 " -h "$rows" -m 32 "enter: save" "$MUTED" "esc: keep the hosts"
  picked="$(record_cols alias tags | awk -F'|' -v tag="$1" "$AWK_LIB"'{
    m = split($2, t, ",")
    for (i = 1; i <= m; i++) if (same(t[i], tag)) { print $1; next }
  }')"
  # As in pick_tags, ENTER prints the selection itself, so no selection
  # takes the tag off every host.
  # shellcheck disable=SC2016 # fzf expands FZF_SELECT_COUNT and {+}.
  out="$(printf '%s\n' "$rows" | bold_at | PICKED="$picked" multi_pick --prompt="hosts> " \
         --bind='enter:become(if [ "$FZF_SELECT_COUNT" -gt 0 ]; then printf "%s\n" {+}; fi)' \
         "${LIST_OPTS[@]}")" \
    || { echo "kept the hosts of $1"; return 0; }
  # One "ALIAS|TAGS|HAD" line per host whose tags change. HAD is 1 when the
  # block already has a tags line.
  changes="$(printf '%s\n' "$out" | cut -f2 | awk -F'|' -v tag="$1" "$AWK_LIB"'
    NR == FNR { if ($0 != "") sel[$0]; next }
    {
      has = 0; tags = ""; m = split($2, t, ",")
      for (i = 1; i <= m; i++) {
        if (same(t[i], tag)) { has = 1; continue }
        tags = tags ((tags == "") ? "" : ",") t[i]
      }
      want = ($1 in sel)
      if (has == want) next
      if (want) tags = tags ((tags == "") ? "" : ",") tag
      print $1 "|" tags "|" (($2 != "") ? 1 : 0)
    }' - <(record_cols alias tags))"
  [[ -n "$changes" ]] || { echo "kept the hosts of $1"; return 0; }
  set_block_tags "$changes"
  echo "$1 is now on $(printf '%s\n' "$out" | grep -c . || true) host(s)"
}

# delete_tag NAME: delete the tag and take it off every host.
delete_tag() {
  local count others
  count="$(record_cols tags | tr ',' '\n' | grep -cxF -- "$1" || true)"
  confirm "delete tag $1 from $count host(s)?" || { echo "kept $1"; return 0; }
  others="$(other_tag_defs "$1")"
  save_tags "$others" "$1" ""
  echo "deleted tag $1"
}
