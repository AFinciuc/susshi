# shellcheck shell=bash
# Help, version, errors and the plain prompts of add and edit.

usage() {
  local line rest cmd color tty=false
  [[ -t 1 ]] && tty=true
  # Indented by one space, as in sx -v.
  logo "$tty" | sed 's/^/ /'
  echo
  # Plain into a pipe, so grep and the tests read the bare text.
  if ! $tty; then usage_text; return; fi
  # Commands in bold cyan and options in yellow, so they stand out from the text.
  while IFS= read -r line; do
    case "$line" in
      "  sx "*) color='1;36' ;;
      "  -"*) color=33 ;;
      usage:*) printf '\033[1m%s\033[0m\n' "$line"; continue ;;
      *) printf '%s\n' "$line"; continue ;;
    esac
    rest="${line#  }" cmd="${rest%%  *}"
    printf '  \033[%sm%s\033[0m%s\n' "$color" "$cmd" "${rest#"$cmd"}"
  done < <(usage_text)
}

usage_text() {
  cat <<'EOF'
usage: sx [<query>] | sx <command> [args]

sx saves your SSH hosts and lets you pick one from a list. In every list,
type to filter, move with the arrow keys and press ENTER. ESC closes the
list, and ? shows every key of that list.

  sx                                       pick a host and connect; ctrl-n new, ctrl-e edit, ctrl-x delete
  sx <query>                               open the host list with <query> already in the search
  sx add                                   add a host, sx asks for each field and the tags
  sx add <alias> <user@host> [-p <port>]   add a host without questions
  sx list [<tag>]                          print the hosts with their tags, or only those with <tag>
  sx import                                pick ssh logins from ~/.zsh_history and add them
  sx remove                                pick hosts and delete them in one go
  sx tags                                  create, edit and delete tags, pick their hosts
  sx put                                   pick local files, then a host and a dir to upload them to
  sx put <path>                            upload <path>: pick a host, then a dir
  sx put <path> <dir>                      upload <path> straight to <dir> on a host you pick
  sx put <path> <alias>:<dir>              upload <path> to <dir> on <alias>, no list
  sx get                                   pick a host, then files to download here
  sx get <query>                           the same, with <query> already in the host search
  sx get <alias> <path> [<dir>]            download <path> to <dir>, or to the current dir
  sx get -r <alias> <path> [<dir>]         download a directory
  sx --menu                                pick one of these lines and print it

  --info <alias>                           print the host pane details of <alias>
  --zsh                                    print zsh completion; add eval "$(sx --zsh)" to ~/.zshrc
  -h, --help                               show this help
  -v, --version                            show the version

Without a terminal, as in a script or an AI agent, sx opens no list and asks
nothing. An upload to a host with a tag that asks stops with status 2, until
you run it again with sx put --yes. SX_TTY=1 or SX_TTY=0 overrides the check.
EOF
}

# Three maki rolls seen from above, one per environment, as pixel art: nori
# (N) outside, rice (R), and filling 1, 2 or 3 in the middle. One
# character holds two pixels, top and bottom, as ▀ in the top color on the
# bottom color as background.
LOGO=".NNNN...NNNN...NNNN.....W.W
NRRRRN.NRRRRN.NRRRRN....W.W
NR11RN.NR22RN.NR33RN...W.W.
NR11RN.NR22RN.NR33RN...W.W.
NRRRRN.NRRRRN.NRRRRN..W.W..
.NNNN...NNNN...NNNN...W.W.."

# logo_color PIXEL: the 256-color number of one pixel letter: nori, rice,
# salmon (S), raw tuna (T) or the wood of the chopsticks (W).
logo_color() {
  case "$1" in N) echo 238 ;; R) echo 255 ;; S) echo 209 ;; T) echo 161 ;; W) echo 180 ;; esac
}

# logo true|false: the logo with or without colors. Without them it is the
# bare shape, for a pipe.
logo() {
  local color="$1" map="$LOGO" n rows top bottom i j t b line
  # Each maki gets salmon or tuna on its own, so all three can match.
  for n in 1 2 3; do
    if ((RANDOM % 2)); then map="${map//$n/S}"; else map="${map//$n/T}"; fi
  done
  # -d '' reads every line of the map; read then returns 1 at the end of input.
  read -r -d '' -a rows <<< "$map" || true
  for ((i = 0; i < ${#rows[@]}; i += 2)); do
    top="${rows[i]}" bottom="${rows[i + 1]}" line=""
    for ((j = 0; j < ${#top}; j++)); do
      t="${top:j:1}" b="${bottom:j:1}"
      if [[ "$t" == . && "$b" == . ]]; then line="${line} "
      elif ! $color; then
        if [[ "$t" == . ]]; then line="${line}▄"
        elif [[ "$b" == . ]]; then line="${line}▀"
        else line="${line}█"; fi
      elif [[ "$t" == . ]]; then line="$line"$'\033[38;5;'"$(logo_color "$b")m▄"$'\033[0m'
      elif [[ "$b" == . ]]; then line="$line"$'\033[38;5;'"$(logo_color "$t")m▀"$'\033[0m'
      else line="$line"$'\033[38;5;'"$(logo_color "$t");48;5;$(logo_color "$b")m▀"$'\033[0m'
      fi
    done
    printf '%s\n' "$line"
  done
}

# The version shares a line with the logo, so `sx -v | grep 'sx '` finds it.
version() {
  local color=false bold="" off="" path="$SX_CONFIG" logo info i=0
  # Not ${path/#$HOME/~}: bash 3.2 and 5 disagree on the ~ in a replacement.
  if [[ "$path" == "$HOME"/* ]]; then path="~${path#"$HOME"}"; fi
  # Checked here: inside the process substitution below, stdout is a pipe.
  if [[ -t 1 ]]; then color=true bold=$'\033[1m' off=$'\033[0m'; fi
  info=("${bold}sx $SX_VERSION${off}" "personal SSH hosts with fzf" "$path")
  while IFS= read -r logo; do
    printf ' %s   %s\n' "$logo" "${info[i]}"
    i=$((i + 1))
  done < <(logo "$color")
}

die() { echo "sx: $*" >&2; exit 1; }
warn() { echo "sx: $*" >&2; }

# has_tty: true when sx can reach a terminal for a list or a question. An AI
# agent or a cron job has none, and fzf would then wait forever. SX_TTY 1 or 0
# overrides the check, for the tests.
has_tty() {
  case "${SX_TTY:-}" in 1) return 0 ;; 0) return 1 ;; esac
  { : > /dev/tty; } 2>/dev/null
}

# need_tty: stop before a list that needs a terminal. Call it in the main
# shell: a die inside the $(...) around fzf would only end that subshell.
need_tty() {
  has_tty || die "no terminal: use sx list, sx get <alias> <path>, sx put <path> <alias>:<dir> or ssh <alias> <command>"
}

# The help's example lines double as the menu, so the two never drift apart.
# The command ends at the first double space, where its description starts,
# so a command in usage_text never holds a double space.
menu() {
  local line
  line=$(usage_text | sed -n 's/^  \(sx .*\)/\1/p' | grep -v -- '--menu' \
         | fzf --prompt="sx> " --reverse "$JUMP") || return 0
  printf '%s\n' "${line%%  *}"
}

# ask LABEL CURRENT [WAS]: on a terminal with zsh, CURRENT is pre-filled and the
# arrow keys move the cursor; bash 3.2 read has no -i, so zsh vared does that.
# Otherwise ENTER keeps the current value. "-" clears it in both cases. WAS,
# the value before an edit, stays in the label once the pre-filled text
# changes.
ask() {
  local v="" label="$1"
  [[ -z "${3:-}" ]] || label="$1 (was $3)"
  if [[ -t 0 ]] && command -v zsh >/dev/null; then
    # shellcheck disable=SC2016  # zsh expands $1 and $2 itself
    v="$(zsh -fc 'v=$1; vared -p "$2" v; print -r -- "$v"' zsh "$2" "$label: ")" || true
    [[ "$v" == - ]] && v=""
    printf '%s\n' "$v"
    return 0
  fi
  read -e -r -p "$label [$2]: " v || true
  case "$v" in
    "") printf '%s\n' "$2" ;;
    -) printf '\n' ;;
    *) printf '%s\n' "$v" ;;
  esac
}

# ask_valid LABEL CURRENT WAS CHECK...: ask until CHECK passes with the answer
# as its last argument. A rejected answer comes back pre-filled, so only the
# typo needs fixing. It returns 1 on an empty answer that CHECK rejects, or on
# the same rejected answer twice, such as ENTER after a rejection. A closed
# stdin gives that too, so it cannot loop.
ask_valid() {
  local v="$2" rejected
  while :; do
    v="$(ask "$1" "$v" "$3")"
    # A subshell, so the die of a check does not stop sx.
    ( "${@:4}" "$v" ) && break
    [[ -n "$v" && "$v" != "${rejected-}" ]] || return 1
    rejected="$v"
  done
  printf '%s\n' "$v"
}

# confirm QUESTION: ask QUESTION with [y/N]; true only on y or yes.
confirm() {
  local answer=""
  read -r -p "$1 [y/N] " answer || true
  case "$answer" in y|Y|yes) return 0 ;; esac
  return 1
}
