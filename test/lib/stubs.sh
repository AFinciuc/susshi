# shellcheck shell=bash
# Stubs on PATH. fzf follows $HOME/fzf.script, one line per call:
# "KEY PATTERN" prints KEY (for --expect, "-" means ENTER) and the input lines
# matching PATTERN; without a line for this call it acts like ESC.
mkdir -p "$WORK/bin"
cat > "$WORK/bin/fzf" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
# --filter, as numbered_lines uses it, keeps the lines whose first field holds
# the query, ignoring case. It is no picker, so it does not count as a call.
for arg in "$@"; do
  [[ "$arg" == --filter=* ]] || continue
  awk -F'\t' -v q="${arg#--filter=}" 'index(tolower($1), tolower(q))'
  exit 0
done
n=$(( $(cat "$HOME/fzf.count" 2>/dev/null || echo 0) + 1 ))
echo "$n" > "$HOME/fzf.count"
args="$*"
# One line per call, also when an argument such as --header holds a newline.
printf '%s\n' "${args//$'\n'/ }" >> "$HOME/fzf.args"
input="$(cat)"
printf '%s\n' "$input" > "$HOME/fzf.in.$n"
# fzf.keys.N holds what the ? pane of call N shows, and fzf.info.N what the
# host pane shows for the first row. The label tells the host lists which.
for arg in "$@"; do
  [[ "$arg" == --preview=* ]] || continue
  FZF_PREVIEW_LABEL=' shortcuts ' sh -c "${arg#--preview=}" > "$HOME/fzf.keys.$n"
  quoted="'$(printf '%s\n' "$input" | head -1 | awk -F'\t' '{ print $NF }')'"
  preview="${arg#--preview=}"
  FZF_PREVIEW_LABEL=' host ' sh -c "${preview//\{-1\}/$quoted}" > "$HOME/fzf.info.$n"
done
# With $HOME/fzf.toggle, run the left binding's reload as if the first row
# matching that pattern were selected, then with nothing selected.
if [[ -f "$HOME/fzf.toggle" ]]; then
  for arg in "$@"; do
    [[ "$arg" == --bind=left:select+*reload-sync:* ]] || continue
    data="$(printf '%s\n' "$input" | grep -E -- "$(cat "$HOME/fzf.toggle")" | head -1 | cut -f2)"
    cmd="${arg#*+reload-sync:}"
    # bash 3.2 keeps quotes in a replacement literally, so quote via a variable.
    quoted="'$data'"
    cmd="${cmd//\{+2\}/$quoted}"
    FZF_SELECT_COUNT=1 sh -c "$cmd" > "$HOME/fzf.redraw.1"
    FZF_SELECT_COUNT=0 sh -c "$cmd" > "$HOME/fzf.redraw.0"
  done
  # shift-left's reload with every row selected.
  for arg in "$@"; do
    [[ "$arg" == --bind=shift-left:select-all+*reload-sync:* ]] || continue
    data="$(printf '%s\n' "$input" | cut -f2 | sed "s/.*/'&'/" | tr '\n' ' ')"
    cmd="${arg#*+reload-sync:}"
    cmd="${cmd//\{+2\}/$data}"
    FZF_SELECT_COUNT="$(printf '%s\n' "$input" | grep -c .)" sh -c "$cmd" > "$HOME/fzf.redraw.all"
  done
fi
instr="$(sed -n "${n}p" "$HOME/fzf.script" 2>/dev/null || true)"
[[ -n "$instr" ]] || exit 130
key="${instr%% *}"
pat="${instr#* }"
# "switch NAME" is #NAME and ENTER: the enter binding prints the mark, and the
# filter matches no row.
if [[ "$key" == switch ]]; then echo "sx-switch#$pat"; exit 1; fi
case " $* " in *" --expect="*) if [[ "$key" == - ]]; then echo; else echo "$key"; fi ;; esac
# Real fzf prints a key only when --expect names it, so a script that presses
# another key fails.
if [[ "$key" == ctrl-* ]]; then
  expect=""
  for arg in "$@"; do [[ "$arg" != --expect=* ]] || expect="${arg#--expect=}"; done
  [[ ",$expect," == *",$key,"* ]] || { echo "fzf stub: $key is not in --expect" >&2; exit 2; }
fi
# PATTERN "!" is a key pressed while the filter matches no row.
[[ "$pat" != '!' ]] || exit 1
# PATTERN "~" is ENTER in a list of pick_tags or tag_hosts with nothing selected:
# their become command prints nothing and exits 0.
[[ "$pat" != '~' ]] || exit 0
sel="$(printf '%s\n' "$input" | grep -E -- "$pat")" || exit 1
case " $* " in
  *" --multi "*) printf '%s\n' "$sel" ;;
  *) printf '%s\n' "$sel" | head -1 ;;
esac
EOF
cat > "$WORK/bin/ssh" <<EOF
#!/usr/bin/env bash
set -euo pipefail
if [[ "\${1:-}" == -G ]]; then exec "$REAL_SSH" "\$@"; fi
opts=""
localcmd=""
while [[ "\${1:-}" == -o || "\${1:-}" == -O ]]; do
  [[ "\$2" != LocalCommand=* ]] || localcmd="\${2#LocalCommand=}"
  opts="\$opts \$1 \$2"; shift 2
done
[[ "\$opts" != *" -O "* ]] || exit 0
if [[ "\${1:-}" == -- ]]; then shift; else echo "ssh called without --" >> "\$HOME/ssh.log"; fi
printf '%s\n' "\$TERM" > "\$HOME/ssh.term"
printf '%s\n' "\$*" >> "\$HOME/ssh.log"
# A remote command runs through a real sh in \$HOME/remote, the fake server home,
# after the noise a server's rc files may print. \$HOME/ssh.ok, when present, holds
# how many remote commands may still succeed; after that the connection is gone.
if [[ \$# -ge 2 ]]; then
  printf '%s\n' "\$opts" >> "\$HOME/ssh.opts"
  if [[ -e "\$HOME/ssh.ok" ]]; then
    left=\$(cat "\$HOME/ssh.ok")
    [[ "\$left" -gt 0 ]] || exit 255
    echo \$((left - 1)) > "\$HOME/ssh.ok"
  fi
  echo "Welcome to the server"
  # With \$HOME/ssh.garbage the server answers without running the command.
  [[ ! -e "\$HOME/ssh.garbage" ]] || exit 0
  cd "\$HOME/remote" && exec sh -c "\$2"
fi
# An interactive login: with \$HOME/ssh.refuse the server refuses it, otherwise
# LocalCommand runs, as real ssh does after a login.
if [[ -e "\$HOME/ssh.refuse" ]]; then echo "Permission denied (publickey)." >&2; exit 255; fi
[[ -z "\$localcmd" ]] || sh -c "\$localcmd"
EOF
cat > "$WORK/bin/scp" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf '[%s]' "$@" >> "$HOME/scp.log"
echo >> "$HOME/scp.log"
if [[ -e "$HOME/scp.fail" ]]; then echo "scp: failed" >&2; exit 1; fi
EOF
# ghostty acts like Ghostty 1.4, or like an older one without +ssh when
# $HOME/ghostty.old exists.
cat > "$WORK/bin/ghostty" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
[[ ! -e "$HOME/ghostty.old" ]] || exit 1
[[ "$*" != "+ssh --help" ]] || exit 0
# Logs the call without the -o pairs, which go to ssh, and runs LocalCommand.
args=("$1"); shift
while [[ "${1:-}" == -o ]]; do
  [[ "$2" != LocalCommand=* ]] || sh -c "${2#LocalCommand=}"
  shift 2
done
printf '%s\n' "${args[*]} $*" >> "$HOME/ghostty.log"
EOF
chmod +x "$WORK/bin/"*
# The zsh completion calls `sx list`, which must be the copy under test.
ln -s "$SX" "$WORK/bin/sx"
export PATH="$WORK/bin:$PATH"
