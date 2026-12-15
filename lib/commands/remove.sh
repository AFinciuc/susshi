# shellcheck shell=bash
# sx remove: select hosts and delete them.

# The counterpart of import: select hosts, and ENTER or ctrl-x, the delete key
# of the other lists, deletes them after one y/N. The list stays open until ESC
# or until no host is left.
cmd_remove() {
  [[ $# -eq 0 ]] || die "remove takes no arguments"
  need_tty
  local rows alias names first=1
  local keys=(31 "enter, ctrl-x: delete selected" "$MUTED" "esc: quit") LIST_OPTS
  while true; do
    # host_lines puts the full alias in the DATA field.
    rows="$(host_lines)"
    if [[ -z "$rows" ]]; then
      [[ -n "$first" ]] && die "$NO_HOSTS"
      echo "no hosts left"
      return 0
    fi
    first=""
    list_keys -l " sx remove: delete hosts " -h "$rows" -m -s "${keys[@]}"
    run_list "$(printf '%s\n' "$rows" | bold_at)" multi_pick --prompt="remove> " "${LIST_OPTS[@]}" || return 0
    names=""
    while IFS= read -r alias; do
      [[ -n "$alias" ]] || continue
      if simple_host "$alias" delete; then names="$names${names:+ }$alias"; fi
    done <<< "$(printf '%s\n' "$LIST_ROWS" | cut -f2)"
    [[ -n "$names" ]] || continue
    confirm "delete $names?" || { echo "kept the hosts"; continue; }
    # One save for all hosts, so the .bak of this round has every one of them.
    delete_blocks "$names"
    echo "deleted $(wc -w <<< "$names" | tr -d ' ') host(s), the file before this delete is in $SX_CONFIG.bak"
  done
}
