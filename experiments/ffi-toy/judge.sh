#!/usr/bin/env bash
# Audit: required, frozen. The judge: the verdict on the agent's files for the
# problem in this folder, laid out as README-infrastructure.md says
# ("Problem layout").
#
# Usage: ./judge.sh AGENT_DIR [--paranoid]
#   AGENT_DIR     a copy of this folder holding the agent's files (the agent
#                 entries in the file lists). Nothing else is read from it. "."
#                 judges this folder's own agent files.
#   --paranoid    also re-check the proofs with five independent kernels (about
#                 35 s instead of about 12 s). Use it for a real audit.
#
# The audited commit is this repository's HEAD: run it with the commit a human
# read checked out, and compare the hash it prints with your record.
#
# Steps (plan and reasons: notes/sandbox-plan.md):
#   1. every frozen file (the file lists: files-infrastructure.txt and
#      files-problem.txt) is in HEAD and unchanged, staged or not, and every
#      tracked file is listed, so the judge that runs and the files judged are
#      the ones committed in HEAD;
#   2. two trees, each holding only the file lists' entries for the "judge"
#      tree: the human ones from this folder, the agent ones from AGENT_DIR.
#      No other file, build output or untracked file gets in;
#   3. CheckLakefile.lean and CheckImplementation.lean, in tree a, before
#      anything is built: lean/lakefile.toml holds only allowed settings, so
#      every lean the build starts parses as the check does and loads no
#      plugin; and the implementation file (lean/Implementation.lean) uses
#      only allowed syntax, so building it runs no agent code and the
#      compiled code follows the definition;
#   4. lake comparator, in tree a: the solution proves the challenge's
#      theorems, using only the axioms permitted in lean/comparator.json. The
#      challenge imports no agent file, so its statements are elaborated
#      before any agent code runs; the implementation is a definition hole;
#   5. lake comparator with lean/comparator-binding.json, in tree b (fresh, so
#      nothing built in step 4 is reused): the solution's implementation is
#      the implementation file's, so the proofs are about the code build.sh
#      compiles.
# Steps 3-5 read or build agent-written files, so they run inside srt with
# sandbox/judge.json: no network, writes only in the tree. Each first fixes
# the Lean tools to the release lean/lean-toolchain pins and checks their
# versions (LEAN_PIN in sandbox/common.sh). (Notes: notes/writable-tree.md.)
set -euo pipefail

if [ $# -lt 1 ] || [ $# -gt 2 ]; then
  echo "usage: $0 AGENT_DIR [--paranoid]"; exit 2
fi
AGENT="$1"
case "${2:-}" in
  "")         PARANOID=""; MODE="kernel only" ;;
  --paranoid) PARANOID="--paranoid"; MODE="paranoid: kernel plus five independent checkers" ;;
  *)          echo "usage: $0 AGENT_DIR [--paranoid]"; exit 2 ;;
esac

HERE="$(cd "$(dirname "$0")" && pwd)"
source "$HERE/sandbox/common.sh"

# 1. The audited judge and files.
check_srt
check_clean
echo "audited commit: $COMMIT"
echo "agent's folder: $(realpath "$AGENT")"

# 2. Two trees.
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
for t in a b; do
  build_tree judge "$WORK/$t" "$AGENT"
done

# 3. The allowlists, on the Lake configuration and the implementation file.
echo "== CheckLakefile.lean, CheckImplementation.lean"
in_sandbox_lean "$HERE/sandbox/judge.json" "$WORK/a" \
  "cd lean && lean --run ../CheckLakefile.lean && lean --run ../CheckImplementation.lean Implementation.lean"

# 4. The comparator: the proofs.
echo "== lake comparator $PARANOID"
in_sandbox_lean "$HERE/sandbox/judge.json" "$WORK/a" "cd lean && lake comparator $PARANOID"

# 5. The comparator again: the binding.
echo "== lake comparator --config comparator-binding.json"
in_sandbox_lean "$HERE/sandbox/judge.json" "$WORK/b" \
  "cd lean && lake comparator --config comparator-binding.json"

echo "JUDGE PASSED ($MODE)"
