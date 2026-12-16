# shellcheck shell=bash
echo "help and version"
fresh
run --help
expect_status 0 "--help exits 0"
for cmd in "sx add" "sx list" "sx import" "sx remove" "sx put" "sx get" "sx tags" "sx --menu"; do
  expect_out "  $cmd " "--help lists $cmd"
done
expect_out "  sx <query>  " "--help names the search text <query>"
expect_lacks "$OUT" "TEXT" "--help uses <placeholders>, not TEXT"
expect_out "upload <path> straight to <dir>" "--help says that sx put uploads"
# A table: every description starts at column 44, after the longest command.
expect_eq "$(grep -E '^  (sx|-)' <<< "$OUT" | grep -cvE '^  .{38}   [^ ]')" "0" "--help starts every description at the same column"
expect_lacks "$OUT" "sx edit" "--help has no sx edit, the picker edits"
expect_lacks "$OUT" $'\033[' "--help prints no colors into a pipe"
# script gives sx a terminal as stdout. Its -q FILE form is the BSD one of macOS.
tty_help="$(script -q /dev/null "$SX" --help 2>/dev/null | tr -d '\r')"
expect_has "$tty_help" $'  \033[1;36msx add <alias> <user@host> [-p <port>]\033[0m' "--help colors a command in a terminal"
expect_has "$tty_help" $'  \033[1;36msx list [<tag>]\033[0m                          print' "--help colors only the command, not its description"
expect_has "$tty_help" $'  \033[33m-h, --help\033[0m' "--help colors an option in a terminal"
narrow_help="$(COLUMNS=70 script -q /dev/null "$SX" --help 2>/dev/null | tr -d '\r' | sed $'s/\033\\[[0-9;]*m//g')"
# As in composer, a long description runs on and the terminal wraps it.
expect_has "$narrow_help" "pick a host and connect; ctrl-n new, ctrl-e edit, ctrl-x delete" "--help keeps a long description on one line in a narrow terminal"
# The menu cuts a line at its first double space, so a command holds none.
fzf_script "- ^sx add <alias>"
run --menu
expect_eq "$OUT" "sx add <alias> <user@host> [-p <port>]" "--menu prints the whole command of the picked line"
run -v
expect_eq "$(head -1 <<< "$OUT")" "sx $(bash -c 'source "$1/config.sh"; echo "$SX_VERSION"' _ "$ROOT/lib")" "-v into a pipe starts with the version"
expect_lacks "$OUT" "▄" "-v prints no logo into a pipe"
expect_lacks "$OUT" $'\033[' "-v prints no colors into a pipe"
expect_out $'\n~/.ssh/config.d/susshi' "-v shows the config path with ~ for home"
tty_version="$(script -q /dev/null "$SX" -v 2>/dev/null | tr -d '\r')"
expect_has "$tty_version" "▀" "-v prints the logo in a terminal"
expect_has "$tty_version" $'\033[1msx 0.' "-v prints the version in bold in a terminal"
run --bogus
expect_status 1 "an unknown option exits 1"
expect_err "unknown option --bogus" "an unknown option is named"
# COMMANDS is the one list of commands, so help, completion and dispatch must
# each know every entry of it.
commands="$(bash -c 'source "$1/config.sh"; printf "%s\n" "$COMMANDS"' _ "$ROOT/lib")"
defined="$(bash -c 'for f in "$1"/*.sh "$1"/commands/*.sh; do source "$f"; done; declare -F' _ "$ROOT/lib")"
run --zsh
zsh_out="$OUT"
run --help
while IFS='|' read -r name switch about; do
  expect_out "  sx $name " "--help names sx $name"
  expect_has "$zsh_out" "'$name:$about'" "completion offers sx $name with its description"
  expect_has "$defined" "declare -f cmd_$name"$'\n' "sx $name runs cmd_$name"
  # Any other value would drop the switch without a word.
  expect_has " switch - " " $switch " "sx $name has SWITCH switch or -"
done <<< "$commands"
