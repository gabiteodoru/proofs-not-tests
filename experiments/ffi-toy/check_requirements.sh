#!/usr/bin/env bash
# Audit: none, not frozen. Checks that this machine has what the
# infrastructure's scripts need (README-infrastructure.md, "Requirements"),
# including the paths the sandbox profiles hardcode. It installs and changes
# nothing. With --problem, it also checks the toy's own needs (README.md,
# "Requirements"). It doesn't test the sandbox itself: sandbox_tests.sh does.
#
# Usage: ./check_requirements.sh [--problem]
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
case "${1:-}" in
  "")        PROBLEM="" ;;
  --problem) PROBLEM=1 ;;
  *)         echo "usage: $0 [--problem]"; exit 2 ;;
esac

FAILED=0
# check DESCRIPTION FIX COMMAND: run COMMAND quietly; ok if it exits 0.
check() {
  if (eval "$3") >/dev/null 2>&1; then
    echo "ok       $1"
  else
    echo "MISSING  $1"; echo "         fix: $2"; FAILED=1
  fi
}
has() { command -v "$1"; }

echo "== The system"
check "Linux" "the scripts need Linux (bwrap); tested on WSL2" '[ "$(uname -s)" = Linux ]'
check "git" "install git" 'has git'
check "bubblewrap (bwrap)" "apt-get install bubblewrap" 'has bwrap'
if [ -e /proc/sys/kernel/apparmor_restrict_unprivileged_userns ]; then
  check "AppArmor allows unprivileged user namespaces" \
    "sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0 (srt's README, Ubuntu 24.04+ note)" \
    '[ "$(cat /proc/sys/kernel/apparmor_restrict_unprivileged_userns)" = 0 ]'
fi
check "nested user namespaces (bwrap inside bwrap, as lake comparator runs inside srt)" \
  "enable unprivileged user namespaces (kernel.unprivileged_userns_clone=1, user.max_user_namespaces > 0)" \
  'bwrap --unshare-user --ro-bind / / --dev /dev --proc /proc bwrap --unshare-user --ro-bind / / --dev /dev --proc /proc true'
check "socat (srt's network bridge)" "apt-get install socat" 'has socat'
check "ripgrep (srt's deny-path search)" "apt-get install ripgrep" 'has rg'
check "curl (sandbox_tests.sh only)" "apt-get install curl" 'has curl'

echo "== srt"
SRT_VERSION="$(sed -n 's/^SRT_VERSION=//p' "$HERE/sandbox/common.sh")"
check "node and npm" "install Node.js (tested: 22)" 'has node && has npm'
check "npm's global prefix is ~/.npm-global (the profiles hardcode it)" \
  "npm config set prefix ~/.npm-global, and put ~/.npm-global/bin on PATH" \
  '[ "$(npm prefix -g)" = "$HOME/.npm-global" ]'
check "srt $SRT_VERSION on PATH (the version sandbox/common.sh requires)" \
  "npm install -g @anthropic-ai/sandbox-runtime@$SRT_VERSION" \
  '[ "$(srt --version)" = "$SRT_VERSION" ]'

echo "== Lean"
PIN="$(cat "$HERE/lean/lean-toolchain")"
check "elan in ~/.elan (the profiles hardcode it)" \
  "install elan with its default location: https://github.com/leanprover/elan" \
  '[ -x "$HOME/.elan/bin/elan" ]'
check "the pinned toolchain $PIN, installed (the sandboxes have no network to fetch it)" \
  "~/.elan/bin/elan toolchain install $PIN" \
  '"$HOME/.elan/bin/elan" toolchain list | grep -qxF "$PIN"'

echo "== Claude Code (run_agent.sh only)"
check "native install: ~/.local/bin/claude links into ~/.local/share/claude/versions/" \
  "install Claude Code with its native installer (https://code.claude.com/docs/en/setup), not with npm" \
  'case "$(realpath "$HOME/.local/bin/claude")" in "$HOME/.local/share/claude/versions/"*) true ;; *) false ;; esac'
check "logged in with an account (~/.claude/.credentials.json; an API key isn't handled)" \
  "run claude and log in" \
  '[ -f "$HOME/.claude/.credentials.json" ]'

echo "== The paths the profiles hardcode"
for profile in "$HERE"/sandbox/*.json; do
  name="sandbox/$(basename "$profile")"
  for p in $(grep -o '"~/[^"]*"' "$profile" | tr -d '"'); do
    check "$name: $p exists" "install what it belongs to (above), at that path" "[ -e \"\$HOME/${p#\~/}\" ]"
  done
  for p in $(grep -o '"/tmp/claude-[0-9]*"' "$profile" | tr -d '"'); do
    check "$name: hides $p, Claude Code's session folder for user $(id -u)" \
      "edit $name to hide /tmp/claude-$(id -u) (a frozen file: needs a re-audit)" \
      '[ "$p" = "/tmp/claude-$(id -u)" ]'
  done
done

if [ -n "$PROBLEM" ]; then
  echo "== The toy problem"
  check "gcc (build.sh compiles the shim and links the library)" "apt-get install gcc" 'has gcc'
  check "python3 (the glue and the tests; tested: 3.12)" "apt-get install python3" 'has python3'
  check "valgrind (optional: the memory check)" "apt-get install valgrind" 'has valgrind'
fi

if [ "$FAILED" = 0 ]; then
  echo "ALL REQUIREMENTS MET (now run ./sandbox_tests.sh to test the sandbox itself)"
else
  echo "SOME REQUIREMENTS MISSING"; exit 1
fi
