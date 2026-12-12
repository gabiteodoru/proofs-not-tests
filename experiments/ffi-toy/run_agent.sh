#!/usr/bin/env bash
# Audit: required, frozen. Starts the agent's session (procedure step 8) inside
# srt with sandbox/agent.json. Plan and reasons: notes/sandbox-plan.md.
#
# Usage: ./run_agent.sh RUN_DIR [CLAUDE_ARGS...]
#   The agent's copy holds the file lists' entries for the "agent" tree, from
#   this folder (the agent entries as placeholders); like judge.sh, it stops
#   if any frozen file differs from HEAD, the audited commit, or a tracked
#   file isn't listed.
#   RUN_DIR       a new folder (it must not exist), outside this repository.
#                 After the session it holds:
#                   problem/        the agent's copy, all writable; judge it with
#                                   ./judge.sh RUN_DIR/problem, from the same commit
#                   claude-config/  the agent's own Claude Code config folder,
#                                   with the session transcripts (the log)
#   CLAUDE_ARGS   passed on to Claude Code (e.g. a prompt).
#
# The agent can write only inside RUN_DIR and reach only Anthropic's API and
# platform.claude.com (interactive mode checks it at startup). Its
# copy has no .git, so it can't commit or push. It logs in with a copy of the
# user's ~/.claude/.credentials.json, which it can read; the copy is deleted
# after the session. ~/.claude itself stays hidden: it configures the user's
# unsandboxed sessions (settings, hooks, skills, memory).
set -euo pipefail

if [ $# -lt 1 ]; then
  echo "usage: $0 RUN_DIR [CLAUDE_ARGS...]"; exit 2
fi
RUN="$1"; shift

HERE="$(cd "$(dirname "$0")" && pwd)"
source "$HERE/sandbox/common.sh"

check_srt
check_clean

# Claude Code: the binary ~/.local/bin/claude currently points at, which must
# be inside the folder agent.json lets the sandbox read.
CLAUDE_BIN="$(realpath "$HOME/.local/bin/claude")"
case "$CLAUDE_BIN" in
  "$HOME/.local/share/claude/versions/"*) ;;
  *) echo "Claude Code binary $CLAUDE_BIN is outside ~/.local/share/claude/versions"; exit 1 ;;
esac

[ ! -e "$RUN" ] || { echo "$RUN already exists"; exit 1; }
mkdir -p "$RUN"; RUN="$(realpath "$RUN")"
case "$RUN/" in
  "$(git -C "$HERE" rev-parse --show-toplevel)/"*) echo "RUN_DIR must be outside this repository"; exit 1 ;;
esac

build_tree agent "$RUN/problem"
mkdir "$RUN/claude-config"
install -m 600 "$HOME/.claude/.credentials.json" "$RUN/claude-config/.credentials.json"
trap 'rm -f "$RUN/claude-config/.credentials.json"' EXIT

echo "audited commit: $COMMIT"
echo "run folder:     $RUN"
echo "claude code:    $("$CLAUDE_BIN" --version)"

STATUS=0
in_sandbox "$HERE/sandbox/agent.json" "$RUN" \
  "cd problem && CLAUDE_CONFIG_DIR=$(printf '%q' "$RUN/claude-config") $(printf '%q ' "$CLAUDE_BIN" "$@")" \
  || STATUS=$?
echo "claude code exited with $STATUS"

# Evidence, not verdict: files the agent added, changed or removed outside its
# own (build output excluded). The verdict ignores them (judge.sh, step 2).
# .audited is the agent's tree with the agent's files taken from its copy, so
# only changes outside them differ.
( build_tree agent "$RUN/.audited" "$RUN/problem" ) \
  || echo "(the agent's files couldn't all be copied, so they may show below too)"
echo "== files changed outside the agent's own:"
(cd "$RUN" && { diff -rq -x .lake -x build -x __pycache__ .audited problem || true; } \
  | grep . || echo "none")
