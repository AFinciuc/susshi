# shellcheck shell=bash
echo "tags"
fresh_with_host prod-db p@10.0.0.1
run add web w@10.0.0.2
fzf_script "ctrl-e ^web "
run_in $'\n\n\n\n'
expect_lacks "$(config)" "# sx: tags" "edit without any tag writes no tags"
rm -f "$HOME/fzf.count" "$HOME/fzf.script"
run_in $'PROD\n\n' tags
expect_out "saved tag PROD" "sx tags without a tag asks for a new one"
expect_has "$(config)" $'# sx: tag PROD\n\nHost prod-db' "a new tag goes above the first Host block"
expect_eq "$(top_of_config)" "$(header)" "a new tag stays below the header"
expect_eq "$(raw_config | grep -c '^# Managed by sx')" "1" "a new tag keeps one header"
expect_lacks "$(config)" "PROD confirm" "a new tag does not ask before a connect by default"
expect_eq "$(file_of fzf.count)" "1" "sx tags opens the list after the first tag"
expect_has "$(file_of fzf.in.1)" "PROD   0 host(s)" "the tag list shows how many hosts have the tag"
expect_has "$(file_of fzf.args)" "--header-label= sx tags: manage tags " "the tag list names its mode"
expect_has "$(keys_of 1)" "ctrl-n new" "the tag key list names ctrl-n"
expect_has "$(file_of fzf.args)" "--preview-label= shortcuts " "the tag key list is labeled shortcuts"
rm -f "$HOME/fzf.count"
fzf_script "- ^PROD "
run_in $'\ny\n' tags
expect_has "$(config)" "# sx: tag PROD confirm" "y at the confirm question makes the tag ask"
expect_has "$(file_of fzf.in.2)" "0 host(s), asks before connect or upload" "the tag list shows a tag that asks"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-n !"
run_in $'WEB\n\n' tags
expect_has "$(config)" $'# sx: tag PROD confirm\n# sx: tag WEB\n\nHost prod-db' "ctrl-n adds a tag, sorted by name"
# A pattern without a match makes the stub exit 1, as fzf does.
before="$(config)"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-n ^nomatch"
run_in $'NEW\n\n' tags
expect_has "$(config)" "# sx: tag NEW" "ctrl-n adds a tag when the filter matches none"
printf '%s\n' "$before" > "$SX_CONFIG"
rm -f "$HOME/fzf.count" "$HOME/fzf.args"
fzf_script "ctrl-e ^WEB "
run_in $'\n\n' tags
expect_out "saved tag WEB" "ctrl-e edits a tag, as it edits a host"
expect_has "$(file_of fzf.args)" "--expect=ctrl-e," "the tag list takes ctrl-e"
expect_has "$(keys_of 1)" "enter, ctrl-e edit" "the tag key list names ctrl-e"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-e ^prod-db " "- ^. (WEB|PROD) "
run_in $'\n\n\n\n'
expect_has "$(file_of fzf.in.2)" "○ PROD   0 host(s), asks before connect or upload"$'\tPROD' "ctrl-e lists every tag to pick from"
expect_has "$(file_of fzf.args)" "--multi" "the tags of ctrl-e are a multi-select list"
expect_has "$(file_of fzf.args)" "--bind=left-click:toggle+transform-query(" "a click selects or deselects a row"
expect_has "$(config)" $'  User p\n  # sx: tags PROD,WEB' "ctrl-e writes the picked tags into the block"
expect_eq "$(resolved prod-db hostname)" "10.0.0.1" "ssh still reads a block with tags"
rm -f "$HOME/fzf.count" "$HOME/fzf.args"
fzf_script "ctrl-e ^prod-db "
run_in $'\n\n\n\n'
plain="$(sed 's/\x1b\[[0-9;]*m//g' "$HOME/fzf.in.2")"
expect_has "$plain" "◉ PROD" "the tag list starts with the tags of the host selected"
expect_has "$plain" "◉ WEB" "every tag of the host starts selected"
expect_has "$(file_of fzf.args)" "--sync --bind=start:pos(1)+select+pos(2)+select+first" "fzf selects the tags of the host on start"
expect_has "$(config)" $'  User p\n  # sx: tags PROD,WEB' "ESC in the tag list keeps the tags"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-e ^web " "- ~"
run_in $'\n\n\n\n'
expect_lacks "$(sed -n '/^Host web$/,/^$/p' "$SX_CONFIG")" "# sx: tags" "ENTER with no tag selected clears the tags"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-e ^web " "- ^. WEB "
run_in $'\n\n\n\n'
run list
expect_eq "$OUT" $'prod-db   p@10.0.0.1   PROD,WEB   confirm\nweb       w@10.0.0.2   WEB' "list shows the tags, and confirm for a tag that asks"
run list prod
expect_eq "$OUT" "prod-db   p@10.0.0.1   PROD,WEB   confirm" "list TAG keeps only the hosts with that tag, ignoring case"
run list WEB
expect_eq "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')" "2" "list TAG keeps every host with that tag"
run list ACC
expect_status 1 "list with an unknown tag exits 1"
expect_err "unknown tag ACC; tags: PROD, WEB" "list with an unknown tag names the tags"
run list a b
expect_status 1 "list takes at most one tag"
run --zsh
if command -v zsh >/dev/null; then
  got="$(printf '%s\n' "$OUT" | zsh -f -c 'compdef() { :; }; eval "$(cat)"
    _describe() { print -l -- "${(@P)4}"; }; words=(sx p); CURRENT=2; _sx' 2>&1)"
  expect_has "$got" "prod-db:p@10.0.0.1" "completion offers an alias with its target"
  expect_has "$got" "tags:manage tags" "completion offers sx tags"
fi
run --info prod-db
plain="$(printf '%s\n' "$OUT" | sed 's/\x1b\[[0-9;]*m//g')"
expect_has "$plain" "- tags: PROD, WEB" "--info shows the tags of the host"
expect_has "$OUT" $'\033[31mPROD\033[0m' "--info shows a tag that asks in red"
expect_lacks "$OUT" $'\033[31mWEB' "--info shows a tag that does not ask in the normal color"

rm -f "$HOME/fzf.count"
fzf_script "- ^prod-db " "- ^prod-db " "- ^web "
run_in $'n\n'
expect_eq "$(file_of ssh.log)" "" "n at the tag question does not connect"
expect_out "not connected" "n at the tag question says so"
run_in $'y\n'
expect_eq "$(file_of ssh.log)" "prod-db" "y at the tag question connects"
expect_has "$(config)" $'  User p\n  # sx: tags PROD,WEB\n  # sx: last login' "a connect keeps the tags"
run
expect_eq "$(sed -n 2p "$HOME/ssh.log")" "web" "a host without a tag that asks connects without a question"

mkdir -p "$WORK/prod"
: > "$WORK/prod/f.txt"
cd "$WORK/prod" || exit 1
mkdir -p "$HOME/remote"
rm -f "$HOME/fzf.count"
fzf_script "- ^prod-db "
run_in $'n\n' put f.txt
expect_eq "$(file_of scp.log)" "" "n at the tag question runs no upload"
expect_out "not uploaded" "a refused upload says so"
rm -f "$HOME/fzf.count"
fzf_script "- ^prod-db " "ctrl-u !"
run_in $'y\n' put f.txt
expect_has "$(file_of scp.log)" "[--][./f.txt][prod-db:/" "y at the tag question uploads"
run get prod-db logs/app.log
expect_eq "$(sed -n 2p "$HOME/scp.log")" "[--][prod-db:logs/app.log][./]" "get from a host with a tag that asks asks nothing"

rm -f "$HOME/fzf.count"
fzf_script "- ^PROD "
run_in $'LIVE\n\n' tags
expect_has "$(config)" "# sx: tag LIVE confirm" "a rename keeps the confirm setting"
expect_has "$(config)" $'  User p\n  # sx: tags LIVE,WEB' "a rename reaches the hosts with the tag"
expect_lacks "$(config)" "PROD" "a rename leaves no trace of the old name"
rm -f "$HOME/fzf.count"
before="$(config)"
fzf_script "- ^LIVE "
run_in $'WEB\n' tags
expect_err "the tag WEB already exists" "a rename to an existing tag fails"
expect_eq "$(config)" "$before" "a refused rename leaves the file alone"
for bad in ELEVENCHARS A,B; do
  rm -f "$HOME/fzf.count"
  fzf_script "ctrl-n !"
  run_in "$bad"$'\n' tags
  expect_err "not '$bad'" "sx tags refuses the name $bad"
done
expect_eq "$(config)" "$before" "refused names leave the file alone"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-n !"
run_in $'NEW\nmaybe\n' tags
expect_err "answer y or n, not 'maybe'" "sx tags refuses another confirm answer"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-n !"
run_in $'db-1!\n\n' tags
expect_out "saved tag db-1!" "a tag may hold digits and symbols"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-n !"
run_in $'TENCHARS10\n\n' tags
expect_out "saved tag TENCHARS10" "a tag may have 10 characters"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-x ^WEB "
run_in $'n\n' tags
expect_out "kept WEB" "n at the delete question keeps the tag"
expect_has "$(config)" "# sx: tag WEB" "a kept tag stays defined"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-x ^WEB "
run_in $'y\n' tags
expect_out "deleted tag WEB" "y at the delete question deletes the tag"
expect_lacks "$(config)" "WEB" "a deleted tag leaves no host"
expect_has "$(config)" $'  User p\n  # sx: tags LIVE' "a delete keeps the other tags of a host"
expect_eq "$(grep -c '# sx: tags' "$SX_CONFIG")" "1" "a host without tags left loses its tags line"

fresh_with_host a a@10.0.0.1
run_in $'1\n\n' tags
for t in 01 1.0; do
  rm -f "$HOME/fzf.count"
  fzf_script "ctrl-n !"
  run_in "$t"$'\n\n' tags
done
rm -f "$HOME/fzf.count"
fzf_script "ctrl-e ^a " "- ^. (1|01|1\.0) "
run_in $'\n\n\n\n'
rm -f "$HOME/fzf.count"
fzf_script "- ^1 "
run_in $'X\n\n' tags
expect_has "$(config)" "  # sx: tags 01,X,1.0" "a rename of 1 leaves 01 and 1.0 alone"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-x ^01 "
run_in $'y\n' tags
expect_has "$(config)" "  # sx: tags X,1.0" "a delete of 01 leaves 1.0 on the host"
expect_has "$(config)" "# sx: tag 1.0" "a delete of 01 keeps the definition of 1.0"
grep -v '^# sx: tag 1\.0$' "$SX_CONFIG" > "$WORK/cfg" && cat "$WORK/cfg" > "$SX_CONFIG"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-e ^a " "- ◉"
run_in $'\n\n\n\n'
expect_has "$(sed 's/\x1b\[[0-9;]*m//g' "$HOME/fzf.in.2")" "◉ 1.0   no longer defined" "the tag list shows a tag of the host that lost its definition"
expect_has "$(config)" "  # sx: tags X,1.0" "edit with ENTER keeps the tags of the host"

fresh_with_host alpha a@10.0.0.1
run add beta b@10.0.0.2
run add gamma g@10.0.0.3
run_in $'DB\n\n' tags
rm -f "$HOME/fzf.count"
fzf_script "ctrl-n !"
run_in $'WEB\n\n' tags
rm -f "$HOME/fzf.count"
fzf_script "ctrl-e ^gamma " "- ^. DB "
run_in $'\n\n\n\n'
rm -f "$HOME/fzf.count" "$HOME/fzf.args"
fzf_script "ctrl-t ^WEB " "- (alpha|gamma) "
run tags
expect_out "WEB is now on 2 host(s)" "ctrl-t in sx tags says how many hosts have the tag"
expect_has "$(keys_of 1)" "ctrl-t pick hosts" "the tag key list names ctrl-t"
expect_has "$(file_of fzf.in.2)" "○ beta" "ctrl-t lists every host to pick from"
expect_has "$(file_of fzf.args)" "--header-label= hosts with tag WEB " "the host list names the tag"
expect_has "$(sed -n '/^Host alpha$/,/^$/p' "$SX_CONFIG")" "  # sx: tags WEB" "ctrl-t gives a selected host the tag"
expect_has "$(sed -n '/^Host gamma$/,/^$/p' "$SX_CONFIG")" "  # sx: tags DB,WEB" "ctrl-t keeps the other tags of a host"
expect_lacks "$(sed -n '/^Host beta$/,/^$/p' "$SX_CONFIG")" "# sx: tags" "ctrl-t leaves a host that is not selected alone"
expect_has "$(file_of fzf.in.3)" "WEB   2 host(s)" "the tag list counts the new hosts"
expect_eq "$(resolved alpha hostname)" "10.0.0.1" "ssh still reads a block that ctrl-t gave a tag"
rm -f "$HOME/fzf.count" "$HOME/fzf.args"
fzf_script "ctrl-t ^WEB " "- alpha "
run tags
expect_has "$(file_of fzf.args)" "--sync --bind=start:pos(1)+select+pos(3)+select+first" "the hosts with the tag start selected"
# fzf keeps only the last --bind for a key, so a second start binding, such
# as the one of the host pane, would drop the selection.
expect_eq "$(sed -n 2p "$HOME/fzf.args" | grep -o -- '--bind=start:' | wc -l | tr -d ' ')" "1" "the host list has one start binding"
expect_has "$(sed -n 2p "$HOME/fzf.args")" "+first+transform:echo" "the start binding also sizes the host pane"
expect_has "$(sed -n '/^Host alpha$/,/^$/p' "$SX_CONFIG")" "  # sx: tags WEB" "a host that stays selected keeps the tag"
expect_has "$(sed -n '/^Host gamma$/,/^$/p' "$SX_CONFIG")" "  # sx: tags DB" "a deselected host loses only that tag"
expect_lacks "$(config)" "DB,WEB" "a deselected host has no trace of the tag"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-t ^WEB " "- ~"
run tags
expect_lacks "$(config)" "tags WEB" "ENTER with no host selected takes the tag off every host"
expect_eq "$(grep -c '# sx: tags' "$SX_CONFIG")" "1" "a host without tags left loses its tags line"
before="$(config)"
rm -f "$HOME/fzf.count"
fzf_script "ctrl-t ^WEB "
run tags
expect_eq "$(config)" "$before" "ESC in the host list changes nothing"

fresh_with_history
fzf_script "ctrl-t ^○   bob "
run import
expect_err "no tags yet" "ctrl-t in import without any tag says so"
expect_lacks "$(config)" "Host bob" "ctrl-t without any tag imports nothing"
fresh_with_history
run_in $'WEB\n\n' tags
rm -f "$HOME/fzf.count"
fzf_script "ctrl-t ^○   bob " "- ^○   carol "
run_in $'WEB\n' import
expect_out "imported 1 host(s) with tags WEB" "ctrl-t in import names the tags"
expect_has "$(keys_of 1)" "ctrl-t import with tags" "the import key list names ctrl-t"
expect_has "$(sed -n '/^Host bob$/,/^$/p' "$SX_CONFIG")" "  # sx: tags WEB" "ctrl-t imports the host with the tags"
expect_lacks "$(sed -n '/^Host carol$/,/^$/p' "$SX_CONFIG")" "# sx: tags" "ENTER in import gives no tags"
