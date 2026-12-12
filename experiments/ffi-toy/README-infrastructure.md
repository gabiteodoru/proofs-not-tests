# Infrastructure

What stays the same from one problem to the next: the judge (`judge.sh` and the checks it runs), the sandbox, the agent's launcher, the file lists' format, the problem layout, and their tests (terms and decisions: `notes/infra-split-plan.md`). For now it shares the toy's folder; the toy's own files, results and findings are in `README.md`. The procedure the scripts serve (spec, challenge, placeholders, freeze, agent's session, evidence) is in handoff section 7b, "The procedure".

## Why a judge, and why the checks

The point of the method is that no human reads the agent's work. A human reads the spec and the infrastructure, the agent writes the implementation and the proofs, and "passed" has to mean that the theorems hold for the implementation that ships. Each part below exists because without it an agent could get "passed" for something else, on purpose or by accident while trying to make a proof go through. `SPEC-infrastructure.md` says what each part must do; this section says what goes wrong without it.

- **Why a judge at all.** Lean's kernel accepts any valid proof of whatever a file states. If nobody reads the proof files, they can change what is proved without touching an audited file: a definition with the same name as an audited one (the toy's fake `Toy.Spec.C1 := True`), a macro that changes how an audited line is parsed, `sorry`, or a made-up axiom. Reading every proof would catch this but defeats the purpose. The judge catches it mechanically: `lake comparator` builds the audited statements with no agent code, and accepts the proofs only if they prove exactly those statements with only the permitted axioms. So the verdict depends on the files, not on anyone having watched the agent, and no human has to keep up with the agent's edits.
- **Why the check against HEAD and fresh trees.** The verdict is only worth something if the judge and the statements it uses are the ones you read. The agent can edit anything in its own copy, and the repository can hold uncommitted edits, build output or stray files. So the scripts refuse to run unless the frozen files match the commit you read, and they copy only the listed files into new folders, taking only the agent's two files from the agent.
- **Why a sandbox.** Building Lean runs code: `#eval`, macros, elaborators and tactics in the agent's files run as programs during the build. Unsandboxed, that code could rewrite the checker that runs next or the files it reads (tested Dec 6: an `#eval` replaced a checker with one that always printed "ok"), reach the network, or change your tools. In the judge's sandbox it can write only inside its own tree.
- **Why the implementation is a hole in the challenge, and why the binding step.** If the challenge imported the agent's implementation, building the statements would run agent code, and nothing built after that could be trusted. So the challenge declares the implementation as a definition hole (fixed name and type, no body), and the proofs are about the body the solution gives it. That leaves a gap: proofs about the solution's definition say nothing about the implementation file that gets compiled. The judge's step 5 closes it by checking that the two definitions are identical.
- **Why `CheckImplementation.lean`.** The proofs are about the definition the kernel checks, but the library runs the compiled code. Lean lets a file make the two differ (`implemented_by`, `extern`, a declaration named `X._unsafe_rec` that replaces `X`'s compiled code) and lets a file run code while it is built. The comparator doesn't look at compiled code, and `build.sh` builds outside it. So, before anything is built, the implementation file is parsed and rejected unless it uses only listed features, none of which runs code during the build or changes the compiled code.
- **Why `CheckLakefile.lean`.** `CheckImplementation.lean` parses the file with Lean's default options, but the Lake configuration can pass options to every `lean` it starts, changing how the file is parsed, or load plugins and libraries that run code of their own. So the configuration is checked first and may hold only settings that do neither.
- **Why `CheckBuild.lean`.** `CheckImplementation.lean` is tested, not proved, and five holes in it were found and fixed by Dec 11 ("Results"). Some holes run no code (like `X._unsafe_rec`), and for those a second, independent layer helps: after the Lean build, `CheckBuild.lean` checks that the compiler's records belong to the implementation's own declarations, in the forms Lean itself makes. It can't help if agent code runs during the build, since that code could forge what it reads. It runs in `build.sh` only; why not in `judge.sh` is in "Who uses each infrastructure file, when, and why".

The tests and reasoning behind these points: `notes/audit-integrity.md` (the judge and the comparator), `notes/writable-tree.md` (the hole and `CheckImplementation.lean`) and `notes/post-build-check.md` (`CheckBuild.lean`).

## Files and their attributes

Two file lists, both audit: required, name every tracked file here, with its owner (human or agent), its audit attribute and the trees it goes into: `files-infrastructure.txt` for the infrastructure's files, whose header defines the format, and `files-problem.txt` for the problem's. The scripts read both. The attributes (agreed Dec 2):
- **audit:** required (a person reads it before the freeze), optional (reading it can only add assurance) or none;
- **frozen:** yes or no. A human-written file is frozen when its audit isn't none or it goes into a tree (the agent's copy, the judged trees, the build tree); so required and optional files are frozen. The audited commit is the repository's HEAD: `judge.sh`, `build.sh` and `run_agent.sh` stop unless every frozen file is in HEAD and has no uncommitted changes, and unless every tracked file is listed in one of the file lists. They build each tree by copying exactly its entries in the file lists from this folder (the agent's files from the agent's folder), so no build output or untracked file gets in. (Until Dec 3 a file check compared frozen files with the commit recorded in `AUDITED_COMMIT`; Dec 3–4 the human gave the audited hash as an argument; until Dec 5 every tracked file was frozen and the trees were exported with `git archive`; until Dec 6 there was one list, `files.txt`; plan and reasons: `notes/sandbox-plan.md`.)

The audited commit is not recorded in a file the scripts read: they use HEAD and print its hash, and the human compares it with their own record. A public record, if wanted, is a git tag.

Humans (the user with Claude) write every frozen file before the freeze; the agent writes only its two files, after it, inside a sandbox (`run_agent.sh`).

## What's here

The infrastructure's files, from `files-infrastructure.txt`, grouped by attribute. The problem's files are in `README.md`, "What's here".

- **Audit required, frozen:**
  - `SPEC-infrastructure.md`: the infrastructure's spec: what a passing verdict, a build and the agent's session guarantee, what each infrastructure file must do for that, what every problem must provide, and what is trusted. Every infrastructure file must meet it, as `Spec.lean` must match `SPEC.md` (draft, Dec 11). Read it first.
  - `files-infrastructure.txt`: the infrastructure's file list and the format of both lists (above). With `files-problem.txt`, it decides what the scripts check and copy, so a wrong line changes what is judged or built.
  - `CheckImplementation.lean`: the allowlist for the implementation file, `lean/Implementation.lean` (draft, Dec 6). It parses the file with Lean's own parser, before anything is built, and rejects it unless every node kind, keyword and symbol, plain attribute and derived class is on its lists; also rules on the text, the imports, the declared names, and `namespace`/`section`/`end`. So building the implementation runs no agent code, and its compiled code follows its definition (no `#eval`, macros, `implemented_by`, `extern`, `partial`, ...). The tactic list is short and provisional (the user, Dec 6): to be widened only after each addition is checked.
  - `CheckLakefile.lean`: the allowlist for `lean/lakefile.toml` (draft, Dec 10). It parses the file with Lake's own TOML parser and rejects it unless every key is on its short list, with a value of the listed type, and unless there is no `lakefile.lean`. So every `lean` the build starts parses the implementation as `CheckImplementation.lean` does (which uses default options), and loads no plugin or library of its own (no `moreLeanArgs`, `weakLeanArgs`, `plugins`, `dynlibs`, per-library options, ...).
  - `CheckBuild.lean`: the check of the built implementation (draft, Dec 11). The problem's `build.sh` runs it after the Lean build and before any C is compiled. It loads the built `Implementation` module without running its code, and rejects it unless the compiler's records (kernel constants, compiled code, `implemented_by`, the extensions with entries) belong to the module's own declarations in the forms Lean itself makes. A second layer behind `CheckImplementation.lean`, for gaps that run no code (like `X._unsafe_rec`); it can't help if agent code runs during the build, since that code could forge what it reads. Plan, rules and tests: `notes/post-build-check.md`.
  - `lean/lean-toolchain`: the pinned Lean version. Lean's version is infrastructure (`notes/infra-split-plan.md`, decision 3), though the file sits in the problem's Lake project.
  - `judge.sh`: the judge, in five steps; see "How to audit". Needs Linux (`bwrap`) and srt. Measured Dec 6 in a scratch clone of the toy: on the placeholders it fails at the comparator after about 31 s; with a cut-down `comparator.json` (only `Toy.c1`) and an honest one-theorem solution it passes in about 16 s, or 22 s with `--paranoid`.
  - `run_agent.sh`: starts the agent's session (procedure step 8) inside the sandbox, on a copy outside the repository holding the agent tree's files (the file lists); logs the audited commit and Claude Code's version, and afterwards lists the files the agent changed outside its own (evidence, not verdict).
  - `sandbox/judge.json` and `sandbox/agent.json`: the two srt profiles. The judge's: no network, writes only in its own folder, the user's home hidden except the Lean toolchain. The agent's: the same, plus Anthropic's API and `platform.claude.com`, and the Claude Code binaries.
  - `sandbox/common.sh`: what the three scripts share: the pinned srt version, reading the file lists, the check against HEAD, building a tree, pinning the Lean tools (`LEAN_PIN`), running a command in a profile. Its header explains the profiles (JSON has no comments).
- **Audit none, not frozen: notes and tests.** Freezing them would force a re-audit for every update.
  - `README-infrastructure.md`: this file.
  - `attacks.sh`: runs the whole `judge.sh` on sabotaged copies and an unchanged one, and checks each verdict (`README.md`, "Results"). Takes `--paranoid` and passes it on to `judge.sh`. About 2 minutes, or 5 with `--paranoid` (measured Nov 28). Not runnable until the agent's session (no implementation or proofs exist before it); it runs next on the agent's final commit (procedure step 9). Out of date since Dec 3: written for the old `judge.sh` (no arguments, `AUDITED_COMMIT`, the file check); to rewrite in step 9. The frozen-file attacks (`edit-spec`, `edit-optional`, `new-file-under-lean`) become checks that an edit in the agent's copy leaves the verdict unchanged.
  - `attacks/`: the sabotages `attacks.sh` applies (`solution-*.lean` replaces `Solution.lean`; `*.diff` patches a file), and the cases of `allowlist_tests.sh` and `buildcheck_tests.sh`.
  - `check_requirements.sh`: checks that this machine has what the scripts need, the hardcoded paths included, and prints a fix for each item missing ("Requirements"). With `--problem`, also the toy's needs. Installs nothing (Dec 11).
  - `sandbox_tests.sh`: runs shell commands inside each srt profile and checks that each forbidden action fails (writing the repository, the home folder, a sibling folder in the same temporary folder as `judge.sh`'s two trees are, `/tmp`, `/var/tmp` or `/dev/shm`, reading `~/.bashrc`, `~/.claude`, `~/.ssh`, the Windows drive, reaching other hosts) and each needed one works. 43 tests, all pass (Dec 11; 33 tests, about 11 s, Dec 3).
  - `files_tests.sh`: checks that the scripts' check against HEAD and their tree building follow `files-infrastructure.txt`'s header: 56 cases on a throwaway clone (edited, staged, deleted or untracked frozen files; unlisted files; every format rule; frozen and agent dirs; symlinks; each list edited or missing; a path in both lists). About 15 s, no srt or Lean (Dec 6).
  - `allowlist_tests.sh` and `attacks/allowlist/`: runs `CheckImplementation.lean` on one case per file (expected verdict on its first line), plus a few byte-level cases the script makes. 107 cases, all as expected (Dec 11; 87 cases, about 45 s at 8 at a time, Dec 6).
  - `lakefile_tests.sh`: runs `CheckLakefile.lean` on Lake configurations it makes, one per case. 24 cases, all as expected, about 10 s (Dec 10).
  - `buildcheck_tests.sh` and `attacks/buildcheck/`: builds each case as the implementation, directly with `lake build` (the allowlist would reject the forgeries first), and runs `CheckBuild.lean` on the result (expected verdict on its first line). Two honest builds (the placeholder and `good-broad.lean`) and seven forgeries, one or more per rule. 9 cases, all as expected, about 25 s at 4 at a time (Dec 11).

## Problem layout

One problem per folder. The scripts find a problem's files at these paths, the same in every problem:

- `files-problem.txt`: the problem's file list: which files it has, who writes each, and which trees each goes into. Format: `files-infrastructure.txt`'s header. Read by `judge.sh`, `run_agent.sh` and `build.sh`, through `sandbox/common.sh`.
- `lean/`: a Lake project, where `judge.sh` (steps 3–5) runs the allowlist and `lake comparator`. It holds:
  - `Challenge.lean`: the statements to prove, with the implementation as a definition hole. It imports no agent file.
  - `Implementation.lean`: the agent's implementation, in one file that imports nothing. `judge.sh` (step 3) runs `CheckImplementation.lean` on it, after `CheckLakefile.lean` on `lean/lakefile.toml`.
  - `comparator.json`: the comparator's configuration for the proofs; it names the challenge and solution modules.
  - `comparator-binding.json`: the same for the binding check; it names the problem's binding module.
- `build.sh AGENT_DIR`: builds the problem's library from the agent's files. Run by hand, after the audit; no infrastructure script runs it. After its Lean build it must run `CheckBuild.lean` in `lean/`, which checks the built module `Implementation`.

Everything else in the folder is named as the problem likes, as long as it's in `files-problem.txt`.

For now the infrastructure shares the toy's folder, so the scripts use their own folder as the problem's. After the move to a shared folder, the problem's folder becomes their first argument: `judge.sh PROBLEM_DIR AGENT_DIR`, `run_agent.sh PROBLEM_DIR RUN_DIR` (agreed Dec 10).

## Who uses each infrastructure file, when, and why

"What's here" says what each file is; this section says who uses it, at which step of the procedure (handoff section 7b), and for what. Every required file is used by you before the freeze (step 7): you read it so that the verdict means what you think. The other uses:
- **Steps and actors.** Step 8: `run_agent.sh` gives the agent a copy of the audited commit; the agent reads what it must prove and builds its own work. After step 8: you run `judge.sh` for the verdict, then the problem's `build.sh` for the library. Step 9: `attacks.sh`, and the problem's own tests, give evidence.
- `files-infrastructure.txt` (and the problem's `files-problem.txt`):
  - `judge.sh`, `build.sh` and `run_agent.sh`, through `sandbox/common.sh`: which files must match HEAD, and which files go into each tree.
- `CheckImplementation.lean`:
  - the agent, in step 8: the rules its implementation file must follow; it can run the checker on its own file;
  - `judge.sh` step 3 and `build.sh`: the check itself, before the implementation is built.
- `CheckLakefile.lean`:
  - `judge.sh` step 3 and `build.sh`: the check of `lean/lakefile.toml`, before anything is built.
- `CheckBuild.lean`:
  - the agent, in step 8: it can run the check on its own build, so a failure shows up in its session rather than at `build.sh`;
  - `build.sh`: the check itself, after the Lean build and before the C is compiled. `judge.sh` doesn't run it: there the proof file's code runs in the same tree and could rewrite what it reads, and the library comes from `build.sh` only (`notes/post-build-check.md`, "Where it runs").
- `lean/lean-toolchain`:
  - every Lean build: the agent's own in step 8, `judge.sh`'s and `build.sh`'s. `sandbox/common.sh` (`LEAN_PIN`) fixes the Lean tools to the release it names and checks their versions.
- `judge.sh`:
  - you, after step 8: the verdict on the agent's two files. Also runnable before it, on the placeholders, where it must fail at the comparator.
- `run_agent.sh`:
  - you, at step 8: starts the agent's session; afterwards it lists the files the agent changed outside its own.
- `sandbox/common.sh`:
  - sourced by `judge.sh`, `build.sh` and `run_agent.sh`: the srt version, reading the file lists, the check against HEAD, building a tree, pinning the Lean tools, running a command in a profile.
- `sandbox/judge.json`:
  - `judge.sh` steps 3–5, and `build.sh`: the sandbox for reading and building agent-written Lean. `sandbox_tests.sh` tests it.
- `sandbox/agent.json`:
  - `run_agent.sh`, in step 8: the agent's sandbox. `sandbox_tests.sh` tests it.

## Requirements

What a machine needs to run the infrastructure's scripts. `./check_requirements.sh` checks every item below, including the hardcoded paths, and prints a fix for each one missing; it installs nothing. `./sandbox_tests.sh` then tests the sandbox itself. Everything was tested on one machine only: WSL2 (Linux 6.6) with Ubuntu 24.04, user id 1000 (Dec 11). For each item: the version, the paths it must be at if they are hardcoded, who needs it, and how to install it.

- **Linux with unprivileged user namespaces, nested.**
  - Why: srt runs commands in bwrap, and `lake comparator` runs its own bwrap inside srt's.
  - On Ubuntu 24.04 and later (not WSL), AppArmor blocks them by default: `sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0` (srt's README).
- **bubblewrap, socat, ripgrep.**
  - Why: srt needs them on Linux (srt's README): bwrap for the sandbox, socat for the network bridge, ripgrep to find the paths to deny.
  - Install: `apt-get install bubblewrap socat ripgrep`. Tested: bwrap 0.9.0, socat 1.8.0.0, ripgrep 14.1.0.
- **srt** (`@anthropic-ai/sandbox-runtime`), exactly 1.0.0.
  - Version: pinned and checked (`SRT_VERSION` in `sandbox/common.sh`). It is trusted (`SPEC-infrastructure.md`, T5), so another version means a re-audit.
  - Path: hardcoded in both profiles as `~/.npm-global/lib/node_modules/@anthropic-ai/sandbox-runtime/vendor`, so npm's global prefix must be `~/.npm-global`.
  - Needs Node.js and npm (tested: Node 22).
  - Install: `npm config set prefix ~/.npm-global`, put `~/.npm-global/bin` on `PATH`, then `npm install -g @anthropic-ai/sandbox-runtime@1.0.0`.
- **elan and the pinned Lean release.**
  - Path: elan in `~/.elan`, hardcoded in both profiles and in the sandbox's `PATH` (`sandbox/common.sh`).
  - Version: the release `lean/lean-toolchain` pins (4.36.0), fixed and checked in every sandboxed step (`LEAN_PIN`). It includes `lake comparator`, `leanc` and the five checkers `--paranoid` uses. Tested: elan 4.4.0.
  - Install: elan with its installer and default location (github.com/leanprover/elan), then `~/.elan/bin/elan toolchain install leanprover/lean4:v4.36.0`. The toolchain must be installed beforehand: the sandboxes have no network to fetch it.
- **Claude Code** (`run_agent.sh` only).
  - Path: the native install, `~/.local/bin/claude` linking into `~/.local/share/claude/versions/`, hardcoded in `sandbox/agent.json` and checked by `run_agent.sh`. An npm install of Claude Code won't do. Install: the native installer, https://code.claude.com/docs/en/setup.
  - Login: with an account (`~/.claude/.credentials.json`, which `run_agent.sh` copies for the session). An API key isn't handled.
  - Version: any; not pinned, since the agent is untrusted whatever its version. `run_agent.sh` logs it. Tested: 2.1.345.
- **git, bash, coreutils;** **curl** for `sandbox_tests.sh` only.
- **Hidden assumptions** (the scripts don't adapt to them; `check_requirements.sh` checks the first):
  - User id 1000: both profiles hide `/tmp/claude-1000`, Claude Code's session folder for that user.
  - WSL: both profiles hide `/mnt` because it holds the Windows drives. Elsewhere this is harmless.

A problem's own requirements are in its README (the toy's: `README.md`, "Requirements"; `./check_requirements.sh --problem` checks them).

## Run it

Run with the audited commit checked out: the scripts use HEAD, print its hash, and refuse to run if any frozen file (in the file lists) is missing from HEAD or has uncommitted changes, or a tracked file isn't listed. `AGENT` is a copy of this folder holding the agent's two files (`.` for this folder's own, e.g. the placeholders before the agent's session).

```sh
./judge.sh $AGENT --paranoid   # the judge's verdict (needs Linux: bwrap, srt)
./run_agent.sh RUN_DIR         # the agent's session, sandboxed; its copy is RUN_DIR/problem
./check_requirements.sh        # what this machine needs ("Requirements")
./sandbox_tests.sh             # what the two sandbox profiles allow
./files_tests.sh               # the check against HEAD and the trees follow the file lists
./allowlist_tests.sh           # CheckImplementation.lean on its attack cases
./lakefile_tests.sh            # CheckLakefile.lean on its cases
./buildcheck_tests.sh          # CheckBuild.lean on honest builds and forgeries
./attacks.sh                   # shows the audit can fail, and where (out of date: see "What's here")
```

## How to audit

The audit has three parts: the claims, the proof, and the wiring. Which problem files each part reads is in the problem's README (the toy's: `README.md`, "How to audit"); this section covers what is the same for every problem.

All three parts are on one commit: the one you read. Record its hash yourself (`git rev-parse HEAD`, with no uncommitted changes). `judge.sh` judges HEAD's files plus the agent's two, and prints HEAD's hash: if it matches your record, "passed" means it passed on exactly what you read.

- **Part 2, the proof.** Besides the problem's files, read:
  - `CheckImplementation.lean` and `CheckLakefile.lean`: the allowlists; their lists are commented.
  - `lean/lean-toolchain`, `files-infrastructure.txt`, `judge.sh`, `sandbox/common.sh` and `sandbox/judge.json`.
  - Then run `./judge.sh AGENT --paranoid`, check that the `audited commit` it prints is the hash you recorded, and see `JUDGE PASSED (paranoid: …)`. Without the flag, only Lean's own kernel checks the proofs, which is faster and fine while working.
  - What `judge.sh` does:
    1. stops unless every frozen file (in the file lists) is in HEAD with no uncommitted changes, staged or not, and every tracked file is listed, so the judge that runs (`judge.sh`, the file lists, `sandbox/common.sh`, `sandbox/judge.json`) and the files judged are the ones you read, committed in HEAD;
    2. builds two trees in a temporary folder, each holding exactly the file lists' entries for the judge's tree: the human-written ones copied from this folder, the agent's two from `AGENT`. So the spec judged is the one you read, whatever the agent did to its own copy, and no build output or untracked file is used;
    3. **`CheckLakefile.lean`** and **`CheckImplementation.lean`**, in the first tree, before anything is built: `lean/lakefile.toml` holds only allowed settings, and the implementation file uses only allowed syntax, so building it runs no agent code and its compiled code follows its definition;
    4. **`lake comparator`** (built into Lean 4.36), in the first tree: builds `Challenge` and `Solution` inside a `bwrap` sandbox, and checks that each theorem in `comparator.json` is proven in `Solution` with exactly the statement it has in `Challenge`, using only the permitted axioms, that the solution's definition for the hole has the hole's type, and that the kernel accepts the proof. `--paranoid` re-checks with five independent checkers;
    5. **`lake comparator --config comparator-binding.json`**, in the second tree (so nothing built in step 4 is reused): the solution's definition for the hole, and everything its body uses, is identical to the one built from the implementation file.
  - Steps 3–5 read or build agent-written files, and building Lean can run code, so they run inside srt with `sandbox/judge.json`, after fixing the Lean tools to the pinned release (`LEAN_PIN`): no network, writes only in the tree.
  - Not a Lean expert? Also run `./attacks.sh`, which shows each step rejecting a concrete sabotage. It shows that those sabotages are caught, not that every possible trick is. The list of channels through which a trick could get in is in `notes/audit-integrity.md`, "Channels".
- **Part 3, the wiring.** Besides the problem's files, read:
  - `CheckBuild.lean`: its four rules and its list of extensions are commented.
  - `run_agent.sh` and `sandbox/agent.json`: the agent's sandbox. The verdict reads only the agent's two files, but it also relies on the machine it runs on: the sandbox keeps the agent from changing `git`, `lake`, the toolchain or your shell's start-up files there (`notes/audit-integrity.md`, channel 15).

## Results

- **The allowlist's own tests** (`allowlist_tests.sh`, Dec 6): 87 cases, all as expected. Our attacks found three holes in the first version, all fixed: `#exit` accepted; modifiers before `section` (`noncomputable`, `meta`, ...) accepted; a mismatched `end`, which Lean reports and goes on after, accepted. Details: `notes/writable-tree.md`.
  - Dec 11: two more holes found and closed, the reserved-name hole (`X._unsafe_rec`, 11 cases) and the autoParam hole (9 cases): 107 cases, all as expected. Details: `notes/writable-tree.md`, "The reserved-name hole" and "The autoParam hole".
- The audit's end-to-end results so far are the toy's: `README.md`, "Results".

## What the infrastructure asks you to trust

What a problem's guarantee rests on, beyond the problem's own trusted files (the toy's: `README.md`, "What is proven, trusted, or out of scope"). The words "proven", "trusted" and "out of scope" are as defined in handoff section 6, "Proven, trusted, out of scope".

- **Trusted, audited by a human** (the audit; see "How to audit"):
  - `judge.sh`, `sandbox/common.sh` and the file lists: that they do what they say;
  - `CheckImplementation.lean`: that its lists hold only features that run none of the file's own code during the build and don't change the compiled code. `allowlist_tests.sh` attacks it; it doesn't prove there's no way past it. With it, the library the host program loads is compiled from the same definition the proofs are about, up to the compilers. It rejects declared names with a component starting with `_`, which Lean reserves (`X._unsafe_rec` replaces `X`'s compiled code); whether the compiler misuses other names is a known risk, not checked (`notes/writable-tree.md`, "Known risk");
  - `CheckLakefile.lean`: that its lists hold only Lake settings that don't change parsing and run no code of their own in the build. `lakefile_tests.sh` tests it;
  - `CheckBuild.lean`: that its rules reject compiled records that don't come from the module's own declarations, and accept those Lean makes for the allowed features. Tested on honest builds and one forgery per rule (`notes/post-build-check.md`), not proved. It reads what the build wrote and doesn't recompile, so it adds nothing if agent code runs during the build.
- **Trusted, not audited by us:**
  - Lean's compiler, runtime and kernel, and its three standard axioms. With `--paranoid`, the kernel's verdict is re-checked by five independent checkers.
  - Lean's core library, at the version pinned by `lean/lean-toolchain`: the definitions a spec relies on, and the run-time code behind library functions marked `@[extern]` or `@[implemented_by]` that an implementation uses. Decided Dec 2: trusted rather than pinned by statements of our own (the toy's reasons and the definitions its spec relies on: `README.md`, "What is proven, trusted, or out of scope"). A problem that moves to a newer Lean re-checks the definitions its spec relies on (`notes/infra-split-plan.md`, decision 3).
  - `lake comparator` and its `bwrap` sandbox: that they do what they say. Like the rest of the toolchain, they are shared by every Lean project and maintained by others.
  - srt 1.0.0 (`@anthropic-ai/sandbox-runtime`, pinned in `sandbox/common.sh`) and bwrap underneath: that the profiles in `sandbox/` are enforced. `sandbox_tests.sh` tests the main cases; it doesn't prove there's no way out. The agent's profile leaves most of `/tmp` readable, on purpose: a privacy exposure, not a way to cheat, since it can't write there (decided Dec 11; `notes/sandbox-plan.md`).
  - The process: that HEAD, when `judge.sh` runs, is the commit the user read; the user compares the hash it prints with their own record.

## Not done yet

- An argument that `SPEC-infrastructure.md`'s requirements and trusted items are enough for its guarantees, and the trusted items restated as only what each tool's provider documents (planned Dec 12: `notes/sufficiency-argument.md`). Until then the spec says what each requirement is for, but not that nothing is missing.
- Portability: the profiles hardcode `~/.npm-global`, `~/.elan`, Claude Code's native install path and `/tmp/claude-1000`, and hide `/mnt` for WSL ("Requirements"). A fix: `sandbox/common.sh` writes the profiles from the real paths at run time. It changes frozen files, so it waits until after the current audit.
- Running `judge.sh` in CI: needs `bwrap`, srt and unprivileged user namespaces (nested, for the comparator's own `bwrap`) on the runner. Untested.
