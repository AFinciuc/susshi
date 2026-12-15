# shellcheck shell=bash
# The tag policy: which tags exist, which ask first, and what a valid tag is.
# storage.sh reads and writes the tag lines themselves.

# confirm_tags ALIAS ACTION: true for a host without a tag that asks first, or
# after a yes. Without a terminal no one can answer, so it stops with status 2
# and tells the caller, an AI agent for example, to ask the user.
confirm_tags() {
  local asking
  asking="$(asking_tags "$(host_fields "$1" tags)")"
  [[ -n "$asking" ]] || return 0
  if ! has_tty; then
    warn "$1 has the tag ${asking// /, }: ask the user first, then run again with --yes"
    exit 2
  fi
  confirm "$1 has the tag ${asking// /, }. $2?"
}

tag_names() { tag_defs | cut -d'|' -f1; }

# other_tag_defs NAME: tag_defs without NAME, separated by spaces, as
# save_tags takes them.
other_tag_defs() {
  tag_defs | awk -F'|' -v o="$1" "$AWK_LIB"'!same($1, o)' | tr '\n' ' '
}

# has_line TEXT LINE: true when a line of TEXT is exactly LINE.
has_line() { grep -qxF -- "$2" <<< "$1"; }

# asking_tags TAGS: the tags of the comma-separated TAGS that ask before a
# connect or upload, separated by spaces.
asking_tags() {
  local defs out="" t list
  [[ -n "$1" ]] || return 0
  defs="$(tag_defs)"
  IFS=',' read -r -a list <<< "$1"
  for t in ${list[@]+"${list[@]}"}; do
    if has_line "$defs" "$t|1"; then out="$out${out:+ }$t"; fi
  done
  printf '%s\n' "$out"
}

# A tag has 1 to 10 printable ASCII characters. A comma separates tags on a
# host, a | separates record fields, and awk -v would turn a \ into an escape.
valid_tag() {
  case "$1" in *[,\|\\]*) return 1 ;; esac
  LC_ALL=C grep -qE '^[!-~]{1,10}$' <<< "$1"
}

# tag_list INPUT [KEEP]: the tags in INPUT, split on spaces and commas, as a
# comma list without duplicates. It runs in $(...), so a tag that does not
# exist fails the caller's assignment. A tag in the comma list KEEP passes
# anyway, so a host whose tag lost its definition stays editable.
tag_list() {
  local names out="" t words
  names="$(tag_names)"
  read -r -a words <<< "${1//,/ }"
  for t in ${words[@]+"${words[@]}"}; do
    case ",${2:-}," in *",$t,"*) ;; *)
      has_line "$names" "$t" || die "no tag '$t'; create it with sx tags" ;;
    esac
    case ",$out," in *",$t,"*) continue ;; esac
    out="$out${out:+,}$t"
  done
  printf '%s\n' "$out"
}
