# shellcheck shell=bash
echo "list and picker"
fresh_with_host charlie c@10.0.0.3
run add Bravo b@10.0.0.2 -p 2200
run add alpha a@10.0.0.1
run list
expect_eq "$(printf '%s\n' "$OUT" | awk '{ print $1 }' | tr '\n' ' ')" "alpha Bravo charlie " "list sorts by alias, ignoring case"
expect_has "$OUT" "b@10.0.0.2:2200" "list shows user, host and port"

fresh_with_host alpha a@10.0.0.1
run add Bravo b@10.0.0.2 -p 2200
run add a-very-long-alias-name-that-is-over-30 z@10.0.0.4
run list
expect_eq "$(printf '%s\n' "$OUT" | awk '{ print index($0, $2) }' | sort -u)" "42" "list keeps full aliases and lines up the targets after the longest"
expect_has "$OUT" "a-very-long-alias-name-that-is-over-30   z@10.0.0.4" "list never cuts an alias"
rm -f "$HOME/fzf.count"
fzf_script "- ^a-very"
run
expect_eq "$(awk '{ print index($0, $2) }' "$HOME/fzf.in.1" | sort -u)" "34" "the picker caps the alias column at 30"
expect_has "$(sed 's/\x1b\[[0-9;]*m//g' "$HOME/fzf.in.1")" "a-very-long-alias-name-that...   z@10.0.0.4" "the picker cuts a longer alias with ..."
expect_has "$(cat "$HOME/fzf.in.1")" $'z\033[1m@\033[22m10.0.0.4' "the picker shows the @ between user and host in bold"
expect_has "$(file_of ssh.log)" "a-very-long-alias-name-that-is-over-30" "a cut alias still connects with its full name"
rm -f "$HOME/fzf.count" "$HOME/fzf.script"
run
expect_has "$(file_of fzf.args)" "--bind=shift-up:half-page-up,shift-down:half-page-down" "shift and an arrow jump half a page"
nums() { sed 's/\x1b\[[0-9;]*m//g' | awk -F'\t' '{ printf "%s ", $2 }'; }
expect_eq "$(nums < "$HOME/fzf.in.1")" "1 2 3 " "the picker numbers the hosts from 1"
expect_has "$(file_of fzf.args)" "--nth=2" "a digit in the filter never matches the number"
expect_has "$(file_of fzf.args)" " --rows {q}" "the picker renumbers on every change of the filter"
run --rows 10.0.0.2
expect_eq "$(printf '%s\n' "$OUT" | nums)" "1 " "the filtered hosts count from 1"
expect_has "$OUT" "Bravo" "the filtered list keeps the matching host"
fresh_with_host charlie c@10.0.0.3
run add Bravo b@10.0.0.2 -p 2200
run add alpha a@10.0.0.1

run --zsh
expect_has "$OUT" "compdef _sx sx" "--zsh prints a completion for sx"
if command -v zsh >/dev/null; then
  got="$(printf '%s\n' "$OUT" | zsh -f -c 'compdef() { :; }; eval "$(cat)"
    _describe() { print -l -- "${(@P)4}"; }; words=(sx b); CURRENT=2; _sx' 2>&1)"
  expect_has "$got" "Bravo:b@10.0.0.2:2200" "completion offers each alias with its target"
  expect_has "$got" "import:" "completion offers the subcommands"
fi

run charlie
expect_status 0 "an exact alias with a cancelled picker exits 0"
expect_eq "$(file_of fzf.count)" "1" "an exact alias opens the picker"
expect_eq "$(file_of ssh.log)" "" "an exact alias does not connect without a pick"
run list
expect_eq "$(printf '%s\n' "$OUT" | awk '{ print $1 }' | tr '\n' ' ')" "alpha Bravo charlie " "connecting does not change the order"

fresh_with_host webapp u@1.1.1.1
run add webapp-staging u@1.1.1.2
fzf_script "- ^webapp-staging "
run web
expect_has "$(file_of fzf.args)" "--query=web" "text pre-fills the filter"
expect_lacks "$(file_of fzf.args)" "--select-1" "text never auto-picks a single match"
expect_lacks "$(file_of fzf.args)" "--height" "the picker fills the whole terminal"
expect_eq "$(file_of ssh.log)" "webapp-staging" "the picked host is connected"

rm -f "$HOME/fzf.args" "$HOME/fzf.count"
run edit
expect_status 0 "sx edit opens the picker"
expect_has "$(file_of fzf.args)" "--query=edit" "edit is no command, so it pre-fills the filter"

fresh_with_host alpha a@10.0.0.1
rm -f "$HOME/fzf.script" "$HOME/fzf.count"
run
expect_status 0 "a cancelled picker exits 0"
expect_eq "$(file_of ssh.log)" "" "a cancelled picker connects to nothing"

fresh_with_host alpha a@10.0.0.1
export TERM=xterm-ghostty
# Each run below picks alpha in its own fzf call.
fzf_script "- ^alpha " "- ^alpha " "- ^alpha " "- ^alpha "
run
expect_eq "$(file_of ghostty.log)" "+ssh -- alpha" "in Ghostty sx connects through ghostty +ssh"
expect_eq "$(file_of ssh.log)" "" "in Ghostty sx does not run ssh itself"
touch "$HOME/ghostty.old"
run
expect_eq "$(file_of ssh.log)" "alpha" "a Ghostty without +ssh falls back to ssh"
expect_eq "$(file_of ssh.term)" "xterm-256color" "the fallback sends TERM xterm-256color"
export TERM=xterm-kitty
run
expect_eq "$(file_of ssh.term)" "xterm-256color" "an uncommon TERM becomes xterm-256color"
export TERM=tmux-256color
run
expect_eq "$(file_of ssh.term)" "tmux-256color" "a common TERM stays as it is"
export TERM=xterm-256color
printf 'Host -oProxyCommand=x\n  HostName 1.2.3.4\n' >> "$SX_CONFIG"
run -oProxyCommand=x
expect_status 1 "an alias that looks like an option is refused"

fresh
run
expect_status 1 "the picker without hosts exits 1"
expect_err "no hosts yet" "the picker without hosts says so"
