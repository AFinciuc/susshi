# shellcheck shell=bash
echo "add"
fresh_with_host webapp webapp@198.51.100.230
expect_status 0 "add exits 0"
expect_eq "$(config)" $'Host webapp\n  HostName 198.51.100.230\n  User webapp' "add writes one Host block"
expect_eq "$(top_of_config)" "$(header)" "add puts the header on top of a new host file"
run add web2 w@10.0.0.9
expect_eq "$(raw_config | grep -c '^# Managed by sx')" "1" "a second add keeps one header"
expect_eq "$(resolved webapp hostname)" "198.51.100.230" "ssh resolves the alias to the host"
expect_eq "$(resolved webapp user)" "webapp" "ssh picks up the user"
expect_eq "$(resolved webapp port)" "22" "no -p leaves the default port"
expect_lacks "$ERR" "no 'Include" "no warning when the Include line is there"
expect_eq "$(stat -f %Lp "$SX_CONFIG")" "600" "the include file is mode 600"
expect_eq "$(stat -f %Lp "$(dirname "$SX_CONFIG")")" "700" "config.d is mode 700"

run add staging deploy@10.0.0.5 -p 2222
expect_eq "$(resolved staging port)" "2222" "-p sets the port"
expect_has "$(cat "$SX_CONFIG.bak")" "Host webapp" "the previous version stays in .bak"
expect_lacks "$(cat "$SX_CONFIG.bak")" "Host staging" ".bak holds the version before the write"
run add bare example.org
expect_eq "$(resolved bare hostname)" "example.org" "add without a user works"

before="$(config)"
reject() {
  local label="$1"
  shift
  run add "$@"
  expect_status 1 "add rejects $label"
  expect_eq "$(config)" "$before" "a rejected add leaves the file alone ($label)"
}
reject "an existing alias" webapp x@1.2.3.4
reject "a subcommand as alias" list x@1.2.3.4
reject "a space in the alias" "a b" x@1.2.3.4
reject "a wildcard alias" "web*" x@1.2.3.4
reject "a newline in the host" x $'u@1.2.3.4\nProxyCommand evil'
reject "a host that is an option" x "u@-oProxyCommand=evil"
reject "a bad user" x "a;b@1.2.3.4"
reject "port 0" x u@1.2.3.4 -p 0
reject "port 70000" x u@1.2.3.4 -p 70000
reject "a non-numeric port" x u@1.2.3.4 -p abc
reject "a missing host" x

# Without arguments sx asks each field.
fresh
run_in $'web\ndeploy\n10.0.0.5\n2222\n' add
expect_status 0 "add without arguments exits 0"
expect_eq "$(config)" $'Host web\n  HostName 10.0.0.5\n  User deploy\n  Port 2222' "add without arguments writes the answers"
expect_eq "$(file_of fzf.count)" "" "without tags, add opens no tag list"
run_in $'web\ndb\nroot\nbad host\n10.0.0.6\n\n' add
expect_err "alias 'web' already exists" "add names a taken alias"
expect_err "host 'bad host' is not a valid" "add names a bad host"
expect_eq "$(resolved db hostname)" "10.0.0.6" "add asks a rejected field again"
expect_eq "$(resolved db port)" "22" "ENTER takes port 22"
before="$(config)"
run_in $'x\n\n' add
expect_out "not added" "an empty required field cancels"
expect_eq "$(config)" "$before" "a cancelled add leaves the file alone"
printf '# sx: tag WEB\n\n%s\n' "$(config)" > "$SX_CONFIG"
fzf_script "- ^. WEB "
run_in $'tagged\nu\n1.1.1.1\n\n' add
expect_has "$(config)" $'Host tagged\n  HostName 1.1.1.1\n  User u\n  Port 22\n  # sx: tags WEB' "add saves the picked tags"

fresh
: > "$SX_SSH_CONFIG"
run add webapp webapp@198.51.100.230
expect_err "no 'Include ~/.ssh/config.d/susshi' line" "add warns when the Include line is missing"
