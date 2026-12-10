# Plan: separating the infrastructure from the problem (toy)

Agreed with the user, Dec 6, 2026 (eighteenth session). The decisions are agreed, and so are the fixed problem layout (step 3) and the file names (`files-infrastructure.txt`, `files-problem.txt`, `CheckChallenge.json`, `README-infrastructure.md`, `problem/`). Still open: JSON for step 1's settings (see "Blocker").

**Handover for the session that does the split:** read this note, then `notes/writable-tree.md`'s first section (the blocker), then the files named in each step. Do steps 0, 2–6 in order; step 1 waits for `notes/writable-tree.md`. Required-audit files are edited with the Edit tool, one visible change per call (handoff 7b). No commit unless the user asks.

## Terms

- **Infrastructure:** everything that stays the same from one problem to the next: the judge (`audit.sh`, `CheckChallenge.lean`'s checks, `sandbox/`), the agent's launcher, the file lists' format, their tests, and the sample problem with its tests.
- **Problem:** everything that changes with each problem: its spec, challenge, configuration, glue, build recipe, problem tests, and the agent's files.
- **Problem test:** a test of one problem (for example the differential test). A **toy problem test** is a problem test we run on the toy now (`difftest.py`); PyJWT will have its own problem tests.
- **Sample problem:** a solved problem kept as fixed test data for the infrastructure. **Sample problem test:** an infrastructure test that runs on the sample problem; it doesn't change with future problems. The toy becomes the sample problem once its agent's session is done.
- **Fixture:** a fixed, known setup that a test runs against. The sample problem is the infrastructure tests' fixture.

## Decisions

1. **Split by "changes with each problem or not".** A file holding both infrastructure and problem parts is split. A file holding infrastructure tests and sample problem tests isn't split: both stay. A file holding infrastructure tests and toy problem tests is split.
2. **The toy is the sample problem** (reading (ii), not (i)): once the toy's agent's session is done, its solution is kept as fixed test data, and the infrastructure tests run on it before each later problem's agent's session. No separate hand-written sample problem.
   - **Cold start:** the first problem has no earlier one, so for the toy the infrastructure tests still run only after its agent's session (procedure step 9, as decided Dec 2). This happens once. It recurs, in small, for an infrastructure feature that the sample problem doesn't use: the first problem that uses it tests it.
   - The attacks, rewritten in step 9, should patch by search-and-replace rather than line numbers, so they keep working as sample problem tests.
3. **Lean's version is infrastructure.** The judge depends on it (`CheckChallenge.lean` uses Lean's internal API; `syntaxTypes` lists the ways to add syntax in one version; `lake comparator` ships with the toolchain; the channel analysis in `notes/audit-integrity.md` was done on 4.36). A problem team that needs a newer Lean asks the infrastructure team for a new release. The spec also relies on Lean's core definitions (trusted, not pinned), so the problem team re-checks those.
4. **Versioned infrastructure.** Each infrastructure release is tagged; each problem records the release it was frozen and judged with, and keeps it. A new problem may use a newer release. A verdict means "judged by release X". Cost: a security fix to the judge must be applied to every release still in use, or the old ones retired.
5. **The infrastructure stays in `experiments/ffi-toy/` for now**, in separate files; it moves to a shared folder when PyJWT starts. Tags (decision 4) start with the move.

## Blocker found Dec 6: the judged tree is writable by agent code

While choosing the format of step 1's settings file, Claude found and tested a hole: agent code running during step 4's `lake build Challenge` can rewrite `CheckChallenge.lean` (and would be able to rewrite its settings file) before it runs. Details and the work: `notes/writable-tree.md`, a session of its own. Its fix decides where the checker and its settings live, so step 1 waits for it; steps 0 and 2–6 don't. The JSON-versus-Lean choice in step 1 has no security difference until then; the remaining reasons for JSON are that the checker stays one program importing no problem file, and the settings are readable without Lean. Not yet agreed by the user.

Since Dec 6 (nineteenth session): the fix is a definition hole, which makes `CheckChallenge.lean`'s statement and syntax checks redundant; its checks 3 and 4 (export name, swapped compiled code) are to be replaced by an allowlist for the implementation file (`notes/writable-tree.md`). So step 1 is likely to change shape (a settings file for checks that are going away), and should be revisited once the allowlist exists.

Since Dec 6 (twentieth session): the blocker is resolved. `CheckChallenge.lean` is deleted, so step 1 is dropped. Its replacement is the allowlist, `CheckImplementation.lean` (infrastructure), whose per-problem settings are the implementation file's path and its allowed imports. For now they are command-line arguments in `audit.sh` and `build.sh` (the toy: `lean/Toy/Categorize.lean`, no imports); the split should move them to the problem's side, e.g. into the fixed problem layout (step 3). New files to assign in step 2: `CheckImplementation.lean`, `allowlist_tests.sh`, `attacks/allowlist/` (infrastructure); `lean/Binding.lean`, `lean/comparator-binding.json`, `lean/Toy/Export.lean` (problem). `notes/writable-tree.md`, twentieth session.

## Steps (proposed)

0. **Record:** handoff section 7b (session entry; the terms under "Terminology") and a pointer in `CLAUDE.md`. Done Dec 6, eighteenth session.
1. **`CheckChallenge.lean`:** the checks stay; the problem's configuration moves to a new file, `CheckChallenge.json` (audit required, frozen; trees agent, judge), read at run time:
   - the theorems and their statements, each as a claim applied to a list of arguments (`Toy.c1`: `Toy.Spec.C1` applied to `Toy.categorizeFFI`; `Toy.c2Reachable`: `Toy.Spec.C2Reachable` applied to nothing);
   - the implementation module (`Toy.Categorize`);
   - the exported declaration and its symbol (`Toy.categorizeFFI`, `toy_categorize`).
   - JSON rather than a Lean module (see "Blocker" above for why this isn't a security choice). Names are parsed from strings; the check must reject a string that doesn't parse to the intended name (to test).
   - Test: `CheckChallenge.lean` on the placeholders, warm cache, timed, `timeout 10`: same 12 results as before. Then a wrong name in the JSON, and a malformed JSON: each must fail.
2. **`files.txt` → two lists:** `files-infrastructure.txt` and `files-problem.txt`, same format; the format header goes in the infrastructure list. `sandbox/common.sh` reads both; its checks are unchanged (every frozen entry in HEAD and unchanged; every tracked file listed in exactly one list). Entries assigned as agreed Dec 6 (infrastructure: the lists themselves, `audit.sh`, `run_agent.sh`, `sandbox/`, `CheckChallenge.lean`, `lean/lean-toolchain`, `files_tests.sh`, `sandbox_tests.sh`, `attacks.sh`, `attacks/`, the infrastructure README; the rest problem). Update `files_tests.sh` and run it.
   - Done Dec 6 (twenty-first session), not committed. `files.txt` renamed (`git mv`) to `files-infrastructure.txt`, which keeps the format header; `files-problem.txt` is new, with a short header pointing there. Infrastructure: `files-infrastructure.txt`, `CheckImplementation.lean`, `lean/lean-toolchain`, `audit.sh`, `run_agent.sh`, `sandbox/` (three files), `attacks.sh`, `attacks/`, `sandbox_tests.sh`, `files_tests.sh`, `allowlist_tests.sh`; the rest problem, including `build.sh` and `README.md` (until step 4 adds the infrastructure README). One choice to confirm: `files-problem.txt` is listed in itself, not in the infrastructure list ("the lists themselves" above), since it changes with each problem (decision 1); both lists are checked against HEAD before either is read either way.
   - `common.sh`: `FILE_LISTS`; `read_files` calls a new `read_list` per list, then checks dirs across both; a path in both lists stops with "path listed twice", naming the list and line where the second copy is read (the infrastructure list is read first); error messages say "file lists" where they said `files.txt`.
   - `files_tests.sh`: 56 cases, all pass, 15 s (new: each list edited, the problem list deleted or not in HEAD, a missing infrastructure file, an entry moved between lists, line numbers per list, a path in both lists). Its copy step missed a file removed from the index (the rename); it now uses `git diff --no-renames HEAD` plus untracked files.
   - Left for step 5: the comments in `audit.sh`, `build.sh`, `run_agent.sh` and the README still name `files.txt`.
3. **`audit.sh`, `run_agent.sh`:** a fixed problem layout instead of parameters (every problem has `lean/Challenge.lean`, `lean/comparator.json`, `CheckChallenge.json`, `build.sh`), written down in the infrastructure README; comments no longer name the toy's files; `run_agent.sh`'s `toy/` folder renamed `problem/`.
   - Done Dec 10 (twenty-first session), not committed. The file list above is out of date (`CheckChallenge.json` is gone); the layout is in `experiments/ffi-toy/README-infrastructure.md`, "Problem layout" (new; only that section so far).
   - Decided Dec 10 (the user): a fixed path, `lean/Implementation.lean`, for every problem's implementation, which may import nothing. Considered: a settings file, `implementation.txt`, holding the path and the allowed imports (built and dropped the same day). Principle (the user): don't decide the infrastructure by how the toy stands today. The toy's `lean/Toy/Categorize.lean` is renamed (older notes use the old name); Lake library `Implementation` added, and `Toy.lean` no longer imports the implementation.
   - The scripts still use their own folder as the problem's. After the move, agreed Dec 10: `audit.sh PROBLEM_DIR AGENT_DIR`, `run_agent.sh PROBLEM_DIR RUN_DIR`.
   - Tested: `files_tests.sh` (56), `allowlist_tests.sh` (87) and `sandbox_tests.sh` pass. In a scratch clone: `audit.sh` on placeholders fails only at the comparator; with `comparator.json` cut down to `Toy.c1`, an honest solution passes and one with its own body fails at the binding step; `#eval` in the implementation is refused by `audit.sh` and `build.sh`; `build.sh` builds; `run_agent.sh RUN_DIR --version` runs (before the rename).
   - Found and fixed, older than this step: in the temporary trees, `CheckImplementation.lean` and `build.sh`'s `lean` and `leanc` ran from the tree's root, where elan doesn't see `lean/lean-toolchain`, so they used its default (`stable`) instead of the pinned version. Every Lean command now runs in the tree's `lean/`. Tested: pinning a version that doesn't exist makes both scripts fail at their first Lean command. (elan looks in the current folder and its parents only.)
4. **`README.md` → two:** `README-infrastructure.md` (how the judge, the sandbox, the file lists and the problem layout work; the infrastructure tests) and the toy's `README.md` (the toy, its results and findings, what's proven).
5. **References:** update `CLAUDE.md`, handoff 7b, `notes/sandbox-plan.md`, `notes/audit-integrity.md` and the scripts' comments where they name `files.txt` or describe a moved part.
6. **Run:** `files_tests.sh`, `sandbox_tests.sh`, `CheckChallenge.lean`, and `audit.sh` in a scratch clone with a throwaway commit (it should still fail only at the comparator, on placeholders).

## Left for the move to a shared folder (PyJWT)

- The shared folder and the first tag.
- A check in `common.sh` that a problem's `lean/lean-toolchain` matches the release's.
- Storing the toy's solution as the sample problem, and the attacks as sample problem tests.
