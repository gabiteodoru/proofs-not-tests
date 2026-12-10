# Plan: try Dafny on the toy

Agreed with the user, Dec 10, 2026, for a session of its own. Nothing started; nothing installed.

## Why

- Lean was the starting choice, not a requirement (the user, Dec 10). Neither was Python: the aim is to demo fixing a bug in an existing library, and PyJWT was chosen as the open-source case closest to recent newsworthy exploits, which were all in closed source. Handoff section 6, "Why Lean, not Dafny", has the corrected record.
- Two reasons Dafny may suit the aim better, both from this session's discussion (from memory; verify before relying on them):
  - **Python interop.** Dafny compiles to Python source, so a verified function could ship as Python, with no FFI, no C shim, no `ctypes` glue and no 230 MB runtime. Those are the toy's hardest parts to audit (handoff section 6, "Auditing the glue takes FFI expertise").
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

## Known trade-offs, to state fairly

- Trusted base: Z3, Boogie (Dafny's verifier back end) and the Dafny-to-Python compiler, against Lean's small kernel with five independent re-checkers in the toolchain.
- Proof automation: SMT does more automatically, but proofs can break unpredictably; Lean's tactics are more stable but more manual.
- AI fluency: likely more Lean than Dafny in training data; step 2 measures it.
- Comparison points worth knowing: Verus (verified Rust; Python through PyO3, which generates bindings from Rust types; but Rust's procedural macros and `build.rs` run code at build time, so it brings back the allowlist problem); SPARK and F* (C output, so the same shim approach as Lean).
