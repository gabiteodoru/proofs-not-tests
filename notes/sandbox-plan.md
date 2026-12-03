# Plan: sandbox the agent and the judge (toy procedure step 8)

Agreed with the user, Dec 3 (fifteenth session). Replaces step 8's to-do list in handoff section 7b ("audit.sh takes the audited hash", "two attacks for attacks.sh", "a sandbox setup"). Why: `notes/audit-integrity.md`, channels 14 and 15.

## Decisions

- **srt** (`@anthropic-ai/sandbox-runtime`, bwrap underneath on Linux) rather than raw bwrap: the agent's session needs one network destination (Anthropic's API), and bwrap gives all network or none. srt is a beta; pin the version (1.0.0 installed). srt allows all reads by default, so each profile denies reading `/home` and re-allows what it needs.
- **The agent writes only its own files** (and build output), so it can't edit `audit.sh`, the spec or `.git`. It works without git: it can't commit, and it has no network to push.
- **The judge is a script, not an agent, and runs sandboxed:** it compiles agent-written Lean, and compiling Lean runs code (`#eval`, `initialize`, macros, elaborators). Auditing a script covers its text, not what the agent's files do when it builds them. Today `audit.sh` step 5 (`lake build Challenge`) and `build.sh` compile the agent's `Toy/Categorize.lean` unsandboxed.
- **The judged tree is built, not checked:** the audited commit (hash given by the human as an argument) exported with `git archive`, plus the agent's two files copied in. Every frozen file comes from what was audited by construction, so these go: the `AUDITED_COMMIT` file, the file check, the clean clone, the uncommitted-changes check. A public record of the audited commit, if wanted, is a git tag, not a file the scripts read.
- **No drift check:** `build.sh` builds from the same tree as the judge, so neither the verdict nor the shipped library depends on the working tree.

## Steps

0. **Feasibility tests, timed**, results in `notes/lean-learnings.md`:
   - srt runs on this WSL;
   - `lake build` inside srt;
   - `lake comparator`'s own bwrap inside srt's bwrap;
   - Claude Code inside srt: network to the API only, separate config folder;
   - the Edit tool on a file that is writable while its folder isn't (srt can mount a single file writable; an atomic replace, write-temp-then-rename, would fail there).
1. **The agent's writable area:** the two files plus `lean/.lake/`, or a folder of its own (e.g. `lean/Agent/`, which changes the lakefile, imports, `Challenge.lean` and `CheckChallenge.lean`). Decided by step 0's Edit-tool test.
2. **srt profiles** in `sandbox/` (frozen, audit: required):
   - agent: writes its area and its own Claude config folder; network: the API only; reads of `/home` denied except the repo, `~/.elan` and the Claude install;
   - judge: no network; writes its temp folder only.
3. **`audit.sh`:** arguments: the audited hash and where the agent's files are. `git archive` the audited commit, copy in the two files, run the comparator and `CheckChallenge.lean` under the judge profile.
4. **`build.sh`:** builds from the same tree under the judge profile; copies out only `build/libtoy.so`.
5. **Agent launcher** (`run_agent.sh`): Claude Code under the agent profile, session logged. Open: how it logs in (API key or separate login; it can read either); whether it can run the comparator inside its sandbox for its own feedback (depends on the nested-bwrap test; its run is not the verdict).
6. **Attacks:** the frozen-file attacks go. New sandbox tests, runnable now (no agent code needed): from inside the agent profile, try to write `audit.sh`, write `.git`, commit, push, reach another domain, read `~/.ssh` and `~/.claude`; each must be denied. Solution and implementation attacks stay for procedure step 9.
7. **Docs:** README ("frozen" becomes "outside the agent's writable area"; "How to audit"; srt in the trusted list); `notes/audit-integrity.md` channels 4, 5, 6, 14, 15; handoff 7b procedure steps 5, 7, 8.
8. Commit and push when the user asks; then procedure step 7, the freeze.

## Progress

(Updated as steps are done.)

- Step 0, Dec 3, on a scratch copy of the toy made with `git archive HEAD` (placeholders), with a test judge profile: `denyRead: ["/home"]`; `allowRead`: `~/.elan`, the work folder, srt's `vendor` folder; `allowWrite`: the work folder; no domains.
  - srt runs on this WSL. The `vendor` folder must be readable: srt's seccomp helper lives there (`~/.npm-global/lib/node_modules/@anthropic-ai/sandbox-runtime/vendor`), and with `/home` denied srt failed with "apply-seccomp: No such file or directory" (exit 127).
  - Reads: `ls -a /home/gabi` showed only `.elan` and `.npm-global` (326 entries outside); `cat ~/.bashrc` and `cat ~/.claude/settings.json` gave "No such file or directory" (a denied folder is hidden, not refused); a file in `~/.elan` could be read. Not checked: that only `vendor` is visible inside `.npm-global`.
  - Writes and network: writing into the repo failed (hidden); `curl https://example.com` got "CONNECT tunnel failed, response 403".
  - `lake build`: works, 4.3 s.
  - `lake comparator` (its own bwrap, nested in srt's): works, once `TMPDIR` is writable. srt sets `TMPDIR=/tmp/claude`, which didn't exist, so Lake failed at once with "no such file or directory" and an empty file name (strace: `openat("/tmp/claude/tmp.XX6kuSQQ", …) = ENOENT`). With `TMPDIR` in the work folder: the expected crash on the placeholders (`Constant Toy.c1 not found`), exit 1, 19.2 s (19.8 s outside srt).
  - Claude Code 2.1.334 in a test agent profile (the judge's reads plus the Claude install and its own config folder; writes: that folder, `TMPDIR`, `lean/.lake`, and the two agent files as single-file mounts; domain: `api.anthropic.com` only), with `CLAUDE_CONFIG_DIR` set to a separate folder holding a copy of `~/.claude/.credentials.json` (the user's choice over making `~/.claude` writable, whose settings, hooks, skills and memory configure the user's unsandboxed sessions): starts logged in; `claude -p` replied in 8.7 s.
  - The Edit and Write tools fail on a single-file mount: both write `<file>.tmp.<n>.<hex>` next to the target first (then presumably rename it over the target), and got `EROFS: read-only file system`. Neither file changed. So the agent needs a writable folder, not writable files.
- Steps 2–5 written (Dec 3, not committed): `sandbox/judge.json`, `sandbox/agent.json`, `sandbox/common.sh`, `run_agent.sh`, the rewritten `audit.sh` and `build.sh`; and `sandbox_tests.sh` for step 6. Tested in a scratch clone with a throwaway commit (the scripts check themselves against the audited hash):
  - `audit.sh HASH .` fails where it should on the placeholders, at the comparator (`Constant Toy.c1 not found`), exit 1, 23.4 s. Step 4 (`CheckChallenge.lean`) isn't reached on placeholders: untested.
  - `build.sh HASH .`: 6.1 s; `python3 expenses.py --lean` runs on the library.
  - An edited `audit.sh` is refused ("differs from its copy in HASH"); an agent file that is a symlink is refused.
  - `run_agent.sh HASH RUN_DIR -p --permission-mode acceptEdits '<prompt>'` (Dec 3, after the network fix; 15.7 s): logs the audited commit, the run folder and Claude Code's version (2.1.334); the agent starts logged in; the Edit tool works on `lean/Solution.lean` and on its copy of `SPEC.md` (the whole copy is writable); the closing diff lists `SPEC.md` and not the agent's two files; the credentials copy is gone afterwards. Then `audit.sh HASH RUN_DIR/toy`: fails at the comparator as expected on the placeholders, exit 1, 23.1 s. Not yet run interactively (needs the user's terminal).
  - Interactive (the user, Dec 3): failed at startup with "Failed to connect to platform.claude.com: ERR_PROXY_TUNNEL"; `-p` mode doesn't check that host. `platform.claude.com` added to `agent.json` (no new way out: the API already reaches Anthropic; probably also needed to refresh the login in a long session, unverified). Checked in the scratch clone under `script` (a pseudo-terminal), 25 s: startup reaches the first-run setup (theme choice), shown on every run since the config folder is new. A run killed by `timeout` still deleted the credentials copy. `sandbox_tests.sh` gained two tests for the host: all 33 pass, 11.5 s. Not yet checked: a full interactive session past the setup.
  - `run_agent.sh` and `sandbox_tests.sh` needed the executable bit (`chmod +x`, done in the repo).
  - srt leaves empty, read-only placeholder files (`.bashrc`, `.gitconfig`, `.mcp.json`, ...) in the folder it starts in while it runs: mount points for its built-in write denies (srt README, "Write denies on paths that do not exist yet"). Harmless; `run_agent.sh`'s closing diff covers `toy/` only, so they don't show there.
- The agent profile seemed unable to reach the API (Dec 3); solved the same day, and nothing in the profiles changed. Two separate causes:
  - Denying all of `/tmp` hides srt's bridge socket (`/tmp/claude-http-<hex>.sock`): `curl` gets `(56) Proxy CONNECT aborted`, 2 out of 2 times; this is the version where Claude Code hung (10 `ECONNRESET` retries). Denying only `/tmp/claude-1000` fixed it: from three start folders, `curl` got an HTTP answer 9 out of 9 times, and `claude -p` replied in 5.4 s, launched as `run_agent.sh` does it.
  - What hid that fix: the in-sandbox proxy (`socat` on `localhost:3128`) starts about 0.2 s after the command does, and `sandbox_tests.sh` ran `curl` at once: `Failed to connect to localhost port 3128`, 3 out of 3 times. The same race made the "denied" network tests pass for the wrong reason. Now network tests wait for the port (at most 5 s), and a denied host must get the proxy's `403`.
  - "Write in the home folder" succeeded inside the sandbox (a read-denied folder is an empty in-memory folder there); the test now checks from the host that the file didn't appear.
  - `sandbox_tests.sh`: all 31 pass, 10.2 s.
  - Open: with only `/tmp/claude-1000` hidden, the rest of `/tmp` is readable in both profiles. Checked Dec 3: nothing sensitive there today, only srt's leftover sockets (about 240 `claude-http-*.sock` and `srt-mux-*.sock`; srt doesn't remove them), a NordVPN daemon socket, and root-owned folders. The sockets are unusable from inside: srt's seccomp filter blocks creating Unix sockets, which connecting needs. But it is a denylist: whatever lands in `/tmp` later is readable. Untested alternative: deny `/tmp`, allow back `/tmp/claude-http-*.sock` and `/tmp/srt-mux-*.sock` (Linux expands `allowRead` globs when the command is wrapped; whether srt has created its socket by then is unknown).
- Step 7, Dec 3: done. README ("What's here", "Run it", "How to audit", trusted list, "Not done yet"), `notes/audit-integrity.md` (channels 4, 5, 6, 14, 15; channel 5 gained an open item: agent code building `Toy.Categorize` can write into the same tree's `.lake/` before `Challenge` is built), handoff 7b (procedure steps 5, 7, 8 and the session entry). `AUDITED_COMMIT` deleted with `git rm`.
- Step 1, decided Dec 3 (the user): the agent gets a full copy of the toy outside the repo, made with `git archive` (no `.git`), all writable; the judge takes only the two files from it. No layout change in the repo. The problem this leaves (the agent can weaken its own copy and believe it's done) and the alternatives, with pros and cons: handoff section 6, "The agent works on a writable copy, so it can mislead itself".
