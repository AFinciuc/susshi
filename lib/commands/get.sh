# shellcheck shell=bash
# sx get: download from a host, straight away or through the browser.

# sx get [TEXT] picks a host and browses its dirs; TEXT only pre-fills the
# picker. sx get [-r] ALIAS REMOTE [LOCAL] downloads straight away. There ALIAS
# is a filter, so a unique part of it is enough.
cmd_get() {
  local flags=()
  if [[ "${1:-}" == "-r" ]]; then flags=(-r); shift; fi
  [[ $# -le 3 ]] || die "usage: sx get [<query>] or sx get [-r] <alias> <path> [<dir>]"
  [[ $# -ge 2 || ${#flags[@]} -eq 0 ]] || die "-r needs an <alias> and a <path>; the browser downloads dirs whole"
  local dest alias=""
  if [[ $# -le 1 ]]; then
    need_tty
    local PICK_LABEL=" sx get: pick a host "
    alias="$(choose_host "download" "${1:-}")"
    switch_from "$alias"
    [[ -n "$alias" ]] || exit 0
    check_include
    browse "$alias"
    return
  fi
  # An exact alias never opens the picker, so a direct download stays scriptable.
  if alias_exists "$1"; then
    alias="$1"
  else
    has_tty || die "no host '$1' (see sx list)"
    alias="$(choose_host "download $2" "$1" --select-1 --exit-0)"
  fi
  [[ -n "$alias" ]] || exit 0
  check_include
  dest="$(local_path "${3:-.}")"
  scp_direct ${flags[@]+"${flags[@]}"} -- "$alias:$2" "$dest"
  warn "downloaded $alias:$2 to $dest"
}
