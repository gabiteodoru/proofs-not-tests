# Spec: the infrastructure

Audit: required, frozen.

**Status: draft, Dec 11, 2026; the user's reading started Dec 12 (up to the judge's section, with changes) and paused for an argument that the requirements suffice (`notes/sufficiency-argument.md`); to be read again from the top.** This file is to the infrastructure what `SPEC.md` is to a problem: the claim the infrastructure makes, and what each of its files must do for that claim to hold. Every infrastructure file must meet its requirements here, as `Spec.lean` must match `SPEC.md`. Each file's header says how it does so; where a header and this file disagree, this file is the one to fix the header against, or to change on purpose.

## Context (informative, not part of the spec)

A problem is a folder holding a spec, a Lean challenge with the implementation left as a definition hole, and the files that turn a Lean implementation into something a host program calls. An agent, in a sandboxed session, writes two files: the implementation and the proofs. A human then runs `judge.sh` for the verdict, and the problem's `build.sh` for the library. The infrastructure is what stays the same from one problem to the next: the file lists' format, the scripts, the checks they run and the sandboxes. Its job is to make "passed" mean something a human can rely on without reading the agent's files. Background: `README-infrastructure.md`; the procedure: handoff section 7b, "The procedure".

## Labels (informative, not part of the spec)

- **G1–G3, guarantees:** what a passing verdict, a successful build, and the agent's session mean.
- **F1–F3, file lists; S1–S4, sandboxes and tools; J1–J6, the judge; K1–K3, the checks; R1, the agent's launcher:** requirements on the infrastructure's files.
- **P1–P5, problem obligations:** what every problem must provide for the guarantees to hold. They are checked when a problem is audited, not here.
- **T1–T6, trusted:** what the guarantees rest on without our checking it.

## Definitions

- **The folder:** the folder holding the scripts; for now, also the problem's folder.
- **Tree:** a folder on disk, with the files and folders inside it, as in "directory tree". It is not a data structure. Each tree here is a new folder that a script creates and fills with copies of the files a run needs, chosen by the file lists. There are three kinds: **agent** (the agent's copy, made by `run_agent.sh`), **judge** (the two copies `judge.sh` judges) and **build** (the copy `build.sh` builds the library in).
- **The file lists:** `files-infrastructure.txt` and `files-problem.txt`. An **entry** is one line of them: a path, an owner (human or agent), an audit attribute (required, optional or none), and the trees it goes into. The format is in `files-infrastructure.txt`'s header.
- **Agent file:** an entry whose owner is agent. **Frozen entry:** an entry whose owner is human and whose audit attribute isn't none or whose trees aren't "-".
- **The checks:** K1–K3, the Lean programs `CheckImplementation.lean`, `CheckLakefile.lean` and `CheckBuild.lean`. Each accepts or rejects one input on one narrow property, and none says on its own that the theorems hold. The judge and `build.sh` run them as gates: a rejection stops the script. Two other checks are named, not counted among "the checks": F2's check (in `sandbox/common.sh`), and `lake comparator`, which checks the proofs and is trusted (T4) rather than specified here.
- **The judge:** `judge.sh`, the procedure in J1–J6: it runs F2's check, K2, K1 and `lake comparator` in fresh trees, in the judge's profile with the pinned tools, and combines their results into one pass or fail verdict on the agent's files, which may be adversarial, without a human reading them. That verdict is what G1 is about. It is a fixed program, not an LLM, and makes no judgement calls. The judge trees and the judge's profile are named after it, though `build.sh` uses the profile too. **To audit** is reserved for a human reading files (an entry's audit attribute; the audited commit); the judge doesn't audit.
- **The audited commit, H:** the repository's HEAD when a script runs. The human records the hash of the commit they read; the scripts print H.
- **`AGENT_DIR`:** a folder holding the agent's files at their entries' paths. Nothing else is read from it.
- **The implementation file:** `lean/Implementation.lean`, an agent file. **The solution file:** `lean/Solution.lean`, the other agent file. **The hole:** the definition `lean/Challenge.lean` declares without a body, for the solution to fill.
- **The pinned release:** the Lean release named in `lean/lean-toolchain`.
- **Agent code:** any term or command written in an agent file.
- **To run (agent code):** to execute it as a program, compiled or interpreted. Reducing terms inside Lean's type checker (as `decide` and `simp` do) is not running them.

## Guarantees

- **G1 (the verdict).** Suppose `./judge.sh AGENT_DIR --paranoid` prints `audited commit: H` and ends with `JUDGE PASSED`, H is the commit the human read, and the trusted items T1–T6 (section "Trusted": the process, Lean, its library, the comparator, the sandbox, the machine) hold. Then:
  1. every theorem named in `lean/comparator.json`, with the statement it has in `lean/Challenge.lean` at H, is proved in `AGENT_DIR`'s solution file, using only the axioms `lean/comparator.json` permits, for the definition the solution gives the hole. The kernel and five independent checkers accept the proofs;
  2. that definition, and every definition its body uses, is identical to the one in `AGENT_DIR`'s implementation file;
  3. so, from 1 and 2, every one of those theorems holds for the implementation file's definition. The proofs and the implementation are separate files, written separately; 2 is what ties them;
  4. building the implementation file, with the problem's Lake configuration at H, on the pinned release, runs no agent code, and the code compiled from it computes what its definition says.
  - Without `--paranoid`, the same holds, except that only Lean's kernel checks the proofs.
- **G2 (the build).** Suppose further that `./build.sh AGENT_DIR` then succeeds on the same commit H and the same agent files. Then the library it outputs is compiled from the implementation file of G1, on the pinned release. Before any C was compiled, the compiler's records for the implementation were found to belong to its own declarations, in the forms Lean itself makes (K3). So, by G1.3 and G1.4, the Lean function in the library computes a function for which the theorems hold.
- **G3 (the session).** The agent's session, started by `./run_agent.sh RUN_DIR`, works on a copy of the agent tree at H outside the repository. It can't change H, the frozen files the verdict uses, or the user's files and tools outside `RUN_DIR`. So G1 and G2 depend on the agent only through its two files.

Not claimed: anything about the glue between the library and its host program (the problem's own trusted files), running time or memory, or code the compilers produce wrongly (T2). G1 says nothing if H isn't the commit the human read.

Also not claimed: anything about what the agent can read. G3 is about changes only. The agent can read most of the machine outside `/home`, `/tmp` included. `judge.sh` and `build.sh` build their trees in `/tmp`, so an agent session running at the same time as another run is judged could read that run's solution. This can't change a verdict, but it could contaminate a measurement, so run one thing at a time (accepted Dec 11; `notes/sandbox-plan.md`).

## Requirements: the file lists

- **F1 (format).** The scripts read both file lists and stop on any line that breaks `files-infrastructure.txt`'s format. A path may appear only once across both lists, and no entry may lie inside a dir entry.
  - Needed for: F2 and F3 act on a well-defined set of entries.
- **F2 (the check against H).** It passes only if:
  1. both file lists are files in H that match it on disk and in the index;
  2. every frozen entry is in H, as a file or a dir as its path says, and matches it on disk and in the index, with no untracked file inside a frozen dir;
  3. every file git tracks in the folder is an entry or lies inside a dir entry.
  - Run by: `judge.sh` (J1), `run_agent.sh` (R1) and every problem's `build.sh` (P5), before anything else; each stops if it fails.
  - Needed for: the judge that runs, and the files it judges, are the ones the human read at H; a new file can't go unnoticed.
- **F3 (the trees).** A tree holds exactly the entries for its kind, at their paths: human entries copied from the folder, agent entries from `AGENT_DIR` (or the folder's placeholders when none is given). Each file must be a regular file reached without symlinks, and each dir must hold only regular files and dirs.
  - Needed for: no build output, untracked file, or file the agent edited in its own copy gets into a tree, except the agent's two files; a symlink can't bring in a file outside the folder.

## Requirements: sandboxes and tools

- **S1 (srt).** The scripts stop unless srt is version 1.0.0.
- **S2 (the judge's profile, `sandbox/judge.json`).** A command run in it has no network; it can write only inside its tree; it can't read `/home` (except the Lean toolchain, srt's helper binaries and its tree), Claude Code's session folders, or the Windows drives; and it starts with a clean environment (only `HOME`, `TERM`, `LANG`, and a fixed `PATH`).
  - Needed for: code run while reading or building agent files can't change the folder, other trees, the user's files or the tools, and can't reach the network.
- **S3 (the agent's profile, `sandbox/agent.json`).** As S2, plus network to `api.anthropic.com` and `platform.claude.com` only, and reads of Claude Code's installed binaries.
- **S4 (the pinned tools).** Before any Lean command in a sandbox, every Lean tool (`lean`, `lake`, `leanc`) is fixed to the pinned release, and the scripts stop unless the pin is a plain release name and the tools report that release and come from its toolchain. A Lean process that panics stops with an error.
  - Needed for: the checks, the comparator and the build all use one Lean, the one the human audited against.

## Requirements: the judge (`judge.sh`)

`judge.sh` must do the following, in this order. Each step says what it is for.

- **J1.** It runs F2's check before anything else, and prints H.
  - Needed for: every later step runs on the files the human read at H, plus the agent's two; the printed H is what the human compares with their record (T1).
- **J2.** It builds two judge trees from `AGENT_DIR` (F3).
  - Needed for: what is judged is exactly H's files plus the agent's two; J5 needs a tree that J4 hasn't built in.
- **J3.** In the first tree, before anything is built, it runs K2, then K1 on the implementation file.
  - Needed for: G1.4. Building runs Lake and `lean` on the agent's files, so the checks must pass first.
- **J4.** Then, in the first tree, it runs `lake comparator`, with `--paranoid` when given.
  - Needed for: G1.1.
- **J5.** Then, in the second tree, it runs `lake comparator --config comparator-binding.json`.
  - Needed for: G1.2, and so G1.3. The second tree is fresh, so nothing built in J4 is reused.
- **J6.** J3–J5 run in the judge's profile (S2) with the pinned tools (S4). `judge.sh` stops at the first step that fails, and prints `JUDGE PASSED` only if every step passed.
  - Needed for: S2 and S4 apply to every step that reads or builds the agent's files; a failed step can't be hidden by a later one passing.

## Requirements: the checks

- **K1 (`CheckImplementation.lean`).** It reads a file as text, with Lean's own parser and default options, and accepts it only if, once the file is built:
  1. no agent code runs during the build;
  2. nothing in the file makes the compiled code compute something other than the definition the kernel checks.
  - It must also accept the features an honest implementation needs; its lists say which ones.
  - Needed for: G1.4, and so that the proofs, the judge's builds and `build.sh` all get the same definition from the file.
- **K2 (`CheckLakefile.lean`).** It accepts the problem's Lake configuration only if there is no `lakefile.lean`, and if `lakefile.toml` holds only settings that don't change how `lean` parses files and that load no code of their own (plugins, dynamic libraries, extra arguments).
  - Needed for: every `lean` the build starts parses the implementation file as K1 did.
- **K3 (`CheckBuild.lean`).** It loads the built `Implementation` module without running its code, and accepts it only if the compiler's records (kernel constants, compiled code, `implemented_by`, the extensions with entries) belong to the module's own declarations, in the forms Lean itself makes.
  - Needed for: G2, as a second layer behind K1 for gaps that run no code. It adds nothing if agent code runs during the build, since that code could forge what K3 reads.

## Requirements: the agent's launcher (`run_agent.sh`)

- **R1.** It runs F2's check before anything else, then fills a new folder outside the repository with the agent tree (F3), with no `.git`, and starts Claude Code there in the agent's profile (S3). It logs H and Claude Code's version, and afterwards lists the files the agent changed outside its own. That list is evidence, not part of the verdict.
  - Needed for: G3.

## Problem obligations

Every problem must provide the following. They are audited with the problem, against its own spec.

- **P1.** The layout in `README-infrastructure.md`, "Problem layout": `files-problem.txt`, and a Lake project in `lean/` holding `lean-toolchain`, `Challenge.lean`, `comparator.json` and `comparator-binding.json`.
- **P2.** `Challenge.lean` imports no agent file, and leaves the implementation as a definition hole.
- **P3.** `comparator.json` names the challenge, the solution, every theorem the spec asks for, and only the permitted axioms.
- **P4.** `comparator-binding.json`, with the problem's binding module, checks that the solution's definition for the hole is identical to the implementation file's.
- **P5.** `build.sh` runs F2's check before anything else, builds a build tree (F3) from the same `AGENT_DIR`, and, in the judge's profile with the pinned tools: runs K2, then K1, before anything is built; runs K3 after the Lean build and before any C is compiled; copies out only regular files.

## Trusted

What G1–G3 rest on that we don't check. Each item says what it is trusted to do.

- **T1 (the process).** H is the commit the human read: they compare the hash a script prints with their own record.
- **T2 (Lean).** Lean's kernel, compiler and runtime at the pinned release, and its three standard axioms. With `--paranoid`, five independent checkers re-check the kernel's verdict.
- **T3 (Lean's library).** Lean's core library at the pinned release: the definitions a spec relies on, and the run-time code behind library functions an implementation uses.
- **T4 (`lake comparator`).** That it and its `bwrap` sandbox do what they say.
- **T5 (srt and bwrap).** That the profiles in `sandbox/` are enforced.
- **T6 (the machine).** The `git`, shell and system tools the scripts run outside the sandbox, which G3 keeps the agent from changing.

The infrastructure's own files are relied on too, but they are left off this list because they are checked: a human reads them before the freeze and confirms that they meet this file's requirements.
