# Audit: required, frozen. Shared by audit.sh, build.sh and run_agent.sh;
# sourced, not run. Plan and reasons: notes/sandbox-plan.md.
#
# The two srt profiles (srt: @anthropic-ai/sandbox-runtime, bwrap underneath).
# Paths in them are relative to the folder srt starts in ("."), which
# in_sandbox below sets; "~" is the user's home.
#   judge.json: no network. Reads: everything except /home, /tmp/claude-1000
#     (Claude Code's session folders: scratchpads, task outputs) and /mnt
#     (WSL's Windows drives), with the Lean toolchain (~/.elan), srt's own
#     helper binaries (its vendor folder) and "." allowed back. Writes: "."
#     only. Not all of /tmp: srt's network bridge inside the sandbox reaches
#     its proxy through a socket file in /tmp, so hiding /tmp cuts the network
#     (notes/sandbox-plan.md, Progress). The other sockets there can't be
#     used: srt's seccomp filter blocks creating Unix sockets. The bridge
#     starts a moment after the command does (about 0.2 s): a connection made
#     at once fails ("Failed to connect to localhost port 3128").
#   agent.json: as judge.json, plus network to api.anthropic.com and
#     platform.claude.com only (interactive mode fails at startup without
#     the second; it gives no new way out, since the API already reaches
#     Anthropic), and
#     reads of Claude Code's installed binaries (~/.local/share/claude/versions).
#     Claude Code isn't pinned: it updates itself, and the agent is untrusted
#     whatever its version. run_agent.sh logs the version used. srt is pinned:
#     it is trusted.
# srt also blocks writes to shell start-up files, .git/hooks, .git/config and
# a few others even inside "." (srt README, "Mandatory Deny Paths").
#
# Callers set HERE (this toy folder) and REL (it, relative to the repo root)
# before sourcing.

SRT_VERSION=1.0.0
AGENT_FILES=(lean/Toy/Categorize.lean lean/Solution.lean) # relative to the toy folder

# Stop unless srt is the version these scripts were audited with. Sets SRT to
# its path, found on the caller's PATH (in_sandbox clears PATH).
check_srt() {
  local v
  SRT="$(command -v srt)" && v="$("$SRT" --version)" || { echo "srt not found"; exit 1; }
  [ "$v" = "$SRT_VERSION" ] || { echo "srt $v found; audited with $SRT_VERSION"; exit 1; }
}

# check_hash HASH: stop unless HASH names a commit in this repository.
check_hash() {
  git -C "$HERE" rev-parse --verify --quiet "$1^{commit}" >/dev/null \
    || { echo "'$1' is not a commit in this repository"; exit 1; }
}

# check_unchanged HASH FILE...: stop unless each FILE (relative to the toy
# folder) is byte-identical to its copy in commit HASH. Scripts use it on
# themselves and on what they read, so the script that runs is the audited one.
check_unchanged() {
  local hash="$1" f; shift
  for f in "$@"; do
    git -C "$HERE" show "$hash:$REL$f" | cmp -s - "$HERE/$f" \
      || { echo "$f differs from its copy in $hash; run the audited version"; exit 1; }
  done
}

# export_toy HASH DEST: DEST becomes the toy folder as in commit HASH (no .git).
# "HASH:REL" names the folder's tree in that commit, so paths in the archive
# are relative to the folder. Run from the repo root: from a subfolder, git
# archive limits itself to that subfolder of the tree, giving an empty archive.
export_toy() {
  mkdir -p "$2"
  git -C "$(git -C "$HERE" rev-parse --show-toplevel)" archive "$1:$REL" | tar -x -C "$2"
}

# copy_agent_files FROM DEST: copy the agent's two files from the toy copy FROM
# into the toy copy DEST. Each must be a regular file reached without symlinks
# (a symlink could point at any file the user can read).
copy_agent_files() {
  local from="$1" dest="$2" f
  for f in "${AGENT_FILES[@]}"; do
    if [ ! -f "$from/$f" ] || [ "$(realpath "$from/$f")" != "$(realpath "$from")/$f" ]; then
      echo "not a regular file reached without symlinks: $from/$f"; exit 1
    fi
    cp "$from/$f" "$dest/$f"
  done
}

# in_sandbox PROFILE DIR COMMAND (after check_srt): run the shell COMMAND inside srt with
# PROFILE, starting in DIR, with a clean environment (nothing from the
# caller's environment but HOME, TERM and LANG). TMPDIR is DIR/.tmp: srt's
# default, /tmp/claude, doesn't exist here (notes/sandbox-plan.md, Progress).
in_sandbox() {
  local profile="$1" dir="$2" cmd="$3"
  mkdir -p "$dir/.tmp"
  (cd "$dir" && env -i HOME="$HOME" TERM="${TERM:-dumb}" LANG="${LANG:-C.UTF-8}" PATH=/usr/bin:/bin \
    "$SRT" --settings "$profile" -c "export PATH=\"\$HOME/.elan/bin:/usr/bin:/bin\" TMPDIR=\"\$PWD/.tmp\"; $cmd")
}
