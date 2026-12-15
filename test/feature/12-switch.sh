# shellcheck shell=bash
echo "switch lists"
fresh_with_host webapp u@1.1.1.1
config_with_tag="$(printf '# sx: tag WEB\n\n%s' "$(config)")"
printf '%s\n' "$config_with_tag" > "$SX_CONFIG"
cp "$FIXTURES/zsh_history" "$SX_HISTFILE"
# switch_args N: the header label and prompt of fzf call N.
switch_args() { sed -n "${1}p" "$HOME/fzf.args" | grep -oE -- '--(header-label|prompt)=[^-]*' | tr '\n' ' '; }
rm -f "$HOME/fzf.count" "$HOME/fzf.args"
fzf_script "ctrl-n ."
run_in $'added\nu\n2.2.2.2\n\n'
expect_eq "$(resolved added hostname)" "2.2.2.2" "ctrl-n in the host picker adds a host"
expect_eq "$(file_of fzf.count)" "3" "after ctrl-n come the tag list and the picker again"
rm -f "$HOME/fzf.count" "$HOME/fzf.args"
fzf_script "ctrl-n !"
run_in $'unmatched\nu\n3.3.3.3\n\n'
expect_eq "$(resolved unmatched hostname)" "3.3.3.3" "ctrl-n adds a host when the filter matches none"
printf '%s\n' "$config_with_tag" > "$SX_CONFIG"
rm -f "$HOME/fzf.count" "$HOME/fzf.args"
fzf_script "switch tags" "switch remove" "switch import" "switch sx"
run
expect_status 0 "a list switched to with #NAME exits 0 on ESC"
expect_has "$(switch_args 1)" "--prompt=ssh> " "the switch starts in the host picker"
expect_has "$(switch_args 2)" "sx tags: manage tags" "#tags in the host picker opens the tag list"
expect_has "$(switch_args 3)" "sx remove: delete hosts" "#remove in the tag list opens the remove list"
expect_has "$(switch_args 4)" "sx import: add hosts from history" "#import in the remove list opens the import list"
expect_has "$(switch_args 5)" "--prompt=ssh> " "#sx in the import list opens the host picker again"
for n in 1 2 3 4; do
  expect_has "$(sed -n "${n}p" "$HOME/fzf.args")" "--bind=enter:transform:case {q} in \#sx|\#import|\#tags|\#get|\#put|\#remove) " "list $n binds #NAME to enter"
  expect_has "$(file_of "fzf.keys.$n")" $'\033[95m\033[1m#get\033[22;95m download' "the key list of list $n names #get in the switch color"
  expect_has "$(keys_of "$n")" $'\n\ntype, then press enter:\n- #sx connect' "the key list of list $n says that a switch needs enter"
done
# The stub does not run bindings, so run the enter transform as fzf would,
# with the quoted query in place of {q}.
transform="$(sed -n '1s/.*--bind=enter:transform:\(case .* echo accept ;; esac\).*/\1/p' "$HOME/fzf.args")"
enter_on() { local quoted="'$1'"; sh -c "${transform//\{q\}/$quoted}"; }
expect_eq "$(enter_on '#get')" "print(sx-switch#get)+accept" "enter on #get prints the switch mark"
expect_eq "$(enter_on ':get')" "accept" "enter on :get is a plain query"
# shellcheck disable=SC2016 # the \$ is text to find in the binding
suggest="$(sed -n '1s/.*--bind=change:+transform:\(m=; .*change-footer(\$m)"\).*/\1/p' "$HOME/fzf.args")"
complete="$(sed -n '1s/.*--bind=tab:transform:\(case .* echo toggle+down ;; esac\).*/\1/p' "$HOME/fzf.args")"
run_on() { local quoted="'$2'"; sh -c "${1//\{q\}/$quoted}"; }
expect_eq "$(run_on "$suggest" '#i')" "change-footer(#import)" "#i suggests #import"
expect_eq "$(run_on "$suggest" '#')" "change-footer(#sx #import #tags #get #put #remove)" "# suggests every switch"
expect_eq "$(run_on "$suggest" 'web')" "change-footer()" "a plain query has no suggestions"
expect_eq "$(run_on "$complete" '#i')" "change-query(#import)" "tab on #i fills in #import"
expect_eq "$(run_on "$complete" '#')" "" "tab on # alone fills in nothing"
expect_eq "$(run_on "$complete" '#x')" "" "tab on an unknown switch does nothing"
expect_eq "$(run_on "$complete" 'web')" "toggle+down" "tab keeps its default on a plain query"
rm -f "$HOME/fzf.count" "$HOME/fzf.args"
mkdir -p "$HOME/remote" "$HOME/tmp"
fzf_script "- ^webapp " "switch tags"
TMPDIR="$HOME/tmp" run get
expect_has "$(switch_args 3)" "sx tags: manage tags" "#tags in the get browser opens the tag list"
expect_eq "$(find "$HOME/tmp" -name 'sx.*')" "" "a switch from the get browser removes its master connection dir"
rm -f "$HOME/fzf.count" "$HOME/fzf.args"
fzf_script "switch get"
run
expect_has "$(switch_args 2)" "--prompt=download> " "#get opens the host picker of sx get"
expect_has "$(sed -n 2p "$HOME/fzf.args")" "--bind=enter:transform" "the host picker of sx get has #NAME like the other lists"

# #put browses the local files first, then the host, then the remote dir.
mkdir -p "$WORK/putdir/sub dir"
: > "$WORK/putdir/sub dir/one.txt"
: > "$WORK/putdir/sub dir/two:b.txt"
cd "$WORK/putdir" || exit 1
PUT_DIR="$PWD"
REMOTE_HOME="$(cd "$HOME/remote" && pwd)"
rm -f "$HOME/fzf.count" "$HOME/fzf.args" "$HOME/scp.log"
fzf_script "switch put" "- sub.dir/" "ctrl-u txt" "- ^webapp " "ctrl-u !"
run
expect_has "$(switch_args 2)" "sx put: pick what to upload" "#put in the host picker opens the local browser"
expect_has "$(sed -n 2p "$HOME/fzf.args")" "--multi" "the local browser selects several entries"
expect_has "$(file_of fzf.keys.2)" "#put" "the key list of the local browser names #put"
expect_has "$(sed -n 5p "$HOME/fzf.args")" "upload: 2 entries" "the remote browser shows how many entries it uploads"
expect_eq "$(sed 's/\[-o\]\[[^]]*\]//g' "$HOME/scp.log")" \
  "[--][$PUT_DIR/sub dir/one.txt][$PUT_DIR/sub dir/two:b.txt][webapp:$REMOTE_HOME/]" "#put uploads the selected files"
rm -f "$HOME/fzf.count" "$HOME/scp.log"
fzf_script "ctrl-u sub.dir/" "- ^webapp " "ctrl-u !"
run put
expect_eq "$(sed 's/\[-o\]\[[^]]*\]//g' "$HOME/scp.log")" \
  "[-r][--][$PUT_DIR/sub dir][webapp:$REMOTE_HOME/]" "sx put without a path uploads a picked dir with -r"
rm -f "$HOME/fzf.count" "$HOME/fzf.script" "$HOME/scp.log"
run put
expect_status 0 "ESC in the local browser exits 0"
expect_eq "$(file_of fzf.count)" "1" "ESC in the local browser opens no host picker"
: > $'tab\tname'
rm -f "$HOME/fzf.count"
run put
expect_lacks "$(file_of fzf.in.1)" "name" "the local browser leaves out a name with a tab"
mkdir locked
chmod 000 locked
rm -f "$HOME/fzf.count"
fzf_script "- [[:space:]]locked/$"
run put
expect_status 0 "ESC after a local dir that cannot be opened exits 0"
expect_err "cannot open $PUT_DIR/locked" "a local dir that cannot be opened says so"
expect_eq "$(file_of fzf.in.2)" "$(file_of fzf.in.1)" "a local dir that cannot be opened shows the last dir again"
chmod 755 locked
rm -f "$HOME/fzf.count"
fzf_script "ctrl-u [[:space:]]\.\./$" "- [[:space:]](locked/|sub.dir/)$"
run put
expect_eq "$(file_of fzf.in.2)" "$(file_of fzf.in.1)" "ctrl-u on only ../ keeps the local dir open"
expect_eq "$(file_of fzf.in.3)" "$(file_of fzf.in.1)" "ENTER on several local entries keeps the dir open"
expect_eq "$(file_of scp.log)" "" "neither key uploads anything"
rmdir locked

# An alias finds its block by a string compare on the first Host pattern.
fresh
printf '# sx: tag PROD confirm\n\nHost 01\n  HostName 10.0.0.1\n\nHost 1\n  HostName 10.0.0.2\n  # sx: tags PROD\n\nHost m m2\n  HostName 10.0.0.3\n' | write_config
fzf_script "- ^1 "
run_in $'n\n' 1
expect_out "not connected" "alias 1 does not take the tags of alias 01"
expect_eq "$(file_of ssh.log)" "" "a refused tag question connects to nothing"
run --info 1
expect_has "$OUT" "10.0.0.2" "--info 1 shows the block of 1"
expect_lacks "$OUT" "10.0.0.1" "--info 1 leaves out the block of 01"
run --info m
expect_has "$OUT" "HostName 10.0.0.3" "--info shows a block with several patterns"

# A key on a filter that matches nothing makes fzf exit 1; the list stays open.
for list in "|-" "|ctrl-e" "|ctrl-x" "remove|-" "remove|ctrl-x" "tags|-" "tags|ctrl-e" "tags|ctrl-t" "tags|ctrl-x"; do
  rm -f "$HOME/fzf.count"
  fzf_script "${list#*|} !"
  run ${list%|*}
  expect_eq "$(file_of fzf.count)" "2" "${list#*|} on an empty filter keeps sx ${list%|*} open"
done
printf ': 1700000000:0;ssh u@imp.example\n' > "$SX_HISTFILE"
for key in - ctrl-t ctrl-x; do
  rm -f "$HOME/fzf.count"
  fzf_script "$key !"
  run import
  expect_eq "$(file_of fzf.count)" "2" "$key on an empty filter keeps sx import open"
  expect_lacks "$OUT" "already imported" "$key on an empty filter imports nothing"
done
rm -f "$HOME/fzf.script"
