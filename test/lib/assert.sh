# shellcheck shell=bash
# Counts each check; only a failure prints, unless VERBOSE.

ok() { PASS=$((PASS + 1)); if $VERBOSE; then printf '  ok    %s\n' "$1"; fi; return 0; }
fail() { FAIL=$((FAIL + 1)); printf '  FAIL  %s\n' "$1"; return 0; }

expect_status() { if [[ "$STATUS" == "$1" ]]; then ok "$2"; else fail "$2 (status $STATUS, want $1; stderr: $ERR)"; fi; }
expect_out()    { if [[ "$OUT" == *"$1"* ]]; then ok "$2"; else fail "$2 (stdout: $OUT)"; fi; }
expect_err()    { if [[ "$ERR" == *"$1"* ]]; then ok "$2"; else fail "$2 (stderr: $ERR)"; fi; }
expect_eq()     { if [[ "$1" == "$2" ]]; then ok "$3"; else fail "$3 (got: $1, want: $2)"; fi; }
expect_has()    { if [[ "$1" == *"$2"* ]]; then ok "$3"; else fail "$3 (missing '$2' in: $1)"; fi; }
expect_lacks()  { if [[ "$1" != *"$2"* ]]; then ok "$3"; else fail "$3 (found '$2' in: $1)"; fi; }
