# shellcheck shell=bash
# The fzf lists: rows, the ? pane, the host pane and the host picker.

# fzf centers a header label, so the title of a list would move with its length
# and with the width left of the ? pane. The position keeps it at the left.
# Without a terminal fzf would hang, so refuse; need_tty in the command gives
# the message. --filter reads no keys, so it runs anyway.
fzf() {
  case " $* " in *" --filter="*) ;; *) need_tty ;; esac
  command fzf "$FZF_COLORS" --header-label-pos=3 "$@"
}

# align_cols MAX: read "PREFIX<tab>ALIAS<tab>TARGET[<tab>DATA]" and pad
# every alias to the longest one, but to at most MAX characters, so the
# targets line up three spaces after the alias column. An alias longer than
# MAX is cut to MAX with "..." at the end. MAX 0 means no limit.
align_cols() {
  awk -F'\t' -v max="$1" '
    {
      n++; p[n] = $1; a[n] = $2; t[n] = $3; d[n] = (NF >= 4) ? "\t" $4 : ""
      if (length($2) > w) w = length($2)
    }
    END {
      if (max > 0 && w > max) w = max
      for (i = 1; i <= n; i++) {
        if (length(a[i]) > w) a[i] = substr(a[i], 1, w - 3) "..."
        printf "%s%-" w "s   %s%s\n", p[i], a[i], t[i], d[i]
      }
    }'
}

# host_lines [MAX]: "alias   user@host:port<tab>alias", the line the picker
# and list show, with the full alias after the tab. fzf shows only the part
# before the tab. MAX is as in align_cols, ALIAS_WIDTH by default.
host_lines() {
  host_targets | awk -F'|' '{ print "\t" $1 "\t" $2 "\t" $1 }' | align_cols "${1:-$ALIAS_WIDTH}"
}

# bold_at: the host_lines on stdin with the @ of user@host in bold, so the user
# stands apart from the host. An alias cannot hold an @, so the first one is it.
# Only for an fzf list with --ansi: the escapes would break the widths and
# filters that read host_lines.
bold_at() { sed $'s/@/\033[1m@\033[22m/'; }

# numbered_lines [QUERY]: the host_lines that match QUERY, best match first,
# as "alias   user@host:port<tab>N<tab>alias" with N counting from 1. The
# picker shows N before the line and reloads these on every change of the
# filter, so N counts only the hosts in view.
numbered_lines() {
  local lines
  lines="$(host_lines)"
  if [[ -n "${1:-}" ]]; then
    lines="$(printf '%s\n' "$lines" | fzf --filter="$1" --delimiter=$'\t' --nth=1)" || true
  fi
  [[ -n "$lines" ]] || return 0
  printf '%s\n' "$lines" | awk -F'\t' -v muted="$MUTED" '
    { l[NR] = $0 }
    END {
      w = length(NR "")
      for (i = 1; i <= NR; i++) {
        split(l[i], f, "\t")
        printf "%s\t\033[" muted "m%" w "d\033[0m\t%s\n", f[1], i, f[2]
      }
    }' | bold_at
}

# The three pickers take rows on stdin and fzf options, usually ending in the
# LIST_OPTS of list_keys, and print what fzf prints.

# numbered_pick FZF_OPTION...: the host list of numbered_lines. It shows N in
# gray before each line, keeps the order of numbered_lines and matches only the
# line, so typing a digit never matches N. The tab after N shows as one space.
numbered_pick() {
  fzf --reverse --delimiter=$'\t' --with-nth=$'{2}\t{1}' --nth=2 --no-sort --ansi --tabstop=1 \
    --bind="change:reload-sync:$(printf '%q' "$0") --rows {q}" "$JUMP" "$@"
}

# single_pick FZF_OPTION...: a list of "LABEL<tab>DATA" rows that shows LABEL.
single_pick() { fzf --reverse --delimiter=$'\t' --with-nth=1 "$JUMP" "$@"; }

# The alias of a host_lines or numbered_lines line.
line_alias() {
  printf '%s\n' "${1##*$'\t'}"
}

# key_text COLOR TEXT: TEXT in the ANSI color COLOR. A TEXT such as
# "ctrl-d: download" shows the key in bold and drops the ": ". The esc key
# keeps the normal text color, whatever COLOR says.
key_text() {
  local color="$1" text="$2"
  [[ "$text" != "esc: "* ]] || color=0
  # 22 ends the bold, and also the faint of MUTED, so the color follows.
  [[ "$text" != *": "* ]] || text=$'\033[1m'"${text%%: *}"$'\033[22;'"${color}m ${text#*: }"
  printf '\033[%sm%s\033[0m' "$color" "$text"
}

# legend COLOR TEXT [COLOR TEXT]...: the key line above a list, with each key_text
# between bars. fzf renders colors in --header even without --ansi.
legend() {
  local out="" sep=""
  while [[ $# -ge 2 ]]; do
    out="$out$sep$(key_text "$1" "$2")"
    sep="  │  "
    shift 2
  done
  printf '%s' "$out"
}

# key_list QUESTION_KEY COLOR TEXT [COLOR TEXT]...: set KEY_CMD to the command
# that prints the keys of a list one per line after a dash, then the keys every
# list has and last QUESTION_KEY, the text for ?. KEY_WIDTH becomes the width
# of the longest line, so every key fits on one line and the list gives up the
# room. Only a terminal too narrow for that wraps lines, and the dash still
# marks where each key starts. key_text styles each key, so "#tags: manage tags"
# does not read as a key with a colon at the end. A TEXT that ends in ":" is a heading for the keys
# after it: it gets no dash, an empty line above it, and the keys every list
# has go before it, so the heading and its keys stay last. The ESC bytes sit
# inside single quotes, so any shell fzf runs the command with prints them as
# is. The caller declares KEY_CMD and KEY_WIDTH local, since bash 3.2 has no
# namerefs.
key_list() {
  local question="$1" text plain dash common=() args=()
  shift
  KEY_CMD="printf '%s\\n'" KEY_WIDTH=0
  common=("$MUTED" "shift-up: half a page up" "$MUTED" "shift-down: half a page down" "$MUTED" "$question")
  while [[ $# -ge 2 ]]; do
    if [[ "$2" == *: && ${#common[@]} -gt 0 ]]; then
      args+=("${common[@]}")
      common=()
    fi
    args+=("$1" "$2")
    shift 2
  done
  # Bash 3.2 calls an empty array unbound under set -u, hence the +.
  set -- "${args[@]}" ${common[@]+"${common[@]}"}
  while [[ $# -ge 2 ]]; do
    text="$2" plain="$2" dash="- "
    if [[ "$text" == *: ]]; then
      dash=""
      KEY_CMD="$KEY_CMD ''"
    elif [[ "$text" == *": "* ]]; then
      plain="${text%%: *} ${text#*: }"
    fi
    KEY_CMD="$KEY_CMD '$dash$(key_text "$1" "$text")'"
    [[ ${#plain} -le $KEY_WIDTH ]] || KEY_WIDTH=${#plain}
    shift 2
  done
  # fzf draws its border and padding outside this width; 2 is for the dash.
  KEY_WIDTH=$((KEY_WIDTH + 2))
}

# help_pane COLOR TEXT [COLOR TEXT]...: set HELP_PANE to the fzf options of
# the pane that ? toggles, with the key_list of these keys. Aliases, hosts and
# paths never contain a ?, so the filter does not need it. The caller declares
# HELP_PANE local.
help_pane() {
  local KEY_CMD KEY_WIDTH
  key_list "?: hide this list" "$@"
  HELP_PANE=(--bind='?:toggle-preview' --preview-window="hidden,wrap,$KEY_WIDTH" --preview="$KEY_CMD" --preview-label=" shortcuts ")
}

# list_keys [-l LABEL] [-h LINES] [-m] [-s] [-t TOP] COLOR TEXT [COLOR TEXT]...:
# set LIST_OPTS to the fzf options that follow from the keys of one list: the
# legend in the header, the ? pane and --expect, which gets every ctrl- key
# named before a ": ". A COLOR that starts with + keeps its key out of the
# legend. -l puts LABEL on the header border, -h makes the pane the host_pane
# of LINES, -m adds the selection keys of multi_pick, -s adds the #NAME
# switches, and -t puts the line TOP above the legend. The caller declares
# LIST_OPTS local and passes it last to one of the pickers.
list_keys() {
  local lines="" switch="" top="" opt OPTIND=1 name names expect="" header HELP_PANE
  local in_legend=() pane=() border=(--header-border=line)
  while getopts l:h:mst: opt; do
    case "$opt" in
      l) border+=(--header-label="$OPTARG") ;;
      h) lines="$OPTARG" ;;
      m) in_legend=("${SELECT_KEYS[@]}") pane=("${SELECT_PANE_KEYS[@]}") ;;
      s) switch=1 ;;
      t) top="$OPTARG"$'\n' ;;
      *) return 1 ;;
    esac
  done
  shift $((OPTIND - 1))
  while [[ $# -ge 2 ]]; do
    pane+=("${1#+}" "$2")
    [[ "$1" == +* ]] || in_legend+=("$1" "$2")
    names="${2%%: *}"
    for name in ${names//,/ }; do
      [[ "$name" != ctrl-* ]] || expect="$expect${expect:+,}$name"
    done
    shift 2
  done
  [[ -z "$switch" ]] || pane+=("${SWITCH_PANE_KEYS[@]}")
  if [[ -n "$lines" ]]; then host_pane "$lines" "${pane[@]}"; else help_pane "${pane[@]}"; fi
  header="$top$(legend "$MUTED" "?: All shortcuts" ${in_legend[@]+"${in_legend[@]}"})"
  LIST_OPTS=("${border[@]}" "${HELP_PANE[@]}" --header="$header")
  [[ -z "$switch" ]] || LIST_OPTS+=("$SWITCH_BIND" "$SUGGEST_BIND" "$COMPLETE_BIND")
  # The tests read the header up to the end of a call, so --expect goes first.
  [[ -z "$expect" ]] || LIST_OPTS=("--expect=$expect" "${LIST_OPTS[@]}")
}

# host_pane LINES COLOR TEXT [COLOR TEXT]...: like help_pane, for a list of the
# host_lines LINES. The pane shows host_info of the current host, and ? swaps
# it for the key list and back. The preview label tells the preview command
# and the ? binding which of the two shows. fzf skips a preview that names the
# current line when the filter matches nothing, which would also blank the key
# list; the {q} makes it run then too. On start and on a resize the host
# pane hides when the list would not fit next to it; the key list always
# shows, since you asked for it.
host_pane() {
  local lines="$1" KEY_CMD KEY_WIDTH list_width count mark min show keys_on
  shift
  key_list "?: back to the host" "$@"
  list_width="$(printf '%s\n' "$lines" | awk -F'\t' '{ if (length($1) > w) w = length($1) } END { print w + 0 }')"
  # The circle of multi_pick or the number of numbered_lines and its space,
  # 2 for fzf's pointer, 5 for the border, padding and gap of the pane.
  count="$(printf '%s\n' "$lines" | grep -c .)"
  mark=$((${#count} + 1))
  [[ "$mark" -ge 2 ]] || mark=2
  min=$((list_width + mark + 2 + INFO_WIDTH + 5))
  # Shell text for fzf: hide-preview or show-preview, by the current width.
  show="\$([ \"\$FZF_COLUMNS\" -lt $min ] && echo hide || echo show)-preview"
  keys_on="[ \"\$FZF_PREVIEW_LABEL\" = ' shortcuts ' ]"
  # fzf draws the label of a preview that was hidden only when the label
  # changes after show-preview.
  HELP_PANE=(--preview-label=" host " --preview-window="right,$INFO_WIDTH,wrap"
    --preview=": {q}; if $keys_on; then $KEY_CMD; else h={-1}; [ -z \"\$h\" ] || $(printf '%q' "$0") --info \"\$h\"; fi"
    --bind="start:transform:echo $show"
    --bind="resize:transform:$keys_on || echo $show"
    --bind="?:transform:if $keys_on; then echo \"change-preview-label( host )+change-preview-window(right,$INFO_WIDTH,wrap)+refresh-preview+$show\"; else echo 'change-preview-window(right,$KEY_WIDTH,wrap)+show-preview+change-preview-label( shortcuts )+refresh-preview'; fi")
}

# show_time TIME: "2026-12-31 18:34", as stored, as "18:34 31-12-'26, 2d ago".
show_time() {
  local d="${1% *}" ago
  ago="$(ago "$1")"
  printf "%s %s-%s-'%s%s\n" "${1#* }" "${d:8:2}" "${d:5:2}" "${d:2:2}" "${ago:+, $ago}"
}

# ago TIME: how long ago TIME, as stored, was: "just now", "7m ago", "2h ago",
# "14d ago" or "3y ago". Empty when date cannot read TIME. BSD date takes -j
# -f, GNU date takes -d.
ago() {
  local stamp d
  stamp="$(date -j -f '%Y-%m-%d %H:%M' "$1" +%s 2>/dev/null || date -d "$1" +%s 2>/dev/null)" || return 0
  d=$(( $(date +%s) - stamp ))
  if ((d < 60)); then echo "just now"
  elif ((d < 3600)); then echo "$((d / 60))m ago"
  elif ((d < 86400)); then echo "$((d / 3600))h ago"
  elif ((d < 31536000)); then echo "$((d / 86400))d ago"
  else echo "$((d / 31536000))y ago"; fi
}

# known_host RESOLVED: true when one of the known_hosts files in RESOLVED, the
# ssh -G output of a host, holds a key for that host, so ssh will not ask to
# accept a new key. ssh -G resolves the HostName, Port, HostKeyAlias and
# UserKnownHostsFile as a connect would.
known_host() {
  local key value name="" port=22 key_alias="" files="" f
  while read -r key value; do
    case "$key" in
      hostname) name="$value" ;;
      port) port="$value" ;;
      hostkeyalias) key_alias="$value" ;;
      userknownhostsfile) files="$value" ;;
    esac
  done <<< "$1"
  name="${key_alias:-$name}"
  [[ -n "$name" ]] || return 1
  # known_hosts writes a host on another port as [host]:port.
  [[ "$port" == 22 ]] || name="[$name]:$port"
  # ssh -G expands the ~ in each path; ssh-keygen -F also finds hashed names.
  for f in $files; do
    [[ -f "$f" ]] && ssh-keygen -F "$name" -f "$f" >/dev/null 2>&1 && return 0
  done
  return 1
}

# host_info ALIAS: the host pane of the lists. First the facts sx keeps, one
# per line after a dash like the key list, then what ssh makes of the host,
# then its Host block. It reads only local files, so it never waits for the
# server.
host_info() {
  local a u h p tags last failed resolved more="" key value asking t list shown="" path="$SX_CONFIG"
  IFS='|' read -r a u h p tags last failed <<< "$(host_card "$1")"
  [[ -n "$a" ]] || return 0
  resolved="$(ssh -G -F "$(ssh_config_or_null)" -- "$a" </dev/null 2>/dev/null)" || resolved=""
  # The Host block below shows the alias, user, host and port. Includes and
  # Host * blocks elsewhere can fill in or change them, so a value a connect
  # gets that the block does not say goes under "resolved by ssh".
  while read -r key value; do
    case "$key" in
      user) [[ "$value" == "$u" ]] || more="$more- "$'\033['"$MUTED"'m'"user"$'\033[0m'" $value"$'\n' ;;
      hostname) [[ "$value" == "${h:-$a}" ]] || more="$more- "$'\033['"$MUTED"'m'"hostname"$'\033[0m'" $value"$'\n' ;;
      port) [[ "$value" == "${p:-22}" ]] || more="$more- "$'\033['"$MUTED"'m'"port"$'\033[0m'" $value"$'\n' ;;
    esac
  done <<< "$resolved"
  if [[ -z "$tags" ]]; then
    info_line "$MUTED" "tags: none"
  else
    # A tag that asks before a connect or upload shows in red.
    asking="$(asking_tags "$tags")"
    IFS=',' read -r -a list <<< "$tags"
    for t in "${list[@]}"; do
      if is_word_in "$t" "$asking"; then t=$'\033[31m'"$t"$'\033[0m'; fi
      shown="$shown${shown:+, }$t"
    done
    info_line 0 "tags: $shown"
  fi
  [[ -z "$failed" ]] || info_line 31 "last failed: $(show_time "$failed")"
  if [[ -n "$last" ]]; then info_line 32 "last login: $(show_time "$last")"
  else info_line "$MUTED" "last login: never through sx"; fi
  if known_host "$resolved"; then info_line 32 "host key: accepted"
  else info_line 33 "host key: new, ssh asks to accept it"; fi

  if [[ "$path" == "$HOME"/* ]]; then path="~${path#"$HOME"}"; fi
  printf '\n\033[1m%s\033[0m\n' "Host block in $path"
  # The sx marks are left out: the facts above already show them. The lines
  # are what the user reads here, so they keep the normal text color.
  block_lines "$a"

  more="$more$(resolved_lines "$resolved")"
  [[ -z "$more" ]] || printf '\n\033[1m%s\033[0m\n%s\n' "resolved by ssh" "${more%$'\n'}"
}

# resolved_lines RESOLVED: the settings of RESOLVED, the ssh -G output of a
# host, that say how ssh connects, as "- key value". host_info adds the user,
# host and port itself. Without an IdentityFile in a config, ssh -G lists
# its default keys, which say nothing about the host, so those stay out.
resolved_lines() {
  local key value keys defaults
  keys="$(awk '$1 == "identityfile"' <<< "$1")"
  defaults="$(ssh -G -F /dev/null -- sx-defaults </dev/null 2>/dev/null | awk '$1 == "identityfile"')" || defaults=""
  while read -r key value; do
    case "$key" in
      proxyjump|proxycommand|forwardagent|localforward|remoteforward|dynamicforward) ;;
      identityfile) [[ "$keys" != "$defaults" ]] || continue ;;
      *) continue ;;
    esac
    [[ "$value" != none ]] || continue
    [[ "$key $value" != "forwardagent no" ]] || continue
    if [[ "$value" == "$HOME"/* ]]; then value="~${value#"$HOME"}"; fi
    printf -- "- \033[${MUTED}m%s\033[0m %s\n" "$key" "$value"
  done <<< "$1"
}

# info_line COLOR TEXT: one line of host_info.
info_line() { printf -- '- \033[%sm%s\033[0m\n' "$1" "$2"; }

# choose_host PROMPT [QUERY [FZF_ARG...]]: print the chosen alias, or nothing
# on cancel. QUERY pre-fills the filter; the extra args reach fzf as they are.
# It runs in $(...), so a die here fails the caller's assignment and set -e
# stops sx; the caller exits 0 on an empty answer.
choose_host() {
  local lines sel status=0 HELP_PANE LIST_OPTS
  local keys=(32 "enter: pick" "$MUTED" "esc: quit") list=()
  lines="$(host_lines)"
  [[ -n "$lines" ]] || die "$NO_HOSTS"
  # A caller that sets PICK_LABEL opens a list of its own rather than a step of
  # a command, so it looks and switches like the other lists. The caller runs
  # switch_from, since an exec in here would only replace the subshell.
  if [[ -n "${PICK_LABEL:-}" ]]; then
    list_keys -l "$PICK_LABEL" -h "$lines" -s "${keys[@]}"
    list=("${LIST_OPTS[@]}")
  else
    host_pane "$lines" "${keys[@]}"
    list=("${HELP_PANE[@]}")
  fi
  local args=(--prompt="$1> " "${list[@]}")
  [[ -n "${2:-}" ]] && args+=(--query="$2")
  args+=("${@:3}")
  sel="$(numbered_lines "${2:-}" | numbered_pick "${args[@]}")" || status=$?
  # Before the status check: a #NAME matches no host, so fzf exits 1.
  if [[ "$sel" == "$SWITCH_MARK#"* ]]; then printf '%s\n' "$sel"; return 0; fi
  [[ "$status" -eq 1 && -n "${2:-}" ]] && die "no host matches '$2'"
  [[ "$status" -eq 0 ]] || return 0
  line_alias "$sel"
}

# switch_from OUT: when OUT, what fzf printed, holds the SWITCH_MARK line of a
# #NAME, run sx NAME in place of this sx. exec skips the EXIT trap, so the
# master connection of the browser closes here.
switch_from() {
  local name
  name="$(printf '%s\n' "$1" | sed -n "s/^$SWITCH_MARK#\([a-z]*\)$/\1/p" | head -1)"
  [[ -n "$name" ]] || return 0
  if [[ -n "$MUX_DIR" ]]; then close_mux; trap - EXIT; fi
  [[ "$name" != sx ]] || exec "$0"
  exec "$0" "$name"
}

# multi_pick FZF_OPTION...: the list where left and right, or a click, select
# rows, for import, remove, the get browser and the tags of ctrl-e. Rows
# "LABEL<tab>DATA" come on stdin; it prints what fzf prints. The rows whose DATA
# is a line of PICKED start selected. It runs in $(...), so its EXIT trap
# removes the rows file and the query file.
multi_pick() {
  local rows_file query_file marks redraw start picked="${PICKED:-}" arg args=() caller_start=""
  rows_file="$(mktemp "${TMPDIR:-/tmp}/sx_rows.XXXXXX")"
  query_file="$rows_file.query"
  # shellcheck disable=SC2064 # both files are local, so expand them now.
  trap "rm -f $(printf '%q' "$rows_file") $(printf '%q' "$query_file")" EXIT
  cat > "$rows_file"
  # fzf keeps only the last --bind for a key, so the start binding of the
  # caller, such as the one of host_pane, joins the one below at the end.
  # A transform there takes the rest of the binding as its command.
  for arg in "$@"; do
    case "$arg" in
      --bind=start:*) caller_start="${arg#--bind=start:}" ;;
      *) args+=("$arg") ;;
    esac
  done
  set -- ${args[@]+"${args[@]}"}
  # fzf can only select rows once they are loaded, so --sync makes the start
  # binding wait for them; pos(N) moves to the N-th row, first goes back up.
  start="$(printf '%s\n' "$picked" | awk -F'\t' 'NR == FNR { if ($0 != "") s[$0] = 1; next }
    ($2 in s) { printf "pos(%d)+select+", FNR }' - "$rows_file")"
  if [[ -n "$start" ]]; then
    set -- --sync --bind="start:${start}first${caller_start:++$caller_start}" "$@"
  elif [[ -n "$caller_start" ]]; then
    set -- --bind="start:$caller_start" "$@"
  fi
  # fzf keeps the selection across reload-sync by the DATA field (--id-nth),
  # so left and right, with or without shift, redraw the rows with ◉ before
  # each selected one. A terminal colors a glyph in one color, so the whole ◉
  # is the theme's yellow (ANSI 33), which needs --ansi. ANSI has no orange,
  # and red already means danger in sx.
  # shellcheck disable=SC2016 # awk fields, not shell variables.
  marks='NR == FNR { if (n > 0) s[$0] = 1; next } { print (($2 in s) ? "\033[33m◉\033[0m " : "○ ") $0 }'
  redraw="printf '%s\\n' {+2} | awk -F'\\t' -v n=\"\$FZF_SELECT_COUNT\" '$marks' - $(printf '%q' "$rows_file")"
  # reload-sync keeps only the selected rows that match the query, so a filter
  # would drop every hidden selection. The redraw therefore puts the query aside
  # in a file, clears it during the reload, and load puts it back.
  redraw="transform-query(printf %s {q} > $(printf '%q' "$query_file"))+reload-sync:$redraw"
  # A click moves fzf's cursor to the row before toggle runs.
  printf '%s\n' "$picked" | awk -F'\t' -v n="${#start}" "$marks" - "$rows_file" \
    | fzf --multi --delimiter=$'\t' --with-nth=1 --reverse \
          --track --id-nth=2 --marker=' ' --ansi \
          --bind="left:select+$redraw" --bind="right:deselect+$redraw" \
          --bind="left-click:toggle+$redraw" \
          --bind="shift-left:select-all+$redraw" \
          --bind="shift-right:deselect-all+$redraw" \
          --bind="load:transform-query:cat $(printf '%q' "$query_file") 2>/dev/null || true" \
          "$JUMP" "$@"
}

# leave_screen NOTES: back from the screen that fzf --no-clear leaves open to
# the shell, then print NOTES of import there. Without a terminal, as in the
# tests, only the NOTES remain.
leave_screen() {
  { tput rmcup > /dev/tty; } 2>/dev/null || true
  [[ -n "$1" ]] || return 0
  printf '%s' "$1"
  check_include
}
