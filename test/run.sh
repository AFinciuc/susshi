#!/usr/bin/env bash
# sx test suite. No fzf, no network and no real ~/.ssh needed.
#
#   test/run.sh            run everything
#   test/run.sh -v         show every assertion, not just failures
#   test/run.sh NAME...    run only the files in test/feature whose name holds NAME
#
# test/lib holds the stubs and helpers every feature file shares. The files in
# test/feature run in the order of their number, in this shell, so they share
# the counters. Each starts with fresh or a fresh_with_* helper, so one also
# runs on its own.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC2034 # test/lib and test/feature read these.
{
  SX="$ROOT/sx"
  FIXTURES="$ROOT/test/fixtures"
  REAL_SSH="$(command -v ssh)"
  VERBOSE=false
}
FILTERS=()
# shellcheck disable=SC2034 # test/lib/assert.sh reads VERBOSE.
for arg in "$@"; do
  case "$arg" in
    -v) VERBOSE=true ;;
    *) FILTERS+=("$arg") ;;
  esac
done

PASS=0
FAIL=0
WORK="$(mktemp -d "${TMPDIR:-/tmp}/sx-test.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

for lib in assert stubs helpers; do
  # shellcheck source=/dev/null
  source "$ROOT/test/lib/$lib.sh"
done

wanted() {
  local name
  [[ ${#FILTERS[@]} -gt 0 ]] || return 0
  for name in "${FILTERS[@]}"; do
    [[ "$(basename "$1")" != *"$name"* ]] || return 0
  done
  return 1
}

for file in "$ROOT"/test/feature/*.sh; do
  wanted "$file" || continue
  # shellcheck source=/dev/null
  source "$file"
  # Some files cd into a local dir; the next one starts from the repo again.
  cd "$ROOT"
done

echo
if [[ "$FAIL" -eq 0 ]]; then
  echo "all $PASS passed"
else
  echo "$FAIL failed, $PASS passed"
  exit 1
fi
