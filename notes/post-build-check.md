# Plan: a check of the compiled implementation, after the build (decided Dec 11)

A handover for its own session. Status: decided by the user, not started. Nothing is written or tested yet.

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
- **`audit.sh`:** probably not. The audit's verdict is about the proofs, and the shipped library comes from `build.sh`. Decide with the user, and record the reason either way.
- **The file:** a new infrastructure file beside `CheckImplementation.lean`. A suggested name is `CheckBuild.lean` (decide with the user). Audit: required, frozen. Add it to `files-infrastructure.txt`, the README's lists, and "Who uses each frozen file".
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

## Known limits, to state in the header

- It inspects the records the build wrote. It doesn't recompile and compare (candidate B), so it can't tell honest IR from a different, well-formed IR for the module's own declaration. That would take agent code running during the build, which is part 1's job.
- It is tested, not proved, like the allowlist.
- On a Lean upgrade, re-run the experiment: the generated names and the extensions' layout change between releases.
