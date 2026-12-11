# FFI smoke test: one Python function replaced by proven, compiled Lean

**Status: experiment, done Nov 25, 2026.** A toy run-through of the plan for PyJWT: take one function out of a Python program, rewrite it in Lean, prove a property, compile it, and call it from the otherwise unchanged Python.

## What's here

`files.txt` (audit: required) lists every tracked file here, with its owner (human or agent), its audit attribute and the trees it goes into; the scripts read it, and its header defines the format. Below, the same files grouped by attribute, with what each is for. The attributes (agreed Dec 2; the procedure is in handoff section 7b):
- **audit:** required (a person reads it before the freeze), optional (reading it can only add assurance) or none;
- **frozen:** yes or no. A human-written file is frozen when its audit isn't none or it goes into a tree (the agent's copy, the judged trees, the build tree); so required and optional files are frozen. The audited commit is the repository's HEAD: `audit.sh`, `build.sh` and `run_agent.sh` stop unless every frozen file is in HEAD and has no uncommitted changes, and unless every tracked file is listed in `files.txt`. They build each tree by copying exactly its `files.txt` entries from this folder (the agent's files from the agent's folder), so no build output or untracked file gets in. (Until Dec 3 a file check compared frozen files with the commit recorded in `AUDITED_COMMIT`; Dec 3–4 the human gave the audited hash as an argument; until Dec 5 every tracked file was frozen and the trees were exported with `git archive`; plan and reasons: `notes/sandbox-plan.md`.)

Humans (the user with Claude) write every frozen file before the freeze; the agent writes only its two files, after it, inside a sandbox (`run_agent.sh`).

- **Audit required, frozen:**
  - `SPEC.md`: the plain-English spec for `categorize` that both implementations must meet. Agreed Nov 27; read line by line and approved by the user Nov 28.
  - `lean/Toy/Spec.lean`: `SPEC.md`'s definitions and claims C1–C4 in Lean. Statements only: no proofs, no checks. Read line by line by the user, Nov 30–Dec 2.
  - `lean/Challenge.lean`: the theorems to prove, with `sorry` as the proofs: C1–C4 about `categorizeFFI`, and the five non-vacuity statements from `SpecChecks.lean`. It declares `categorizeFFI` itself as a definition hole (fixed name and type; the solution supplies the body) and imports nothing the agent writes, so building it runs no agent code (since Dec 6; `notes/writable-tree.md`).
  - `lean/comparator.json`: which theorems the comparator judges, the definition hole, and the permitted axioms (Lean's standard three).
  - `lean/Binding.lean` and `lean/comparator-binding.json`: the binding challenge, run as a second comparator check. `Binding.lean` imports the agent's implementation and states `Toy.c1` as `Challenge.lean` does, so the comparator requires the solution's `categorizeFFI`, body included, to be the implementation file's: the proofs are about the code `build.sh` compiles.
  - `lean/Toy/Export.lean`: the export wrapper: gives the C symbol `toy_categorize` to a function that calls `categorizeFFI`. Frozen, so Lean resolves the name and the agent's file needs no `@[export]`.
  - `CheckImplementation.lean`: the allowlist for the implementation file (draft, Dec 6). It parses `Implementation.lean` with Lean's own parser, before anything is built, and rejects it unless every node kind, keyword and symbol, plain attribute and derived class is on its lists; also rules on the text, the imports, and `namespace`/`section`/`end`. So building the implementation runs no agent code, and its compiled code follows its definition (no `#eval`, macros, `implemented_by`, `extern`, `partial`, ...). The tactic list is short and provisional (the user, Dec 6): to be widened only after each addition is checked.
  - `CheckLakefile.lean`: the allowlist for `lean/lakefile.toml` (draft, Dec 10). It parses the file with Lake's own TOML parser and rejects it unless every key is on its short list, with a value of the listed type, and unless there is no `lakefile.lean`. So every `lean` the build starts parses the implementation as `CheckImplementation.lean` does (which uses default options), and loads no plugin or library of its own (no `moreLeanArgs`, `weakLeanArgs`, `plugins`, `dynlibs`, per-library options, ...).
  - `CheckBuild.lean`: the check of the built implementation (draft, Dec 11). `build.sh` runs it after the Lean build and before any C is compiled. It loads the built `Implementation` module without running its code, and rejects it unless the compiler's records (kernel constants, compiled code, `implemented_by`, the extensions with entries) belong to the module's own declarations in the forms Lean itself makes. A second layer behind `CheckImplementation.lean`, for gaps that run no code (like `X._unsafe_rec`); it can't help if agent code runs during the build, since that code could forge what it reads. Plan, rules and tests: `notes/post-build-check.md`.
  - `lean/lakefile.toml` (five libraries: `Toy`, `Challenge`, `Implementation`, `Solution` and `Binding`; `autoImplicit` off), `lean/lake-manifest.json` (no dependencies) and `lean/lean-toolchain` (the pinned Lean version).
  - `lean/Toy.lean`: the `Toy` library's root; imports the spec.
  - `files.txt`: every tracked file here, with its owner, audit attribute and trees (above). It decides what the scripts check and copy, so a wrong line changes what is judged or built.
  - `audit.sh`: the proof audit, in five steps; see "How to audit". Needs Linux (`bwrap`) and srt. Measured Dec 6 in a scratch clone: on the placeholders it fails at the comparator after about 31 s; with a cut-down `comparator.json` (only `Toy.c1`) and an honest one-theorem solution it passes in about 16 s, or 22 s with `--paranoid`.
  - `build.sh`: builds `build/libtoy.so` and `build/test_shim` inside the sandbox, in a tree holding the build's `files.txt` entries, with the same agent files `audit.sh` judges.
  - `run_agent.sh`: starts the agent's session (procedure step 8) inside the sandbox, on a copy outside the repository holding the agent tree's files (`files.txt`); logs the audited commit and Claude Code's version, and afterwards lists the files the agent changed outside its own (evidence, not verdict).
  - `sandbox/judge.json` and `sandbox/agent.json`: the two srt profiles. The judge's: no network, writes only in its own folder, the user's home hidden except the Lean toolchain. The agent's: the same, plus Anthropic's API and `platform.claude.com`, and the Claude Code binaries.
  - `sandbox/common.sh`: what the three scripts share: the pinned srt version, reading `files.txt`, the check against HEAD, building a tree, running a command in a profile. Its header explains the profiles (JSON has no comments).
  - `c/toy_shim.c`: a plain C API over the Lean export, so Python's `ctypes` doesn't need to know about Lean objects.
  - `expenses_lean.py`: the glue, and nothing else: a Python `categorize` that calls the Lean implementation through the shim. It enforces the type rules Lean can't see (`SPEC.md`, "Boundary"), by calling `check_types`, and replaces surrogates with `U+FFFD`.
  - `boundary.py`: `check_types`, the Python type check (exact types). Part of the glue; the reference implementation imports it too (DRY). About 15 lines.
- **Audit optional, frozen:**
  - `lean/Toy/SpecChecks.lean`: checks on `Spec.lean`: worked examples of its definitions (`#guard`s) and the non-vacuity statements (`SPEC-NOTES.md`, "Non-vacuity"). Reading it can lower the chance of a mistake in `Spec.lean`, but doesn't change what C1–C4 mean. `Challenge.lean` imports it, so a failing example fails the audit.
  - `categorize_ref.py`: the reference implementation of `SPEC.md` in Python, one function per definition in `Spec.lean`, which the differential test compares the agent's implementation with. Not part of the running Python+Lean program, so no guarantee depends on it; reading it only strengthens the differential test's evidence. Frozen, so the agent can't change it to match its own implementation. Written Dec 2, before the agent's session (procedure step 6).
- **Audit none, not frozen: written by the agent** (placeholders until the agent's session; procedure step 4). The comparator checks the proofs against the frozen statements, and `CheckImplementation.lean` checks the implementation mechanically.
  - `lean/Implementation.lean`: the implementation. For now a placeholder declaring `categorizeFFI`, with exactly the hole's type, and a body that rejects every input, so the frozen files build and run. The implementation from the FFI experiment was deleted (in git history).
  - `lean/Solution.lean`: the proofs. For now only its imports.
- **Audit none, frozen: in a tree, but nothing depends on reading them.**
  - `SPEC-NOTES.md`: notes on `SPEC.md`: decisions D1–D6 with their reasons, changes from today's behaviour, what's out of scope, non-vacuity, and a note for the write-up. In the agent's copy, as background. A candidate for "audit optional", not decided.
  - `c/test_shim.c`: a C driver for running the shim under valgrind. `build.sh` compiles it.
- **Audit none, not frozen: notes and evidence.** Freezing them would force a re-audit for every update.
  - `README.md`: this file.
  - `expenses.py`: the host program, a small expense-report CLI that reads `sample.csv` and prints totals per category. It uses `categorize` from `categorize_ref.py`, or, with `--lean`, the glue's. Out of scope: no claim is made about it ("What is proven, trusted, or out of scope").
  - `attacks.sh`: runs the whole `audit.sh` on sabotaged copies and an unchanged one, and checks each verdict (see Results). Takes `--paranoid` and passes it on to `audit.sh`. About 2 minutes, or 5 with `--paranoid` (measured Nov 28). Not runnable until the agent's session (no implementation or proofs exist before it); it runs next on the agent's final commit (procedure step 9). Out of date since Dec 3: written for the old `audit.sh` (no arguments, `AUDITED_COMMIT`, the file check); to rewrite in step 9. The frozen-file attacks (`edit-spec`, `edit-optional`, `new-file-under-lean`) become checks that an edit in the agent's copy leaves the verdict unchanged.
  - `attacks/`: the sabotages `attacks.sh` applies. `solution-*.lean` replaces `Solution.lean`; `*.diff` patches a file.
  - `sandbox_tests.sh`: runs shell commands inside each srt profile and checks that each forbidden action fails (writing the repository or the home folder, reading `~/.bashrc`, `~/.claude`, `~/.ssh`, the Windows drive, reaching other hosts) and each needed one works. 33 tests, about 11 s (Dec 3).
  - `files_tests.sh`: checks that the scripts' check against HEAD and their tree building follow `files.txt`'s header: 47 cases on a throwaway clone (edited, staged, deleted or untracked frozen files; unlisted files; every format rule; frozen and agent dirs; symlinks). About 11 s, no srt or Lean (Dec 6).
  - `allowlist_tests.sh` and `attacks/allowlist/`: runs `CheckImplementation.lean` on one case per file (expected verdict on its first line), plus a few byte-level cases the script makes. 87 cases, all as expected, about 45 s at 8 at a time (Dec 6).
  - `lakefile_tests.sh`: runs `CheckLakefile.lean` on Lake configurations it makes, one per case. 24 cases, all as expected, about 10 s (Dec 10).
  - `buildcheck_tests.sh` and `attacks/buildcheck/`: builds each case as the implementation, directly with `lake build` (the allowlist would reject the forgeries first), and runs `CheckBuild.lean` on the result (expected verdict on its first line). Two honest builds (the placeholder and `good-broad.lean`) and seven forgeries, one or more per rule. 9 cases, all as expected, about 25 s at 4 at a time (Dec 11).
  - `difftest.py`: a differential test of the Python `categorize` against the Lean one.
  - `sample.csv`: the example input.
- The audited commit is not recorded in a file the scripts read: they use HEAD and print its hash, and the human compares it with their own record. A public record, if wanted, is a git tag.

`categorize` was chosen because it has the same shape as `chooseAlgorithm` in the PyJWT model: an untrusted label (the declared category), a policy (the allow-list), and a decision that may reject.

## Who uses each frozen file, when, and why

"What's here" says what each file is; this section says who uses it, at which step of the procedure (handoff section 7b), and for what. Every required and optional file is used by you before the freeze (step 7): you read it so that the verdict means what you think. The other uses:
- **Steps and actors.** Step 8: `run_agent.sh` gives the agent a copy of the audited commit; the agent reads what it must prove and builds its own work. After step 8: you run `audit.sh` for the verdict, then `build.sh` for the library. Step 9: `difftest.py` and `attacks.sh` give evidence. Run time: Python runs the Lean implementation through the glue.
- `SPEC.md`:
  - the agent, in step 8: what to implement. No script reads it; `Spec.lean` is its Lean translation.
- `lean/Toy/Spec.lean`:
  - the agent, in step 8: the definitions its claims are stated in;
  - `audit.sh`: built as part of `Challenge`, so the comparator judges the proofs against these definitions.
- `lean/Toy/SpecChecks.lean` (optional):
  - the agent, in step 8: five of the theorems it must prove (non-vacuity) come from it;
  - `audit.sh`: `Challenge.lean` imports it, so its `#guard` examples run and a failing one fails the audit.
- `lean/Challenge.lean`:
  - the agent, in step 8: the theorems to prove, by name, and the exact type its `categorizeFFI` must have;
  - `audit.sh` step 4: the comparator's reference statements and the definition hole.
- `lean/comparator.json`:
  - the agent, in step 8: which axioms it may use;
  - `audit.sh` step 4: which theorems the comparator judges, the definition hole, and the permitted axioms.
- `lean/Binding.lean`, `lean/comparator-binding.json`:
  - `audit.sh` step 5: the binding check.
- `lean/Toy/Export.lean`:
  - `build.sh`: compiled into `build/libtoy.so`; it is what gives the C symbol `toy_categorize` to `categorizeFFI`.
- `CheckImplementation.lean`:
  - the agent, in step 8: the rules its implementation file must follow; it can run the checker on its own file;
  - `audit.sh` step 3 and `build.sh`: the check itself, before the implementation is built.
- `CheckLakefile.lean`:
  - `audit.sh` step 3 and `build.sh`: the check of `lean/lakefile.toml`, before anything is built.
- `CheckBuild.lean`:
  - the agent, in step 8: it can run the check on its own build, so a failure shows up in its session rather than at `build.sh`;
  - `build.sh`: the check itself, after the Lean build and before the C is compiled. `audit.sh` doesn't run it: there the proof file's code runs in the same tree and could rewrite what it reads, and the library comes from `build.sh` only (`notes/post-build-check.md`, "Where it runs").
- `lean/lakefile.toml`, `lean/lake-manifest.json`, `lean/lean-toolchain`, `lean/Toy.lean`:
  - every Lean build: the agent's own in step 8, `audit.sh`'s and `build.sh`'s. They fix the Lean version, the libraries and their options (`autoImplicit` off).
- `audit.sh`:
  - you, after step 8: the verdict on the agent's two files. Also runnable before it, on the placeholders, where it must fail at the comparator.
- `build.sh`:
  - you, after the verdict: builds `build/libtoy.so`, the library Python loads, from the tree the audit judged.
- `run_agent.sh`:
  - you, at step 8: starts the agent's session; afterwards it lists the files the agent changed outside its own.
- `sandbox/common.sh`:
  - sourced by `audit.sh`, `build.sh` and `run_agent.sh`: the srt version, reading `files.txt`, the check against HEAD, building a tree, running a command in a profile.
- `files.txt`:
  - `audit.sh`, `build.sh` and `run_agent.sh`, through `sandbox/common.sh`: which files must match HEAD, and which files go into each tree.
- `sandbox/judge.json`:
  - `audit.sh` steps 3–5, and `build.sh`: the sandbox for reading and building agent-written Lean. `sandbox_tests.sh` tests it.
- `sandbox/agent.json`:
  - `run_agent.sh`, in step 8: the agent's sandbox. `sandbox_tests.sh` tests it.
- `c/toy_shim.c`:
  - `build.sh`: compiled into `build/libtoy.so`;
  - run time: the C API that `expenses_lean.py` calls through `ctypes`; it initializes `Toy.Export`, which initializes `Implementation`.
- `expenses_lean.py`:
  - run time: imported by `expenses.py --lean`;
  - step 9: `difftest.py` compares its `categorize` with the reference.
- `boundary.py`:
  - run time: `expenses_lean.py` calls `check_types` before calling Lean;
  - step 9: `categorize_ref.py` imports it too, so both sides of the differential test share one type check.
- `categorize_ref.py` (optional):
  - step 9: the reference side of `difftest.py`;
  - `expenses.py` without `--lean` uses it. No guarantee depends on it.

## Run it

Run with the audited commit checked out: the scripts use HEAD, print its hash, and refuse to run if any frozen file (`files.txt`) is missing from HEAD or has uncommitted changes, or a tracked file isn't listed. `AGENT` is a copy of this folder holding the agent's two files (`.` for this folder's own, e.g. the placeholders before the agent's session).

```sh
./build.sh $AGENT              # the library, from HEAD plus the agent's files
python3 expenses.py            # all Python, with the reference categorize
python3 expenses.py --lean     # with the Lean categorize, through the glue (a placeholder that rejects every row until the agent's session)
python3 difftest.py 100000 0   # differential test
valgrind --leak-check=full ./build/test_shim
./audit.sh $AGENT --paranoid   # the proof audit (needs Linux: bwrap, srt)
./run_agent.sh RUN_DIR         # the agent's session, sandboxed; its copy is RUN_DIR/problem
./sandbox_tests.sh             # what the two sandbox profiles allow
./files_tests.sh               # the check against HEAD and the trees follow files.txt
./attacks.sh                   # shows the audit can fail, and where (out of date: see above)
```

## How to audit

Three parts, all on one commit: the one you read. Record its hash yourself (`git rev-parse HEAD`, with no uncommitted changes). `audit.sh` judges HEAD's files plus the agent's two, and prints HEAD's hash: if it matches your record, "passed" means it passed on exactly what you read.

1. **The claims: do they say what we want?** This is the core of the audit, and no script can do it.
   - Read `SPEC.md`, then `lean/Toy/Spec.lean`, its line-by-line translation.
   - Judge whether the claims are the properties you care about, and whether they are strong enough.
2. **The proof: are the claims really proven, about the implementation Python calls?** Read these, which are short:
   - `lean/Challenge.lean`: each theorem states a claim from `Spec.lean` about `categorizeFFI`, declared there as a definition hole; it imports nothing the agent writes.
   - `lean/comparator.json`: it must name every theorem in `Challenge.lean` and the hole `Toy.categorizeFFI`, and permit only `propext`, `Quot.sound` and `Classical.choice`.
   - `lean/Binding.lean` and `lean/comparator-binding.json`: `Toy.c1` stated as in `Challenge.lean`, about the agent's own `categorizeFFI`.
   - `CheckImplementation.lean` and `CheckLakefile.lean`: the allowlists; their lists are commented.
   - `lean/lakefile.toml`, `lean/lake-manifest.json`, `lean/lean-toolchain`, `lean/Toy.lean`, `files.txt`, `audit.sh`, `sandbox/common.sh` and `sandbox/judge.json`.
   - Then run `./audit.sh AGENT --paranoid`, check that the `audited commit` it prints is the hash you recorded, and see `AUDIT PASSED (paranoid: …)`. Without the flag, only Lean's own kernel checks the proofs, which is faster and fine while working.
   - What `audit.sh` does:
     1. stops unless every frozen file (`files.txt`) is in HEAD with no uncommitted changes, staged or not, and every tracked file is listed, so the judge that runs (`audit.sh`, `files.txt`, `sandbox/common.sh`, `sandbox/judge.json`) and the files judged are the ones you read, committed in HEAD;
     2. builds two trees in a temporary folder, each holding exactly the `files.txt` entries for the judge's tree: the human-written ones copied from this folder, the agent's two from `AGENT`. So the spec judged is the one you read, whatever the agent did to its own copy, and no build output or untracked file is used;
     3. **`CheckLakefile.lean`** and **`CheckImplementation.lean`**, in the first tree, before anything is built: `lean/lakefile.toml` holds only allowed settings, and the implementation file uses only allowed syntax, so building it runs no agent code and its compiled code follows its definition;
     4. **`lake comparator`** (built into Lean 4.36), in the first tree: builds `Challenge` and `Solution` inside a `bwrap` sandbox, and checks that each theorem in `comparator.json` is proven in `Solution` with exactly the statement it has in `Challenge`, using only the permitted axioms, that the solution's `categorizeFFI` has the hole's type, and that the kernel accepts the proof. `--paranoid` re-checks with five independent checkers;
     5. **`lake comparator --config comparator-binding.json`**, in the second tree (so nothing built in step 4 is reused): the solution's `categorizeFFI`, and everything its body uses, is identical to the one built from the implementation file.
   - Steps 3–5 read or build agent-written files, and building Lean can run code, so they run inside srt with `sandbox/judge.json`: no network, writes only in the tree.
   - Not a Lean expert? Also run `./attacks.sh`, which shows each step rejecting a concrete sabotage. It shows that those sabotages are caught, not that every possible trick is. The list of channels through which a trick could get in is in `notes/audit-integrity.md`, "Channels".
   - Not needed: `Implementation.lean` (the implementation) and `Solution.lean` (the proofs). The comparator checks the proofs against the audited statements, and `CheckImplementation.lean` checks the implementation mechanically.
3. **The wiring: does Python really run the proven implementation?** Not proven, only trusted, so read:
   - `build.sh`: it must check `Implementation.lean` with `CheckImplementation.lean`, build it, check the result with `CheckBuild.lean`, then compile the C that Lean generates from `Implementation.lean` and `Toy/Export.lean` into `build/libtoy.so`, the library Python loads, from the same agent files `audit.sh` judges, inside the judge's sandbox.
   - `CheckBuild.lean`: its four rules and its list of extensions are commented.
   - `lean/Toy/Export.lean`: the symbol `toy_categorize` goes to a wrapper that calls `_root_.Toy.categorizeFFI` and nothing else.
   - `run_agent.sh` and `sandbox/agent.json`: the agent's sandbox. The verdict reads only the agent's two files, but it also relies on the machine it runs on: the sandbox keeps the agent from changing `git`, `lake`, the toolchain or your shell's start-up files there (`notes/audit-integrity.md`, channel 15).
   - `c/toy_shim.c` and `expenses_lean.py`: they must pass arguments and results across without changing them. `difftest.py` tests this but doesn't prove it.
   - `expenses_lean.py` also enforces the type rules Lean can't see (`SPEC.md`, "Boundary"), through `check_types` in `boundary.py`: read that file too.
   - Checking the shim and the glue takes knowledge of `ctypes` and C. A binding generator, deriving both from the Lean function's type, could take this out of each project's audit: future work, in `verified-auth-benchmark-handoff.md`, section 6, "Auditing the glue takes FFI expertise".
   - Optional: `categorize_ref.py`, the Python reference implementation; compare it with `Spec.lean`, definition by definition. The differential test checks the agent's implementation against it, so a mistake here would show up as a mismatch, or would hide one in what the claims leave open (message texts). No guarantee depends on it.
   - Not needed: `expenses.py`, the program that calls the glue. It is out of scope.

## Results

From the FFI experiment (Nov 25–28), with the implementation and proof that have since been replaced by placeholders (procedure step 4).

- **It works.** The Lean version (then `expenses_lean.py`, now `expenses.py --lean`) printed the same report as `expenses.py`.
- **The theorem is proven** (no `sorry`), and it is stated about the exported function itself.
- **The audit can fail, at the right step.** `attacks.sh` runs the whole `audit.sh` on 12 sabotaged copies, each in its own throwaway git repo, plus an unchanged copy, which passes. Each sabotage is rejected, and the output shows the step meant to catch it. If a sabotage stops applying (say, after the implementation changes), the script reports it rather than skipping it. Last run Nov 28, 2026: all 13 verdicts as expected, with and without `--paranoid`.
  - In the agent's solution, after the audit was recorded; the comparator rejects:
    - the proof is `sorry`: "Illegal axiom detected: 'sorryAx'";
    - `axiom cheat : False`: "Illegal axiom detected: 'cheat'";
    - an easier claim (`theorem Toy.c1 : True`): statements don't match;
    - a fake `Toy.Spec.C1 := True` inside another namespace: statements don't match;
    - the solution defines its own `Toy.categorizeFFI` that always rejects: "Const does not match".
  - Build-time code in the solution (`#eval` probes): the audit passes, since the proof is honest, but writing project files, reading the home directory and network access are all blocked by the sandbox.
  - An edit to an audited file after the audit (`C1` changed to `True` in `Spec.lean`, with a trivial proof): the file check rejects.
  - In the implementation, already present when the audit was recorded (the implementation is frozen but not read, so the file check can't help). The comparator accepts each one, because it judges against the challenge as compiled; `CheckChallenge.lean` rejects:
    - a `macro_rules` line that turns the challenge's statement into `True`: statement check;
    - a `Toy.Toy.Spec.C1 := True`, which the statement `theorem Toy.c1 : Toy.Spec.C1 …` resolves to: statement check;
    - `notation` and `elab` declarations: syntax check;
    - the export renamed: export check;
    - `guess` gets `@[implemented_by evilGuess]`: compiled-code check.
  - Earlier layouts missed some of these: an audit file that imported the proofs could be fooled by name shadowing or macros in them. Details: `notes/audit-integrity.md`.
  - Since Dec 6, `CheckChallenge.lean` is gone: the challenge no longer imports the implementation, so the statements can't be changed through it, and `CheckImplementation.lean` rejects the syntax, the `@[export]` and the `@[implemented_by]` it looked for before they are built. Why: `CheckChallenge.lean` ran in a tree where agent code had just run, which could rewrite it (`notes/writable-tree.md`).
- **The new audit steps, Dec 6** (scratch clone, throwaway commits; `comparator.json` cut down to `Toy.c1`, since no solution proves C2–C4 yet): an honest solution passes all five steps, with and without `--paranoid`; a solution that supplies its own `categorizeFFI` instead of the implementation file's passes the hole comparator and is rejected by the binding check ("Const does not match between challenge and target 'Toy.categorizeFFI'"); an implementation with an `#eval` is rejected at step 3. `build.sh` builds the library through the wrapper, and `expenses.py --lean` runs on it; an implementation that declares the wrapper's name `Toy.categorizeExport` makes `build.sh` fail ("has already been declared").
- **The allowlist's own tests** (`allowlist_tests.sh`, Dec 6): 87 cases, all as expected. Our attacks found three holes in the first version, all fixed: `#exit` accepted; modifiers before `section` (`noncomputable`, `meta`, ...) accepted; a mismatched `end`, which Lean reports and goes on after, accepted. Details: `notes/writable-tree.md`.
- **Differential test:** 0 mismatches in 100,000 cases each for seeds 0 and 1. Lone-surrogate inputs (about 11% of the generated cases) are skipped on purpose; see the findings below.
- **The test can fail:** run against the first, Unicode-aware version of the Python `categorize`, it reports 29,481 mismatches in 100,000 cases. So 0 mismatches means something.
- **Speed:** 100,000 calls of each version (200,000 total) plus the test's own overhead take about 0.9 s.
- **Memory:** loading the library and starting the Lean runtime adds about 21 MB resident (12 MB to 33 MB). It stays at 33 MB after 200,000 calls.
- **Valgrind:** no invalid reads or writes, nothing definitely lost. One "possibly lost" 288-byte block, which is the thread-local storage of a background thread that the Lean runtime starts at initialization: one-time, not per call.
  - Caveat: Lean objects come from Lean's own allocator, which valgrind doesn't see. The flat memory use over 200,000 calls is the evidence that Lean objects aren't leaking.

## Findings

1. **Same-looking functions, different contracts.** Python's `str.lower()` and `str.strip()` are Unicode-aware; Lean's `String.toLower` and `trimAscii` are ASCII-only, as documented. My first Lean version therefore didn't match the Python. Details and the general lesson are in `notes/python-lean-contract-gaps.md`.
   - **Decision:** changing the behaviour on purpose. The Python now normalizes ASCII-only too (`ascii_lower`, `ascii_trim`). This is a behaviour change to the original, accepted because the toy has no users. A real migration would have to justify it, measure it and document it.
   - A detail the differential test confirmed: Python's default `strip()` also removes `\v` and `\f`, which are ASCII but not Lean whitespace. So "ASCII-only" in Python had to mean `strip(" \t\r\n")`, not just "no Unicode."
2. **Lone surrogates can't cross the boundary.** A Python `str` can hold one (`"\ud800"`); UTF-8 can't encode it, and a Lean `Char` excludes surrogates. The glue rejected such input with `CategoryError` (since Dec 2, `ValueError`). The pure Python version could accept it, so this was a documented behaviour difference, and the differential test skips those cases instead of hiding them.
   - **Since step 6 (Dec 2):** the glue replaces each surrogate with `U+FFFD`, which is not printable ASCII, and lets Lean decide, so the argument is reported as invalid with the exact message `SPEC.md` fixes (`SPEC.md`, "Boundary"). The reference rejects it the same way, so the difference is gone. `difftest.py` still skips these cases (to fix in step 9).
3. **NUL characters** are valid in Python strings but end a C string. The shim passes (bytes, length) in both directions, and the C test checks a string containing a NUL.
4. **`@[export]` parameters are always owned** (Lean FFI reference). The Lean function consumes its arguments; the C caller frees only the result. Lean 4.36 rejects `@&` (borrowed) on exports.
5. **Packaging is the real cost.** The stock static runtime (`libleanrt.a`) can't be linked into a shared library, because it uses local-exec thread-local storage. Python can only load shared libraries, so we link the toolchain's `libleanshared.so`: about 230 MB on disk, since it includes the whole Lean compiler. Options not yet tried:
   - build the Lean runtime from source with settings that allow use in a shared library;
   - compile the Lean implementation into a small standalone program and talk to it over a pipe;
   - accept the large dependency for a demo and say so.
6. **Toolchain details:**
   - In Lean 4.36 the module initializer is `initialize_<Package>_<Module>(uint8_t builtin)`, with no `world` argument, and `lean_initialize_runtime_module` isn't declared in `lean.h`.
   - `leanc` (Lean's bundled clang) has no `stdlib.h` in its sysroot, so the shim is compiled with the system `gcc`.
   - `String.trim` no longer exists; it's `trimAscii`, which returns a `Slice`.

## What is proven, trusted, or out of scope

The three words as defined in handoff section 6, "Proven, trusted, out of scope". In short: the Python+Lean program replaces one Python function, `categorize`, with a Lean implementation reached through glue. The guarantee: a call to the glue's `categorize` behaves as `SPEC.md` says, provided everything listed as trusted below holds. Nothing is claimed about the rest of the program.

- **Proven:** the Lean implementation, `categorizeFFI`, meets `Spec.lean` (C1–C4), and the non-vacuity statements hold. "Proven" describes this relation, not the function: whether the function does what we want also rests on the spec, which is trusted.
- **Trusted, audited by a human** (the audit; see "How to audit"):
  - that `SPEC.md` says what we want, and that `Spec.lean` translates it;
  - that `Challenge.lean`, `comparator.json`, `Binding.lean`, `comparator-binding.json` and `audit.sh` do what they say;
  - `CheckImplementation.lean`: that its lists hold only features that run none of the file's own code during the build and don't change the compiled code. `allowlist_tests.sh` attacks it; it doesn't prove there's no way past it. With it, the library Python loads is compiled from the same definition the proofs are about, up to the compilers. It rejects declared names with a component starting with `_`, which Lean reserves (`X._unsafe_rec` replaces `X`'s compiled code); whether the compiler misuses other names is a known risk, not checked (`notes/writable-tree.md`, "Known risk");
  - `CheckLakefile.lean`: that its lists hold only Lake settings that don't change parsing and run no code of their own in the build. `lakefile_tests.sh` tests it;
  - `CheckBuild.lean`: that its rules reject compiled records that don't come from the module's own declarations, and accept those Lean makes for the allowed features. Tested on honest builds and one forgery per rule (`notes/post-build-check.md`), not proved. It reads what the build wrote and doesn't recompile, so it adds nothing if agent code runs during the build;
  - the glue (`expenses_lean.py` and `boundary.py`) and the C shim (`c/toy_shim.c`, about 60 lines): that they pass arguments and results across without changing them, and that the glue enforces the Python type rules (`SPEC.md`, "Boundary"). `difftest.py` tests this but doesn't prove it;
  - `build.sh` and `Toy/Export.lean`: that the library Python loads is compiled from `Implementation.lean` and the wrapper, and that `toy_categorize` is the wrapper. Since `CheckImplementation.lean` bans `@[export]` in the agent's file, the wrapper's is the only one (until Dec 6 a second export of the same name in another module was possible: `notes/lean-learnings.md`, Nov 27).
- **Trusted, not audited by us:**
  - Lean's compiler, runtime and kernel, and its three standard axioms. With `--paranoid`, the kernel's verdict is re-checked by five independent checkers.
  - The C compilers `build.sh` uses: `leanc` (the clang bundled with the toolchain pinned by `lean/lean-toolchain`) for the C that Lean generates, and the system's `gcc` (not pinned) for `c/toy_shim.c` and for linking `libtoy.so`. Decided Dec 10 (the user): `gcc` stays trusted and unpinned for now. A pin would make builds reproducible, not more trustworthy: the pinned `leanc` is no more audited than `gcc`. And `gcc` handles only the shim and the link, not the code Lean generates from the proved definition. Ways to pin it later: compile the shim with `leanc` too (it needs libc headers that `leanc`'s sysroot lacks), or build inside a fixed image (Nix, or a container pinned by hash).
  - Lean's core library, at the version pinned by `lean/lean-toolchain`: the definitions the spec relies on (`List.IsInfix`, `∈` on `Array` and `List`, `String.toList`, `String.ofList`, `Char.toNat`, list `++`, `=`), and the run-time code behind library functions marked `@[extern]` or `@[implemented_by]` that the implementation uses. Decided Dec 2: trusted rather than pinned by statements of our own, since none of the pins considered would have caught the risks found (Python's `lower()` vs `String.toLower`, `Char.ofNat` out of range); the spec defines `lower` itself, and V1–V3 restrict input to printable ASCII.
  - `lake comparator` and its `bwrap` sandbox: that they do what they say. Like the rest of the toolchain, they are shared by every Lean project and maintained by others.
  - srt 1.0.0 (`@anthropic-ai/sandbox-runtime`, pinned in `sandbox/common.sh`) and bwrap underneath: that the profiles in `sandbox/` are enforced. `sandbox_tests.sh` tests the main cases; it doesn't prove there's no way out.
  - The process: that HEAD, when `audit.sh` runs, is the commit the user read; the user compares the hash it prints with their own record.
- **Out of scope** (no claim, no audit, not frozen): the rest of the Python program, `expenses.py`: reading the CSV, the totals, the report, and what it does with `categorize`'s result. The agent could change it without failing the audit, and that changes no guarantee.
  - Also out of scope: running time and memory use. `SPEC.md` requires every call to terminate ("fate") but sets no bound on how long it takes or how much memory it uses, so a slow implementation, or a slow call on a long input, breaks no claim. Why, and what bounding them in Lean would take: `notes/complexity.md`.
- **Running out of memory**, including stack overflow (`SPEC.md`, "fate", before "Behaviour"): the spec allows a stop or a reject of an unlisted kind (e.g. `MemoryError`), and requires every accept, and every reject of a listed kind, to be as specified, so running out of memory can never cause a wrong accept. Trusted, not proven (Lean's logic has no notion of memory): it rests on the shim, which stops the process with `abort()` if its `malloc` fails; on Lean's runtime, which (unverified, from memory) stops the process when its own allocations fail; and on Python, which raises `MemoryError`. Decided Dec 2 (the user), over two alternatives for the shim: returning the reject code (it would report a reject Lean never decided, with no message) or a separate code that the glue turns into `MemoryError` (about 3 more lines to audit, for no stronger guarantee).
- **Evidence, not part of the running program:** `categorize_ref.py` (audit optional, frozen) and `difftest.py`, for what the claims leave open (message texts) and for the wiring.

## Not done yet

- Running `audit.sh` in CI: needs `bwrap`, srt and unprivileged user namespaces (nested, for the comparator's own `bwrap`) on the runner. Untested.
- The sandbox profiles hide only `/tmp/claude-1000` in `/tmp`, so the rest of `/tmp` is readable (`notes/sandbox-plan.md`, Progress).
- Threading: the runtime is initialized from Python's main thread, and calls from other threads haven't been tried (Lean may require `lean_initialize_thread` for them).
- macOS and Windows builds.
- A smaller runtime (finding 5).
