# shellcheck shell=bash
# Lists dirs locally and over ssh, and the browser of put and get.

# scp reads "a:b" as remote, so a relative local path gets a ./ in front.
local_path() {
  case "$1" in
    /*|./*|../*|~*) printf '%s\n' "$1" ;;
    .|..) printf '%s/\n' "$1" ;;
    *) printf './%s\n' "$1" ;;
  esac
}

# ssh hands the command to the remote login shell, so every path in it is
# single-quoted, with each ' written as '\''.
squote() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }

# scp_direct [-r] -- SRC DEST: the scp of sx put and sx get. Without a
# terminal it adds SCRIPT_SCP_OPTS, so a script never waits on a question.
scp_direct() {
  local flags=()
  [[ "$1" == "-r" ]] && { flags=(-r); shift; }
  has_tty || flags+=("${SCRIPT_SCP_OPTS[@]}")
  scp ${flags[@]+"${flags[@]}"} "$@"
}

# scp globs a remote path, so x[1].log would fetch x1.log. A backslash makes
# each glob character literal.
noglob() { printf '%s' "$1" | sed 's/[][\\*?]/\\&/g'; }

# Runs locally for sx put, and on the server through sh -s, because a zsh login
# shell aborts on a glob without matches. Prints the absolute dir, then one entry per line with a / after
# each dir. -d follows symlinks, so a link to a dir opens like a dir.
# shellcheck disable=SC2016 # expands on the server, not here
LIST_SCRIPT='cd -- "$1" || exit 1
echo "$2"
pwd
for f in * .[!.]* ..?*; do
  [ -e "$f" ] || [ -L "$f" ] || continue
  if [ -d "$f" ]; then printf "%s/\n" "$f"; else printf "%s\n" "$f"; fi
done'

MUX_DIR=""
MUX_ALIAS=""
close_mux() {
  ssh -o "ControlPath=$MUX_DIR/s" -O exit -- "$MUX_ALIAS" 2>/dev/null || true
  rm -rf "$MUX_DIR"
}

# run_list ROWS CMD...: run CMD, an fzf list with --expect, on ROWS. LIST_KEY
# gets the key, empty for ENTER, and LIST_ROWS the picked lines. fzf exits 1
# for a key on a filter that matches nothing, so that is a key without rows and
# not a cancel. It returns 1 on ESC or a failure. It must not run in $(...) or
# in a pipe, because a #NAME switch execs.
run_list() {
  local rows="$1" out status=0
  shift
  LIST_KEY="" LIST_ROWS=""
  out="$(printf '%s\n' "$rows" | "$@")" || status=$?
  switch_from "$out"
  [[ "$status" -le 1 ]] || return 1
  LIST_KEY="${out%%$'\n'*}"
  [[ "$out" != *$'\n'* ]] || LIST_ROWS="${out#*$'\n'}"
}

# list_rows DIR ENTRIES: the "NAME<tab>NAME" rows of a browser. A name is unique
# in its dir, so it is both the LABEL and the DATA of a row. A name with a tab
# would split the row and pick another file, so it stays out.
list_rows() {
  { [[ "$1" == / ]] || echo ../; [[ -z "$2" ]] || printf '%s\n' "$2"; } | awk '!/\t/ { print $0 "\t" $0 }'
}

# Text that a server's rc files print lands before this line and is dropped.
LIST_MARK="--sx-list--"

# The two ways to list a dir for walk: each prints what LIST_SCRIPT prints.
list_local() { sh -c "$LIST_SCRIPT" sh "$1" "$LIST_MARK"; }
# mux holds the ssh options of browse, its only caller.
list_remote() {
  printf '%s\n' "$LIST_SCRIPT" | ssh "${mux[@]}" -- "$MUX_ALIAS" "sh -s -- $(squote "$1") $LIST_MARK"
}

# walk LISTER PREFIX PICKER...: show the dir WALK_DIR in the fzf list PICKER,
# with PREFIX and the dir as prompt; ENTER opens a dir. It returns 0 on the
# action key of the list, in LIST_KEY, and 1 on ESC. WALK_HERE then holds the
# open dir and WALK_PICKS the full paths of the picked entries, never ../.
# The caller starts with WALK_HERE empty and calls again to stay in the dir.
# WALK_NO_START and WALK_LOST replace "cannot list DIR" when set. It runs in a
# condition, where errexit is off, and must not run in $(...), because a #NAME
# switch execs.
walk() {
  local lister="$1" prefix="$2" listing entries sel name
  shift 2
  while :; do
    if ! listing="$("$lister" "$WALK_DIR")"; then
      [[ -n "$WALK_HERE" ]] || die "${WALK_NO_START:-cannot list $WALK_DIR}"
      # A failure on the dir that listed fine before means it is gone, or the
      # connection to it.
      [[ "$WALK_DIR" != "$WALK_HERE" ]] || die "${WALK_LOST:-cannot list $WALK_DIR}"
      warn "cannot open $WALK_DIR"
      WALK_DIR="$WALK_HERE"
      continue
    fi
    [[ "$listing" == *"$LIST_MARK"$'\n'* ]] || die "unexpected listing from ${prefix%:}"
    listing="${listing#*"$LIST_MARK"$'\n'}"
    WALK_HERE="${listing%%$'\n'*}"
    WALK_DIR="$WALK_HERE"
    entries=""
    [[ "$listing" == *$'\n'* ]] && entries="${listing#*$'\n'}"
    run_list "$(list_rows "$WALK_HERE" "$entries")" \
      "$1" --prompt="$prefix$WALK_HERE> " "${@:2}" || return 1
    sel="$(printf '%s\n' "$LIST_ROWS" | cut -f2)"
    if [[ -z "$LIST_KEY" ]]; then
      # ENTER on a file, or with several entries picked, keeps the dir open.
      if [[ "$sel" == */ && "$sel" != *$'\n'* ]]; then WALK_DIR="${WALK_HERE%/}/${sel%/}"; fi
      continue
    fi
    WALK_PICKS=()
    while IFS= read -r name; do
      if [[ -n "$name" && "$name" != ../ ]]; then WALK_PICKS+=("${WALK_HERE%/}/${name%/}"); fi
    done <<< "$sel"
    return 0
  done
}

# pick_local: walk the local dirs from the current one; ctrl-u puts the current
# entry, or every entry selected with left, as absolute paths in LOCAL_PICKS.
# ESC leaves it empty. It must not run in $(...), see walk.
pick_local() {
  local LIST_OPTS
  LOCAL_PICKS=()
  list_keys -l " sx put: pick what to upload " -m -s 32 "enter: open dir" 33 "ctrl-u: upload" "$MUTED" "esc: quit"
  WALK_DIR="$PWD" WALK_HERE="" WALK_NO_START="" WALK_LOST=""
  while walk list_local "" multi_pick "${LIST_OPTS[@]}"; do
    [[ ${#WALK_PICKS[@]} -gt 0 ]] || continue
    LOCAL_PICKS=("${WALK_PICKS[@]}")
    return 0
  done
}

# browse ALIAS [LOCAL...]: walk the remote dirs from home. Without LOCAL, ctrl-d downloads the current entry, or every entry selected with
# left, to the current dir. With LOCAL, ctrl-u uploads them into the open dir.
# One master connection carries every listing and the scp, so the handshake and
# any passphrase prompt happen only once.
browse() {
  local alias="$1" path
  shift
  local uploads=() upload="" src
  for src in "$@"; do uploads+=("$(local_path "$src")"); done
  if [[ $# -eq 1 ]]; then upload="$1"; elif [[ $# -gt 1 ]]; then upload="$# entries"; fi
  MUX_DIR="$(mktemp -d "${TMPDIR:-/tmp}/sx.XXXXXX")"
  MUX_ALIAS="$alias"
  trap close_mux EXIT
  # close_mux ends the master on exit; the 10m only limits a master that a
  # killed sx leaves behind. Browsing is idle time for ssh, so 60s was too short.
  local mux=(-o ControlMaster=auto -o "ControlPath=$MUX_DIR/s" -o ControlPersist=10m)
  # An upload is a step of a command, so its list has no #NAME switches, and it
  # takes one dir, so it has no selection either.
  local picker LIST_OPTS flags=()
  if [[ -n "$upload" ]]; then
    for src in "$@"; do [[ ! -d "$src" ]] || flags=(-r); done
    picker=single_pick
    list_keys -t "upload: $upload" 32 "enter: open dir" 33 "ctrl-u: upload here" "$MUTED" "esc: quit"
  else
    picker=multi_pick
    list_keys -l " sx get: pick what to download " -m -s -t "download to: $PWD" 32 "enter: open dir" 33 "ctrl-d: download" "$MUTED" "esc: quit"
  fi
  WALK_DIR="." WALK_HERE=""
  WALK_NO_START="cannot list the home dir on $alias"
  WALK_LOST="lost the connection to $alias"
  while walk list_remote "$alias:" "$picker" "${LIST_OPTS[@]}"; do
    # Before the picks: ctrl-u uploads into an empty dir too.
    if [[ "$LIST_KEY" == ctrl-u ]]; then
      # scp takes a remote target literally, so it needs no noglob.
      scp "${mux[@]}" ${flags[@]+"${flags[@]}"} -- "${uploads[@]}" "$alias:${WALK_HERE%/}/"
      warn "uploaded $upload to $alias:$WALK_HERE"
      return
    fi
    [[ ${#WALK_PICKS[@]} -gt 0 ]] || continue
    local srcs=()
    for path in "${WALK_PICKS[@]}"; do srcs+=("$alias:$(noglob "$path")"); done
    scp "${mux[@]}" -r -- "${srcs[@]}" ./
    warn "downloaded to $PWD"
    return
  done
}
