# shellcheck shell=bash
# Checks on aliases, ports and targets before sx saves them.

valid_name() { [[ "$1" =~ $NAME_RE ]]; }

valid_port() { [[ "$1" =~ ^[0-9]{1,5}$ ]] && (( 10#$1 >= 1 && 10#$1 <= 65535 )); }

is_word_in() { case " $2 " in *" $1 "*) return 0 ;; esac; return 1; }

alias_exists() { [[ -n "$(host_fields "$1" alias)" ]]; }

# check_alias ALIAS [OLD]: a usable new alias, or the alias it replaces.
check_alias() {
  valid_name "$1" || die "alias '$1' may only hold letters, digits, '.', '_' and '-', and must start with a letter or digit"
  # Keeping an alias is fine even when a newer sx made it a command.
  [[ "$1" == "${2:-}" ]] && return 0
  is_word_in "$1" "$COMMAND_NAMES" && die "alias '$1' is an sx command"
  alias_exists "$1" && die "alias '$1' already exists"
  return 0
}

check_target() {
  [[ -z "$1" ]] || valid_name "$1" || die "user '$1' is not a valid user name"
  valid_name "$2" || die "host '$2' is not a valid host name or IP"
  [[ -z "${3:-}" ]] || valid_port "$3" || die "port '$3' is not between 1 and 65535"
}

# check_target_user USER: check_target for the user alone.
check_target_user() { check_target "$1" placeholder ""; }
