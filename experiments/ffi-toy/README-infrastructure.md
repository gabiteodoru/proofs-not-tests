# Infrastructure

What stays the same from one problem to the next. Draft: for now only the problem layout; the rest moves here from `README.md` (`notes/infra-split-plan.md`, step 4).

## Problem layout

One problem per folder. The scripts find a problem's files at these paths, the same in every problem:

- `files-problem.txt`: the problem's file list: which files it has, who writes each, and which trees each goes into. Format: `files-infrastructure.txt`'s header. Read by `audit.sh`, `run_agent.sh` and `build.sh`, through `sandbox/common.sh`.
- `lean/`: a Lake project, where `audit.sh` (steps 3–5) runs the allowlist and `lake comparator`. It holds:
  - `Challenge.lean`: the statements to prove, with the implementation as a definition hole. It imports no agent file.
  - `Implementation.lean`: the agent's implementation, in one file that imports nothing. `audit.sh` (step 3) runs `CheckImplementation.lean` on it, after `CheckLakefile.lean` on `lean/lakefile.toml`.
  - `comparator.json`: the comparator's configuration for the proofs; it names the challenge and solution modules.
  - `comparator-binding.json`: the same for the binding check; it names the problem's binding module.
- `build.sh AGENT_DIR`: builds the problem's library from the agent's files. Run by hand, after the audit; no infrastructure script runs it. After its Lean build it must run `CheckBuild.lean` in `lean/`, which checks the built module `Implementation`.

Everything else in the folder is named as the problem likes, as long as it's in `files-problem.txt`.

For now the infrastructure shares the toy's folder, so the scripts use their own folder as the problem's. After the move to a shared folder, the problem's folder becomes their first argument: `audit.sh PROBLEM_DIR AGENT_DIR`, `run_agent.sh PROBLEM_DIR RUN_DIR` (agreed Dec 10).
