# Dafny as a judge: research answers and checks (Dec 11, 2026)

Answers from a research Claude to `notes/dafny-research-prompt.md`, received Dec 11, with what I re-tested on Dafny 4.11.0 the same day. Each point is marked:

- **[tested]:** reproduced here. The probe files are in `experiments/dafny-pyjwt/probes/`.
- **[research, primary]:** the research Claude read it in Dafny's docs, issues, or source at upstream master `f8d33e1` (Dec 9, 2026).
- **[research, inferred]:** the research Claude's reasoning, untested.

The research Claude couldn't search dafny-lang/dafny's issue tracker directly (GitHub blocks automated issue search), so its upstream coverage comes from web search. Claude Code searched the tracker for the import bug later on Dec 11 and found #2557 (section 1); the other bugs' upstream status is unsearched. Nothing was posted or filed.

## 1. The abstract-import soundness bug

- **Upstream record, the one to cite:** [dafny-lang/dafny #2557](https://github.com/dafny-lang/dafny/issues/2557), "Missing refinement check for functions with bodies", opened Aug 5, 2022 and still open on Dec 11, 2026. [Read by Claude Code.]
  - It's our bug: an abstract import replaced by a module that doesn't refine the original. The title is narrower than the bug, because our probe's replaced function has no body in the abstract module. That's probably why the web search missed it.
  - A comment posted minutes later gives a public proof of `false`.
  - It credits Rustan Leino, Dafny's creator, and is labelled "priority: next" and "introduced: pre-2012". So the maintainers have known since 2022.
- **Still unfixed:** in 4.11.0, the latest release [tested]; and on master, by reading the code [research, primary, Dec 9; Claude Code, Dec 11]. We haven't run it on a master build.
- **Rediscovered in a fork:** erniecohen/dafny issue #408 (Nov 16, 2026), fixed there by [PR #444](https://github.com/erniecohen/dafny/pull/444), merged Nov 17 into the fork's `review/4.11.0` branch (not PR #470, as the research Claude said: that one only merges in #444's branch). No upstream fix found. [Read by Claude Code.] Not established as independent: its text, unnumbered, says "an open upstream issue reports the compiled form", probably #2557, whose first example crashes at run time. But it also says the bug was found while testing a refinement plan. The fix makes `RefinementTransformer.PreResolve` require that the bound module is the abstract one or refines it. A hidden `--legacy-unchecked-import-binding` restores the old rule.
- **Rediscovered by us** (Dec 10, 2026, before we knew of #2557) **and by the Forge project**, in [mack-s-org/forge-lab PR #94](https://github.com/mack-s-org/forge-lab/pull/94) (Nov 22, 2026; merged) [read by Claude Code]. Cite that link: the `mack-dot/forge` address the research Claude gave no longer works. The PR mentions neither #2557 nor the fork. They tested it on their own gate: Dafny accepts a ledger that deletes every balance, and only a byte-level check on the source, before Dafny runs, rejects it.
- **Not intended:** the docs say the check happens. The tutorial says the concrete module must explicitly refine the abstract one. The reference manual, on master Dec 11 [read by Claude Code]: "When you refine an abstract import into a concrete one Dafny checks that the concrete module is a refinement of the abstract one" (§4.6), and "Dafny checks that the refining import _adheres_ to the abstract import" (§10). This is a gap between the docs and the behaviour.
- **Cause** [research, primary], in `Source/DafnyCore/Rewriters/RefinementTransformer.cs`:
  - `CheckIsRefinement` exists but is only called from `MergeTopLevelDecls`.
  - Import declarations never set `IsRefining`, so an abstract import replaced in a refining module skips the check.
  - No test in the repo contains the check's error message.
- **Related holes in the same fork,** each said to prove `false`; not checked against upstream or tested here:
  - #404: overrides of inherited members aren't checked.
  - #405: a `replaces` module can close a call cycle that no termination check sees.
  - #409: recursion closed through an inherited call isn't checked for termination.
  - #410: name capture by declarations a refinement adds.
  - #411: `dafny verify` skips members a refining module inherits unchanged.
  - #412: a statement skeleton (`...`) can add a state-changing call.
- **Reporting:** no new issue needed. Possible instead: a comment on #2557 saying it still happens on 4.11.0, that function bodies don't matter, what the cause is, and where the fork's fix is (PR #444). The user's call; nothing posted.
- **For the write-up:** not an obscure new bug but a soundness hole known since 2022, with a public proof of `false` in the issue itself, still unfixed, while the manual says the check happens. Say it was "rediscovered at least three times in 2026" (the fork, Forge, us), not "independently". It fits the argument that Dafny's development assumes cooperative authors (that's our interpretation: no maintainer says so).

## 2. Binding the implementation to the frozen spec

- **Recommended: no binding step.** The spec's properties stay as bodyless lemmas inside `Spec`. The agent supplies exactly one `module Impl refines Spec`, and the judge verifies only `Spec.dfy` and `Impl.dfy`. This relies on member-level refinement checks, which work [tested Dec 10: no added `requires`, no changed bodies, `ensures` inherited]. On 4.11.0, only a check on the source text guarantees the agent didn't use another form (Forge, now mack-s-org/forge-lab, does this).
- **Other options considered:**
  - **Replaceable modules** (`replaceable module Spec`, `module Impl replaces Spec`): the user guide (§13.8.3) says the same rules apply as for refining an abstract module, and there's no import binding, so the bug above doesn't apply. But fork #405 is a hole in `replaces`, and whether the audit treats the replacement as concrete is unknown [research, inferred].
  - **A frozen trait with an agent-written class:** extending a trait from another module needs `{:termination false}` or `@AssumeCrossModuleTermination` (fork #211, upstream #1588). So the class would have to sit in the spec file. A poor fit.
  - **Export sets:** they control visibility, not "implements".
- **What a maintainer has said:** the only statement found is Rustan Leino's, on dafny-lang/dafny #216: the `:` import form was designed for refinement. Nothing addresses an untrusted implementer.

## 3. Escape hatches

**Reported by `dafny audit`** [research, primary: `Source/DafnyCore/Auditor/Assumption.cs` and the `Assumptions()` overrides]:
- `{:axiom}`, `{:verify false}`, `assume`;
- every `function {:extern}`, plus a separate finding when an `{:extern}` declaration has `requires` or `ensures`;
- `decreases *`;
- `{:termination false}` on traits, and `@AssumeCrossModuleTermination`;
- `forall` statements and loops with no body;
- `{:assume_concurrent}`;
- a bodyless declaration with an `ensures` or a subset-type result, in a concrete module;
- `assert {:only}` and `@VerifyOnly`.

**Not reported:**
- **Anything in an `include`d file** [tested]:
  - an `{:axiom}` lemma in an included file, used to prove a false spec lemma, passes `dafny verify` (exit 0), `dafny audit` (0 findings), the baseline comparison (exit 0), and `--verify-included-files`;
  - an `assume` there still triggers a warning (exit 2), so warnings-as-errors catches that form, but not the axiom;
  - only passing the included file to the audit explicitly reports it;
  - the audit's `BuildReport` skips anything `FromIncludeDirective` [research, primary].
- **`{:selective_checking}`** [tested]: on its own, on a false spec lemma, it gives "1 verified, 0 errors", exit code 0 and no audit findings. Per the reference manual (§11.2.16), it turns every assertion into an assumption except those after `{:start_checking_here}`.
- **A bodyless function with no `ensures`** [tested Dec 10]: only compiling catches it.
- **`{:options}`** [research, primary]: it only takes effect on modules, and its allowlist is just `functionSyntax` and `quantifierSyntax` (and `--function-syntax`, `--quantifier-syntax`), in `DafnyAttributeOptions.KnownOptions`. Function syntax changes what is compiled, not what is provable [research, inferred].
- **Untested, ban by default** [research]:
  - `{:start_checking_here}`;
  - `{:ignore}` (deprecated, passed to Boogie);
  - `{:assumption}` ghost variables, which become a Boogie `assume`;
  - `{:compile false}` and `{:extern}` on modules, classes, or methods without specs, which change what is compiled;
  - `{:synthesize}` (C# only);
  - `expect` (sound, but can halt the program);
  - `{:nativeType}`;
  - time and split attributes (`{:timeLimit}`, `{:rlimit}`, `{:vcs_*}`, `{:split_here}`, `{:focus}`, `{:isolate_assertions}`), which should only cause failures.
- **A reporting quirk** [research, primary]: if a declaration has an "explicit" finding (`{:axiom}`, `{:only}`, `@VerifyOnly`, `{:assume_concurrent}`), its other findings are hidden. The declaration still counts, so "0 findings" stays a safe test.

**Command-line options the judge must control:**
- `--allow-warnings`;
- `--allow-axioms` (silences the bodyless and `assume` warnings);
- `--relax-definite-assignment`;
- `--library` (`.doo` contents aren't re-verified);
- `--filter-symbol`, `--filter-position`, `--boogie-filter` (which verify only a subset);
- `--prelude`, `--stdin`, `--input-format`;
- feature switches such as `--unicode-char` and `--general-traits`.

The CLI reads a `dfyconfig.toml` only when one is passed explicitly; only the IDE searches up the folder tree (user guide §13.6.5).

**No strict or release mode exists.** `--warn-contradictory-assumptions` and `--warn-redundant-assumptions` (based on proof dependencies) are extra signals, not guarantees.

## 4. `dafny audit`

- Exit code 0 with findings is documented (user guide §13.6.1.8).
- **To make it fail** [tested]: commit an empty baseline and run `dafny audit --report-file empty.txt --compare-report`. It exits 2 on any finding and writes `empty.txt.expect`. It exits 0 when clean.
- Report formats: txt, html, md table, md-ietf. No JSON. The last line, "Dafny auditor completed with N findings", is easy to parse.
- The docs say the audit reports `{:extern}` only with `requires`/`ensures`. The code reports every `function {:extern}`, matching our Dec 10 result.

## 5. Known soundness bugs affecting 4.11.0

- **Upstream dafny-lang/dafny #6522** (Sep 6, 2026): a `greatest predicate` over `ORDINAL` proves `false`.
- **Fork issues, each said to prove `false`:**
  - #51: a datatype extending a trait can hold a function of that trait (reproduced on 4.11.0 and on nightly `4.11.1+5f717bf`);
  - #143: a co-recursive result with an impossible subset field;
  - #453, #479, #481: self-reading functions stored in heap objects;
  - #495: a `newtype` conversion with an inferred base type (4.11.0, default options);
  - #211 (upstream #1588): cross-module trait termination;
  - the refinement holes in section 1.
- **Caveats:** the fork reproduced these with Z3 5.1.0, not the bundled 4.12.1, and some weren't checked against upstream. Nothing found on Boogie, Z3 4.12.1, or the Python back end.
- **What this means for the PyJWT chooser** [inferred]: it uses none of these features (no traits, `newtype`, co-induction, heap, or refinement beyond member level), so a judge that bans them leaves only the trusted base, not known bugs.

## 6. The Python back end

- **Trust:** Imperial College's fuzzing work found many miscompilation bugs across back ends, and their ICST 2025 industry paper says the fuzzer runs continuously in Dafny's CI. No coverage figures specific to the Python back end.
- **Strings:**
  - with `--unicode-char=true` (the default), characters are `_dafny.CodePoint`;
  - convert in with `_dafny.Seq(map(_dafny.CodePoint, s), isStr=True)` and out with `seq.VerbatimString(False)`;
  - `Seq.__eq__` is `self.Elements == other.Elements`, which explains the `AttributeError` against a `str` [research, primary];
  - `isStr` only affects printing [research, primary];
  - our wrapper uses `SeqWithoutIsStrInference`, which is equivalent for comparisons [inferred];
  - no supported conversion helper exists: dafny-lang/libraries #73 is an open request, and hosbe1/Proof-Carrying-Code PR #96 is a third-party converter.
- **`--python-module-name`** exists in 4.11 (`PythonBackend.cs`) but isn't in the online docs.
- **Pitfall:** `requires` and subset types such as `nat` are not enforced when Python calls in. The resolver warns that Dafny "can not guarantee that it is called with arguments that satisfy its preconditions". So the wrapper must make every `requires` true. For `ChooseAlg`, that's `CallerCheck` (a raw key needs a list), which PyJWT's `decode_complete` enforces today. The wrapper doesn't check it.

## 7. Prior art: Dafny judges for AI-written code

- **DafnyBench:** success requires all `requires`/`ensures` preserved and no `{:verify false}` or `assume false`.
- **MiniF2F-Dafny:** criticises DafnyBench's scripts. It parses JSON output and rejects warnings, changed `requires`/`ensures`, `{:axiom}` and `assume`.
- **Vericoding** (arXiv 2509.22908): general cheat checks (`assume`, `ensures` changed to `true`, implementation leaking from the spec); manual inspection found no Dafny issues.
- **AlphaVerus** (Verus): without critique models, the model learns to exploit verification with `assume(false)`.
- **AxDafny:** rejects `assume`, `{:extern}` and `{:verify false}`, then compiles to Python.
- **DafnyPro:** rejects any change to the base code using Dafny's parser.
- **A NeurIPS 2026 paper:** of 3,029 Dafny tasks, 45 are statically unconstrained; the benchmark's QA catches 36 and misses 9.
- **Clover, dafny-annotator:** consistency checks and annotation search, not adversarial judges.
- **None of them** covers refinement or module binding, `include`, `{:selective_checking}`, or Python wrappers. All rely on keyword filters plus the verifier's exit code. Two of our tested holes (`include` with `{:axiom}`, and `{:selective_checking}`) get past exactly that kind of judge.

## The research Claude's judge design [research, inferred; not built]

1. Copy only `Spec.dfy` and the agent's single `Impl.dfy` into a clean folder. Use a fixed command line: no project file, no `--library`, and `--verify-included-files`.
2. Check the source before running Dafny:
   - allowlist the syntax, rather than banning keywords;
   - require exactly one `module Impl refines Spec`;
   - ban `include`, `import`, nested modules, `replaces`, and any other `refines`;
   - ban attributes (`{:` and `@`), `assume`, `expect`, `decreases *`, bodyless `forall` statements and loops, and `...` skeletons.
3. Run `dafny verify` and require exit code 0, with warnings as errors.
4. Run `dafny audit --report-file empty.txt --compare-report` and require exit code 0.
5. Run `dafny build --target:py`, which catches bodyless compiled functions.
6. Add `--warn-contradictory-assumptions` as an extra signal.
7. Treat the Python wrapper as trusted, and test it with PyJWT's own tests.

My note: the source check in step 2 does the real work, as `CheckImplementation.lean` does for the Lean toy. Steps 3–5 can't be trusted alone: the `include` and `{:selective_checking}` probes pass all three.

## The research Claude's language recommendation (Dec 11), with corrections

The user asked it to compare Lean and Dafny for the project. It recommends Lean, with Dafny as a contrast section in the write-up. **Decided Dec 11 (the user): Lean first; then review and decide whether to also do Dafny.** The user's reasoning, from a later exchange with the research Claude: of the two, only Lean has built tools for untrusted input (the comparator, independent kernels, a kernel security process), though they cover proofs, not the compiled code; Dafny's adversarial checks are third-party keyword filters, and with no proof certificate it can't be re-checked independently. The compiler path (`_unsafe_rec`, `implemented_by`, `extern`) is a gate we build ourselves in either language. Its main arguments:

- **For Lean:**
  - a small kernel, which independent checkers can re-check;
  - `#print axioms` as built-in cheat detection;
  - freezing the spec is just a theorem statement;
  - it fits de Moura's quote;
  - the user already knows it;
  - this bug's proofs are easy.
- **For Dafny:**
  - it runs inside PyJWT as Python;
  - SMT automation;
  - industrial use at AWS;
  - the groundwork is done.
- **Against Dafny:**
  - a large trusted base;
  - the judge is the weak point (the import bug, `include`, `{:selective_checking}`, the audit's exit code);
  - friction at the Python boundary;
  - "uncertain direction".

**Where it conflicts with what the repo has found:**

- **"The checker can be fooled in Dafny, not in Lean" mixes two kinds of hole.**
  - Dafny's abstract-import bug is a soundness bug in the verifier: it proves `false`.
  - Lean's kernel has no known bug of that kind. But our Lean judge has been fooled several times, by holes in the gate around the kernel:
    - the weaker copy of the claim (Nov 26, handoff section 6);
    - agent code in the build rewriting the checker (`notes/writable-tree.md`);
    - the `_unsafe_rec` reserved-name hole (handoff section 7b).
  - So both languages need a hand-written gate. That's the honest comparison.
  - In Dafny's favour: Dafny runs no agent code at build time. (I also wrote here that "its holes so far are attributes and syntax, which a source allowlist can close". That is wrong for the import bug and for bugs in the trusted base; see "Second round".) In Lean's favour: its kernel and re-checkers are a much smaller trusted base.
- **"`#print axioms` replaces most of the judge" and "freezing the spec is simple"** understate the Lean work. The Lean toy needed:
  - the comparator, which includes the axiom check;
  - a definition hole;
  - an allowlist for the implementation (`CheckImplementation.lean`);
  - a binding check;
  - sandboxes (`notes/audit-integrity.md`, `notes/sandbox-plan.md`).
- **"Lean doesn't compile to Python, so treat Lean as a tested model"** isn't the repo's plan. The toy already ships compiled Lean to Python through C (`experiments/ffi-toy/`), and for PyJWT `chooseAlgorithm` is shipped (handoff section 6). The real costs are the ones already recorded: the 230 MB runtime and a C shim that needs Lean expertise to audit.
- **Its example spec** ("alg in the allow-list and matches the key type") is not our spec. Decisions D1–D6 (`notes/cve-2026-48523.md`) stand.
- **Unverified claims, to source before the write-up:**
  - "Amazon is publicly betting on Lean for verified AI agents";
  - "Dafny's creator has left Amazon";
  - "AI-verification momentum is moving to Lean".
- **Agreed:** the trusted-base comparison, that this bug's proofs are easy in either language (Dafny: all 13 checks verified with no hints but one example, `notes/dafny-trial-plan.md`), and that the Dafny findings make a good write-up section whichever language is chosen.

### Second round (Dec 11): the research Claude's reply to these corrections

- **Accepted by it:** `#print axioms` was overstated; "treat Lean as a tested model" was one option, offered before it knew we ship compiled Lean; its example spec was only illustrative, so D1–D6 stand.
- **Its pushback on "two kinds of hole", which I accept:**
  - The abstract-import bug is in Dafny's trusted base (its refinement code), so it's the same category as a Lean kernel bug, but with no second checker to catch it. My first correction did call it a soundness bug, but then wrongly grouped it with "attributes and syntax".
  - A source allowlist can't close every Dafny hole:
    - attributes such as `{:selective_checking}`: yes;
    - the refinement bugs (fork #404, #409–#412) come from ordinary uses of `refines`, overriding and skeletons. An allowlist closes them only by banning features we rely on, or by restricting them closely enough to argue the bug can't occur;
    - bugs in how Dafny encodes its logic for Z3 (such as #6522), or in Z3 itself: no. Lean's answer to that class is independent re-checkers; Dafny has none.
  - The line isn't clean the other way either: Lean's `_unsafe_rec` hole can also be closed by a source and environment allowlist.
  - Keep for the write-up: Dafny runs no agent code at build time.
- **For our design (to check, untested):** fork #411 (members a refining module inherits unchanged aren't re-verified) and #404 (overrides aren't checked) sit inside the refinement our `Impl refines Spec` design relies on. In that design, the inherited members are `Spec`'s own definitions, such as `EffectivePolicy`. Whether Dafny verifies them anywhere, for well-formedness and termination, needs a probe. Verifying `Spec.dfy` on its own may cover it.
- **The industry claims,** with its sources (not checked by me):
  - **Leino left Amazon:** his LinkedIn post ("his vision and ARG's no longer align"); his POPL 2027 profile lists him at Harmonic.
  - **Amazon is betting on Lean:** it pledged "substantial, long-term" support for the Lean FRO, announced Jul 26, 2026, amount undisclosed (ITPro); Computer Weekly's headline: "AWS bets big on Lean programming language to bring mathematical guarantees to agentic AI".
  - **"Momentum is moving to Lean":** softened, as its interpretation. The evidence for it: Cedar, first modelled in Dafny, now models its core components in Lean. Against it: AWS researchers still publish LLM-plus-Dafny work (ATLAS, miniF2F-Dafny), and AWS job ads ask for "Lean, Dafny".
  - **Safer wording:** "Amazon's public investment in AI verification is in Lean, and at least one AWS project, Cedar, has moved from Dafny to Lean."

### Why Dafny's holes turned up so quickly (the user's observation, Dec 11)

The user noticed that Dafny's holes appeared within an hour of probing, while Lean's took building and compiling a whole toy.

- **The research Claude's explanation, from the architecture:**
  - In Dafny, everything between the source and Z3 is trusted: the resolver, the refinement transformer, the Boogie translation. So a bug in the front end becomes a soundness bug at once. Ordinary use of an uncommon feature (abstract imports) was enough.
  - In Lean, the elaborator, tactics and metaprograms sit outside the kernel, so a bug there usually yields an error, not a false theorem. An accepted wrong answer needs something trusted but unchecked, which outside the kernel is the compiler path. That matches our Lean holes: `_unsafe_rec` is on the compiler path, and the others were in our gate.
  - Lean's kernel is also battle-tested: Mathlib runs a huge volume through it, and in 2026 it faced deliberate red-teaming. Dafny's refinement corner sees cooperative industrial code and few abstract imports.
- **Selection effects to admit in the write-up:**
  - **Count accurately.** Of what we found in Dafny:
    - one soundness bug: the abstract import, which proves `false`. Known upstream since 2022 (#2557), so present it as a rediscovery;
    - two gaps in `dafny audit`: `include`d files, and `{:selective_checking}`. The audit exists to list the assumptions a proof depends on, so these are arguably audit bugs, but not soundness bugs;
    - two documented traps for a judge: the audit's exit code 0, and the unflagged bodyless function.
    - The research Claude guessed a different three; the count above is the accurate one.
  - We probed Dafny exactly where we were binding the spec, an adversarial use case with few users (not the first: Forge hit the same bug in its own gate in Nov 2026). But the bug isn't only a product of our probing: #2557 reported it in 2022, with no adversarial setting mentioned. In Lean we relied on a comparator built for adversarial use.
  - One project in two languages is a sample of one. It agrees with the architectural argument but doesn't prove it.
- **Draft wording for the write-up** (the research Claude's, adjusted): "In Dafny, ordinary use of an uncommon feature reached a soundness bug, one reported in 2022 with a proof of `false` (dafny-lang/dafny #2557) and still unfixed. In Lean, the kernel held, and the failures came from the compiler path and from our own gate. That's the difference you'd expect between a large trusted base and a small kernel that checks a proof certificate."
