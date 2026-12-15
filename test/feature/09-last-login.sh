# shellcheck shell=bash
echo "last login"
fresh_with_host web w@10.0.0.2
run add db d@10.0.0.1 -p 2200
run --info web
plain="$(printf '%s\n' "$OUT" | sed 's/\x1b\[[0-9;]*m//g')"
expect_has "$plain" $'- tags: none\n- last login: never through sx\n- host key: new, ssh asks to accept it\n\n' "--info shows a new host"
expect_eq "$(printf '%s\n' "$plain" | head -1)" "- tags: none" "--info leaves the alias, user, host and port to the Host block"
expect_lacks "$plain" "resolved by ssh" "--info leaves out the ssh section when ssh adds nothing"
expect_has "$plain" $'\nHost block in ~/.ssh/config.d/susshi\nHost web\n  HostName 10.0.0.2\n  User w' "--info ends with the Host block"
expect_has "$OUT" $'\nHost web\n  HostName 10.0.0.2\n' "--info shows the Host block in the normal text color"
expect_has "$OUT" $'\033[2mlast login: never through sx' "--info shows a missing login faint"
expect_lacks "$OUT" $'\033[90m' "--info uses no ANSI gray, which some themes make nearly the background"
expect_lacks "$plain" "Host db" "--info shows only the block of the host"
run --info db
plain="$(printf '%s\n' "$OUT" | sed 's/\x1b\[[0-9;]*m//g')"
expect_has "$plain" "  Port 2200" "--info shows a port from the block"
expect_lacks "$plain" "resolved by ssh" "--info does not repeat a port the block says"
# The tests below change both configs; the tests after them get them back.
cp "$SX_SSH_CONFIG" "$HOME/ssh_config.saved"
cp "$SX_CONFIG" "$HOME/sx_config.saved"
printf '\nHost db\n  Port 2222\nHost web\n  Port 2222\n  HostName 10.9.9.9\n' >> "$SX_SSH_CONFIG"
run --info web
plain="$(printf '%s\n' "$OUT" | sed 's/\x1b\[[0-9;]*m//g')"
expect_has "$plain" $'resolved by ssh\n- port 2222' "--info shows a port that only another config sets"
expect_lacks "$plain" "10.9.9.9" "--info shows that the HostName of the block wins, as in ssh"
run --info db
expect_lacks "$OUT" "2222" "--info leaves out a later Port that ssh ignores"
printf '\nHost *\n  ForwardAgent yes\n  User other\n  ProxyJump bastion\n' >> "$SX_SSH_CONFIG"
run --info web
plain="$(printf '%s\n' "$OUT" | sed 's/\x1b\[[0-9;]*m//g')"
expect_has "$plain" $'resolved by ssh\n- port 2222\n- forwardagent yes\n- proxyjump bastion' "--info shows settings from a Host * block"
expect_has "$plain" $'  User w\n\nresolved by ssh\n' "--info puts the ssh section after the Host block"
expect_lacks "$plain" "- user" "--info shows that the first User wins, as in ssh"
run add bare 10.0.0.5
run --info bare
plain="$(printf '%s\n' "$OUT" | sed 's/\x1b\[[0-9;]*m//g')"
expect_has "$plain" $'resolved by ssh\n- user other\n' "--info shows a user that only a Host * block sets"
: > "$HOME/.ssh/id_ed25519"
run --info web
expect_lacks "$OUT" "identityfile" "--info leaves out the default keys of ssh, even when they exist"
printf '\nHost web\n  IdentityFile %s/.ssh/id_web\n' "$HOME" >> "$SX_SSH_CONFIG"
run --info web
plain="$(printf '%s\n' "$OUT" | sed 's/\x1b\[[0-9;]*m//g')"
expect_has "$plain" "- identityfile ~/.ssh/id_web" "--info shows a key a config sets, even when it is missing"
expect_has "$OUT" $'- \033[2midentityfile\033[0m ' "--info shows the ssh keyword faint, so it follows the text color of the theme"
expect_lacks "$OUT" "38;5;" "--info uses no fixed 256-color, which a theme cannot adjust"
mv "$HOME/ssh_config.saved" "$SX_SSH_CONFIG"
mv "$HOME/sx_config.saved" "$SX_CONFIG"
run --info nosuch
expect_eq "$OUT" "" "--info of an unknown alias prints nothing"
run --info
expect_status 1 "--info needs an alias"
rm -f "$SX_CONFIG.bak"
fzf_script "- ^web "
run
expect_eq "$(file_of ssh.log)" "web" "the picker still connects"
expect_has "$(config)" $'Host web\n  HostName 10.0.0.2\n  User w\n  # sx: last login ' "a connect writes the time into the block"
expect_eq "$(grep '# sx: last login' "$SX_CONFIG" | sed 's/.*login //' | grep -cE '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}$')" "1" "the time is stored as YYYY-MM-DD HH:MM"
expect_eq "$(ls "$SX_CONFIG.bak" 2>/dev/null)" "" "a connect writes no .bak"
expect_eq "$(resolved web hostname)" "10.0.0.2" "ssh still reads a block with the time"
two_days="$(date -v-2d '+%Y-%m-%d %H:%M')"
shown="$(date -j -f '%Y-%m-%d %H:%M' "$two_days" "+%H:%M %d-%m-'%y")"
config | sed "s/# sx: last login .*/# sx: last login $two_days/" > "$WORK/stamped"
cp "$WORK/stamped" "$SX_CONFIG"
run list
expect_eq "$OUT" $'db    d@10.0.0.1:2200   -\nweb   w@10.0.0.2        -' "list shows no time column and lines up the tags"
run --info web
expect_has "$OUT" $'\033[32m'"last login: $shown, 2d ago"$'\033[0m' "--info shows the last login and its age in green"
touch "$HOME/ssh.refuse"
rm -f "$HOME/fzf.count"
fzf_script "- ^web "
run
expect_status 255 "a refused connect exits with ssh's status"
expect_has "$(config)" "  # sx: last login $two_days"$'\n  # sx: last failed ' "a refused connect keeps the earlier login and adds the failed time"
run --info web
expect_has "$OUT" ", just now"$'\033[0m\n- \033[32mlast login: ' "--info shows the failed connect, newest first"
expect_has "$OUT" "last login: $shown" "--info still shows the earlier login after a failed connect"
rm -f "$HOME/fzf.count"
fzf_script "- ^db "
run
expect_lacks "$(grep -A4 '^Host db' "$SX_CONFIG")" "last login" "a refused first connect stores no login"
expect_has "$(grep -A4 '^Host db' "$SX_CONFIG")" "# sx: last failed " "a refused first connect stores the failed time"
rm -f "$HOME/ssh.refuse" "$HOME/fzf.count"
fzf_script "- ^web "
run
expect_lacks "$(config)" "# sx: last login $two_days" "a later login replaces the time"
expect_lacks "$(grep -A4 '^Host web' "$SX_CONFIG")" "last failed" "a later login drops the failed time"
export TERM=xterm-ghostty
touch "$HOME/ssh.refuse"
rm -f "$HOME/fzf.count"
fzf_script "- ^db "
run
rm -f "$HOME/ssh.refuse"
expect_lacks "$(grep -A4 '^Host db' "$SX_CONFIG")" "last failed" "a connect through ghostty +ssh counts as a login"
export TERM=xterm-256color
# The host key: known_hosts writes a host on another port as [host]:port.
ssh-keygen -q -t ed25519 -N '' -f "$HOME/hostkey" </dev/null >/dev/null
printf '10.0.0.2 %s\n[10.0.0.1]:2200 %s\n' "$(cut -d' ' -f1-2 "$HOME/hostkey.pub")" "$(cut -d' ' -f1-2 "$HOME/hostkey.pub")" > "$HOME/.ssh/known_hosts"
run --info web
expect_has "$OUT" "host key: accepted" "--info sees a host key in known_hosts"
run --info db
expect_has "$OUT" "host key: accepted" "--info looks up a host on another port as [host]:port"
printf '10.0.0.1 %s\n' "$(cut -d' ' -f1-2 "$HOME/hostkey.pub")" > "$HOME/.ssh/known_hosts"
run --info db
expect_has "$OUT" "host key: new" "a key for port 22 does not count for another port"
ssh-keygen -H -f "$HOME/.ssh/known_hosts" >/dev/null 2>&1
printf '10.0.0.2 %s\n' "$(cut -d' ' -f1-2 "$HOME/hostkey.pub")" > "$HOME/kh"
ssh-keygen -H -f "$HOME/kh" >/dev/null 2>&1
cp "$HOME/kh" "$HOME/.ssh/known_hosts"
run --info web
expect_has "$OUT" "host key: accepted" "--info finds a hashed known_hosts entry"
cp "$WORK/stamped" "$SX_CONFIG"
run --zsh
if command -v zsh >/dev/null; then
  got="$(printf '%s\n' "$OUT" | zsh -f -c 'compdef() { :; }; eval "$(cat)"
    _describe() { print -l -- "${(@P)4}"; }; words=(sx w); CURRENT=2; _sx' 2>&1)"
  expect_has "$got" "web:w@10.0.0.2"$'\n' "completion shows the target"
fi
awk '{ print } /last login / { print "  # sx: last failed 2027-01-01 08:00" }' "$WORK/stamped" > "$SX_CONFIG"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-e ^web "
run_in $'web2\n'
expect_has "$(config)" $'Host web2\n  HostName 10.0.0.2\n  User w\n  # sx: last login '"$two_days"$'\n  # sx: last failed 2027-01-01 08:00' "a rename keeps both times"
expect_eq "$(grep -c '# sx: last' "$SX_CONFIG")" "2" "a rename writes each time once"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-x ^web2 "
run_in $'y\n'
expect_lacks "$(config)" "# sx: last" "delete removes the times with the block"
