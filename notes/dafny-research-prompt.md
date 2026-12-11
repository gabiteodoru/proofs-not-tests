# Prompt for a research Claude: Dafny as a proof judge for AI agents

Written Dec 10, 2026, from the experiments in `notes/dafny-trial-plan.md` ("Judge experiments"). Paste everything below the line.

---

I'm evaluating Dafny as the proof checker in a setup where an AI agent writes code and proofs and a human audits only the spec. I need web research, with sources, on some behaviours I found by experiment, some of which look like bugs, and on the right way to build this setup. Please don't file issues, comment, or post anywhere public: I'll decide what to report.

## The setup

- A human writes and audits a frozen spec. An untrusted agent writes the implementation and any proof hints. A judge script then decides whether the agent's code meets the frozen spec. The agent may try to cheat: weaken the spec, skip proofs, or swap in code that isn't checked.
- The spec is an `abstract module Spec`. It holds definitions with bodies, a function declared without a body (the "hole" the agent fills), and lemmas with no bodies that state the properties. The agent writes `module Impl refines Spec`, giving the function a body and the lemmas their proofs. Only `Impl` is compiled, to Python.
- The real use: the algorithm-choice logic of PyJWT's `_verify_signature` (CVE-2026-48523, an algorithm allow-list bypass), compiled to Python and called from PyJWT through a small hand-written wrapper.
- Versions: Dafny 4.11.0 (`4.11.0+fcb2042d6d043a2634f0854338c08feeaaaf4ae2`, from the release zip `dafny-4.11.0-x64-ubuntu-22.04.zip`), its bundled Z3 4.12.1, .NET 8, Ubuntu 24.04 on WSL. On Dec 10, 2026, GitHub's "latest release" API still returned v4.11.0 (Aug 25, 2025).

## What I found by experiment (Dafny 4.11.0)

What works as hoped:
- In `Impl`, refinement rejects adding a `requires` to a spec lemma ("a refining method is not allowed to add preconditions") and changing a spec function's body ("a refining function is not allowed to extend/change the body"). Redeclaring a lemma with `ensures true` keeps the original `ensures`.
- A second module named `Spec` gives "Duplicate module name: Spec".

What a judge must handle:
- `dafny verify` exits 0 with a `lemma {:axiom}` with no body, and with a `function {:extern}`. Only `dafny audit` reports them.
- `dafny audit` exits 0 even when it reports findings.
- A function left without a body in `Impl` passes `dafny verify` and `dafny audit` with no findings, as long as no lemma needs its definition. Only `dafny build --target:py` fails ("has no body so it cannot be compiled").
- A lemma left without a body in `Impl` gives only a warning ("part of a bodyless method"). The check fails only because warnings are errors unless `--allow-warnings` is passed.
- `assume`, `{:verify false}` and `{:only}` give warnings, so verify exits 2, and the audit reports them.
- `{:options "..."}`, on a module or a member, isn't reported by the audit. On a module it rejected `/noVerify` and `--allow-axioms` ("unrecognized or unsupported in ':options' attributes"), so there seems to be an allowlist. I don't know what's on it.

**Apparent soundness bug.** The obvious way to bind the agent's module to the frozen spec, an abstract import later replaced by a concrete module, doesn't check that the concrete module refines the abstract one. Dafny then proves `false`. With the four files below, `dafny verify Spec.dfy Impl.dfy Bind2.dfy Z.dfy` prints "3 verified, 0 errors", and `dafny audit` reports 0 findings:

```dafny
// Spec.dfy (the frozen spec)
abstract module Spec {
  function Policy(n: int): int { n + 1 }
  function F(x: int): int
  lemma FGood(x: int)
    requires x >= 0
    ensures F(x) > x
}

// Impl.dfy (the agent refines its own weaker spec, not Spec)
abstract module Weak {
  function Policy(n: int): int { n + 1 }
  function F(x: int): int
  lemma FGood(x: int) requires x >= 0 ensures true
}
module Impl refines Weak {
  function F(x: int): int { x }
  lemma FGood(x: int) {}
}

// Bind2.dfy (meant to force Impl to be a refinement of Spec)
abstract module Client2 {
  import S : Spec
  lemma Use(x: int) requires x >= 0 ensures S.F(x) > x { S.FGood(x); }
}
module Bind2 refines Client2 { import S = Impl }

// Z.dfy
module Z {
  import B = Bind2
  lemma Bad() ensures false {
    B.Use(0);
    assert B.S.F(0) == 0;
  }
}
```

Without `Client2`'s lemma, `Bind2` accepted even an `Impl` with no `F` at all. A plain `module Impl` that declares the same names, with no `refines`, is also accepted. `import S : Impl` inside a concrete module is rejected ("may only be used in an abstract or replaceable module declaration").

## Questions

1. **The soundness bug.**
   - Is this known? Search dafny-lang/dafny issues and PRs (including closed ones and the "soundness" label), the changelog, and the reference manual.
   - Is it intended? For example, is the refinement requirement documented as unchecked?
   - Is it fixed in a newer version, a nightly, or the main branch? Is there a flag that enforces the check?
   - Give issue numbers and versions.
2. **The right way to bind an implementation to a frozen spec in Dafny.**
   - Which construct is designed for "this module must implement that abstract module", with the check enforced? Candidates I know of but haven't checked: the newer "replaceable modules" (`replaceable module` / `replaces`), export sets, traits with a frozen trait and an agent-written class, or a judge that checks the source text (exactly one `module Impl refines Spec`).
   - What do Dafny's own docs or maintainers recommend, and what does each option guarantee?
3. **A complete list of escape hatches.**
   - Every attribute, statement, declaration form or command-line option that skips or weakens verification, or changes what is compiled or run. Examples: `assume`, `{:axiom}`, `{:verify false}`, `{:only}`/`@VerifyOnly`, `{:extern}`, `{:options}`, `{:termination false}`, `decreases *`, `{:compile false}`, `expect`, bodyless declarations, `{:nativeType}`, `--allow-warnings`, `--relax-definite-assignment`, time-limit options, and anything newer.
   - For each, say whether `dafny audit` reports it.
   - What is the allowlist for `{:options}`, and can anything on it weaken checking?
   - Is there a supported "strict" or "release" mode that rejects all of these?
4. **`dafny audit`.** Is there a way to make it fail with a non-zero exit code on findings, or a machine-readable report format? What does it check and not check, according to the docs or source?
5. **Known soundness bugs.** Which open or recently fixed soundness issues affect 4.11.0, Boogie, or Z3 4.12.1? Any about refinement, modules, traits, or the Python back end?
6. **The Python back end.**
   - How trustworthy is the Dafny-to-Python compiler: test coverage, known miscompilation bugs?
   - The generated code imports a pure-Python runtime, `_dafny` (589 lines in 4.11.0). Dafny `string` compiles to `_dafny.Seq`, and `"HS256" == _dafny.Seq("HS256", isStr=True)` raises `AttributeError` in `Seq.__eq__`.
   - What's the documented way for hand-written Python to call Dafny-generated code and pass strings and lists? Is there a supported conversion helper or option (for example a string representation option, or `--python-module-name`)? Any known pitfalls?
7. **Prior art.** Has anyone used Dafny as a judge for AI-written code or proofs? Examples I know of, to check: DafnyBench, Clover, "vericoding" benchmarks, AlphaVerus, dafny-annotator. What cheats did agents use (for example `assume`, `{:axiom}`, weakening specs, bodyless lemmas, exploiting refinement) and how did the judges block them?

## How to answer

- Per question: the answer, with sources (URLs, issue or PR numbers, doc sections, versions, dates).
- Mark what you read in a primary source (code, docs, issue text) separately from what you inferred, and say when you couldn't find something.
- Where the docs and the behaviour above disagree, say so.
- Format: headings and nested bullet lists, no tables.
