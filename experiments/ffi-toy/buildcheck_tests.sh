#!/usr/bin/env bash
# Evidence, not frozen. Tests CheckBuild.lean: for every case in
# attacks/buildcheck/, and for the placeholder lean/Implementation.lean, builds
# a copy of lean/ with the case as Implementation.lean, as build.sh does
# (lake build Toy.Export:c), then runs CheckBuild.lean on the result, and
# compares the verdict with the case's first line:
#   -- expect: accept
#   -- expect: reject TEXT     (TEXT must appear in the checker's output)
# The cases are built directly, without CheckLakefile.lean and
# CheckImplementation.lean, which reject the forgeries before anything is
# built, and without LEAN_ABORT_ON_PANIC, so that a forgery whose build panics
# stands in for one that builds cleanly. Not in srt: the cases are ours (one
# runs code at build time, by design). Notes: notes/post-build-check.md.
# Usage: ./buildcheck_tests.sh [-j JOBS]    (default 4 cases at a time)
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
JOBS=4
if [ "${1:-}" = "-j" ]; then JOBS="$2"; fi

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/cases" "$WORK/out"
cp "$HERE"/attacks/buildcheck/*.lean "$WORK/cases/"
{ echo '-- expect: accept'; cat "$HERE/lean/Implementation.lean"; } > "$WORK/cases/placeholder.lean"

run_case() {
  local f="$1" work="$2" here="$3"
  local name expect out code verdict dir
  name="$(basename "$f" .lean)"
  expect="$(head -n 1 "$f" | sed -e 's/^-- expect: //')"
  dir="$work/$name"
  mkdir "$dir"
  tar cf - -C "$here" --exclude=.lake lean | tar xf - -C "$dir"
  cp "$f" "$dir/lean/Implementation.lean"
  set +e
  out="$(cd "$dir/lean" && timeout 300 lake build Toy.Export:c 2>&1)"
  code=$?
  if [ $code -eq 0 ]; then
    out="$(cd "$dir/lean" && timeout 120 lean --run "$here/CheckBuild.lean" 2>&1)"
    code=$?
  else
    out="build failed: $(printf '%s' "$out" | grep -m 3 -i 'error')"
    code="build $code"
  fi
  set -e
  case "$expect" in
    accept) [ "$code" = 0 ] && verdict=PASS || verdict=FAIL ;;
    reject\ *)
      if [ "$code" = 1 ] && [[ "$out" == *"${expect#reject }"* ]]; then verdict=PASS; else verdict=FAIL; fi ;;
    *) verdict="FAIL (no expect line)" ;;
  esac
  {
    printf '%s %s (exit %s)\n' "$verdict" "$name" "$code"
    printf '%s\n' "$out" | sed 's/^/     /'
    if [ "$verdict" != PASS ]; then printf '     expected: %s\n' "$expect"; fi
  } > "$work/out/$name.txt"
}
export -f run_case

ls "$WORK"/cases/*.lean | xargs -P "$JOBS" -I{} bash -c 'run_case "$1" "$2" "$3"' _ {} "$WORK" "$HERE"
cat "$WORK"/out/*.txt > "$WORK/results.txt"
cat "$WORK/results.txt"
total=$(grep -cE '^(PASS|FAIL)' "$WORK/results.txt" || true)
failed=$(grep -c '^FAIL' "$WORK/results.txt" || true)
echo "$((total - failed)) of $total cases as expected"
[ "$failed" -eq 0 ]
