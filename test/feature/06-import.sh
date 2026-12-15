# shellcheck shell=bash
echo "import"
fresh_with_history
run add app-old webapp@198.51.100.229
fzf_script "- ."
run import
expect_status 0 "import exits 0"
expect_has "$(file_of fzf.args)" "--multi " "import allows several rows"
expect_has "$(file_of fzf.args)" "--bind=left:select+transform-query(" "left selects a row and redraws the list"
expect_has "$(file_of fzf.args)" "--bind=right:deselect+transform-query(" "right deselects a row and redraws the list"
expect_has "$(file_of fzf.args)" "--track --id-nth=2 " "the redraw keeps the cursor and the selection by the data field"
# reload-sync drops selected rows that the query hides, so the redraw clears
# the query first and the load binding puts it back.
expect_has "$(file_of fzf.args)" "--bind=left:select+transform-query(printf %s {q} > " "the redraw puts the query aside before the reload"
expect_has "$(file_of fzf.args)" "--bind=load:transform-query:cat " "the query comes back once the redraw is loaded"
expect_eq "$(grep -c '^○ ' "$HOME/fzf.in.1")" "$(grep -c . "$HOME/fzf.in.1")" "every row starts with an empty circle"
expect_lacks "$(file_of fzf.args)" "--bind=start:" "import selects nothing in advance"
expect_has "$(file_of fzf.args)" "--bind=shift-left:select-all+transform-query(" "shift-left selects every row and redraws the list"
expect_has "$(file_of fzf.args)" "--bind=shift-right:deselect-all+transform-query(" "shift-right deselects every row and redraws the list"
import_args="$(file_of fzf.args)"
expect_lacks "${import_args##*--header=}" "shift-left: select all" "the import header leaves select all to the key list"
expect_lacks "${import_args##*--header=}" "shift-right: deselect all" "the import header leaves deselect all to the key list"
expect_has "$(keys_of 1)" "shift-left select all" "the import key list names shift-left"
expect_lacks "${import_args##*--header=}" "ctrl-t" "the import header leaves ctrl-t to the key list"
expect_has "$(file_of fzf.keys.1)" $'import selected\033[0m\n- \033[33m\033[1mctrl-t\033[22;33m import with tags' "the import key list names ctrl-t after enter"
expect_has "$(file_of fzf.args)" $'\033[36m\033[1mleft\033[22;36m select\033[0m  │  \033[35m\033[1mright\033[22;35m deselect\033[0m' "the import header colors each key"
expect_has "$(file_of fzf.args)" "--header-border=line" "a line separates the import legend from the list"
expect_has "$(file_of fzf.args)" $'--header=\033[2m\033[1m?\033[22;2m All shortcuts\033[0m  │  ' "the import legend starts with ?"
expect_has "$(keys_of 1)" "shift-right deselect all" "the import key list shows every key"
expect_has "$(keys_of 1)" "- ✓ is already in sx" "the import key list explains the check mark"
expect_eq "$(file_of fzf.count)" "2" "the import list opens again until ESC"
new_rows="$(grep '^○   ' "$HOME/fzf.in.1" | awk '{ print $2 }')"
expect_eq "$new_rows" "$(printf '%s\n' "$new_rows" | sort -f)" "new rows are sorted by alias"
expect_eq "$(printf '%s\n' "$new_rows" | sed -n 1p)" "10.0.0.13" "the sort starts at the lowest alias"
done_rows="$(grep '^○ ✓' "$HOME/fzf.in.2" | awk '{ print $3 }')"
expect_eq "$done_rows" "$(printf '%s\n' "$done_rows" | sort -f)" "rows with a check mark are sorted by alias"
expect_eq "$(tail -1 "$HOME/fzf.in.1" | awk '{ print $2, $3 }')" "✓ app-old" "a destination sx already has sits at the bottom with a check mark"
run list
for want in "webapp " "webapp-2 " "10.0.0.5 " "10.0.0.6 " "bob " "carol " "dave " "eve " "frank " "10.0.0.13 " "list-2 " "gina " "pi-2 "; do
  expect_has "$OUT" "$want" "import adds ${want% }"
done
for skip in "multi" "knownalias" "app-old-" "bad" "sshpass" "keygen"; do
  expect_lacks "$OUT" "$skip" "import skips $skip"
done
expect_eq "$(printf '%s\n' "$OUT" | grep -c '198.51.100.230')" "1" "a repeated destination is imported once"
expect_eq "$(printf '%s\n' "$OUT" | grep -c 'webapp@198.51.100.229')" "1" "an already saved destination is not imported again, also with -p 22"
expect_eq "$(resolved pi-2 hostname)" "10.0.0.15" "an alias taken in the main ssh config gets a suffix"
expect_eq "$(resolved webapp hostname)" "198.51.100.230" "the newest destination gets the plain alias"
expect_eq "$(resolved 10.0.0.5 port)" "2222" "import keeps -p"
expect_eq "$(resolved bob user)" "bob" "import keeps -l"
expect_eq "$(resolved dave port)" "2200" "import reads ssh:// URLs"
expect_eq "$(resolved eve proxyjump)" "bastion" "import keeps -J"
expect_has "$(config)" "IdentityFile ~/.ssh/id_ed25519" "import keeps -i"
expect_eq "$(resolved frank port)" "22" "an option argument is not read as a port"
rm -f "$HOME/fzf.count"
before="$(config)"
run import
expect_out "already imported" "a second import finds nothing new"
expect_eq "$(config)" "$before" "a second import adds nothing"
expect_eq "$(grep -c '^○   ' "$HOME/fzf.in.1")" "0" "a second import shows only rows with a check mark"
expect_has "$(file_of fzf.args)" "--header-label= sx import: add hosts from history " "the import list names its mode"
expect_has "$(file_of fzf.args)" "--no-clear " "the import list keeps its screen, so ENTER does not flash the shell"

# ssh keeps the first value of a repeated option, before or after the host.
fresh
printf '%s\n' 'ssh -p 2300 -p 2400 hank@10.0.0.16' 'ssh ivy@10.0.0.17 -p 2500 -p 2600' > "$SX_HISTFILE"
fzf_script "- ."
run import
expect_eq "$(resolved hank port)" "2300" "import keeps the first -p before the host"
expect_eq "$(resolved ivy port)" "2500" "import keeps the first -p after the host"

fresh_with_history
echo '^○   bob ' > "$HOME/fzf.toggle"
run import
filled=$'\033[33m◉\033[0m'
filled_re=$'^\033\\[33m◉'
expect_has "$(file_of fzf.args)" "--ansi " "import lets fzf show the colored circle"
expect_eq "$(grep -c "$filled_re" "$HOME/fzf.redraw.1")" "1" "left redraws one selected row"
expect_has "$(file_of fzf.redraw.1)" "$filled   bob " "left marks the selected row with a filled circle in the theme's yellow"
expect_eq "$(grep -c '^○' "$HOME/fzf.redraw.1")" "$(( $(grep -c . "$HOME/fzf.in.1") - 1 ))" "left keeps the other rows empty"
expect_eq "$(grep -c '◉' "$HOME/fzf.redraw.0")" "0" "right on the last selected row leaves every row empty"
expect_eq "$(grep -c "$filled_re" "$HOME/fzf.redraw.all")" "$(grep -c . "$HOME/fzf.in.1")" "shift-left marks every row with a filled circle"

fresh_with_history
fzf_script "- ^○   (bob|carol) " "- ^○   dave "
run import
expect_out "imported 2 host(s)" "the first pick imports the two selected rows"
expect_out "imported 1 host(s)" "a second pick in the same list imports more"
expect_eq "$(grep -c '^○ ✓' "$HOME/fzf.in.2")" "2" "the reopened list marks the imported rows"
expect_eq "$(tail -2 "$HOME/fzf.in.2" | grep -c '^○ ✓')" "2" "the reopened list puts the imported rows last"
run list
expect_eq "$(printf '%s\n' "$OUT" | awk '{ print $1 }' | sort | tr '\n' ' ')" "bob carol dave " "only the selected hosts are imported"

fresh_with_history
# zsh writes a metafied byte as 0x83 plus the byte, which is not valid UTF-8.
printf ': 1700000021:0;echo caf\xc3\xa9 \x83\xa2\n' >> "$SX_HISTFILE"
cp "$SX_HISTFILE" "$HOME/history.orig"
# Not 600, which mktemp gives anyway.
chmod 640 "$SX_HISTFILE"
fzf_script "ctrl-x ^○   (bob|carol) "
LC_ALL=en_US.UTF-8 run_in $'y\n' import
expect_out "deleted 2 line(s)" "ctrl-x in import deletes the history lines of the selected rows"
LC_ALL=C grep -v -e 'ssh -l bob' -e 'carol@' "$HOME/history.orig" > "$HOME/history.want" || true
if cmp -s "$SX_HISTFILE" "$HOME/history.want"; then ok "ctrl-x keeps every other history line byte for byte"
else fail "ctrl-x keeps every other history line byte for byte ($(diff "$HOME/history.want" "$SX_HISTFILE" | head -5))"; fi
expect_eq "$(cat "$SX_HISTFILE.bak")" "$(cat "$HOME/history.orig")" "ctrl-x keeps the old history in .bak"
expect_eq "$(find "$SX_HISTFILE" -perm 640)" "$SX_HISTFILE" "ctrl-x keeps the mode of the history file"
expect_lacks "$(file_of fzf.in.2)" "carol" "the reopened list drops the deleted rows"
expect_eq "$(config)" "" "ctrl-x imports nothing"

fresh_with_history
fzf_script "ctrl-x ^○   bob "
run_in $'n\n' import
expect_out "kept the history" "ctrl-x asks before it deletes"
expect_eq "$(cat "$SX_HISTFILE")" "$(cat "$FIXTURES/zsh_history")" "answering no keeps the history"
expect_eq "$(file_of .zsh_history.bak)" "" "answering no writes no .bak"

fresh_with_history
fzf_script "ctrl-x !"
run import
expect_status 0 "ctrl-x on an empty filter does not stop import"
expect_eq "$(file_of fzf.count)" "2" "ctrl-x on an empty filter reopens the list"
expect_lacks "$OUT" "kept the history" "ctrl-x on an empty filter asks nothing"

fresh
mkdir "$HOME/hist"
export SX_HISTFILE="$HOME/hist/.zsh_history"
cp "$FIXTURES/zsh_history" "$SX_HISTFILE"
printf 'stale\n' > "$SX_HISTFILE.bak"
chmod 444 "$SX_HISTFILE.bak"
chmod 555 "$HOME/hist"
fzf_script "ctrl-x ^○   bob "
run_in $'y\n' import
chmod 755 "$HOME/hist"
expect_err "could not update" "a failed .bak copy says so"
expect_eq "$(cat "$SX_HISTFILE")" "$(cat "$FIXTURES/zsh_history")" "a failed .bak copy leaves the history alone"
expect_lacks "$OUT" "deleted" "a failed .bak copy claims no delete"

fresh_with_history
run add app-old webapp@198.51.100.229
fzf_script "ctrl-x ^○ ✓ app-old +webapp@198.51.100.229"$'\t'
run_in $'y\n' import
expect_out "deleted 1 line(s)" "ctrl-x on a row with a check mark deletes its history line"
expect_lacks "$(cat "$SX_HISTFILE")" "ssh webapp@198.51.100.229"$'\n' "the deleted destination is gone from the history"
expect_has "$(cat "$SX_HISTFILE")" "ssh -p 22 webapp@198.51.100.229" "a row with another port stays in the history"
expect_has "$(config)" "Host app-old" "ctrl-x on a row with a check mark keeps the saved host"

fresh
mkdir "$HOME/dotfiles"
cp "$FIXTURES/zsh_history" "$HOME/dotfiles/zsh_history"
ln -s "$HOME/dotfiles/zsh_history" "$SX_HISTFILE"
fzf_script "ctrl-x ^○   bob "
run_in $'y\n' import
expect_eq "$( [[ -L "$SX_HISTFILE" ]] && echo link)" "link" "ctrl-x keeps a symlinked history a symlink"
expect_lacks "$(cat "$HOME/dotfiles/zsh_history")" "bob" "ctrl-x writes through a symlinked history"

fresh
run import
expect_status 1 "import without a history file exits 1"
expect_err "no history file" "import without a history file says so"
