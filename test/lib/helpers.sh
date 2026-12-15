# shellcheck shell=bash
# Each test gets a clean fake HOME. ssh finds ~ through the passwd entry, so
# the ssh config here uses absolute paths and sx gets it through SX_SSH_CONFIG.
fresh() {
  export HOME="$WORK/home.$PASS.$FAIL.$RANDOM"
  mkdir -p "$HOME/.ssh"
  export SX_CONFIG="$HOME/.ssh/config.d/susshi"
  export SX_SSH_CONFIG="$HOME/.ssh/config"
  export SX_HISTFILE="$HOME/.zsh_history"
  unset GHOSTTY_BIN_DIR
  export TERM=xterm-256color SX_GHOSTTY_APP="$HOME/no-ghostty-app"
  # The fzf stub needs no terminal; a test sets SX_TTY=0 for the no-terminal path.
  export SX_TTY=1
  # ssh -G would otherwise name the real ~/.ssh/known_hosts.
  printf 'Include %s\n\nHost knownalias\n  HostName 9.9.9.9\n\nHost pi\n  HostName 8.8.8.8\n\nHost *\n  UserKnownHostsFile %s\n' \
    "$SX_CONFIG" "$HOME/.ssh/known_hosts" > "$SX_SSH_CONFIG"
}

# fresh_with_host ALIAS TARGET [OPTIONS...]: a clean HOME with one host added.
fresh_with_host() { fresh; run add "$@"; }
# A clean HOME whose zsh history holds the fixture's ssh calls.
fresh_with_history() { fresh; cp "$FIXTURES/zsh_history" "$SX_HISTFILE"; }
# write_config < FILE: the sx config as if written by hand.
write_config() { mkdir -p "$(dirname "$SX_CONFIG")"; cat > "$SX_CONFIG"; }

# run ARGS...: one sx call with no stdin. run_in INPUT ARGS...: with stdin.
run() { run_in "" "$@"; }
run_in() {
  local input="$1"
  shift
  # The || keeps set -e from stopping the suite on an expected failure.
  STATUS=0
  OUT="$(printf '%s' "$input" | "$SX" "$@" 2>"$WORK/err")" || STATUS=$?
  ERR="$(cat "$WORK/err")"
}

fzf_script() { printf '%s\n' "$@" > "$HOME/fzf.script"; }
# The local dir that put and get start in, with a dir site and a file a:b.txt.
local_cwd() { mkdir -p "$WORK/cwd/site"; : > "$WORK/cwd/a:b.txt"; cd "$WORK/cwd"; }
# What ssh makes of an alias, through the include sx writes.
resolved() { ssh -G -F "$SX_SSH_CONFIG" "$1" 2>/dev/null | awk -v k="$2" '$1 == k { print $2; exit }'; }
config() { cat "$SX_CONFIG" 2>/dev/null || true; }
file_of() { cat "$HOME/$1" 2>/dev/null || true; }
# keys_of N: the ? pane of fzf call N without its colors and bold.
keys_of() { sed 's/\x1b\[[0-9;]*m//g' "$HOME/fzf.keys.$1" 2>/dev/null || true; }
