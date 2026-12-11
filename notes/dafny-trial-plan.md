# Plan: try Dafny on the toy

Agreed with the user, Dec 10, 2026, for a session of its own. Step 1 done Dec 10 (see "Step 1 results"); step 2 not started.

## Why

- Lean was the starting choice, not a requirement (the user, Dec 10). Neither was Python: the aim is to demo fixing a bug in an existing library, and PyJWT was chosen as the open-source case closest to recent newsworthy exploits, which were all in closed source. Handoff section 6, "Why Lean, not Dafny", has the corrected record.
- Two reasons Dafny may suit the aim better, both from this session's discussion (from memory; verify before relying on them):
  - **Python interop.** Dafny compiles to Python source, so a verified function could ship as Python, with no FFI, no C shim, no `ctypes` glue and no 230 MB runtime (checked Dec 10: there is a 589-line Python runtime, and a small wrapper is still needed at the boundary; see "Step 1 results"). Those are the toy's hardest parts to audit (handoff section 6, "Auditing the glue takes FFI expertise").
  - **No user metaprogramming.** Dafny has no macros, no `#eval` and no user elaborators, so the build may run no agent code at all, and the allowlist problem (`notes/writable-tree.md`) may shrink to banning a few attributes. This bears on the user's argument that Lean has too many metaprogramming features to be a safe implementation language (handoff section 6, "Proof language vs implementation language").
- The question the user wants answered: how well Claude writes Dafny.

## What to measure

- Effort: wall time, verifier round-trips, lines of annotations (invariants, lemmas, decreases clauses) next to lines of code, and proof brittleness (SMT timeouts after small edits; Dafny's best-known weakness). Compare with the Lean toy once its proofs exist.
- The Python result: size of the generated code, its runtime dependency, whether the glue and the shim are gone, and what of `SPEC.md`'s "Boundary" (exact `str`, printable ASCII, `list` of `str`) still needs hand-written Python.
- The audit story: which of the Lean toy's defences have a Dafny equivalent, which become unnecessary, and the trusted base.

## Steps

1. **Install** (needs the user's go-ahead: it installs software on their machine). Dafny needs the .NET 8 runtime; Dafny's release download bundles Z3. Neither is installed (checked Dec 10: no `dafny`, no `dotnet`, no `z3`; `~/.dotnet` holds only a stray `corefx` folder). Record versions; pin them as `lean-toolchain` pins Lean.
2. **Spec, implementation, proofs, Python.** In `experiments/dafny-toy/`, separate from the Lean toy. Translate `experiments/ffi-toy/SPEC.md` (C1–C4, V1–V3, the non-vacuity statements) into Dafny; write the implementation and the proofs; compile to Python; run the existing difftest (`experiments/ffi-toy/difftest.py`) against it, adapted to call the generated code. This answers "how well does Claude code in Dafny".
3. **Only if step 2 goes well: the audit layer.** Candidate equivalents, all to verify:
   - definition hole → module refinement: a frozen abstract module declares the method and its spec; the agent's module `refines` it, and Dafny checks it meets the spec;
   - the comparator's axiom check → `dafny audit` (reports `assume`, `{:axiom}`, `{:extern}`, and similar);
   - the allowlist → maybe only a ban on `{:extern}` (Dafny's `implemented_by`) and similar attributes, perhaps via `dafny audit`; check whether anything else runs code or changes compiled code;
   - the sandbox → still wanted for the agent's session (channel 15, `notes/audit-integrity.md`), maybe not for the judge if the build runs no agent code;
   - run the Lean toy's attack list (`notes/audit-integrity.md`, `attacks/`) against it.
4. **Write up** the comparison for the article, whichever way it goes.

## Step 1 results (Dec 10)

- Installed: the .NET 8 runtime from Ubuntu's package (`dotnet-runtime-8.0`, run by the user with sudo; WSL, Ubuntu 24.04) and Dafny 4.11.0 (latest release, Aug 2025) unpacked to `~/.local/dafny-4.11.0/`, not on `PATH`. The zip's sha256 matched the digest GitHub records for the asset. Versions and checksum are pinned in `experiments/dafny-toy/dafny-toolchain`.
- Smoke test (scratchpad, not kept): a loop with an invariant verified in about 1 s; a wrong postcondition was rejected with exit code 4; `dafny build --target:py` and `dafny run --target:py` worked.
- Correction to "Why": the generated Python is not runtime-free. It imports `_dafny`, a pure-Python runtime of 589 lines (standard library only), emitted next to the generated code. That runtime joins the trusted base and needs auditing, but it is far smaller than Lean's 230 MB.
- The boundary still needs hand-written Python. Dafny `string` becomes `_dafny.Seq`, not `str`. Passing a native `str` and `list` happened to work in the smoke test, but `"HS256" == _dafny.Seq("HS256", isStr=True)` raises `AttributeError` in `Seq.__eq__`. So a small wrapper must convert `str` to `Seq` and check the input types, which is the Dafny equivalent of `SPEC.md`'s "Boundary". It's much smaller than the FFI glue and the C shim, but it's still glue to audit.

## PyJWT's chooser in Dafny (Dec 10, ahead of step 2)

At the user's request: steps 1–4 of `_verify_signature` (the Lean plan's `chooseAlgorithm`, in `notes/cve-2026-48523.md`) in `experiments/dafny-pyjwt/ChooseAlg.dfy`, pre-fix and post-fix in one function with a `Version` flag. The wrapper is `choose_alg.py`; the generated code goes to `build/`, which is gitignored.

- **Proved:** S1 and S2 for post-fix, given the caller's check that a raw key comes with a list; S4 at the level of the choice; the pre-fix bug, using the PoC as the witness; pre-fix S1 with no list (D5); and that raw keys behave the same before and after the fix. S3 is not covered, because the crypto isn't modelled.
- **Effort:** everything verified on the first try in 0.4 s. Every lemma body is empty except the witness, which is two lines. Retargeting S1 and S2 at pre-fix makes both fail, so the proofs aren't vacuous.
- **Generated Python:** `ChooseAlg.py` is 210 lines. `ChooseAlgorithm` is 15 of them, a near line-by-line mirror of the Dafny. About 170 are datatype classes. The lemmas are erased. Equality and `in` on sequences are implemented in the `_dafny` runtime.
- **Boundary:** the wrapper converts `str` to `Seq`, and rejects a `str` passed as `algorithms`. That closes PyJWT's substring gap (issue #944) at the boundary. Inside Dafny, `in` is always membership. A non-`str` header `alg` (a JSON number, for example) raises `TypeError` in the wrapper, where PyJWT raises `InvalidAlgorithmError`. That's a behaviour difference to settle before wiring this into PyJWT.
- **Checked by hand:** the wrapper's eight cases match the notes, including the PoC: pre-fix runs RS256, post-fix rejects it. Not yet called from PyJWT, and not difftested.

## Judge experiments (Dec 10)

Before splitting `ChooseAlg.dfy` into a frozen spec and the agent's implementation, I tested on small files whether Dafny can enforce the split. The planned layout: a frozen abstract `Spec`, the agent's `Impl refines Spec`, a frozen pre-fix model, the wrapper, and a judge. Full findings and the reproduction are in `notes/dafny-research-prompt.md`, written for a research Claude. In short:

- **What holds:** refinement stops the agent from adding preconditions, changing spec definitions, or dropping `ensures`. A duplicate module name is an error.
- **What the judge must do itself:**
  - run `dafny audit` and read its output, because `{:axiom}` and `{:extern}` pass `dafny verify` with exit code 0, and the audit exits 0 even when it has findings;
  - compile, because a function left without a body passes both verify and audit;
  - never pass `--allow-warnings`;
  - handle `{:options}`, which the audit doesn't report. It seems to accept only an allowlist of options; the list isn't known yet.
- **Unsolved:** binding `Impl` to the frozen `Spec`. An abstract import replaced by `Impl` doesn't check that `Impl` refines `Spec`, and with it Dafny 4.11.0 proves `false`, with no findings from the audit. The reproduction is in `experiments/dafny-pyjwt/probes/unsound/`: `dafny verify Spec.dfy Impl.dfy Bind2.dfy Z.dfy`. Known upstream since 2022 (dafny-lang/dafny #2557).
- **Research answers (Dec 11), in `notes/dafny-judge-research.md`:**
  - the bug is known upstream (dafny-lang/dafny #2557, open since 2022) but fixed only in a fork (erniecohen/dafny #408);
  - the recommended binding is none: one `module Impl refines Spec`, enforced by a check on the source text;
  - two more holes, both re-tested: an `{:axiom}` in an `include`d file, and `{:selective_checking}`. Each passes `dafny verify` with exit code 0 and gets 0 audit findings;
  - an empty baseline with `--compare-report` makes the audit fail on findings (tested).
- **Open, for the user:**
  - Lean or Dafny for PyJWT. The research Claude recommends Lean; its arguments and my corrections are in the same note.
  - Whether to comment on #2557 (no new report needed).

## Known trade-offs, to state fairly

- Trusted base: Z3, Boogie (Dafny's verifier back end) and the Dafny-to-Python compiler, against Lean's small kernel with five independent re-checkers in the toolchain.
- Proof automation: SMT does more automatically, but proofs can break unpredictably; Lean's tactics are more stable but more manual.
- AI fluency: likely more Lean than Dafny in training data; step 2 measures it.
- Comparison points worth knowing: Verus (verified Rust; Python through PyO3, which generates bindings from Rust types; but Rust's procedural macros and `build.rs` run code at build time, so it brings back the allowlist problem); SPARK and F* (C output, so the same shim approach as Lean).
