# shellcheck shell=bash
echo "get browser"
# scp lines without the -o pairs, whose ControlPath differs per run.
scp_line() { sed -n "${1}p" "$HOME/scp.log" | sed 's/\[-o\]\[[^]]*\]//g'; }
fresh_with_host webapp u@1.1.1.1
R="$HOME/remote"
WEIRD="it's \$(touch pwned)"
mkdir -p "$R/logs/old" "$R/$WEIRD" "$R/locked"
# The path pwd prints, without the double / that a TMPDIR ending in / leaves.
R="$(cd "$R" && pwd)"
: > "$R/logs/app.log"; : > "$R/logs/x[1].log"; : > "$R/logs/x1.log"; : > "$R/.env"; : > "$R/$WEIRD/x"
local_cwd
# browse STEP...: one sx get with a fresh fzf count. fzf call 1 picks webapp,
# so call 2 is the home list. A browser row is "MARK NAME<tab>NAME", so a ^
# in a STEP anchors at the tab before the second NAME.
browse() {
  local steps=() s
  for s in "$@"; do steps+=("${s/ ^/ [[:space:]]}"); done
  rm -f "$HOME/fzf.count"; fzf_script "- ^webapp " ${steps[@]+"${steps[@]}"}; run get
}

rm -f "$HOME/fzf.count" "$HOME/fzf.script" "$HOME/fzf.args"
run get
expect_has "$(sed -n 1p "$HOME/fzf.args")" "--prompt=download> " "sx get opens the host picker"
expect_eq "$(file_of fzf.count)" "1" "a cancelled host pick opens no browser"
expect_has "$(file_of fzf.args)" "--header-label= sx get: pick a host " "the get host picker is labeled"
expect_has "$(file_of fzf.args)" $'--header=\033[2m\033[1m?\033[22;2m All shortcuts\033[0m  │  ' "the get host picker legend starts with ?"
expect_has "$(file_of fzf.keys.1)" $'\033[95m\033[1m#sx\033[22;95m connect' "the get host picker lists the switches"
rm -f "$HOME/fzf.count" "$HOME/fzf.args"
fzf_script "switch remove"
run get nomatch
expect_has "$(sed -n 2p "$HOME/fzf.args")" "sx remove: delete hosts" "#remove in the get host picker opens the remove list, also with TEXT"
rm -f "$HOME/fzf.script"
rm -f "$HOME/fzf.count" "$HOME/fzf.args"
fzf_script "- ^webapp "
run get webapp
expect_has "$(sed -n 1p "$HOME/fzf.args")" "--query=webapp" "sx get TEXT pre-fills the host picker"
expect_lacks "$(sed -n 1p "$HOME/fzf.args")" "--select-1" "sx get TEXT never picks a host by itself"
rm -f "$HOME/fzf.args"

browse "- ^logs/$" "- ^app.log$" "ctrl-d ^app.log$"
expect_status 0 "a browser download exits 0"
expect_has "$(file_of fzf.args)" "download to: $PWD" "the browser shows where a download goes"
expect_has "$(sed -n 2p "$HOME/fzf.args")" "--header-label= sx get: pick what to download " "the get browser is labeled"
expect_err "sx: downloaded to $PWD" "a browser download says where it went"
expect_eq "$(cut -f2 "$HOME/fzf.in.2")" "../"$'\n'"$WEIRD/"$'\nlocked/\nlogs/\n.env' "the home list has ../, dirs with a /, dotfiles and no rc noise"
expect_eq "$(grep -c '^○ ' "$HOME/fzf.in.2")" "5" "every browser row starts with an empty circle"
expect_has "$(sed -n 2p "$HOME/fzf.args")" "--bind=left:select+transform-query(" "left selects an entry in the browser and redraws the list"
expect_has "$(keys_of 2)" "shift-left select all" "the browser key list shows the select keys"
expect_lacks "$(keys_of 2)" "tab select" "the browser key list no longer names tab"
expect_eq "$(file_of fzf.in.4)" "$(file_of fzf.in.3)" "ENTER on a file keeps the dir open"
expect_eq "$(scp_line 1)" "[-r][--][webapp:$R/logs/app.log][./]" "ctrl-d downloads the entry by its absolute path"
expect_has "$(file_of ssh.opts)" "ControlPath=" "listings share one master connection"
expect_has "$(sed -n 1p "$HOME/scp.log")" "[-o][ControlPath=" "scp reuses the master connection"
expect_has "$(file_of fzf.args)" "--bind=?:toggle-preview --preview-window=hidden,wrap,29 " "? toggles the key list in the browser, as wide as its longest line"
expect_has "$(file_of fzf.args)" "--preview-label= shortcuts " "the browser key list is labeled shortcuts"
expect_has "$(file_of fzf.keys.2)" $'\033[33m\033[1mctrl-d\033[22;33m download\033[0m\n' "the browser key list shows ctrl-d in bold on its own line, without a colon"
expect_has "$(keys_of 2)" "shift-down half a page down" "the browser key list shows the half-page keys"

printf '%s' $'\tlocked/$' > "$HOME/fzf.toggle"
browse
expect_has "$(file_of fzf.redraw.1)" $'\033[33m◉\033[0m locked/\tlocked/' "left marks the selected entry in the browser"
expect_eq "$(grep -c '^○ ' "$HOME/fzf.redraw.1")" "4" "left marks only the selected entry"
rm -f "$HOME/fzf.toggle"

browse "- ^logs/$" "ctrl-d ^(\.\./|app\.log|old/)$"
expect_eq "$(scp_line 2)" "[-r][--][webapp:$R/logs/app.log][webapp:$R/logs/old][./]" "ctrl-d downloads every picked entry, but never ../"

browse "- ^it" "- ^\.\./$" "ctrl-d ^\.env$"
expect_eq "$(cut -f2 "$HOME/fzf.in.3")" "../"$'\n'"x" "a dir with a quote and \$() in its name opens"
expect_eq "$([[ -e "$R/pwned" || -e "$R/$WEIRD/pwned" ]] && echo yes || echo no)" "no" "a dir name never runs as code"
expect_eq "$(scp_line 3)" "[-r][--][webapp:$R/.env][./]" "../ goes back up"

browse "- ^logs/$" "ctrl-d ^x\[1\]\.log$"
expect_eq "$(scp_line 4)" "[-r][--][webapp:$R/logs/x\\[1\\].log][./]" "glob characters in a name reach scp escaped"

chmod 000 "$R/locked"
browse "- ^locked/$"
expect_err "cannot open $R/locked" "a dir that cannot be opened says so"
expect_eq "$(file_of fzf.in.3)" "$(file_of fzf.in.2)" "a dir that cannot be opened shows the last dir again"
expect_status 0 "ESC in the browser exits 0"
expect_eq "$(wc -l < "$HOME/scp.log" | tr -d ' ')" "4" "ESC in the browser runs no scp"
chmod 755 "$R/locked"

echo 1 > "$HOME/ssh.ok"
browse "- ^app"
expect_status 1 "a lost connection in the browser exits 1"
expect_err "lost the connection to webapp" "a lost connection says so once instead of looping"
rm -f "$HOME/ssh.ok"

echo 0 > "$HOME/ssh.ok"
browse
expect_status 1 "a failed first listing exits 1"
expect_err "cannot list the home dir on webapp" "a failed first listing says so"
rm -f "$HOME/ssh.ok"

: > "$HOME/ssh.garbage"
browse
expect_status 1 "a listing without the marker exits 1"
expect_err "unexpected listing from webapp" "a listing without the marker says so"
rm -f "$HOME/ssh.garbage"

browse "- ^(logs/|\.env)$"
expect_eq "$(file_of fzf.in.3)" "$(file_of fzf.in.2)" "ENTER on several entries keeps the dir open"

browse "- ^logs/$" "ctrl-d ^\.\./$"
expect_eq "$(file_of fzf.in.4)" "$(file_of fzf.in.3)" "ctrl-d on only ../ keeps the dir open"
expect_eq "$(wc -l < "$HOME/scp.log" | tr -d ' ')" "4" "ctrl-d on only ../ downloads nothing"

mkdir "$R/empty"
rm -f "$HOME/fzf.count"
fzf_script "- ^webapp " "- [[:space:]]empty/$" "ctrl-u ^nomatch"
run put "$WORK/cwd/site"
expect_eq "$(scp_line 5)" "[-r][--][$WORK/cwd/site][webapp:$R/empty/]" "ctrl-u uploads into an empty dir"
rmdir "$R/empty"

run add webapp-2 u@2.2.2.2
rm -f "$HOME/fzf.count" "$HOME/fzf.script"
run get webapp logs/app.log
expect_eq "$(file_of fzf.count)" "" "an exact alias downloads without the picker"
expect_eq "$(scp_line 6)" "[--][webapp:logs/app.log][./]" "an exact alias wins over a longer one that contains it"
run get -r webapp
expect_status 1 "get -r without a REMOTE path exits 1"
expect_err "-r needs an <alias> and a <path>" "get -r without a REMOTE path says why"
