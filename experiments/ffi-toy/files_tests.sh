#!/usr/bin/env bash
# Audit: none, not frozen (evidence). Checks that check_clean and build_tree in
# sandbox/common.sh do what files-infrastructure.txt's header says about the
# two file lists: each case changes a
# clone, then runs check_clean and builds the three trees, and expects either
# success or a stop with a given message.
#
# Usage: ./files_tests.sh
# Works on a clone of this repository in a temporary folder, with this
# folder's uncommitted changes and untracked (not ignored) files committed
# there as one throwaway commit, so it tests the files as they are now. It
# uses this folder's sandbox/common.sh with HERE set to the clone. Nothing in
# this repository changes. No srt or Lean needed: nothing is built. About 10 s.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
TOP="$(git -C "$HERE" rev-parse --show-toplevel)"
REL="$(git -C "$HERE" rev-parse --show-prefix)"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
FAILED=0

# The clone, with this folder's working changes as one commit.
git clone -q "$TOP" "$WORK/repo"
T="$WORK/repo/$REL"
(cd "$HERE" && git diff -z --name-only --no-renames --relative HEAD -- . && git ls-files -z -o --exclude-standard -- .) | while IFS= read -r -d '' f; do
  if [ -e "$HERE/$f" ]; then mkdir -p "$(dirname "$T/$f")"; cp "$HERE/$f" "$T/$f"; else rm -f "$T/$f"; fi
done
commit() { git -c user.email=test@example.invalid -c user.name=files_tests commit -q --allow-empty -m test "$@"; }
(cd "$T" && git add -A . && commit)
BASE="$(git -C "$T" rev-parse HEAD)"

# probe [AGENT_DIR]: check_clean, then build all three trees in WORK/trees.
probe() {
  ( HERE="$T"; source "$HERE_REAL/sandbox/common.sh"; check_clean
    for t in agent judge build; do build_tree $t "$WORK/trees/$t" "${1:-}"; done )
}
HERE_REAL="$HERE"

# agent_copy: WORK/agent becomes a folder holding the clone's agent files.
agent_copy() {
  rm -rf "$WORK/agent"; mkdir -p "$WORK/agent/lean"
  cp "$T/lean/Solution.lean" "$WORK/agent/lean/"; cp "$T/lean/Implementation.lean" "$WORK/agent/lean/"
}

# expect WHAT ok|stop MESSAGE SETUP [AGENT_DIR]: reset the clone's toy folder
# to the test commit (untracked and ignored files removed), run the shell
# commands SETUP there, then probe. "ok" expects success; "stop" a failure
# whose output contains MESSAGE.
expect() {
  local what="$1" want="$2" msg="$3" setup="$4" agent="${5:-}" out got
  git -C "$T" reset -q --hard "$BASE"; git -C "$T" clean -qfdx -- .
  rm -rf "$WORK/trees"
  if ! (cd "$T" && eval "$setup") >/dev/null 2>&1; then echo "FAIL   $what (setup failed)"; FAILED=1; return; fi
  if out="$(probe "$agent" 2>&1)"; then got=ok; else got=stop; fi
  if [ "$got" = "$want" ] && { [ "$want" = ok ] || grep -qF -- "$msg" <<< "$out"; }; then
    echo "pass   $what"
  else
    echo "FAIL   $what (expected $want${msg:+: $msg}; got $got: $(tail -1 <<< "$out"))"; FAILED=1
  fi
}

# tree_matches TREE: after a probe, WORK/trees/TREE holds exactly the file
# entries that the two lists give TREE (derived here with awk, separately
# from read_files).
tree_matches() {
  local want got
  want="$(awk -v t="$1" '{ sub(/#.*/, "") } NF == 4 && index("," $4 ",", "," t ",") { print $1 }' \
    "$T/files-infrastructure.txt" "$T/files-problem.txt" | sort)"
  got="$(cd "$WORK/trees/$1" && find . -type f | sed 's|^\./||' | sort)"
  if [ "$want" = "$got" ]; then echo "pass   the $1 tree holds exactly its entries"
  else echo "FAIL   the $1 tree: expected"; echo "$want"; echo "got"; echo "$got"; FAILED=1; fi
}

# Passes.
expect "unchanged" ok "" ":"
for t in agent judge build; do tree_matches $t; done
expect "README edited (not frozen)" ok "" "echo x >> README.md"
expect "untracked, unlisted file" ok "" "touch new.txt"
expect "new tracked file inside a dir entry (attacks/)" ok "" "echo x > attacks/new.diff && git add attacks && commit"
agent_copy
expect "agent files from another folder" ok "" ":" "$WORK/agent"

# Frozen entries changed, or not in HEAD.
expect "frozen file edited" stop "uncommitted changes to frozen files" "echo x >> SPEC.md"
expect "frozen file edited and staged" stop "uncommitted changes to frozen files" "echo x >> SPEC.md && git add SPEC.md"
expect "frozen file deleted" stop "uncommitted changes to frozen files" "rm SPEC.md"
expect "frozen file with trees - edited" stop "uncommitted changes to frozen files" "echo x >> sandbox/judge.json"
expect "infrastructure list edited, not committed" stop "uncommitted changes to frozen files" "echo '# x' >> files-infrastructure.txt"
expect "problem list edited, not committed" stop "uncommitted changes to frozen files" "echo '# x' >> files-problem.txt"
expect "problem list deleted, not committed" stop "uncommitted changes to frozen files" "rm files-problem.txt"
expect "problem list not in HEAD, still on disk" stop "not a file in HEAD: files-problem.txt" "git rm -q --cached files-problem.txt && commit"
expect "required file not in HEAD, still on disk" stop "not a file in HEAD: boundary.py" "git rm -q --cached boundary.py && commit"
expect "required infrastructure file not in HEAD" stop "not a file in HEAD: audit.sh" "git rm -q --cached audit.sh && commit"
expect "a file listed as a dir" stop "not a dir in HEAD: SPEC.md" "sed -i 's|^SPEC.md |SPEC.md/ |' files-problem.txt && commit -a"

# Coverage.
expect "new tracked file, unlisted" stop "tracked file not in the file lists: extra.txt" "echo x > extra.txt && git add extra.txt && commit"
expect "new staged file, unlisted" stop "tracked file not in the file lists: extra.txt" "echo x > extra.txt && git add extra.txt"
expect "a dir listed without its slash" stop "tracked file not in the file lists: attacks/" "sed -i 's|^attacks/ |attacks |' files-infrastructure.txt && commit -a"
expect "an entry moved to the other list" ok "" "sed -i '/^difftest.py /d' files-problem.txt && echo 'difftest.py human none -' >> files-infrastructure.txt && commit -a"

# Format. bad appends a line to the problem list, bad_infra to the
# infrastructure list; the message must name the list and the line.
bad() { expect "files-problem.txt: $1" stop "$2" "echo '$3' >> files-problem.txt && commit -a"; }
bad_infra() { expect "files-infrastructure.txt: $1" stop "$2" "echo '$3' >> files-infrastructure.txt && commit -a"; }
lines() { git -C "$T" show "$BASE:./$1" | wc -l; }   # in the test commit, not as the last case left it
n_problem=$(($(lines files-problem.txt) + 1)); n_infra=$(($(lines files-infrastructure.txt) + 1))
bad "line number"              "files-problem.txt line $n_problem: not four columns"        "x.txt human none"
bad_infra "line number"        "files-infrastructure.txt line $n_infra: not four columns"   "x.txt human none"
bad "in both lists"            "files-problem.txt line $n_problem: path listed twice"       "audit.sh human required -"
# The infrastructure list is read first, so the problem list's SPEC.md line is the second.
n_spec=$(git -C "$T" show "$BASE:./files-problem.txt" | grep -n '^SPEC.md ' | cut -d: -f1)
bad_infra "in both lists"      "files-problem.txt line $n_spec: path listed twice"          "SPEC.md human required agent"
bad "three columns"            "not four columns"                 "x.txt human none"
bad "five columns"             "not four columns"                 "x.txt human none - extra"
bad "bad character"            "bad character in path"            "x*.txt human none -"
bad "\"..\" part"              "part in path"                     "lean/../x.txt human none -"
bad "\".\" part"               "part in path"                     "./x.txt human none -"
bad "leading slash"            "part in path"                     "/x.txt human none -"
bad "two final slashes"        "part in path"                     "x// human none -"
bad "duplicate"                "path listed twice"                "SPEC.md human none -"
bad "duplicate, dir and file"  "path listed twice"                "attacks human none -"
bad "unknown owner"            "OWNER must be human or agent"     "x.txt robot none -"
bad "unknown audit"            "AUDIT must be"                    "x.txt human maybe -"
bad "audited agent entry"      "an agent entry must have AUDIT none" "x.txt agent optional -"
bad "unknown tree"             "unknown tree jugde"               "x.txt human none jugde"
bad "empty tree name"          "single commas"                    "x.txt human none agent,,judge"
bad "tree listed twice"        "tree listed twice"                "x.txt human none judge,judge"
bad "entry inside a dir"       "lies inside the dir attacks/"     "attacks/x.diff human none -"

# Frozen dirs.
frozen_dir="sed -i 's|^attacks/ .*|attacks/ human optional judge|' files-infrastructure.txt && commit -a"
expect "frozen dir, unchanged" ok "" "$frozen_dir"
expect "frozen dir, tracked file edited" stop "uncommitted changes to frozen files" "$frozen_dir && echo x >> attacks/edit-spec.diff"
expect "frozen dir, untracked file inside" stop "untracked files inside frozen dirs" "$frozen_dir && touch attacks/new.diff"
expect "frozen dir, ignored file inside" stop "untracked files inside frozen dirs" "$frozen_dir && mkdir attacks/__pycache__ && touch attacks/__pycache__/x"
expect "frozen dir in a tree, committed symlink inside" stop "not only regular files and dirs" "$frozen_dir && ln -s ../SPEC.md attacks/link && git add attacks && commit"

# Agent files.
agent_copy; ln -sf "$HOME/.bashrc" "$WORK/agent/lean/Implementation.lean"
expect "agent file is a symlink" stop "not a regular file reached without symlinks" ":" "$WORK/agent"
agent_copy; rm "$WORK/agent/lean/Implementation.lean"
expect "agent file missing" stop "not a regular file reached without symlinks" ":" "$WORK/agent"
agent_copy; mv "$WORK/agent/lean" "$WORK/agent/real-lean"; ln -s real-lean "$WORK/agent/lean"
expect "agent file reached through a symlinked dir" stop "not a regular file reached without symlinks" ":" "$WORK/agent"

# Agent dirs.
agent_dir="echo 'lean/Agent/ agent none judge' >> files-problem.txt && commit -a"
agent_copy; mkdir -p "$WORK/agent/lean/Agent/sub"; echo a > "$WORK/agent/lean/Agent/sub/A.lean"
expect "agent dir" ok "" "$agent_dir" "$WORK/agent"
[ -f "$WORK/trees/judge/lean/Agent/sub/A.lean" ] && echo "pass   agent dir copied into the judge tree" \
  || { echo "FAIL   agent dir not copied into the judge tree"; FAILED=1; }
expect "tracked file inside an agent dir, unlisted" ok "" "$agent_dir && mkdir -p lean/Agent && echo t > lean/Agent/T.lean && git add lean/Agent && commit" "$WORK/agent"
ln -s "$HOME/.bashrc" "$WORK/agent/lean/Agent/sub/link"
expect "symlink inside an agent dir" stop "not only regular files and dirs" "$agent_dir" "$WORK/agent"
agent_copy
expect "agent dir missing" stop "not a dir reached without symlinks" "$agent_dir" "$WORK/agent"

[ "$FAILED" = 0 ] && echo "ALL FILES TESTS PASSED" || { echo "SOME FILES TESTS FAILED"; exit 1; }
