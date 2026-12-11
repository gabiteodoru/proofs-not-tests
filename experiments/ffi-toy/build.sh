#!/usr/bin/env bash
# Audit: required, frozen. Builds build/libtoy.so (the library Python loads)
# and build/test_shim (a C driver for valgrind).
#
# Usage: ./build.sh AGENT_DIR
#   AGENT_DIR as for audit.sh. The build uses the file lists' entries for the
#   "build" tree: the human ones from this folder, the agent ones from
#   AGENT_DIR, the same agent files the audit judges. Like audit.sh, it stops
#   if any frozen file differs from HEAD or a tracked file isn't listed, and
#   it checks the implementation file with CheckImplementation.lean before
#   building it, so no agent code runs during the build and the library gets
#   the definition the audit judged. After the Lean build, CheckBuild.lean
#   checks the compiler's records for the implementation, a second layer in
#   case the first check has a gap that runs no code. It still runs inside srt
#   with sandbox/judge.json (in case the checks have a gap); only the two
#   outputs are copied out.
set -euo pipefail

if [ $# -ne 1 ]; then
  echo "usage: $0 AGENT_DIR"; exit 2
fi
AGENT="$1"

HERE="$(cd "$(dirname "$0")" && pwd)"
source "$HERE/sandbox/common.sh"

check_srt
check_clean
echo "audited commit: $COMMIT"

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
build_tree build "$WORK/t" "$AGENT"

# Inside the sandbox, in the tree. First the Lean tools are fixed to the
# release lean/lean-toolchain pins, and their versions checked (LEAN_PIN in
# sandbox/common.sh); the same release does the allowlist, Lean -> C and leanc.
# 0. The Lake configuration and the implementation file pass their allowlists
#    (before anything is built).
# 1. Lean -> C. Builds only the export wrapper and the implementation it
#    imports: the library needs nothing else, and the proofs are checked by
#    audit.sh. Then CheckBuild.lean reads the built implementation's records
#    (kernel constants, compiled code, compiler attributes) and stops the
#    build unless they belong to its own declarations in the forms Lean makes
#    (notes/post-build-check.md).
# 2. C -> objects. The generated Lean C compiles with leanc (Lean's bundled
#    clang); the shim needs libc headers that leanc's sysroot lacks, so gcc.
# 3. Link. The stock static runtime (libleanrt.a) can't go into a shared
#    library (it uses local-exec TLS), so we link the toolchain's
#    libleanshared.so (about 230 MB on disk, about 21 MB resident in practice).
# 4. C test driver for valgrind.
in_sandbox_lean "$HERE/sandbox/judge.json" "$WORK/t" '
set -eu
cd lean
lean --run ../CheckLakefile.lean
lean --run ../CheckImplementation.lean Implementation.lean
P=$(lean --print-prefix)
mkdir -p ../build
lake build Toy.Export:c
lean --run ../CheckBuild.lean
leanc -c -fPIC -O2 .lake/build/ir/Implementation.c -o ../build/Implementation.o
leanc -c -fPIC -O2 .lake/build/ir/Toy/Export.c -o ../build/Export.o
cd ..
gcc -c -fPIC -O2 -Wall -I"$P/include" c/toy_shim.c -o build/toy_shim.o
gcc -shared -o build/libtoy.so build/Implementation.o build/Export.o build/toy_shim.o \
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
