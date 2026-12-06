#!/usr/bin/env bash
# Evidence, not frozen. Runs CheckImplementation.lean on every case in
# attacks/allowlist/ and on a few byte-level cases made here, and compares each
# verdict with the case's first line:
#   -- expect: accept
#   -- expect: reject TEXT     (TEXT must appear in the checker's output)
# Usage: ./allowlist_tests.sh [-j JOBS]    (default 8 cases at a time)
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
JOBS=8
if [ "${1:-}" = "-j" ]; then JOBS="$2"; fi

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
cp "$HERE"/attacks/allowlist/*.lean "$WORK/"

# Byte-level cases: the text rules in CheckImplementation.lean's checkText.
printf -- '-- expect: reject control byte 13\r\ndef f : Nat := 1\r\n' > "$WORK/bytes-crlf.lean"
printf -- '\xef\xbb\xbf-- expect: reject byte order mark\ndef f : Nat := 1\n' > "$WORK/bytes-bom.lean"
printf -- '-- expect: reject byte order mark\ndef f : String := "\xef\xbb\xbf"\n' > "$WORK/bytes-bom-inside.lean"
printf -- '-- expect: reject control byte 9\ndef f : Nat :=\t1\n' > "$WORK/bytes-tab.lean"
printf -- '-- expect: reject control byte 0\ndef f : Nat := 1 -- \x00\n' > "$WORK/bytes-nul.lean"
printf -- '-- expect: reject not valid UTF-8\ndef f : Nat := 1 -- \xff\n' > "$WORK/bytes-invalid-utf8.lean"

run_case() {
  local f="$1" work="$2" here="$3"
  local expect out code verdict
  expect="$(head -n 1 "$f" | tr -d '\r' | sed -e 's/^\xef\xbb\xbf//' -e 's/^-- expect: //')"
  set +e
  out="$(cd "$here" && timeout 60 lean --run CheckImplementation.lean "$f" 2>&1)"
  code=$?
  set -e
  case "$expect" in
    accept) [ $code -eq 0 ] && verdict=PASS || verdict=FAIL ;;
    reject\ *)
      local text="${expect#reject }"
      if [ $code -eq 1 ] && [[ "$out" == *"$text"* ]]; then verdict=PASS; else verdict=FAIL; fi ;;
    *) verdict="FAIL (no expect line)" ;;
  esac
  local name; name="$(basename "$f" .lean)"
  {
    printf '%s %s (exit %s)\n' "$verdict" "$name" "$code"
    if [ "$verdict" != PASS ]; then
      printf '     expected: %s\n     got: %s\n' "$expect" "$(printf '%s' "$out" | head -n 3)"
    fi
  } > "$work/out/$name.txt"
}
export -f run_case

mkdir "$WORK/out"
ls "$WORK"/*.lean | xargs -P "$JOBS" -I{} bash -c 'run_case "$1" "$2" "$3"' _ {} "$WORK" "$HERE"
cat "$WORK"/out/*.txt > "$WORK/results.txt"
cat "$WORK/results.txt"
total=$(grep -cE '^(PASS|FAIL)' "$WORK/results.txt" || true)
failed=$(grep -c '^FAIL' "$WORK/results.txt" || true)
echo "$((total - failed)) of $total cases as expected"
[ "$failed" -eq 0 ]
