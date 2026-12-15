# shellcheck shell=bash
# The zsh completion that sx --zsh prints.

# Completes saved aliases, with user@host as the description, and the
# commands of COMMANDS. It reads sx list on each TAB, so a new host shows up at once.
zsh_completion() {
  local name about
  cat <<'EOF'
_sx() {
  local -a hosts cmds w
  local line
  for line in ${(f)"$(command sx list 2>/dev/null)"}; do
    w=(${=line})
    hosts+=("$w[1]:$w[2]")
  done
  cmds=(
EOF
  while IFS='|' read -r name _ about; do
    printf "    '%s:%s'\n" "$name" "$about"
  done <<< "$COMMANDS"
  cat <<'EOF'
  )
  if (( CURRENT == 2 )); then
    _describe -t hosts 'host' hosts
    _describe -t commands 'command' cmds
  elif [[ $words[2] == put ]]; then
    _files
  elif [[ $words[2] == get && ( CURRENT == 3 || ( CURRENT == 4 && $words[3] == -r ) ) ]]; then
    _describe -t hosts 'host' hosts
  fi
}
compdef _sx sx
EOF
}
