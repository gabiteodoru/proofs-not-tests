# FFI smoke test: one Python function replaced by proven, compiled Lean

**Status: experiment, done Nov 25, 2026.** A toy run-through of the plan for PyJWT: take one function out of a Python program, rewrite it in Lean, prove a property, compile it, and call it from the otherwise unchanged Python.

## What's here

This folder holds the toy (the problem) and, for now, the infrastructure shared by every problem: the judge, the sandbox, the agent's launcher and their tests. The infrastructure, the file lists' format and the attributes (audit, frozen) are described in `README-infrastructure.md`. Below, the toy's files, from `files-problem.txt`, grouped by attribute, with what each is for.

- **Audit required, frozen:**
  - `files-problem.txt`: the toy's file list: every tracked file of the toy, with its owner, audit attribute and trees. It decides what the scripts check and copy, so a wrong line changes what is judged or built.
  - `SPEC.md`: the plain-English spec for `categorize` that both implementations must meet. Agreed Nov 27; read line by line and approved by the user Nov 28.
  - `lean/Toy/Spec.lean`: `SPEC.md`'s definitions and claims C1–C4 in Lean. Statements only: no proofs, no checks. Read line by line by the user, Nov 30–Dec 2.
  - `lean/Challenge.lean`: the theorems to prove, with `sorry` as the proofs: C1–C4 about `categorizeFFI`, and the five non-vacuity statements from `SpecChecks.lean`. It declares `categorizeFFI` itself as a definition hole (fixed name and type; the solution supplies the body) and imports nothing the agent writes, so building it runs no agent code (since Dec 6; `notes/writable-tree.md`).
  - `lean/comparator.json`: which theorems the comparator judges, the definition hole, and the permitted axioms (Lean's standard three).
  - `lean/Binding.lean` and `lean/comparator-binding.json`: the binding challenge, run as a second comparator check. `Binding.lean` imports the agent's implementation and states `Toy.c1` as `Challenge.lean` does, so the comparator requires the solution's `categorizeFFI`, body included, to be the implementation file's: the proofs are about the code `build.sh` compiles.
  - `lean/Toy/Export.lean`: the export wrapper: gives the C symbol `toy_categorize` to a function that calls `categorizeFFI`. Frozen, so Lean resolves the name and the agent's file needs no `@[export]`.
  - `lean/lakefile.toml` (five libraries: `Toy`, `Challenge`, `Implementation`, `Solution` and `Binding`; `autoImplicit` off), and `lean/lake-manifest.json` (no dependencies). `lean/lean-toolchain`, also in `lean/`, is infrastructure.
  - `lean/Toy.lean`: the `Toy` library's root; imports the spec.
  - `build.sh`: builds `build/libtoy.so` and `build/test_shim` inside the sandbox, in a tree holding the file lists' entries for the build tree, with the same agent files `judge.sh` judges.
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
  - `difftest.py`: a differential test of the Python `categorize` against the Lean one.
  - `sample.csv`: the example input.

`categorize` was chosen because it has the same shape as `chooseAlgorithm` in the PyJWT model: an untrusted label (the declared category), a policy (the allow-list), and a decision that may reject.

## Who uses each frozen file, when, and why

"What's here" says what each file is; this section says who uses it, at which step of the procedure (handoff section 7b), and for what. Every required and optional file is used by you before the freeze (step 7): you read it so that the verdict means what you think. The steps and actors, and the infrastructure's files, are in `README-infrastructure.md`, "Who uses each infrastructure file". The toy adds: step 9, `difftest.py` gives evidence; run time, Python runs the Lean implementation through the glue. The other uses:
- `SPEC.md`:
  - the agent, in step 8: what to implement. No script reads it; `Spec.lean` is its Lean translation.
- `lean/Toy/Spec.lean`:
  - the agent, in step 8: the definitions its claims are stated in;
  - `judge.sh`: built as part of `Challenge`, so the comparator judges the proofs against these definitions.
- `lean/Toy/SpecChecks.lean` (optional):
  - the agent, in step 8: five of the theorems it must prove (non-vacuity) come from it;
  - `judge.sh`: `Challenge.lean` imports it, so its `#guard` examples run and a failing one fails the audit.
- `lean/Challenge.lean`:
  - the agent, in step 8: the theorems to prove, by name, and the exact type its `categorizeFFI` must have;
  - `judge.sh` step 4: the comparator's reference statements and the definition hole.
- `lean/comparator.json`:
  - the agent, in step 8: which axioms it may use;
  - `judge.sh` step 4: which theorems the comparator judges, the definition hole, and the permitted axioms.
- `lean/Binding.lean`, `lean/comparator-binding.json`:
  - `judge.sh` step 5: the binding check.
- `lean/Toy/Export.lean`:
  - `build.sh`: compiled into `build/libtoy.so`; it is what gives the C symbol `toy_categorize` to `categorizeFFI`.
- `lean/lakefile.toml`, `lean/lake-manifest.json`, `lean/Toy.lean`:
  - every Lean build: the agent's own in step 8, `judge.sh`'s and `build.sh`'s. They fix the libraries and their options (`autoImplicit` off).
- `build.sh`:
  - you, after the verdict: builds `build/libtoy.so`, the library Python loads, from the same files judge.sh judged.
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

## Requirements

Besides the infrastructure's (`README-infrastructure.md`, "Requirements"); `./check_requirements.sh --problem` checks both.

- **gcc:** `build.sh` compiles the shim (`c/toy_shim.c`) and links the library with it, since `leanc`'s sysroot has no libc headers. Not pinned (trusted list below). Tested: 13.3.0. Install: `apt-get install gcc`.
- **python3:** the glue (`expenses_lean.py`, `boundary.py`) and the tests. Tested: 3.12.3. Install: `apt-get install python3`.
- **valgrind** (optional): the memory check of `build/test_shim`. Tested: 3.22.0. Install: `apt-get install valgrind`.

## Run it

`build.sh` runs on the audited commit, as `judge.sh` does; what that means, what `AGENT` is, and the infrastructure's commands (`judge.sh`, `run_agent.sh`, the tests): `README-infrastructure.md`, "Run it".

```sh
./build.sh $AGENT              # the library, from HEAD plus the agent's files
python3 expenses.py            # all Python, with the reference categorize
python3 expenses.py --lean     # with the Lean categorize, through the glue (a placeholder that rejects every row until the agent's session)
python3 difftest.py 100000 0   # differential test
valgrind --leak-check=full ./build/test_shim
```

## How to audit

Three parts, all on one commit: the one you read. Below, the toy's files for each part; how to record the commit, run `judge.sh` and check its verdict, what `judge.sh` does, and the infrastructure's files to read in parts 2 and 3 are in `README-infrastructure.md`, "How to audit".

1. **The claims: do they say what we want?** This is the core of the audit, and no script can do it.
   - Read `SPEC.md`, then `lean/Toy/Spec.lean`, its line-by-line translation.
   - Judge whether the claims are the properties you care about, and whether they are strong enough.
2. **The proof: are the claims really proven, about the implementation Python calls?** Read these, which are short:
   - `lean/Challenge.lean`: each theorem states a claim from `Spec.lean` about `categorizeFFI`, declared there as a definition hole; it imports nothing the agent writes.
   - `lean/comparator.json`: it must name every theorem in `Challenge.lean` and the hole `Toy.categorizeFFI`, and permit only `propext`, `Quot.sound` and `Classical.choice`.
   - `lean/Binding.lean` and `lean/comparator-binding.json`: `Toy.c1` stated as in `Challenge.lean`, about the agent's own `categorizeFFI`.
   - `lean/lakefile.toml`, `lean/lake-manifest.json`, `lean/Toy.lean` and `files-problem.txt`.
   - The infrastructure's files for this part, then run `judge.sh`: `README-infrastructure.md`, "How to audit", part 2.
   - Not needed: `Implementation.lean` (the implementation) and `Solution.lean` (the proofs). The comparator checks the proofs against the audited statements, and `CheckImplementation.lean` checks the implementation mechanically.
3. **The wiring: does Python really run the proven implementation?** Not proven, only trusted, so read:
   - `build.sh`: it must check `Implementation.lean` with `CheckImplementation.lean`, build it, check the result with `CheckBuild.lean`, then compile the C that Lean generates from `Implementation.lean` and `Toy/Export.lean` into `build/libtoy.so`, the library Python loads, from the same agent files `judge.sh` judges, inside the judge's sandbox.
   - `lean/Toy/Export.lean`: the symbol `toy_categorize` goes to a wrapper that calls `_root_.Toy.categorizeFFI` and nothing else.
   - The infrastructure's files for this part (`CheckBuild.lean`, the agent's sandbox): `README-infrastructure.md`, "How to audit", part 3.
   - `c/toy_shim.c` and `expenses_lean.py`: they must pass arguments and results across without changing them. `difftest.py` tests this but doesn't prove it.
   - `expenses_lean.py` also enforces the type rules Lean can't see (`SPEC.md`, "Boundary"), through `check_types` in `boundary.py`: read that file too.
   - Checking the shim and the glue takes knowledge of `ctypes` and C. A binding generator, deriving both from the Lean function's type, could take this out of each project's audit: future work, in `verified-auth-benchmark-handoff.md`, section 6, "Auditing the glue takes FFI expertise".
   - Optional: `categorize_ref.py`, the Python reference implementation; compare it with `Spec.lean`, definition by definition. The differential test checks the agent's implementation against it, so a mistake here would show up as a mismatch, or would hide one in what the claims leave open (message texts). No guarantee depends on it.
   - Not needed: `expenses.py`, the program that calls the glue. It is out of scope.

## Results

From the FFI experiment (Nov 25–28), with the implementation and proof that have since been replaced by placeholders (procedure step 4).

- **It works.** The Lean version (then `expenses_lean.py`, now `expenses.py --lean`) printed the same report as `expenses.py`.
- **The theorem is proven** (no `sorry`), and it is stated about the exported function itself.
- **The audit can fail, at the right step.** `attacks.sh` runs the whole `judge.sh` on 12 sabotaged copies, each in its own throwaway git repo, plus an unchanged copy, which passes. Each sabotage is rejected, and the output shows the step meant to catch it. If a sabotage stops applying (say, after the implementation changes), the script reports it rather than skipping it. Last run Nov 28, 2026: all 13 verdicts as expected, with and without `--paranoid`.
  - In the agent's solution, after the audit was recorded; the comparator rejects:
    - the proof is `sorry`: "Illegal axiom detected: 'sorryAx'";
    - `axiom cheat : False`: "Illegal axiom detected: 'cheat'";
    - an easier claim (`theorem Toy.c1 : True`): statements don't match;
    - a fake `Toy.Spec.C1 := True` inside another namespace: statements don't match;
    - the solution defines its own `Toy.categorizeFFI` that always rejects: "Const does not match".
  - Build-time code in the solution (`#eval` probes): the judge passes it, since the proof is honest, but writing project files, reading the home directory and network access are all blocked by the sandbox.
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
  - that `Challenge.lean`, `comparator.json`, `Binding.lean` and `comparator-binding.json` do what they say;
  - the glue (`expenses_lean.py` and `boundary.py`) and the C shim (`c/toy_shim.c`, about 60 lines): that they pass arguments and results across without changing them, and that the glue enforces the Python type rules (`SPEC.md`, "Boundary"). `difftest.py` tests this but doesn't prove it;
  - `build.sh` and `Toy/Export.lean`: that the library Python loads is compiled from `Implementation.lean` and the wrapper, and that `toy_categorize` is the wrapper. Since `CheckImplementation.lean` bans `@[export]` in the agent's file, the wrapper's is the only one (until Dec 6 a second export of the same name in another module was possible: `notes/lean-learnings.md`, Nov 27).
- **Trusted, through the infrastructure:** everything in `README-infrastructure.md`, "What the infrastructure asks you to trust": `judge.sh`, the allowlists, `CheckBuild.lean`, Lean's toolchain and core library, `lake comparator`, srt, and the process.
- **Trusted, not audited by us:**
  - The C compilers `build.sh` uses: `leanc` (the clang bundled with the toolchain pinned by `lean/lean-toolchain`) for the C that Lean generates, and the system's `gcc` (not pinned) for `c/toy_shim.c` and for linking `libtoy.so`. Decided Dec 10 (the user): `gcc` stays trusted and unpinned for now. A pin would make builds reproducible, not more trustworthy: the pinned `leanc` is no more audited than `gcc`. And `gcc` handles only the shim and the link, not the code Lean generates from the proved definition. Ways to pin it later: compile the shim with `leanc` too (it needs libc headers that `leanc`'s sysroot lacks), or build inside a fixed image (Nix, or a container pinned by hash).
  - Lean's core library (trusted through the infrastructure, above): the toy's spec relies on `List.IsInfix`, `∈` on `Array` and `List`, `String.toList`, `String.ofList`, `Char.toNat`, list `++` and `=`. Decided Dec 2: trusted rather than pinned by statements of our own, since none of the pins considered would have caught the risks found (Python's `lower()` vs `String.toLower`, `Char.ofNat` out of range); the spec defines `lower` itself, and V1–V3 restrict input to printable ASCII.
- **Out of scope** (no claim, no audit, not frozen): the rest of the Python program, `expenses.py`: reading the CSV, the totals, the report, and what it does with `categorize`'s result. The agent could change it without failing the audit, and that changes no guarantee.
  - Also out of scope: running time and memory use. `SPEC.md` requires every call to terminate ("fate") but sets no bound on how long it takes or how much memory it uses, so a slow implementation, or a slow call on a long input, breaks no claim. Why, and what bounding them in Lean would take: `notes/complexity.md`.
- **Running out of memory**, including stack overflow (`SPEC.md`, "fate", before "Behaviour"): the spec allows a stop or a reject of an unlisted kind (e.g. `MemoryError`), and requires every accept, and every reject of a listed kind, to be as specified, so running out of memory can never cause a wrong accept. Trusted, not proven (Lean's logic has no notion of memory): it rests on the shim, which stops the process with `abort()` if its `malloc` fails; on Lean's runtime, which (unverified, from memory) stops the process when its own allocations fail; and on Python, which raises `MemoryError`. Decided Dec 2 (the user), over two alternatives for the shim: returning the reject code (it would report a reject Lean never decided, with no message) or a separate code that the glue turns into `MemoryError` (about 3 more lines to audit, for no stronger guarantee).
- **Evidence, not part of the running program:** `categorize_ref.py` (audit optional, frozen) and `difftest.py`, for what the claims leave open (message texts) and for the wiring.

## Not done yet

- Threading: the runtime is initialized from Python's main thread, and calls from other threads haven't been tried (Lean may require `lean_initialize_thread` for them).
- macOS and Windows builds.
- A smaller runtime (finding 5).
