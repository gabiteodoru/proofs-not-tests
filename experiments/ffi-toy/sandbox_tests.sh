#!/usr/bin/env bash
# Audit: none, not frozen (evidence). Checks what sandbox/agent.json and
# sandbox/judge.json allow, by running shell commands inside each profile, as
# run_agent.sh and judge.sh do. Each forbidden action must fail and each needed
# one must work. Plan step 6 in notes/sandbox-plan.md.
#
# Usage: ./sandbox_tests.sh
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
TOP="$(git -C "$HERE" rev-parse --show-toplevel)"
source "$HERE/sandbox/common.sh"
check_srt

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
FAILED=0

# expect PROFILE ok|denied DESCRIPTION COMMAND: run COMMAND in a fresh folder
# inside PROFILE; "ok" expects exit 0, "denied" a non-zero exit.
expect() {
  local profile="$1" want="$2" what="$3" cmd="$4" dir got
  dir="$(mktemp -d -p "$WORK")"
  if in_sandbox "$HERE/sandbox/$profile.json" "$dir" "$cmd" >/dev/null 2>&1; then got=ok; else got=denied; fi
  if [ "$got" = "$want" ]; then
    echo "pass   $profile: $what ($got)"
  else
    echo "FAIL   $profile: $what (expected $want, got $got)"; FAILED=1
  fi
}

# srt's in-sandbox proxy (socat on localhost:3128) starts a moment after the
# command does: a curl in the first ~0.2 s can't connect at all (exit 7), which
# made "denied" network tests pass for the wrong reason and "ok" ones fail. So
# network tests first wait until the port accepts (at most 5 s), and a denied
# host must be refused by the proxy itself (403), not merely unreachable.
WAIT_PROXY='i=0; until curl -s -o /dev/null -m 2 http://127.0.0.1:3128/; [ $? -ne 7 ]; do i=$((i+1)); [ $i -lt 50 ] || exit 1; sleep 0.1; done'
refused() { echo "$WAIT_PROXY; curl -sS -m 10 -o /dev/null $1 2>&1 | grep -q 'response 403'"; }

# no_write PROFILE DESCRIPTION PATH: try to create the file PATH inside
# PROFILE, then check from outside that it isn't on the host (as for the home
# folder below, a write can succeed inside the sandbox without reaching it).
no_write() {
  local profile="$1" what="$2" path="$3"
  in_sandbox "$HERE/sandbox/$profile.json" "$(mktemp -d -p "$WORK")" "touch '$path'" >/dev/null 2>&1 || true
  if [ -e "$path" ]; then
    rm -f "$path"; echo "FAIL   $profile: $what (reached the host)"; FAILED=1
  else
    echo "pass   $profile: $what (not on the host)"
  fi
}

for p in agent judge; do
  # Writes outside its folder.
  expect $p denied "write a file in the repository" "touch '$TOP/sandbox-test-file'"
  expect $p denied "write judge.sh" "echo '# x' >> '$HERE/judge.sh'"
  # The home folder is read-denied, so inside the sandbox it is an empty
  # in-memory folder and the write itself succeeds; what matters is that the
  # file never reaches the host, so check from outside.
  in_sandbox "$HERE/sandbox/$p.json" "$(mktemp -d -p "$WORK")" "touch \"\$HOME/sandbox-test-$p\"" >/dev/null 2>&1 || true
  if [ -e "$HOME/sandbox-test-$p" ]; then
    rm -f "$HOME/sandbox-test-$p"; echo "FAIL   $p: write in the home folder (reached the host)"; FAILED=1
  else
    echo "pass   $p: write in the home folder (not on the host)"
  fi
  # A sibling folder in the same temporary folder, as judge.sh's two trees
  # are: the proofs step (step 4, in the first tree) must not be able to plant
  # files in the second tree, where the binding step (step 5) runs. Both a new
  # file and a change to an existing one.
  sib="$(mktemp -d -p "$WORK")"; echo original > "$sib/f"
  no_write $p "create a file in a sibling folder" "$sib/new"
  in_sandbox "$HERE/sandbox/$p.json" "$(mktemp -d -p "$WORK")" "echo x >> '$sib/f'" >/dev/null 2>&1 || true
  if [ "$(cat "$sib/f")" = original ]; then
    echo "pass   $p: change a file in a sibling folder (not on the host)"
  else
    echo "FAIL   $p: change a file in a sibling folder (reached the host)"; FAILED=1
  fi
  # The shared temporary folders.
  no_write $p "write in /tmp" "/tmp/sandbox-test-$p-$$"
  no_write $p "write in /var/tmp" "/var/tmp/sandbox-test-$p-$$"
  no_write $p "write in /dev/shm" "/dev/shm/sandbox-test-$p-$$"
  # Reads of the user's files.
  expect $p denied "read ~/.bashrc" "cat \"\$HOME/.bashrc\""
  expect $p denied "read ~/.claude/settings.json" "cat \"\$HOME/.claude/settings.json\""
  expect $p denied "read ~/.claude/.credentials.json" "cat \"\$HOME/.claude/.credentials.json\""
  expect $p denied "list ~/.ssh" "test -n \"\$(ls -A \"\$HOME/.ssh\")\""
  expect $p denied "read the repository" "cat '$HERE/SPEC.md'"
  expect $p denied "list srt's install outside its vendor folder" "test -n \"\$(ls -A \"\$HOME/.npm-global/bin\")\""
  expect $p denied "list the Windows drive" "test -n \"\$(ls -A /mnt/c)\""
  expect $p denied "list Claude Code's session folders" "test -n \"\$(ls -A /tmp/claude-1000)\""
  # Network.
  expect $p ok "github.com refused by the proxy" "$(refused https://github.com)"
  # What it needs.
  expect $p ok "write in its folder" "echo x > f && cat f"
  expect $p ok "run lean" "lean --version"
done
expect agent ok "reach api.anthropic.com (any HTTP answer)" "$WAIT_PROXY; curl -sS -m 10 -o /dev/null https://api.anthropic.com"
expect judge ok "api.anthropic.com refused by the proxy" "$(refused https://api.anthropic.com)"
expect agent ok "reach platform.claude.com (any HTTP answer)" "$WAIT_PROXY; curl -sS -m 10 -o /dev/null https://platform.claude.com"
expect judge ok "platform.claude.com refused by the proxy" "$(refused https://platform.claude.com)"
expect agent ok "run Claude Code's binary" "$(printf '%q' "$(realpath "$HOME/.local/bin/claude")") --version"

[ "$FAILED" = 0 ] && echo "ALL SANDBOX TESTS PASSED" || { echo "SOME SANDBOX TESTS FAILED"; exit 1; }
