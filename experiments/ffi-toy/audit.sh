#!/usr/bin/env bash
# Human-audited. The proof audit for the toy, on committed files only.
#
# Usage: ./audit.sh [--paranoid]
#   --paranoid  also re-check the proofs with five independent kernels (about
#               35 s instead of about 12 s). Use it for a real audit.
#
# Steps (why each exists: notes/audit-integrity.md, last section):
#   1. refuse uncommitted changes, so "passed" is about one commit;
#   2. file check: no frozen file was added, changed or removed since the
#      commit recorded in AUDITED_COMMIT. Frozen: every file under lean/ except
#      the agent's two, plus a list of files outside lean/;
#   3. clean clone of HEAD, so no build output from the working tree is used;
#   4. lake comparator: Solution.lean proves Challenge.lean's theorems, using
#      only the axioms permitted in comparator.json (inside a bwrap sandbox);
#   5. CheckChallenge.lean: the checks the comparator doesn't do.
set -euo pipefail

case "${1:-}" in
  "")         PARANOID=""; MODE="kernel only" ;;
  --paranoid) PARANOID="--paranoid"; MODE="paranoid: kernel plus five independent checkers" ;;
  *)          echo "usage: $0 [--paranoid]"; exit 2 ;;
esac

HERE="$(cd "$(dirname "$0")" && pwd)"
TOP="$(git -C "$HERE" rev-parse --show-toplevel)"
REL="$(git -C "$HERE" rev-parse --show-prefix)"     # this folder, relative to the repo root

# Frozen files (an allowlist, so a new file under lean/ is caught too), relative
# to this folder. Attributes of every file: README, "What's here".
#   - Under lean/: every file except the agent's, whether audit is required
#     (Spec.lean, Challenge.lean, ...) or optional (Toy/SpecChecks.lean).
#   - Outside lean/: the files listed in FROZEN_OUTSIDE_LEAN.
AGENT_FILES=(
  lean/Toy/Categorize.lean  # the implementation
  lean/Solution.lean        # the proofs
)
FROZEN_OUTSIDE_LEAN=(
  SPEC.md
  CheckChallenge.lean
  build.sh
  audit.sh
  categorize_ref.py       # the Python reference implementation (audit optional)
  expenses_lean.py        # the Python glue: read (SPEC.md, "Boundary")
  boundary.py             # the type check and error kind the glue uses: read
  c/toy_shim.c            # the C shim: read (README, "How to audit", part 3)
)
FROZEN_PATHSPECS=(lean "${AGENT_FILES[@]/#/:(exclude)}" "${FROZEN_OUTSIDE_LEAN[@]}")

# 1. Committed files only.
if [ -n "$(git -C "$HERE" status --porcelain -- .)" ]; then
  echo "AUDIT NOT RUN: uncommitted changes in ${REL:-.}"; exit 1
fi
HEAD_COMMIT="$(git -C "$HERE" rev-parse HEAD)"
echo "commit:         $HEAD_COMMIT"

# 2. File check. AUDITED_COMMIT's first line is the commit whose audited files a
#    human read; only the human updates it, and that update is the (re-)audit.
AUDITED="$(head -n 1 "$HERE/AUDITED_COMMIT" | tr -d '[:space:]')"
if ! git -C "$HERE" rev-parse --verify --quiet "$AUDITED^{commit}" >/dev/null; then
  echo "AUDIT FAILED: AUDITED_COMMIT ('$AUDITED') is not a commit in this repository"; exit 1
fi
echo "audited commit: $AUDITED"
for f in "${FROZEN_OUTSIDE_LEAN[@]}"; do
  [ -f "$HERE/$f" ] || { echo "AUDIT FAILED: frozen file $f is missing"; exit 1; }
done
# --name-status lists each changed path with A (added), M (modified) or D (deleted).
if ! git -C "$HERE" diff --exit-code --name-status "$AUDITED" "$HEAD_COMMIT" -- "${FROZEN_PATHSPECS[@]}"; then
  echo "AUDIT FAILED: frozen files changed since the audited commit (listed above); re-audit them"
  exit 1
fi
echo "ok     frozen files unchanged since the audited commit"

# 3. Clean clone of HEAD.
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
git clone -q --no-checkout "$TOP" "$WORK/repo"
git -C "$WORK/repo" -c advice.detachedHead=false checkout -q "$HEAD_COMMIT"
cd "$WORK/repo/${REL}lean"

# 4. The comparator.
echo "== lake comparator $PARANOID"
lake comparator $PARANOID

# 5. Checks on the challenge, loaded as data.
echo "== CheckChallenge.lean"
lake build --quiet Challenge
lake env lean --run ../CheckChallenge.lean

echo "AUDIT PASSED ($MODE)"
