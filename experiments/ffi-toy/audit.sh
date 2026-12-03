#!/usr/bin/env bash
# Audit: required, frozen. The proof audit for the toy.
#
# Usage: ./audit.sh AGENT_DIR [--paranoid]
#   AGENT_DIR     a copy of this folder holding the agent's two files,
#                 lean/Toy/Categorize.lean and lean/Solution.lean. Nothing else
#                 is read from it. "." judges this folder's own two files.
#   --paranoid    also re-check the proofs with five independent kernels (about
#                 35 s instead of about 12 s). Use it for a real audit.
#
# The audited commit is this repository's HEAD: run it with the commit a human
# read checked out, and compare the hash it prints with your record.
#
# Steps (plan and reasons: notes/sandbox-plan.md):
#   1. no frozen file in this folder (every tracked file but the agent's two)
#      differs from HEAD, staged or not, so the judge that runs and the files
#      judged are the ones committed in HEAD;
#   2. two trees, each this folder as in HEAD plus the agent's two files.
#      Every other file comes from HEAD, not from this folder, so no build
#      output or untracked file gets in;
#   3. lake comparator, in tree a: Solution.lean proves Challenge.lean's
#      theorems, using only the axioms permitted in comparator.json;
#   4. CheckChallenge.lean, in tree b (fresh, so nothing built in step 3 is
#      reused): the checks the comparator doesn't do.
# Steps 3 and 4 build agent-written Lean, and building Lean runs code, so they
# run inside srt with sandbox/judge.json: no network, writes only in the tree.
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
REL="$(git -C "$HERE" rev-parse --show-prefix)"     # this folder, relative to the repo root
source "$HERE/sandbox/common.sh"

# 1. The audited judge and files.
check_srt
check_clean
echo "audited commit: $COMMIT"
echo "agent's files:  $(realpath "$AGENT")"

# 2. Two trees.
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
for t in a b; do
  export_toy "$COMMIT" "$WORK/$t"
  copy_agent_files "$AGENT" "$WORK/$t"
done

# 3. The comparator.
echo "== lake comparator $PARANOID"
in_sandbox "$HERE/sandbox/judge.json" "$WORK/a" "cd lean && lake comparator $PARANOID"

# 4. Checks on the challenge, loaded as data.
echo "== CheckChallenge.lean"
in_sandbox "$HERE/sandbox/judge.json" "$WORK/b" \
  "cd lean && lake build --quiet Challenge && lake env lean --run ../CheckChallenge.lean"

echo "AUDIT PASSED ($MODE)"
