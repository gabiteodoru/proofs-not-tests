# proofs-not-tests: start here

A public portfolio repo: a Lean proof that the fix for PyJWT CVE-2026-48523 (an algorithm allow-list bypass) is correct, and that the bug existed before it. "AI writes the Lean proofs, humans audit the spec" (Leo de Moura).

## What to read, in order

1. `verified-auth-benchmark-handoff.md`, **section 7b only** ("Session state"): what's done, what's next, how the user works. Read section 6 too if the task is about the plan or the write-up.
2. `notes/cve-2026-48523.md`: the bug, the decision logic, the spec (decisions D1–D6, agreed with the user; don't reopen them unless asked), and the Lean modeling plan.
3. Only when the task touches it:
   - `experiments/ffi-toy/README.md`: the toy problem: calling compiled Lean from Python (build steps, ownership rules, packaging limits), its files, results, findings, and what's proven.
   - `experiments/ffi-toy/SPEC-infrastructure.md`: the infrastructure's spec (audit: required): its guarantees, each file's requirements, the problem's obligations, what's trusted.
   - `experiments/ffi-toy/README-infrastructure.md`: what stays the same across problems: the file attributes, the judge (`judge.sh` and its checks), the sandbox, the problem layout, their tests, and what they ask you to trust.
   - `notes/python-lean-contract-gaps.md`: Python vs Lean primitives with different contracts.
   - `notes/audit-integrity.md`: whether the proven claim is the one a human audited (shadowing, the comparator, binding the audited spec to the judged one, team-level spec ownership).
   - `notes/sandbox-plan.md`: the srt sandboxes for the agent and the judge (decisions, steps, test results), and how `judge.sh`, `build.sh` and `run_agent.sh` check the frozen files against the audited commit (HEAD) and build their trees from the file lists (`files-infrastructure.txt`, `files-problem.txt`; one `files.txt` until Dec 6).
   - `notes/infra-split-plan.md`: separating the infrastructure (the judge, sandbox, file lists, sample problem) from each problem: terms, decisions, agreed file names, steps.
   - `notes/writable-tree.md`: the hole found Dec 6 (agent code in `judge.sh`'s builds can rewrite the checker or its input), its root cause (the challenge imported the implementation), the fix for the proofs (a definition hole), and the binary gap's fix (the allowlist `CheckImplementation.lean`, the export wrapper and the binding check), built and tested Dec 6.
   - `notes/post-build-check.md`: the check of the compiled implementation's records after `build.sh`'s Lean build (`CheckBuild.lean`): why, where it runs, the experiment, the four rules, tests (done Dec 11).
   - `notes/sufficiency-argument.md`: to do (planned Dec 12): an argument that `SPEC-infrastructure.md`'s requirements and trusted items imply its guarantees, process by process; the rule for third-party tools (trust only what the provider documents, never our experiments); the compiler as an assumption, and the better approach for the write-up.
   - `notes/lean-judge-prior-art-survey.md`: research Claude's survey of Lean proof judges, their exploits and fixes (Dec 6), written from `notes/lean-judge-research-prompt.md`.
   - `notes/audit-scoping.md`: marking code must-read vs may-skip as an idea of its own; prior work (TCB, LCF, isolation), why security libraries lack it, the CVE as "check vs use", and a prompt for a research session.
   - `notes/dafny-trial-plan.md`: trying Dafny on the toy (Lean and Python weren't requirements): why, what to measure, steps; for its own session (Dec 10). Its prompt for a research Claude (Dafny as a judge, the soundness bug found Dec 10) is `notes/dafny-research-prompt.md`; its answers, re-tested, and its Lean-vs-Dafny recommendation with corrections, are in `notes/dafny-judge-research.md` (Dec 11).
   - `notes/complexity.md`: running time and memory: what Lean can bound, the counter problem, fit with the toy and PyJWT, slowdown-attack candidates (out of scope for now).
   - `notes/lean-learnings.md`: Lean facts found by experiment, with commands to repeat them.
   - `references/`: third-party documents kept unmodified (RFC 8725, the JWT best-practice standard), with sources and licenses in its README.

## Usually skip

- Handoff sections 1–5 and 6b: background research and a backup plan.
- `Literature check AI-written specs and proofs (answers for Claude Code).md`: prior-work survey; read it for the write-up only.
- `vendor/` (gitignored clones of PyJWT and lean-zip). For PyJWT, read the specific function at the specific commit (pre-fix `95791b1^`, fix `95791b1`, `jwt/api_jws.py`, `_verify_signature`), not whole files.

## Working rules

- Keep session state and repo rules in handoff section 7b, not here; this file only points. Update 7b at the end of a session.
- Each fact has one home; elsewhere, summarize in a line and point to it.
- Lean 4.36.0. `lake build` at the root builds the main library; `experiments/ffi-toy/build.sh` builds the toy.
- To move or copy a block of lines between files (or within one), use `cut_paste.py` at the root: `./cut_paste.py {copy|cut} <src> <start> <end> <dst> <dst_line> [--yes]`. Lines are 1-indexed and inclusive; the block goes before `dst_line`, or at the end if it's 0; `dst` is created if missing. It asks before writing unless `--yes` is given.
