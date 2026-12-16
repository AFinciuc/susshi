# shellcheck shell=bash
echo "no terminal"
fresh
write_config <<'EOF'
# sx: tag PROD confirm

Host prod
  HostName 10.0.0.1
  User p
  # sx: tags PROD

Host web
  HostName 10.0.0.2
  User w
EOF
: > "$SX_HISTFILE"
local_cwd
last_scp() { tail -1 "$HOME/scp.log" 2>/dev/null || true; }
batch="[-o][BatchMode=yes][-o][ConnectTimeout=10]"
export SX_TTY=0

for args in "" "fake" "get" "get fake" "put" "put a:b.txt" "put a:b.txt backups" "tags" "import" "remove" "--menu"; do
  rm -f "$HOME/fzf.count"
  # shellcheck disable=SC2086 # The words of args are the arguments.
  run $args
  expect_status 1 "sx $args without a terminal exits 1"
  expect_err "no terminal: use sx list, sx get <alias> <path>" "sx $args without a terminal names the direct forms"
  expect_eq "$(file_of fzf.count)" "" "sx $args without a terminal opens no list"
done

rm -f "$HOME/fzf.count"
run_in $'db\nd\n10.0.0.3\n22\n' add
expect_status 1 "sx add with answers on stdin and tags defined exits 1 without a terminal"
expect_err "no terminal: use sx list" "sx add without a terminal names the direct forms"
expect_lacks "$(cat "$SX_CONFIG")" "Host db" "sx add without a terminal saves no host without its tags"

run list
expect_eq "$OUT" $'prod   p@10.0.0.1   PROD   confirm\nweb    w@10.0.0.2   -' "list works without a terminal"
run --info prod
expect_lacks "$OUT" $'\033' "--info without a terminal prints no colors"
expect_has "$OUT" "tags: PROD" "--info without a terminal still shows the tags"

run get web logs/a.log
expect_eq "$(last_scp)" "${batch}[--][web:logs/a.log][./]" "get with an exact alias downloads without a terminal, in batch mode"
run get fak logs/a.log
expect_status 1 "get with part of an alias exits 1 without a terminal"
expect_err "no host 'fak' (see sx list)" "get with part of an alias points to sx list"
expect_eq "$(file_of fzf.count)" "" "get with part of an alias opens no list without a terminal"

run put a:b.txt web:/tmp/
expect_eq "$(last_scp)" "${batch}[--][./a:b.txt][web:/tmp/]" "put LOCAL ALIAS:REMOTE uploads straight away, in batch mode"
expect_err "uploaded a:b.txt to web:/tmp/" "the direct put says where it went"
run put site web:
expect_eq "$(last_scp)" "[-r]${batch}[--][./site][web:]" "put of a dir to ALIAS: adds -r and goes to the home dir"
run put a:b.txt 'web:~/x'
expect_eq "$(last_scp)" "${batch}[--][./a:b.txt][web:x]" "put to ALIAS:~/x drops the ~/"
run put a:b.txt 'web:~'
expect_eq "$(last_scp)" "${batch}[--][./a:b.txt][web:]" "put to ALIAS:~ goes to the home dir"
run put a:b.txt fake:/tmp
expect_status 1 "put to an unknown alias exits 1 without a terminal"
expect_err "no host 'fake' (see sx list)" "put to an unknown alias points to sx list"
run put missing.txt web:/tmp
expect_err "no such file" "the direct put checks the local file"

lines_before="$(wc -l < "$HOME/scp.log")"
run put a:b.txt prod:/tmp
expect_status 2 "put to a host with a tag that asks exits 2 without a terminal"
expect_err "prod has the tag PROD: ask the user first, then run again with --yes" "put to a host with a tag that asks says to ask the user"
expect_eq "$(wc -l < "$HOME/scp.log")" "$lines_before" "put to a host with a tag that asks runs no scp"
run put --yes a:b.txt prod:/tmp
expect_eq "$(last_scp)" "${batch}[--][./a:b.txt][prod:/tmp]" "put --yes uploads to a host with a tag that asks"
run put --yes a:b.txt
expect_status 1 "put --yes without ALIAS:REMOTE exits 1"
expect_err "--yes needs the form sx put --yes <path> <alias>:<dir>" "put --yes without ALIAS:REMOTE says why"

export SX_TTY=1
rm -f "$HOME/fzf.count"
run_in $'n\n' put a:b.txt prod:/tmp
expect_out "not uploaded" "with a terminal the direct put still asks for a tag that asks"
expect_eq "$(file_of fzf.count)" "" "the direct put opens no list"
run_in $'y\n' put a:b.txt prod:/tmp
expect_eq "$(last_scp)" "[--][./a:b.txt][prod:/tmp]" "with a terminal the direct put runs scp without batch mode"
run --info prod
expect_has "$OUT" $'\033[31mPROD\033[0m' "--info with a terminal keeps the colors"
rm -f "$HOME/fzf.count"
run put a:b.txt fake:/tmp
expect_status 1 "with a terminal put to an unknown alias exits 1"
expect_err "no host 'fake' (see sx list)" "with a terminal a typo in the alias points to sx list"
expect_eq "$(file_of fzf.count)" "" "with a terminal a typo in the alias opens no list"
rm -f "$HOME/fzf.count"
run put a:b.txt ./c:d
expect_eq "$(file_of fzf.count)" "1" "put to ./NAME:X keeps the colon in the remote name and opens the host list"

cat >> "$SX_CONFIG" <<'EOF'

Host dev
  HostName 10.0.0.3
  User d
  # sx: tags ACC,BACKUP
EOF
run list
expect_eq "$OUT" $'dev    d@10.0.0.3   ACC,BACKUP\nprod   p@10.0.0.1   PROD         confirm\nweb    w@10.0.0.2   -' "confirm starts after the widest tags of all hosts"

run --info fake
expect_status 1 "--info of an unknown alias exits 1"
expect_err "no host 'fake' (see sx list)" "--info of an unknown alias points to sx list"
export SX_TTY=0
run tags
expect_err "sx --info <alias> shows a host, sx --help every command" "without a terminal sx names --info and --help"
run --help
expect_lacks "$OUT" "▄" "--help into a pipe prints no logo"
expect_eq "$(head -1 <<< "$OUT")" "usage: sx [<query>] | sx <command> [args]" "--help into a pipe starts with the usage line"
