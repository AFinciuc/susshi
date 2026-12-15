# shellcheck shell=bash
echo "edit"
fresh_with_host webapp webapp@198.51.100.230
printf '  IdentityFile ~/.ssh/id_web\n' >> "$SX_CONFIG"
run add other o@10.0.0.9
fzf_script "ctrl-e ^webapp "
run_in $'web\n\n\n2222\n'
expect_status 0 "sx exits 0 after ESC"
expect_eq "$(file_of ssh.log)" "" "ctrl-e edits and does not connect"
expect_eq "$(file_of fzf.count)" "2" "the picker opens again after an edit"
header="$(sed -n 1p "$HOME/fzf.args")"
expect_has "$header" $'\033[32m\033[1menter\033[22;32m connect\033[0m  │  ' "the header shows enter in bold green, then a bar"
expect_has "$header" $'\033[34m\033[1mctrl-e\033[22;34m edit\033[0m  │  ' "the header shows ctrl-e in blue"
expect_has "$header" $'\033[31m\033[1mctrl-x\033[22;31m delete\033[0m  │  ' "the header shows ctrl-x in red"
expect_lacks "$header" $'\033[0m, ' "the header has no commas between keys"
expect_has "$header" $'\033[0m\033[1mesc\033[22;0m quit\033[0m' "the header shows esc in the normal text color"
expect_has "$header" "--color=16,fg+:-1:bold:reverse,bg+:-1,hl+:2:bold:reverse,header:-1 " "the picker takes its colors from the terminal theme"
expect_lacks "$header" $'\033[90m' "the header uses no ANSI gray, which some themes make nearly the background"
expect_has "$header" "--header-border=line" "a line separates the legend from the host list"
expect_has "$header" "--header-label= sx: connect to a host " "the picker names its mode"
expect_has "$header" "--header-label-pos=3 " "the title stays at the left, also next to the ? pane"
expect_has "$header" "--preview-label= host  --preview-window=right,40,wrap " "the picker shows the host pane by default"
expect_has "$header" "--preview=: {q}; " "the key list stays when the filter matches nothing"
expect_has "$header" "--bind=?:transform:if [ \"\$FZF_PREVIEW_LABEL\" = ' shortcuts ' ]; then echo \"change-preview-label( host )+change-preview-window(right,40,wrap)" "? swaps the key list back for the host pane"
expect_has "$header" "echo 'change-preview-window(right,29,wrap)+show-preview+change-preview-label( shortcuts )" "? shows the key list, as wide as its longest line"
# "webapp   webapp@198.51.100.230" is 30 wide; 9 for fzf and the border, 40 for the pane.
expect_has "$header" "--bind=resize:transform:[ \"\$FZF_PREVIEW_LABEL\" = ' shortcuts ' ] || echo \$([ \"\$FZF_COLUMNS\" -lt 79 ] && echo hide || echo show)-preview " "a resize hides the host pane when the list would not fit next to it"
expect_has "$header" "--bind=start:transform:echo \$([ \"\$FZF_COLUMNS\" -lt 79 ]" "the host pane starts hidden in a narrow terminal"
expect_eq "$(file_of fzf.keys.1)" "$(printf -- '- \033[%sm\033[1m%s\033[22;%sm %s\033[0m\n' 32 enter 32 connect 33 ctrl-n 33 new 34 ctrl-e 34 edit 31 ctrl-x 31 delete 0 esc 0 quit \
  2 shift-up 2 "half a page up" 2 shift-down 2 "half a page down" 2 "?" 2 "back to the host"
  printf '\n\033[95mtype, then press enter:\033[0m\n'
  printf -- '- \033[%sm\033[1m%s\033[22;%sm %s\033[0m\n' 95 '#sx' 95 connect 95 '#import' 95 "add from history" 95 '#tags' 95 "manage tags" 95 '#get' 95 download 95 '#put' 95 upload 95 '#remove' 95 "delete hosts")" "the picker key list shows each key in bold on its own line, after a dash, with the switches last after an empty line"
expect_has "$(file_of fzf.info.1)" "HostName 10.0.0.9" "the host pane shows the current host"
expect_eq "$(resolved web port)" "2222" "edit changes the port"
expect_eq "$(resolved web hostname)" "198.51.100.230" "ENTER keeps the host"
expect_has "$(resolved web identityfile)" "/.ssh/id_web" "edit keeps other lines of the block"
expect_lacks "$(config)" "Host webapp" "the old alias is gone"
expect_has "$(config)" "Host other" "other blocks stay"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-e ^web "
run_in $'\n\n\n-\n'
expect_eq "$(resolved web port)" "22" "'-' clears the port"
expect_has "$(tail -n 1 "$HOME/fzf.args")" "--sync --bind=start:+pos(2)" "the list reopens on the edited host"
expect_lacks "$(sed -n 1p "$HOME/fzf.args")" "--sync" "the first list opens at the top"

rm -f "$HOME/fzf.count"
fzf_script "ctrl-e ^web "
run_in $'\nroot\n\n99999\n2200\n'
expect_err "port '99999' is not between" "edit names a bad port"
expect_eq "$(resolved web port)" "2200" "edit asks only the rejected field again"
expect_eq "$(resolved web user)" "root" "a rejected field keeps the answers before it"
rm -f "$HOME/fzf.count"
before="$(config)"
fzf_script "ctrl-e ^web "
run_in $'\n\n\n99999\n\n'
expect_out "not saved" "ENTER on a rejected value cancels the edit"
expect_eq "$(config)" "$before" "a cancelled edit leaves the file alone"

# On a terminal each field starts with its value, and the label keeps the value
# from before the edit. script gives sx a terminal; the alarm stops a prompt
# that would wait for more input.
rm -f "$HOME/fzf.count"
fzf_script "ctrl-e ^web "
tty_out="$(printf '\n\n\n\n' | perl -e 'alarm 10; exec @ARGV' script -q /dev/null "$SX" 2>&1)" || true
expect_has "$tty_out" "port (was 2200): 2200" "a terminal shows the value before the edit in the label"
expect_has "$tty_out" "saved web" "a terminal edit saves"

rm -f "$HOME/fzf.count"
fzf_script "ctrl-e ^web "
before="$(config)"
run_in $'list\n\n\n\n'
expect_err "is an sx command" "edit rejects a bad alias"
expect_eq "$(config)" "$before" "a rejected edit leaves the file alone"

rm -f "$HOME/fzf.count"
fzf_script "ctrl-x ^web "
run_in $'n\n'
expect_has "$(config)" "Host web" "answering n keeps the host"
rm -f "$HOME/fzf.count"
run_in $'y\n'
expect_lacks "$(config)" "Host web" "ctrl-x and y delete the host"
expect_lacks "$(config)" "id_web" "delete removes the whole block"
expect_has "$(config)" "Host other" "delete keeps other blocks"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-x ^other " "- ^other "
run_in $'n\n'
expect_eq "$(file_of ssh.log)" "other" "ENTER after a kept delete connects"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-x ^other "
run_in $'y\n'
expect_out "no hosts left" "deleting the last host ends the picker"
expect_status 0 "an emptied list exits 0"
fresh
write_config < "$FIXTURES/handwritten"
run list
expect_eq "$(printf '%s\n' "$OUT" | awk '{ print $1 }' | tr '\n' ' ')" "a eqhost tabbed " "list reads tabs, '=', several patterns and skips wildcards"
expect_has "$OUT" "bob@1.2.3.4" "a lowercase keyword counts"
before="$(config)"
fzf_script "ctrl-e ^a "
run_in $'b\n\n\n\n'
expect_err "several Host patterns" "edit refuses a block with several patterns"
expect_eq "$(config)" "$before" "a refused edit leaves the file alone"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-x ^a "
run_in $'y\n'
expect_err "several Host patterns" "delete refuses a block with several patterns"
expect_eq "$(config)" "$before" "a refused delete leaves the file alone"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-e ^tabbed "
run_in $'tab2\n\n\n\n'
expect_has "$(config)" "Host tab2" "a hand-written block can be renamed"
expect_has "$(config)" "# my hosts" "comments stay"
expect_has "$(config)" "Host *.internal" "wildcard blocks stay"
expect_has "$(config)" "hostname=7.7.7.7" "untouched blocks stay byte for byte"

fresh_with_host a u@1.1.1.1
run add b u@1.1.1.2
fzf_script "ctrl-n ^$"
run_in $'c\nu\n1.1.1.3\n\n'
expect_has "$(tail -n 1 "$HOME/fzf.args")" "--sync --bind=start:+pos(3)" "the list reopens on a host added with ctrl-n"
