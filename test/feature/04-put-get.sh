# shellcheck shell=bash
echo "put and get"
fresh_with_host webapp u@1.1.1.1
local_cwd
mkdir -p "$HOME/remote/my backups"
REMOTE_HOME="$(cd "$HOME/remote" && pwd)"
# The scp calls without the -o pairs of the browser.
puts() { sed 's/\[-o\]\[[^]]*\]//g' "$HOME/scp.log"; }
fzf_script "- ^webapp " "- my.backups/" "ctrl-u !"
run put a:b.txt
expect_eq "$(puts | sed -n 1p)" "[--][./a:b.txt][webapp:$REMOTE_HOME/my backups/]" "put uploads to the dir open in the browser and guards a colon"
expect_err "sx: uploaded a:b.txt to webapp:$REMOTE_HOME/my backups" "a browser upload says where it went"
expect_has "$(file_of fzf.args)" "--expect=ctrl-u" "the put browser uploads with ctrl-u"
expect_has "$(file_of fzf.args)" "upload: a:b.txt" "the put browser shows what it uploads"
expect_lacks "$(sed -n 2p "$HOME/fzf.args")" "--multi" "the put browser selects no entries"
rm -f "$HOME/fzf.count"
fzf_script "- ^webapp " "- ^webapp " "- ^webapp "
run put site /var/www
expect_eq "$(sed -n 2p "$HOME/scp.log")" "[-r][--][./site][webapp:/var/www]" "put of a directory adds -r"
expect_err "sx: uploaded site to webapp:/var/www" "put confirms the upload"
run get webapp logs/app.log
expect_eq "$(sed -n 3p "$HOME/scp.log")" "[--][webapp:logs/app.log][./]" "get downloads to the current dir"
expect_err "sx: downloaded webapp:logs/app.log to ./" "get confirms the download"
run get -r webapp logs /tmp/x
expect_eq "$(sed -n 4p "$HOME/scp.log")" "[-r][--][webapp:logs][/tmp/x]" "get -r passes -r and an absolute path"
run put missing.txt
expect_status 1 "put of a missing file exits 1"
expect_err "no such file" "put of a missing file says so"
rm -f "$HOME/fzf.script" "$HOME/fzf.count"
run put a:b.txt
expect_status 0 "a cancelled upload exits 0"
expect_eq "$(wc -l < "$HOME/scp.log" | tr -d ' ')" "4" "a cancelled upload runs no scp"
# zsh expands "~/x" to the local home before sx sees it.
rm -f "$HOME/fzf.count"
fzf_script "- ^webapp " "- ^webapp "
run put site "$HOME/rox_backups"
expect_eq "$(tail -1 "$HOME/scp.log")" "[-r][--][./site][webapp:rox_backups]" "put maps a locally expanded ~/ to the remote home"
run put site "$HOME"
expect_eq "$(tail -1 "$HOME/scp.log")" "[-r][--][./site][webapp:]" "put maps a locally expanded ~ to the remote home"
expect_err "uploaded site to webapp:~" "put names the remote home as ~"
rm -f "$HOME/fzf.count"
fzf_script "- ^webapp " "ctrl-u ^nomatch"
run put site
expect_eq "$(puts | tail -1)" "[-r][--][./site][webapp:$REMOTE_HOME/]" "ctrl-u uploads when the filter matches nothing"
rm -f "$HOME/fzf.count"
fzf_script "- ^webapp " "ctrl-u ^my"
run put site
expect_eq "$(puts | tail -1)" "[-r][--][./site][webapp:$REMOTE_HOME/]" "ctrl-u uploads to the open dir, not to the highlighted one"
rm -f "$HOME/fzf.count"
fzf_script "- ^webapp "
run put site
expect_status 0 "ESC in the put browser exits 0"
expect_lacks "$ERR" "uploaded" "ESC in the put browser uploads nothing"
rm -f "$HOME/fzf.count"
fzf_script "- ^webapp " "ctrl-u !"
: > "$HOME/scp.fail"
run put site
expect_status 1 "a failed upload exits 1"
expect_lacks "$ERR" "uploaded" "a failed upload prints no confirmation"
rm -f "$HOME/scp.fail" "$HOME/fzf.count"
fzf_script "- ^nomatch"
run get logs/app.log
expect_status 1 "get with a path where the alias goes exits 1"
expect_err "no host matches 'logs/app.log'" "get with a path where the alias goes names it"
