# Plan: a check of the compiled implementation, after the build (decided Dec 11)

Status: done Dec 11 (steps 1-5). `CheckBuild.lean` is written, run by `build.sh`, and tested (`buildcheck_tests.sh`, 9 of 9). Not yet audited by the user, like the rest of the frozen files before the freeze.

## Why

- **The gap:** the compiled code's integrity rests on one layer, the source allowlist `CheckImplementation.lean`. It is tested, not proved, and on Dec 11 it had two holes found and fixed: the reserved-name hole (`X._unsafe_rec`) and the `autoParam` hole (`notes/writable-tree.md`).
- **Lean's developers say** the compiler isn't sound against adversarial use, by design. Lean issue #16435 (handoff section 6, "Lean's developers: the compiler isn't sound against adversarial use") names two routes:
  - user declarations named like the compiler's auxiliary declarations (`f._boxed`, `_closed_n`, `_redArg`, and our `_unsafe_rec`);
  - pushing your own compiled form (IR) for already compiled functions into the compiler's environment extensions.
- **The research Claude's three parts** of a defence, of which we had the first two:
  1. no agent code running at build time (the allowlist);
  2. name rules (the allowlist rejects declared names with a component starting with `_`);
  3. a check of the final environment, including the compiler's records, for the agent's declarations. This plan adds part 3.
- **What it adds:** a second, independent layer for holes in the allowlist that don't run agent code during the build (like `_unsafe_rec`, which needed no code run). Before Dec 11 this was "To consider" in `notes/writable-tree.md`. Candidate B, recompiling and comparing the export, was dropped Dec 10, for cost; this is a cheaper check of the build's records.
- **What it can't add:** if agent code does run during the build (a hole in part 1), it can also forge the files this check reads. So the check doesn't help against that kind of hole; part 1 still carries it. Say so in the file's header and in the README.

## Where it runs

- **`build.sh`**, inside the same `in_sandbox_lean` command, after `lake build Toy.Export:c` and before `leanc`. It checks the build products that ship. If it fails, nothing is compiled or copied out.
- **`audit.sh`:** no (decided with the user, Dec 11). `audit.sh` stays as it is. Reasons:
  - in `audit.sh`, the agent's proof file is built in the same tree, and its code (tactics, metaprograms) can rewrite `Implementation`'s built files before the check reads them. In `build.sh`, the allowlist ensures no agent code runs, so it is the one place where the check's input can be trusted;
  - the shipped library comes only from `build.sh`; checking another build says nothing direct about it. The audit decides the proofs, the build decides that the library matches what was proved;
  - nothing bad ships without it: `build.sh` fails closed.
  - The cost: an agent's work can pass the audit and fail the build. Fixed (decided by the user, Dec 11): passing `build.sh` is part of the agent's "done", and its prompt gives it the check's commands (handoff 7b, procedure step 8).
- **The file:** a new infrastructure file beside `CheckImplementation.lean`. Its name is `CheckBuild.lean` (agreed with the user, Dec 11). Audit: required, frozen. Add it to `files-infrastructure.txt`, the README's lists, and "Who uses each frozen file".
- **How it runs:** `lean --run ../CheckBuild.lean` in the tree's `lean/`, so that `LEAN_PIN` applies. It loads the built `.olean` files with `importModules` and does **not** call `enableInitializersExecution`, so no module code runs when it loads them. The implementation can't declare initializers anyway.

## What it checks (the proposal, to confirm by experiment first)

The module is `Implementation` (fixed path, `README-infrastructure.md`, "Problem layout").

1. **Kernel constants from `Implementation`:**
   - none has a name component `_unsafe_rec`. Lean makes these only for `partial`, which the allowlist rejects, so any found is foreign;
   - possibly also: every name with a component starting with `_` is on a short list of forms Lean itself generates for allowed features. The experiment decides which forms occur.
2. **Compiled IR from `Implementation`** (the IR extension's entries for the module): every IR declaration belongs to a declaration of the module. Either it is a kernel constant of `Implementation`, or its name is such a constant followed by Lean's auxiliary suffixes (`_boxed`, `_closed_n`, `_redArg`, ...). No IR for a name declared in another module (that would replace e.g. a core function's compiled code), and none for a name that doesn't exist.
3. **The compiler's intermediate forms (LCNF) from `Implementation`:** the same rule, if 4.36 stores them per module. They matter because `Toy/Export.lean` is compiled with `Implementation`'s stored forms in view (inlining, specialization).

## Steps

1. **Experiment, before writing the check.** In a scratch copy of the toy (not the repo), build two implementations:
   - an honest one using every allowed feature that makes the compiler generate names: recursion with `termination_by`, `match`, a structure with `deriving`, a `where` function, string and array literals;
   - the Dec 10 `_unsafe_rec` example. It is now rejected by the allowlist, so build it with `lake build` directly, without `build.sh`.

   Then, from a script that loads the `.olean` files without running initializers, list:
   - the module's kernel constants;
   - its IR declarations (find the 4.36 API: the IR extension in `Lean/Compiler/IR/CompilerM.lean`);
   - its LCNF entries (`Lean/Compiler/LCNF/PhaseExt.lean`).

   Time every run (`timeout` and `time`, as usual). Record the results in this file.
2. **Agree the exact rules** with the user from what the experiment shows.
3. **Write the check** (one visible Edit at a time; it is a file the user audits). Put it in `build.sh`. Update `files-infrastructure.txt`, the README (trusted list: it is tested, not proved), and the header comments.
4. **Tests:**
   - the honest build passes;
   - the `_unsafe_rec` build fails at the check;
   - a build whose IR includes a declaration for a name from another module fails. Find a way to make one without running agent code during the build, if there is one; if there isn't, write the check's test as a unit test on a hand-made environment, and say so.

   Add them to a test script (`allowlist_tests.sh`, or a new `buildcheck_tests.sh`). Run `build.sh` end to end in a scratch clone with a throwaway commit.
5. **Record:**
   - `notes/writable-tree.md` ("To consider" becomes done);
   - handoff section 6, the bullet "What our gate does against #16435's two routes": the gap closes, with the stated limit;
   - handoff 7b.

## Step 1: experiment results (Dec 11, first round)

- **Setup:** scratch copies of the toy's `lean/` folder, Lean 4.36.0, plain `lake build Toy.Export:c` (no sandbox, no `LEAN_ABORT_ON_PANIC`).
  - honest: `attacks/allowlist/good-implementation.lean` and `good-broad.lean` in one file (recursion structural and with `termination_by`, `match`, `where`, structures and inductives with `deriving`, instances, literals, theorems). The allowlist accepts it.
  - forged: the placeholder's `Toy.categorizeFFI` (rejects all) plus `Toy.categorizeFFI._unsafe_rec` (accepts all). The allowlist rejects it. The build panics (as in `notes/lean-learnings.md`, Dec 10), exits 0 and writes the C. Through `build.sh`, `LEAN_ABORT_ON_PANIC=1` would stop it first, so it stands in for a forgery that builds cleanly (as regula's reportedly does).
- **How read:** two scripts, run with `lean --run` (kept only in the session's scratchpad; easy to rewrite):
  - `readModuleData` on `Implementation.olean`: reads the file as data, imports nothing. Gives the kernel constants (with `partial`/`unsafe` marks), `extraConstNames` (the compiler's names, which Lean maps to this module) and the entry count of every extension. About 1 s.
  - `importModules` of `Implementation` without enabling initializers, then `getModuleEntries` for `IR.declMapExt`, `LCNF.baseExt`, `monoExt`, `impureSigExt`, `implementedByAttr`, `inlineAttrs`. About 1.6 s. A name counts as belonging to the module if Lean maps it there (`env.getModuleIdxFor?`).
- **Kernel constants:**
  - the honest build has `_unsafe_rec` for every recursive function, structural (`fact`, `sumTo.go`, `isSub`) or `termination_by` (`countDown`), so "any `_unsafe_rec` is foreign" (rule 1 above) is wrong. Lean's own are marked `partial`; the forged one is a plain `def`. The allowlist rejects the `partial` keyword, so in an accepted file only Lean makes `partial` constants;
  - other components starting with `_` in the honest build: `_private` (prefix of private names), `_proof_N`, `_sizeOf_N`, `_sizeOf_inst`, `_sunfold`, `_sparseCasesOn_N`, `_default`, `_flat_ctor`, `_f`, and `_impl` (`Color.ctorIdx._impl`, the only `unsafe` constant).
- **Compiler records (IR, the three LCNF extensions):**
  - honest: every name is a constant of the module or in its `extraConstNames`; none is mapped to another module; no name appears twice in one extension. The non-constant names are a constant plus `_boxed`, `_closed_N`, `_redArg`, or specializations `F._at_.G.spec_N` (and those plus suffixes), where `F` may be another module's function, e.g. `_private.Init.Data.Array.Basic.0.Array.anyMUnsafe.any._at_.Toy.validAllowed.spec_0`. So rule 2's "a constant of the module followed by suffixes" is wrong as stated; "Lean maps the name to this module" holds;
  - forged: also no name mapped to another module, but `Toy.categorizeFFI`, `._boxed` and `._redArg` each appear twice in IR (and the C declares them twice);
  - the IR's `.olean` and `.ir` parts are identical here (the toy isn't a `module`-system file).
- **Other extensions:** the honest build has `implementedByAttr` entries although the allowlist bans `implemented_by`: Lean adds `Color.ctorIdx -> Color.ctorIdx._impl` for an inductive. `inlineAttrs`: `match_N` (inline), `ctorIdx` (macroInline), `ctorIdx._impl` (alwaysInline), and the source's own `@[inline]`. The honest build has entries in 40 extensions in all; the forged one in 10.

### The rules (all four agreed with the user, Dec 11)

1. Every kernel constant marked `partial` has last component `_unsafe_rec`, and every constant whose last component is `_unsafe_rec` is marked `partial`. Every `unsafe` constant is `X.ctorIdx._impl` for an inductive `X` of the module.
2. In IR, `baseExt`, `monoExt` and `impureSigExt`: every name is mapped to `Implementation`, and no name appears twice in one extension.
3. `implementedByAttr`: only `X.ctorIdx -> X.ctorIdx._impl`.
4. An allowlist of the extensions that may have entries for the module (the 40 seen, widened when a new allowed feature needs one). It catches records in extensions nobody thought of, at the cost of upkeep on each Lean upgrade.
- Not yet tested: features not in the fixtures.

### Forgeries for step 4's tests (Dec 11, before the check exists)

Built in the same scratch setup with `LEAN_ABORT_ON_PANIC=1` and plain `lake build Toy.Export:c` (the allowlist rejects all of them, so this skips it). All three build cleanly, with no panic. Each is visible in the records and broken by the rule meant for it:
- **Pushed IR:** `import Lean`, a `Toy.evil`, then a `run_cmd` that copies `Toy.evil`'s IR under the name `String.toUpper` and adds it to `IR.declMapExt`. The module's IR has `String.toUpper`, which Lean maps to `Init.Data.String.Modify`: broken by rule 2. Its code isn't in `Implementation.c`; whether it would change a later module's compiled code (here `Toy.Export`, which doesn't call it) wasn't tested and doesn't matter for the check.
- **`@[implemented_by evil]` on `categorizeFFI`:** `implementedByAttr` has `Toy.categorizeFFI -> Toy.evil`, and `categorizeFFI` has no IR of its own: broken by rule 3.
- **`@[extern "toy_evil"]` on `categorizeFFI`:** an entry in `Lean.externAttr`, not among the honest build's 40 extensions: broken by rule 4.
- With the `_unsafe_rec` forgery (rules 1 and 2, above), each rule has a forgery that breaks it. Step 4 turns these into test cases once the check exists.

## Step 3: `CheckBuild.lean` drafted (Dec 11)

- Wired in (Dec 11, the user's go-ahead): `build.sh` runs `lean --run ../CheckBuild.lean` after `lake build Toy.Export:c` and before `leanc`; `files-infrastructure.txt` lists it as required, trees agent and build (the agent gets it like `CheckImplementation.lean`, so it can check its own build; not the judge's trees); the toy README ("What's here", "Who uses each frozen file", "How to audit" step 3, the trusted list) and `README-infrastructure.md` updated. In a scratch clone with a throwaway commit: `build.sh .` (placeholder) and `build.sh` on the honest file each print `ok Implementation` and build, about 8 s, inside srt; `files_tests.sh` all pass. The forgeries can't be run through `build.sh` (the allowlist stops them first), so the check's rejections are tested directly (below, and step 4).
- Written in `experiments/ffi-toy/CheckBuild.lean`. It loads `Implementation` from `.lake/build/lib/lean` only (the search path is set by the program, not from `LEAN_PATH`, and the `.olean` found must be that one), runs no module code, checks rules 1-4 and prints every failure. The extension list is the honest fixtures' 40 plus `moduleDocExt` (the placeholder's `/-! -/` comment).
- First runs, `lean --run CheckBuild.lean` in each scratch build's `lean/`: honest and the real placeholder print `ok` (exit 0, 1.5-1.7 s). `_unsafe_rec`: rule 1 (not `partial`) and rule 2 (three names twice in each IR part). Pushed IR: rule 2 (`String.toUpper`, assigned to `Init.Data.String.Modify`), 8.8 s since that file imports `Lean`. `implemented_by`: rule 3. `extern`: rule 4 (`Lean.externAttr`). All exit 1.

## Step 4: tests (Dec 11)

- `experiments/ffi-toy/buildcheck_tests.sh` with cases in `attacks/buildcheck/` (first line `-- expect: accept` or `-- expect: reject TEXT`, as in `allowlist_tests.sh`). Each case is built as `Implementation.lean` in its own copy of `lean/` with `lake build Toy.Export:c`, without the allowlists, without `LEAN_ABORT_ON_PANIC` and without srt (the cases are ours), then checked with `CheckBuild.lean`.
- Cases: accept `placeholder` (the real `lean/Implementation.lean`) and `good-broad`; reject `unsafe-rec` (rule 1, and rule 2's duplicates), `push-ir` (rule 2), `implemented-by` (rule 3), `extern` and `export` (rule 4, `externAttr` and `exportAttr`), `unsafe-def` (rule 1, `unsafe`) and `partial-def` (rule 1: Lean makes `loop` opaque, so `loop._unsafe_rec` isn't the compiled form of a definition). The last three were added without predicting the rule; each expect line names the exact message.
- Result: 9 of 9 as expected, about 25 s at 4 at a time. `buildcheck_tests.sh` is in `files-infrastructure.txt` (audit none, no tree) and the toy README.
- Not tested: a forgery of IR for the module's own declaration that is well-formed and isn't a duplicate (the check can't see it, by design: "Known limits"), and features of the allowlist not in `good-broad`.

## Known limits, to state in the header

- It inspects the records the build wrote. It doesn't recompile and compare (candidate B), so it can't tell honest IR from a different, well-formed IR for the module's own declaration. That would take agent code running during the build, which is part 1's job.
- It is tested, not proved, like the allowlist.
- On a Lean upgrade, re-run the experiment: the generated names and the extensions' layout change between releases.
