#!/usr/bin/env bash
# Evidence, not frozen. Runs CheckLakefile.lean on each case below, a Lake
# configuration made here in a folder of its own, and compares the verdict
# with the expected one: "accept", or "reject TEXT" (TEXT must appear in the
# checker's output).
# Usage: ./lakefile_tests.sh
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
pass=0; total=0

# check NAME EXPECT TOML: write TOML as DIR/lakefile.toml (unless TOML is
# "-"), run the checker on DIR, compare. Extra files: put them in DIR first.
check() {
  local name="$1" expect="$2" toml="$3" dir="$WORK/$1" out code verdict
  mkdir -p "$dir"
  [ "$toml" = "-" ] || printf '%s\n' "$toml" > "$dir/lakefile.toml"
  set +e
  out="$(cd "$HERE" && timeout 60 lean --run CheckLakefile.lean "$dir" 2>&1)"
  code=$?
  set -e
  case "$expect" in
    accept) [ $code -eq 0 ] && verdict=PASS || verdict=FAIL ;;
    reject\ *)
      if [ $code -eq 1 ] && [[ "$out" == *"${expect#reject }"* ]]; then verdict=PASS; else verdict=FAIL; fi ;;
  esac
  total=$((total + 1))
  if [ $verdict = PASS ]; then pass=$((pass + 1)); fi
  printf '%s %s (exit %s)\n' $verdict "$name" $code
  if [ $verdict != PASS ]; then
    printf '     expected: %s\n     got: %s\n' "$expect" "$(printf '%s' "$out" | head -n 3)"
  fi
}

B='name = "Toy"'

check toy accept "$(cat "$HERE/lean/lakefile.toml")"
check minimal accept "$B"
check options-table-form accept "$B
[leanOptions]
autoImplicit = true"
check options-dotted-key accept "$B
leanOptions.autoImplicit = false"

# Settings passed to lean, or code run in the build.
check more-lean-args "reject \`moreLeanArgs\` is not an allowed key" "$B
moreLeanArgs = [\"-DautoImplicit=true\"]"
check weak-lean-args "reject \`weakLeanArgs\` is not an allowed key" "$B
weakLeanArgs = [\"--plugin=x\"]"
check more-server-options "reject \`moreServerOptions\` is not an allowed key" "$B
moreServerOptions = { autoImplicit = true }"
check plugins "reject \`plugins\` is not an allowed key" "$B
plugins = [\"x\"]"
check dynlibs "reject \`dynlibs\` is not an allowed key" "$B
dynlibs = [\"x\"]"
check precompile "reject \`precompileModules\` is not an allowed key" "$B
precompileModules = true"
check require "reject \`require\` is not an allowed key" "$B
[[require]]
name = \"x\"
path = \"x\""
check snake-case "reject \`more_lean_args\` is not an allowed key" "$B
more_lean_args = [\"--plugin=x\"]"
check lean-exe "reject \`lean_exe\` is not an allowed key" "$B
[[lean_exe]]
name = \"x\""

# Options other than the listed ones, at the top and per library.
check option-other "reject \`leanOptions.maxRecDepth\` is not an allowed key" "$B
leanOptions = { autoImplicit = false, maxRecDepth = 7 }"
check option-dotted "reject \`leanOptions.pp\` is not an allowed key" "$B
leanOptions = { pp.all = true }"
check option-wrong-type "reject \`leanOptions.autoImplicit\` has the wrong type" "$B
leanOptions = { autoImplicit = \"false\" }"
check lib-options "reject \`lean_lib.leanOptions\` is not an allowed key" "$B
[[lean_lib]]
name = \"Toy\"
leanOptions = { autoImplicit = true }"
check lib-more-lean-args "reject \`lean_lib.moreLeanArgs\` is not an allowed key" "$B
[[lean_lib]]
name = \"Toy\"
moreLeanArgs = [\"--plugin=x\"]"
check lib-not-table "reject \`lean_lib\` must hold only tables" "$B
lean_lib = [\"Toy\"]"
check targets-not-strings "reject \`defaultTargets\` must hold only strings" "$B
defaultTargets = [1]"

# The file itself.
check missing "reject missing" -
mkdir -p "$WORK/lean-file"; echo 'import Lake' > "$WORK/lean-file/lakefile.lean"
check lean-file "reject a lakefile.lean is present" "$B"
check no-parse "reject doesn't parse" "$B
name ="
check duplicate-key "reject doesn't parse" "$B
name = \"Other\""

echo "$pass of $total cases as expected"
[ "$pass" -eq "$total" ]
