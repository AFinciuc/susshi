# shellcheck shell=bash
echo "a connect leaves a hand-edited block as it is"
fresh
printf 'Host odd\n\thostname=10.0.0.7\n  User "john doe"\n  # keep this note\n  Port 2200\n  Port 2201\n  ServerAliveInterval 30\n\n# header of next\nHost next\n  HostName 10.0.0.8\n' | write_config
cp "$SX_CONFIG" "$HOME/odd.saved"
# unmarked: the config without the header and the lines a connect may write.
unmarked() { config | grep -vE '# sx: last (login|failed) '; }
fzf_script "- ^odd "
run
expect_eq "$(unmarked)" "$(cat "$HOME/odd.saved")" "a connect changes no other line"
expect_eq "$(top_of_config)" "$(header)" "a connect puts the header on top of a hand-written file"
expect_eq "$(ssh -G -F "$SX_SSH_CONFIG" odd 2>/dev/null | grep '^user ')" "user john doe" "ssh still reads a quoted user after a connect"
expect_has "$(config)" $'ServerAliveInterval 30\n  # sx: last login ' "the time follows the last setting of the block"
touch "$HOME/ssh.refuse"
rm -f "$HOME/fzf.count"
fzf_script "- ^odd "
run
expect_eq "$(unmarked)" "$(cat "$HOME/odd.saved")" "a refused connect changes no other line"
expect_eq "$(grep -c '# sx: last' "$SX_CONFIG")" "2" "a refused connect adds one line"
rm -f "$HOME/ssh.refuse" "$HOME/fzf.count"
fzf_script "- ^odd "
run
expect_eq "$(unmarked)" "$(cat "$HOME/odd.saved")" "a later login changes no other line"
expect_eq "$(grep -c '# sx: last' "$SX_CONFIG")" "1" "a later login leaves one time"
printf 'Host odd\n  HostName 10.0.0.7\n  # sx: last login   \n' | write_config
rm -f "$HOME/fzf.count"
fzf_script "- ^odd "
run
expect_eq "$(grep -c '# sx: last' "$SX_CONFIG")" "1" "a login replaces a last login line without a time"
echo "the store reads a hand-edited config without fzf"
fresh
printf '# sx: tag PROD\nHost *\n  User nobody\nHost odd\n  Port 2200\n  hostname=10.0.0.7\n  Port 2201\n  User "john doe"\n  ProxyJump bastion\n  IdentityFile ~/.ssh/odd\n  # sx: tags PROD\n  # sx: last login 2026-12-01 10:00\nHost two second\n  HostName 10.0.0.8\nMatch host x\n  User matched\n' | write_config
# store CMD...: CMD with all of lib loaded, as sx runs it.
store() { bash -c 'for f in "$1"/*.sh "$1"/commands/*.sh; do source "$f"; done; shift; "$@"' _ "$ROOT/lib" "$@"; }
expect_eq "$(store records)" $'odd|john doe|10.0.0.7|2200|~/.ssh/odd|bastion|1|PROD|2026-12-01 10:00|\ntwo||10.0.0.8||||0|||' "records follows RECORD_FIELDS, first value wins, no wildcard block"
expect_eq "$(store host_fields odd failed port alias)" "|2200|odd" "host_fields gives the fields in the asked order"
expect_eq "$(store host_fields none alias)" "" "host_fields gives nothing for an unknown alias"
expect_eq "$(store record_cols alias single)" $'odd|1\ntwo|0' "record_cols gives the asked fields per host"
