# shellcheck shell=bash
# sx put: upload to a host, straight away or through the browser.

# sx put [LOCAL [REMOTE]] picks a host, and without REMOTE browses its dirs.
# sx put [--yes] LOCAL ALIAS:REMOTE uploads straight away when ALIAS is an
# exact alias, so a script or an AI agent needs no list. --yes answers the
# question of a tag that asks first.
cmd_put() {
  local yes=false srcs=() what remote alias=""
  if [[ "${1:-}" == "--yes" ]]; then yes=true; shift; fi
  [[ $# -le 2 ]] || die "usage: sx put [<path> [<dir>]] or sx put [--yes] <path> <alias>:<dir>"
  remote="${2:-}"
  # A colon before any / names the host, as in scp, so a typo in the alias
  # stops here instead of becoming a dir on a host picked from the list.
  if [[ "$remote" == *:* && "${remote%%:*}" != */* ]]; then
    alias="${remote%%:*}" remote="${remote#*:}"
    alias_exists "$alias" || die "no host '$alias' (see sx list)"
  else
    if $yes; then die "--yes needs the form sx put --yes <path> <alias>:<dir>"; fi
    need_tty
  fi
  remote="$(home_relative "$remote")"
  if [[ $# -eq 0 ]]; then
    pick_local
    [[ ${#LOCAL_PICKS[@]} -gt 0 ]] || return 0
    srcs=("${LOCAL_PICKS[@]}")
    what="${srcs[0]}"
    [[ ${#srcs[@]} -eq 1 ]] || what="${#srcs[@]} entries"
  else
    [[ -e "$1" ]] || die "no such file or directory: $1"
    srcs=("$1")
    what="$1"
  fi
  [[ -n "$alias" ]] || alias="$(choose_host "upload $what")"
  [[ -n "$alias" ]] || exit 0
  $yes || confirm_tags "$alias" "Upload $what" || { echo "not uploaded"; exit 0; }
  check_include
  if [[ $# -lt 2 ]]; then
    browse "$alias" "${srcs[@]}"
    return
  fi
  local flags=()
  [[ -d "$1" ]] && flags=(-r)
  # A bare "alias:" is the home dir; "alias:~" is not reliably expanded over SFTP.
  scp_direct ${flags[@]+"${flags[@]}"} -- "$(local_path "$1")" "$alias:$remote"
  warn "uploaded $1 to $alias:${remote:-~}"
}

# home_relative PATH: PATH relative to the remote home, as "alias:PATH" takes
# it. The shell turns ~/x into the local home before sx sees it, and leaves a
# ~ after a colon alone. Both mean the remote home.
home_relative() {
  case "$1" in
    \~|"$HOME") echo ;;
    \~/*) printf '%s\n' "${1:2}" ;;
    "$HOME"/*) printf '%s\n' "${1#"$HOME"/}" ;;
    *) printf '%s\n' "$1" ;;
  esac
}
