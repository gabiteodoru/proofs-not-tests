#!/usr/bin/env bash
# Audit: required, frozen. Builds build/libtoy.so (the library Python loads)
# and build/test_shim (a C driver for valgrind).
#
# Usage: ./build.sh AUDITED_HASH AGENT_DIR
#   Same arguments as audit.sh. The build uses the same tree the audit judges:
#   this folder as in AUDITED_HASH plus the agent's two files from AGENT_DIR,
#   so the library comes from what was audited and judged, not from the working
#   tree. It builds agent-written Lean, so it runs inside srt with
#   sandbox/judge.json; only the two outputs are copied out.
set -euo pipefail

if [ $# -ne 2 ]; then
  echo "usage: $0 AUDITED_HASH AGENT_DIR"; exit 2
fi
HASH="$1"; AGENT="$2"

HERE="$(cd "$(dirname "$0")" && pwd)"
REL="$(git -C "$HERE" rev-parse --show-prefix)"     # this folder, relative to the repo root
source "$HERE/sandbox/common.sh"

check_srt
check_hash "$HASH"
check_unchanged "$HASH" build.sh sandbox/common.sh sandbox/judge.json

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
export_toy "$HASH" "$WORK/t"
copy_agent_files "$AGENT" "$WORK/t"

# Inside the sandbox, in the tree:
# 1. Lean -> C. Builds only the implementation: the library needs nothing else,
#    and the proofs are checked by audit.sh.
# 2. C -> objects. The generated Lean C compiles with leanc (Lean's bundled
#    clang); the shim needs libc headers that leanc's sysroot lacks, so gcc.
# 3. Link. The stock static runtime (libleanrt.a) can't go into a shared
#    library (it uses local-exec TLS), so we link the toolchain's
#    libleanshared.so (about 230 MB on disk, about 21 MB resident in practice).
# 4. C test driver for valgrind.
in_sandbox "$HERE/sandbox/judge.json" "$WORK/t" '
set -eu
P=$(lean --print-prefix)
mkdir -p build
(cd lean && lake build Toy.Categorize:c)
leanc -c -fPIC -O2 lean/.lake/build/ir/Toy/Categorize.c -o build/Categorize.o
gcc -c -fPIC -O2 -Wall -I"$P/include" c/toy_shim.c -o build/toy_shim.o
gcc -shared -o build/libtoy.so build/Categorize.o build/toy_shim.o \
  -L"$P/lib/lean" -lleanshared -Wl,-rpath,"$P/lib/lean"
gcc -O1 -g -Wall c/test_shim.c -o build/test_shim -Lbuild -ltoy -Wl,-rpath,"\$ORIGIN"
'

# Outputs of a build that ran agent code: copy them only if they are regular
# files, not symlinks (cp would follow one to any file the user can read).
mkdir -p "$HERE/build"
for f in libtoy.so test_shim; do
  if [ -L "$WORK/t/build/$f" ] || [ ! -f "$WORK/t/build/$f" ]; then
    echo "build output $f is not a regular file"; exit 1
  fi
  cp "$WORK/t/build/$f" "$HERE/build/"
done
echo "built build/libtoy.so and build/test_shim"
