# shellcheck shell=bash
echo "remove"
fresh
run remove
expect_status 1 "remove without hosts exits 1"
expect_err "no hosts yet" "remove without hosts says so"
run remove alpha
expect_status 1 "remove takes no arguments"
run add remove r@10.0.0.9
expect_err "is an sx command" "remove is not a usable alias"
run add edit e@10.0.0.9
expect_status 0 "edit is a usable alias"
printf 'Host remove\n  HostName 10.0.0.8\n' | write_config
fzf_script "ctrl-e ^remove "
run_in $'\n\n\n2222\n'
expect_eq "$(resolved remove port)" "2222" "a host saved before its name became a command can still be edited"
rm -f "$SX_CONFIG" "$HOME/fzf.count"
run add alpha a@10.0.0.1
run add bravo b@10.0.0.2
printf '  IdentityFile ~/.ssh/id_bravo\n' >> "$SX_CONFIG"
run add charlie c@10.0.0.3
fzf_script "- ^○ (alpha|bravo) "
run_in $'y\n' remove
expect_status 0 "remove exits 0 after ESC"
expect_has "$(file_of fzf.args)" "--multi " "remove allows several rows"
expect_has "$(file_of fzf.args)" "--bind=left:select+transform-query(" "left selects a host to remove"
expect_has "$(file_of fzf.args)" "--bind=shift-left:select-all+transform-query(" "shift-left selects every host"
expect_has "$(file_of fzf.args)" "--prompt=remove> " "the remove list has its own prompt"
expect_has "$(file_of fzf.args)" "--header-label= sx remove: delete hosts " "the remove list names its mode"
expect_has "$(keys_of 1)" "enter, ctrl-x delete selected" "the remove key list names enter and ctrl-x"
expect_has "$(keys_of 1)" "click select or deselect" "every selection list names the click"
expect_has "$(keys_of 1)" "shift-right deselect all" "the remove key list names shift-right"
expect_eq "$(keys_of 1 | sed -n 1,4p)" $'- left select\n- shift-left select all\n- right deselect\n- shift-right deselect all' "each shift key follows its plain arrow in the key list"
remove_args="$(file_of fzf.args)"
expect_lacks "${remove_args##*--header=}" "select all" "the remove header leaves select all to the key list"
expect_eq "$(grep -c '^○ ' "$HOME/fzf.in.1")" "3" "every host row starts with an empty circle"
expect_out "deleted 2 host(s)" "enter and y delete the selected hosts"
expect_eq "$(file_of fzf.count)" "2" "the remove list opens again until ESC"
expect_eq "$(grep -c '^○ ' "$HOME/fzf.in.2")" "1" "the reopened list shows only the hosts left"
expect_lacks "$(config)" "id_bravo" "remove deletes the whole block"
expect_has "$(config)" "Host charlie" "remove keeps the other hosts"
expect_has "$(cat "$SX_CONFIG.bak")" "Host alpha" "the old file stays in .bak"
expect_has "$(cat "$SX_CONFIG.bak")" "Host bravo" "one save keeps every deleted host in .bak"
rm -f "$HOME/fzf.count"
fzf_script "- ^○ charlie "
run_in $'n\n' remove
expect_has "$(config)" "Host charlie" "answering n keeps the hosts"
fzf_script "ctrl-x ^○ charlie "
rm -f "$HOME/fzf.count" "$HOME/fzf.args"
run_in $'n\n' remove
expect_has "$(file_of fzf.args)" "--expect=ctrl-x " "the remove list takes ctrl-x"
expect_out "kept the hosts" "ctrl-x in remove asks before it deletes, as enter does"
expect_lacks "$ERR" "several Host patterns" "the ctrl-x key line is not read as a host"
fzf_script "- ^○ charlie "
rm -f "$HOME/fzf.count"
run_in $'y\n' remove
expect_out "no hosts left" "removing the last host ends the list"
expect_status 0 "an emptied remove list exits 0"
fresh
write_config < "$FIXTURES/handwritten"
before="$(config)"
fzf_script "- ^○ a "
run_in $'y\n' remove
expect_err "several Host patterns" "remove refuses a block with several patterns"
expect_eq "$(config)" "$before" "a refused remove leaves the file alone"
