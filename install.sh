#!/usr/bin/env bash
# Symlink sx into a bin dir on PATH. Safe to re-run.
#
#   ./install.sh              create/refresh the symlink
#   ./install.sh --dry-run    show what would happen, change nothing
#   ./install.sh --uninstall  remove the symlink, if it points at this clone
#
# SX_BIN_DIR overrides the target dir (default ~/.local/bin).
set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/sx"
BIN_DIR="${SX_BIN_DIR:-$HOME/.local/bin}"
DEST="$BIN_DIR/sx"

DRY_RUN=false
UNINSTALL=false
case "${1:-}" in
  "") ;;
  --dry-run) DRY_RUN=true ;;
  --uninstall) UNINSTALL=true ;;
  *) echo "usage: $0 [--dry-run|--uninstall]" >&2; exit 1 ;;
esac

if $UNINSTALL; then
  # Only remove our own link, so uninstalling from a second clone leaves the real install alone.
  if [[ -L "$DEST" && "$(readlink "$DEST")" == "$SRC" ]]; then
    rm "$DEST"
    echo "remove $DEST"
  else
    echo "skip   $DEST (not a link to $SRC)"
  fi
  exit 0
fi

if [[ -L "$DEST" && "$(readlink "$DEST")" == "$SRC" ]]; then
  echo "ok     $DEST"
elif [[ -e "$DEST" && ! -L "$DEST" ]]; then
  echo "skip   $DEST (a real file is in the way, move it first)" >&2
  exit 1
elif $DRY_RUN; then
  echo "would  $DEST -> $SRC"
else
  mkdir -p "$BIN_DIR"
  ln -sfn "$SRC" "$DEST"
  echo "link   $DEST -> $SRC"
fi

for dep in fzf ssh scp; do
  command -v "$dep" >/dev/null || echo "warn   $dep not found on PATH, sx needs it" >&2
done

case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *) echo "warn   $BIN_DIR is not on PATH" >&2 ;;
esac
