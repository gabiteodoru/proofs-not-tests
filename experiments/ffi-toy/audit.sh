#!/usr/bin/env bash
# Audit: required, frozen. The proof audit for the toy.
#
# Usage: ./audit.sh AUDITED_HASH AGENT_DIR [--paranoid]
#   AUDITED_HASH  the commit whose frozen files a human read. Take it from your
#                 own record, never from a file the agent could have written.
#   AGENT_DIR     a copy of this folder holding the agent's two files,
#                 lean/Toy/Categorize.lean and lean/Solution.lean. Nothing else
#                 is read from it. "." judges this folder's own two files.
#   --paranoid    also re-check the proofs with five independent kernels (about
#                 35 s instead of about 12 s). Use it for a real audit.
#
# Steps (plan and reasons: notes/sandbox-plan.md):
#   1. this script, sandbox/common.sh and sandbox/judge.json must be identical
#      to their copies in AUDITED_HASH, so the judge that runs is the audited one;
#   2. two trees, each this folder as in AUDITED_HASH plus the agent's two
#      files. Every other file comes from the audited commit, so no frozen file
#      can differ from what a human read;
#   3. lake comparator, in tree a: Solution.lean proves Challenge.lean's
#      theorems, using only the axioms permitted in comparator.json;
#   4. CheckChallenge.lean, in tree b (fresh, so nothing built in step 3 is
#      reused): the checks the comparator doesn't do.
# Steps 3 and 4 build agent-written Lean, and building Lean runs code, so they
# run inside srt with sandbox/judge.json: no network, writes only in the tree.
set -euo pipefail

if [ $# -lt 2 ] || [ $# -gt 3 ]; then
  echo "usage: $0 AUDITED_HASH AGENT_DIR [--paranoid]"; exit 2
fi
HASH="$1"; AGENT="$2"
case "${3:-}" in
  "")         PARANOID=""; MODE="kernel only" ;;
  --paranoid) PARANOID="--paranoid"; MODE="paranoid: kernel plus five independent checkers" ;;
  *)          echo "usage: $0 AUDITED_HASH AGENT_DIR [--paranoid]"; exit 2 ;;
esac

HERE="$(cd "$(dirname "$0")" && pwd)"
REL="$(git -C "$HERE" rev-parse --show-prefix)"     # this folder, relative to the repo root
source "$HERE/sandbox/common.sh"

# 1. The audited judge.
check_srt
check_hash "$HASH"
check_unchanged "$HASH" audit.sh sandbox/common.sh sandbox/judge.json
echo "audited commit: $(git -C "$HERE" rev-parse "$HASH")"
echo "agent's files:  $(realpath "$AGENT")"

# 2. Two trees.
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
for t in a b; do
  export_toy "$HASH" "$WORK/$t"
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
