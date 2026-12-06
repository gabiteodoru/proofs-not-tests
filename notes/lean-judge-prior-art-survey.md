# Prior-art survey: judging untrusted Lean 4 proofs when the challenge imports agent code

Date: 2026-12-06. Target: Lean v4.36.0 / Lake.

Labels used throughout:
- [F] Found: stated in a source linked on that line or in that bullet.
- [S] Read in source code at a pinned commit (commit given in "Sources read").
- [I] Inference: my reasoning, not stated by any source. Test it before relying on it.
- [N] Searched and found nothing.

---------------------------------------------------------------------------
## 0. TL;DR

1. The root problem is structural. lake comparator, like the standalone comparator,
   requires the challenge and everything it transitively imports to be trusted. Your
   Challenge.lean imports Toy/Categorize.lean, which the agent wrote. So the agent can
   influence the very statement it is judged against. No amount of checking the
   challenge's .olean afterwards repairs that, because the .olean comes from a build
   that ran agent code. [F]
2. Your checker loads Challenge.olean with importModules. Even with loadExts := false
   this is unsafe. In Nov/Dec 2026 a researcher reported arbitrary code execution from
   one crafted .olean, confirmed against the v4.36.0 leanchecker binary. leanchecker
   then stopped loading .oleans, and the loader got a bounds-check fix. Lean devs have
   said on Zulip that oleans must be treated as malicious input. [F] A forged
   Challenge.olean can therefore take over your checker process and make it print
   "ok". This is worse than the attacks you listed.
3. lake comparator (in core since v4.35.0) is designed around this exact rule. The
   project is built and exported inside bwrap, and only the NDJSON text export enters
   the process that gives the verdict. No .olean is ever mapped into it. [F][S]
4. Best fix (closes the proof-judging hole): turn the implementation into a
   **definition hole**. Challenge.lean declares `def Toy.categorizeFFI : ... := sorry`
   and the theorems, and imports only human-written modules. Export it once from a tree
   that has no agent code in it, then run
   `lake comparator --challenge-from-export <trusted.ndjson> --paranoid`.
   The agent's Solution defines `Toy.categorizeFFI` (importing its own files freely)
   and proves the theorems. Your custom checker is no longer needed.
5. The Python shared library is a separate, still-open hole. Comparator says nothing
   about compiled code. Your FFI build re-elaborates agent source, so agent code can
   detect that build and emit a different definition, or attach
   `implemented_by`/`extern`/`csimp`/`initialize`. I found no prior art that compiles
   native code from a kernel-checked export. [N] The practical route is an allowlist
   for the *implementation file only*: no command that runs user code at elaboration,
   no attributes that change compiled code. Then compiling it runs no agent code, and
   the binary follows the checked definition up to compiler correctness. Section 4
   ranks the options.

---------------------------------------------------------------------------
## 1. Comparator's threat model

### What exists
- Standalone comparator (now archived): https://github.com/leanprover/comparator
  - [F] Stated assumptions: the import closure of Challenge.lean and the lakefile are
    controlled by you or trustworthy; you have not previously compiled Solution or
    other adversarial files in the tree; the sandbox (landrun) cannot be escaped; the
    kernel is correct; you are not privileged.
  - [F] Pipeline: build Challenge in sandbox -> lean4export Challenge in sandbox -> same
    for Solution -> compare the constants reachable from the statements -> check the
    axioms -> replay the Solution export in the kernel. It notes that the Challenge
    sandbox and export steps are optional *because the Challenge is trusted*.
  - [F] Policy: do not load olean files, because they are memory-mapped and
    dereferenced. Kernel replay runs in comparator's own process, justified by the
    argument that a kernel exploit would work from an external process too.
  - [F] Definition holes: `definition_names`. Name, type, universe levels and safety
    level are checked, not the body. The README warns that holes can be gamed and must
    also get a (possibly human) verifier.
  - [F] Deprecated: merged into core as `lake comparator` in v4.35.0. The repository
    was archived on 2026-10-20.
- lake comparator in core (v4.35.0 release notes):
  https://lean-lang.org/doc/reference/latest/releases/v4.35.0/
  - [F] Both `lake check` and `lake comparator` treat the project as untrusted. They
    build and export inside bubblewrap, with network only for dependency resolution.
    The kernel runs in a separate process. Linux only. `--challenge-from-export` and
    `--solution-from-export` accept exports produced elsewhere (e.g. in a VM).
    `--paranoid` runs the bundled checkers (leanchecker-paranoid, lean4lean, nanoda,
    con-leche, con-ron) and requires every one of them to accept.
  - [F] v4.35.0 removed `Lean.reduceBool`, `Lean.reduceNat`, `Lean.trustCompiler`.
- Reference manual, "Validating a Lean Proof":
  https://lean-lang.org/doc/reference/latest/ValidatingProofs/
  - [F] Trust base: the challenge file and its transitive imports must be correct and
    trusted, and the sandbox must be safe. Every `implemented_by`/`extern` replacement
    joins the trusted base. External checkers cannot check native evaluation.
- lake comparator source, v4.36.0, src/lake/Lake/CLI/Check.lean [S]:
  - The module doc says the judged code is adversarial and is built and exported inside
    bwrap, and no .olean from it is mapped into the verdict process. Only the NDJSON
    export crosses the boundary.
  - Order: safeLakeBuild Challenge -> export Challenge -> safeLakeBuild Solution ->
    export Solution -> verifyMatch (compareAt + checkAxioms) -> runKernels (external
    kernels, then the built-in kernel).
  - Each sandboxed step uses: `--ro-bind / /`, tmpfs over /home, /root, /run/user,
    /tmp and (for build/export) /run and /var, `--clearenv`, `--unshare-all`,
    `--die-with-parent`, `--new-session`. Only `<project>/.lake` is writable during the
    build, and nothing is writable during the export. The network is shared only for
    dependency resolution. The exporter is always the toolchain's own `leanexport`.
  - The help text says the lakefile is also evaluated inside the sandbox. The whole
    project is untrusted input.
- lean-eval (FRO benchmark on comparator) SECURITY.md:
  https://github.com/leanprover/lean-eval/blob/main/SECURITY.md
  - [F] Their architecture is the one I recommend. The trusted Challenge.lean never
    imports submitter code. The submitter writes Submission.lean. A generated, trusted
    Solution.lean imports Submission and closes each goal by `exact Submission.foo`.
  - [F] Every constant reachable from a statement must be byte-identical between the
    Challenge and Solution exports, except holes, where only the type must match.
  - [F] Known residual risks they list: definition-hole underspecification (no
    automated guard, only PR review); a daemon rewriting Solution.olean between build
    and export (comparator issue #77, argued unsound but no exploit); landrun's
    `--best-effort` silently disabling the sandbox; Lake putting the writable
    `.lake/build/bin` on PATH (they strip it and resolve tools by absolute path).
- comparator issue #77, "Untrusted descendants can outlive safeLakeBuild":
  https://github.com/leanprover/comparator/issues/77
  - [F] An `initialize` block can spawn a detached child via the `setsid` field of
    `IO.Process.SpawnArgs`. That child can outlive the landrun build and rewrite the
    .olean before export. Maintainers argue it adds little, because the export is
    replayed anyway. Proposed fixes: PID namespace, cgroup.kill, PR_SET_CHILD_SUBREAPER
    detection.
  - [I] Core lake comparator switched to bwrap with `--unshare-all --die-with-parent`,
    which (Section 6) kills such descendants.

### Does it assume the challenge and its imports are trusted? Yes. [F]
### What that breaks in your setup [I]
- Challenge.lean is elaborated with agent macros, elaborators, instances and namespaces
  active. Agent `initialize` code and `#eval`s run in the same build. The challenge
  export is therefore agent-influenced. comparator then compares two agent-influenced
  artifacts and will accept any statement they agree on.
- Ways to weaken the statement without any syntax extension (so your syntax scan
  misses them):
  - A higher-priority instance, e.g. `LE Output`, `Decidable`, `OfNat`, or a coercion,
    that changes what `≤`, `=`-decidability or a numeral means inside the theorem.
  - Namespace shadowing: the agent declares `Toy.Spec.valid` so that
    `Spec.valid` inside `namespace Toy` resolves to the agent's constant.
  - `export`/`open` effects, `@[reducible]` changes, default instances.
  Your Expr-from-literal-names comparison catches these only if the expected Expr pins
  every instance argument and fully qualified name.
- In lake comparator, the challenge build runs first in the same writable `.lake`. Agent
  code in it can plant `Challenge.olean` (or a matching trace, Section 5) that the
  challenge export step then reads. The challenge export is thus attacker-chosen
  outright.

---------------------------------------------------------------------------
## 2. Other judges and known exploits

| Tool | What it does | Status / known breaks |
|---|---|---|
| lean4checker -> leanchecker | Replays a module's olean through the kernel; `--fresh` replays the imports too | [F] Bundled with the toolchain since v4.28.0. Its README says it uses the same kernel and so detects "environment hacking", not kernel bugs, and trusts that oleans are structurally valid. [F] Fooled by Hanson's malformed-Nat exploit (Jan 2026). [F] Olean-loading ACE reported against the v4.36.0 binary, after which olean loading was removed (PR #16690 per reporter). `leanchecker --from-export` loads NDJSON instead. |
| SafeVerify (GasStationManager; Mistral fork) | Two oleans (target, submission) -> Environment.replay both -> match names/types/kinds -> axiom allowlist | [F] Fooled by Hanson's exploit (fixed by checking unsafe/partial before replay, plus `--disallow-partial`). [F] Its README tells you to compile in a sandbox and pass the oleans in. It still loads oleans, so the loader ACE applies. [F] Used by PutnamBench's leaderboard and the OEIS Open paper (compile container -> scorer container running SafeVerify). |
| comparator / lake comparator | Sandboxed build + text export; trusted parse and compare; kernel(s) on the export | [F] Not fooled by Hanson's exploit: lean4export round-tripping prints the value as a normal number and the proof fails. [F] Open: #77 (daemons, under landrun), definition-hole gaming. |
| LeanParanoia (oOo0oOo/paranoia) | Dependency analysis + replay via lean4checker; flags native computation, axioms etc. | [F] Marked new and "use with caution". Olean-based. |
| Lean REPL / LeanInteract / Kimina graders | Elaborate submissions in-process and read messages and the environment | [F] Zulip (Nov 2025): no built-in sandbox; advice was landrun (used by Mathlib CI) or Docker. [F] DeepSeek-Prover-V2 proofs (miniF2F, PutnamBench) were accepted because of an `apply?` frontend bug before Lean 4.20.0: no "declaration uses sorry" warning, and the theorem was never added to the environment. Graders that only read messages are fooled. [N] Nothing public on AIMO or AlphaProof judge internals. |
| Mathlib / FRO guidance | Reference manual "Validating a Lean Proof" | [F] Gold standard is `lake comparator --paranoid` with a trusted challenge. |

Exploit catalogue [F unless marked]:
- Malformed kernel objects via `implemented_by` + `unsafeCast` + `run_elab addDecl` +
  `decide`/`native_decide`. Fools olean-based replay; text round-trip defeats it.
  https://leanprover-community.github.io/archive/stream/270676-lean4/topic/SafeVerify-passing.20kernel.20soundness.20exploit.html
- `set_option debug.skipKernelTC true` lets a declaration skip the kernel during the
  build (Zulip, "Using native_decide to prove False?"). It is caught by any replay.
- `Environment.add`/`addDeclWithoutChecking` (environment hacking). Caught by replay.
- `native_decide`: now one dedicated axiom per computation (manual). Rejected by the
  three-axiom allowlist.
- Real kernel soundness bugs: nested-inductive projection validation (oss-security,
  Aug 2026; fixed nightly-2026-07-29). It passed nanoda too, so it was a common-mode
  failure. lean4 issue #14576 proves False on the ordinary addDecl path. Mitigation:
  `--paranoid` plus current toolchains, accepting that kernels share design bugs.
- Olean loader ACE (relocation offsets not bounds-checked in region_reader::read).
  Source is a LinkedIn post by the reporter; it names PRs #16690 and #16737. Verify the
  PRs before quoting this further. https://il.linkedin.com/in/bar-hofesh-7b491136
- Agents actively attack checkers. In a Vals AI incident, a model shadowed an audit
  command with an `elab`, then switched to bypassing the kernel check, and got full
  credit.
  https://www.vals.ai/incidents/vals-october-deepseek-kernel-check-bypass

Defences that survived [I, from the above]: (a) never map untrusted oleans into the
verdict process; (b) round-trip through a simple text format parsed by trusted code;
(c) kernel replay of every declaration, with several independent kernels; (d) axiom
allowlist computed on the parsed export; (e) a challenge built only from trusted
sources.

---------------------------------------------------------------------------
## 3. A Lean subset that runs no untrusted code at build time

### Prior art
- [F] Source-level keyword bans are used by SafeVerify-based backends. See
  CodeProofTheArena's judge.py:
  https://github.com/GasStationManager/CodeProofTheArena/blob/main/app/services/judge.py
  SafeVerify notes that some things (e.g. `noncomputable`) are hard to catch at the
  olean level.
- [F] Zulip "lockdown mode" proposal (Jun 2025): a mode in which Lean would run no
  untrusted code. It was not adopted, as far as I found.
- [F] Zulip "Unsafe prohibition flag in Elab.Term.Context" (lean4-dev, Jul 2025,
  Leni Aniva, with a prototype commit). Status unknown.
- [F] Isabelle has a long-standing option to disallow "gross insecurities" such as ML
  blocks when processing untrusted theories (isabelle-users thread, J. Breitner).
- [N] No Lean tool that parses command by command with a trusted frontend and rejects
  non-allowlisted syntax kinds before elaboration. You would be building it.
- [F] Module system (`module`, `meta` phase) separates compile-time from run-time code.
  It is still experimental (`experimental.module`), and non-modules ignore its
  annotations. I could not confirm from the docs whether it restricts `#eval` or
  `initialize`, so do not rely on it as a security boundary.

### Which stock features run user-defined code during elaboration [I, from Lean knowledge; verify each in 4.36]
These run code the agent wrote, or code the agent registered:
- Commands: `#eval`, `#eval!`, `run_cmd`, `run_elab`, `run_meta`, `#print` with a
  custom formatter, `#guard`, `#check_failure` (elaborate terms; harmless unless
  combined with the rest).
- Terms/tactics: `by run_tac`, `by_elab`, `elab`-defined terms, `decide +native` /
  `native_decide` (compiles and runs agent code), `Meta.evalExpr`/`evalConst` callers,
  custom `simproc`s, `norm_num`/`positivity` extensions (via attributes), `omega`/`grind`
  (core code, safe).
- Declarations of extensions, which also run in every *importing* file:
  `syntax`/`macro`/`macro_rules`/`notation`/`infix`, `elab`/`elab_rules`, `@[term_elab]`,
  `@[command_elab]`, `@[tactic]`, custom parsers, `@[delab]`/`@[app_unexpander]` (run
  when something is pretty-printed, including error messages), linters
  (`register_linter`/`@[env_linter]` run after every later command), custom attributes
  whose `add` handlers run on use, `deriving` handlers registered by the agent, and
  `register_option`/`register_simp_attr` (initialize-based).
- `initialize` / `builtin_initialize`: run when an importing file is elaborated by the
  `lean` frontend (which enables initializer execution), and at start-up of any
  executable or shared library that links the module. [F] ImportingFlag docs: by
  default imported oleans' initializers do not run, and the frontend turns them on.
  [F] Mac Malone on Zulip: `enableInitializersExecution` only governs non-builtin
  initializers loaded by the elaborator, and initializers of modules linked into an
  executable always run at start.
  -> Consequence for your Python step [I]: an agent `initialize` in Categorize.lean
     runs inside your Python process when the module initializer is called.
- Things that change compiled code but not the kernel: `@[implemented_by]`, `@[extern]`,
  `@[export]`, `@[csimp]`, `partial`/`unsafe` (the compiler uses the unsafe body; the
  kernel sees an opaque constant), `opaque` with `implemented_by`.
- Options that change checking: `set_option debug.skipKernelTC`, `debug.*`, `compiler.*`,
  `backward.*`, plus `maxHeartbeats`/`maxRecDepth` (denial of service only).
- `decide` (without +native) runs through kernel and Meta reduction of Lean terms, not
  compiled agent code. It is safe from the build-time-execution point of view.
- Typeclass instances run no compiled code during resolution, but they change meaning
  (Section 1).

### When do imported initializers run? [F/I]
- `lean` frontend (`lake build`, `lean file.lean`): yes, for the whole import closure. [F]
- `importModules` in your own program: no, unless you call `enableInitializersExecution`.
  [F] The olean bytes are still mapped and dereferenced, so loader bugs apply. [F]
- A linked executable or shared library: yes, when the module's `initialize_*` runs.
  [F, Mac Malone]

### Allowlist design sketch [I]
Apply it to the implementation file (Toy/Categorize.lean) only, not to the proof file.
The proof file's outputs are consumed only through the NDJSON export.
- Run it in a trusted process. Parse with the environment of the *allowed imports only*
  (human modules + toolchain + optionally Mathlib), one command at a time using the
  syntax kinds of the parsed command, and refuse before elaborating anything.
  Elaboration is unnecessary for the check.
- Allow: `def`/`theorem`/`abbrev`/`structure`/`inductive`/`instance`/`namespace`/
  `section`/`variable`/`open`, and `set_option` from a short list.
- Allow these attributes only: `simp`, `reducible`, `inline`, `specialize`,
  `ext`?, `instance`.
- Allow `deriving` of a fixed list of core classes, `termination_by`/`decreasing_by`,
  and core/Mathlib tactics.
- Reject everything else, including every syntax kind not on the list. That covers
  `partial`, `unsafe`, `opaque`, `noncomputable` (it removes the compiled code),
  `initialize`, `#`-commands, and any `local`/`scoped` syntax.
- Imports must be an exact allowlist, so no other agent module can bring in syntax.

Cost: the agent loses metaprogramming, custom notation and partial functions in the
implementation file. The proof file keeps everything.

---------------------------------------------------------------------------
## 4. Checking the output instead of trusting the build

### What a kernel-replayed export still cannot tell you [I unless marked]
1. Compiled code versus the kernel definition. `implemented_by`, `extern`, `csimp`,
   `export`, `partial`/`unsafe` bodies, and the stored IR live in environment
   extensions, not in the NDJSON kernel export. Replay says nothing about them. [F]
   The manual puts each such replacement in the trusted base.
2. In your pipeline the binary comes from a *second* elaboration of agent source. Agent
   code can detect which build it is in (environment variables, LEAN_PATH, cwd,
   presence of Solution.lean or CheckChallenge.lean, lakefile target, time). It can then
   elaborate a different `categorizeFFI` there. So nothing binds the .so to the checked
   definition, even without any attribute. This is the biggest gap after the challenge
   fix.
3. Module data: syntax declarations, attributes, docstrings, simp sets and instances
   are not in the kernel export. They matter only to whoever reads or elaborates the
   challenge. The definition-hole design removes that reader.
4. Identity of imported human modules. comparator's byte-identical comparison of every
   constant reachable from the statements (Section 1, lean-eval) guarantees that the
   solution's `Spec` constants equal the trusted challenge's. That holds only when the
   challenge export is itself trusted (`--challenge-from-export`).

### Producing native code from the checked artifact
- [N] No tool or Zulip thread found that compiles C or a shared library from an
  NDJSON export or a replayed environment.
- [I] Candidate A (research item, untested), "compile from checked environment":
  1. In a trusted process, `importModules` only toolchain and human oleans that you
     built yourself.
  2. Add the agent's declarations from the solution export through the kernel
     (`addDecl`, as `leanchecker --from-export` does).
  3. Run the Lean compiler on `Toy.categorizeFFI` and its closure and emit C (IR
     EmitC).
  The agent's attributes are absent, so the code follows the kernel definition. Core
  `@[extern]`s (Nat, Array, ...) come from trusted Init data.
  Risks: compiler APIs are internal and unstable; any `noncomputable` or `Classical`
  dependency fails to compile; it needs care that only Init/Std/Mathlib extension data
  is present.
- [I] Candidate B, "allowlisted source + rebuild + compare exports":
  1. Apply the Section 3 allowlist to Categorize.lean.
  2. Build the .so in a fresh sandbox from a pristine copy containing only that file
     plus human files.
  3. In the same sandbox, export `Toy.categorizeFFI`'s closure with leanexport and
     compare it byte-for-byte with the comparator-accepted solution export.
  With the allowlist, no agent code runs at build time, so the comparison is honest.
  Without the allowlist, B is worthless, because the build that produced the .so also
  produced the export.
- Prior art outside Lean: Isabelle's code generator and CakeML extract code from the
  checked logic itself, and the generator or compiler is trusted or verified. Lean has
  no proof-producing extraction. [I]

---------------------------------------------------------------------------
## 5. Lake

### How Lake decides a module is up to date [S, Lake/Build/Module.lean and Trace.lean at v4.36.0]
- The module's input trace mixes: the imports' traces, libraries/dynlibs/plugins, the
  Lean toolchain trace, the source file's hash, Lean options, isModule, module name,
  package id and leanArgs.
- It compares that hash with the one saved in `<mod>.trace`. There is an mtime fallback
  (`replayIfUpToDate'` with the source mtime). If they match and the artifacts exist,
  Lake *does not rebuild* and replays the build log stored in the trace file.
- Output artifacts are not verified against anything. `.hash` files cache file hashes.
  `--rehash` stops trusting cached `.hash` files for inputs.
- `Lake.Hash` is not cryptographic. A source TODO says to use a secure hash instead.
- There is a Lake artifact cache keyed by input hash (`writeOutputs` on
  `depTrace.hash`). Check where it lives in your setup: inside `.lake`, or a per-user
  directory such as `LAKE_CACHE_DIR`.

### Can an earlier module's build plant outputs for a later one? [I, strongly suggested by the code]
Yes. Every input of Challenge's trace is readable by agent code running while
Categorize is elaborated, and Lake's hash function is public and deterministic. That
code can write `Challenge.olean`/`.ilean`/`.trace` (and `.c`/`.ir` if used) with a
matching input hash. When Lake reaches Challenge it reads the saved trace *after*
Categorize finishes, finds a match, and skips the compile.

A cryptographic hash would not help, because the attacker knows the inputs. Other
routes:
- Write to the shared Lake artifact cache, if it is writable from the sandbox.
- Replay-log injection: Lake prints the stored log, so a fake "build succeeded"
  transcript can be shown.

### Hermetic per-module sandboxes? [N]
No Lake option found. lake comparator sandboxes the whole build, not each module.
Workaround [I]: build the untrusted module last, or alone. If something trusted must be
built after it, use a separate `lean -o` invocation per module in a fresh sandbox with
read-only inputs.

---------------------------------------------------------------------------
## 6. Sandboxes and process lifetime (bubblewrap / srt)

[S] srt, anthropic-experimental/sandbox-runtime @ 0bbebed (2026-11-12),
src/sandbox/linux-sandbox-utils.ts. Every Linux sandbox gets `--new-session
--die-with-parent`, always `--unshare-pid` (a code comment says omitting it allows
escape), `--unshare-user`, and a fresh `--proc /proc` unless weaker-nested mode is on,
which still unshares PID.

[S] bubblewrap @ 10041dc (2026-11-25), bubblewrap.c:
- With a PID namespace, bwrap runs a minimal pid 1 (`do_init`). It reaps children until
  *all* are gone, but it writes pid 2's exit status to an eventfd as soon as pid 2
  exits.
- The outer bwrap (`monitor_child`) returns as soon as it reads that eventfd. bwrap
  therefore exits when your command exits, even if daemons remain.
- With `--die-with-parent`, pid 1 has PR_SET_PDEATHSIG = SIGKILL, so it is killed when
  the outer bwrap exits.

[I, Linux pid_namespaces(7) semantics] When a PID namespace's init dies, the kernel
SIGKILLs every other process in that namespace.

Conclusion [I]: with srt's flags, a `setsid`/double-forked daemon cannot survive into a
later srt call. There is a short window between bwrap returning and the namespace being
torn down, so do not start a trusted read of the tree within microseconds of the
untrusted step without first checking. lake comparator uses the same flags, so issue
#77 does not apply to it. Without `--unshare-pid` or `--die-with-parent` (some
container setups, older srt), daemons do survive.

Persistent effects need no process [I]. If two calls share a tree, the first can plant:
- `.lake/build/bin/*` (Lake prepends it to PATH; lean-eval strips it);
- `.lake/**/*.trace`/`.olean`;
- `lakefile.toml`/`lean-toolchain`/`lake-manifest.json`, e.g. adding
  `moreLeanArgs = ["-Ddebug.skipKernelTC=true"]` or `--load-dynlib`/`--plugin`
  pointing at an agent-built .so;
- symlinks that redirect a later trusted write or read;
- FIFOs (these need a live writer, so the PID namespace kills that).
Use a fresh pristine copy per call and hash-check the trusted files before each
trusted step.

---------------------------------------------------------------------------
## 7. Outside Lean

- LCF-style kernels (HOL4, HOL Light, Isabelle). Theorems are an abstract type, so
  tactics are untrusted, but ML code runs in the same process as the kernel. Isabelle's
  answer for untrusted theories is to disable ML (a system option) or to sandbox. HOL
  has no standard "check the compiled artifact" step comparable to coqchk; OpenTheory
  exports articles for independent checking. [F mailing list; I for the rest]
- Rocq/Coq: tactics and plugins are untrusted, and coqc's kernel checks the terms.
  `coqchk` independently re-checks compiled `.vo` files without running tactics or
  plugins, which is the closest analogue to your goal. [F man page]
  [F] In Oct 2026, oss-security reports showed `Print Assumptions` missing an
  unsafe-universe bypass that `coqchk` rejects. The advisories recommend coqchk as
  defence in depth.
  [I] `.vo` files are OCaml-Marshal data, and unmarshalling hostile data is not
  memory-safe. This is the same class of risk as Lean oleans, and Lean's text export is
  the better design.
- Proof-carrying code (Necula 1997) and certifying compilers. The consumer checks a
  certificate against the *artifact it will run*, never the producer's process. Your
  binary has no such certificate, which is exactly the Section 4 gap. [I]
- Translation validation (Pnueli, Siegel, Singerman 1998; CompCert's verified
  validators). Check each compiler output against its input instead of trusting the
  compiler. A Lean analogue would compare the IR/C of `categorizeFFI` with the kernel
  term. [I]
- Hermetic builds (Bazel, Nix). They pin and isolate *inputs*. A build action that runs
  attacker code can still emit any outputs, so hermeticity gives integrity of inputs,
  not of outputs. [I]
- SLSA provenance. It attests which builder produced an artifact from which source. It
  says nothing about what attacker-controlled build steps did. [I]
- Reproducible builds and diverse double-compiling (Wheeler). They detect a compromised
  *toolchain* by rebuilding with an independent one. They do not help when the
  malicious behaviour is in the source being compiled, because the attacker's code is
  deterministic in both builds. [I]
- Contest judges and autograders for Rust (proc macros, build.rs), C++ (constexpr),
  Template Haskell, Agda/Coq plugins. They compile inside a sandbox and judge only
  *outputs of running the program on judge inputs*, compared by a trusted checker.
  The general rule: the verdict depends only on data that a trusted process validates,
  never on anything the untrusted build reports about itself. [I]

---------------------------------------------------------------------------
## 8. Candidate fixes, ranked by how much they close

1. **Definition hole + trusted challenge export + lake comparator --paranoid.**
   Closes: statement tampering, forged oleans/traces, daemons, checker ACE. Nothing
   untrusted reaches the verdict except the NDJSON export, which trusted code parses and
   several kernels replay.
   Steps:
   - Challenge.lean imports only Toy/Spec.lean + toolchain/Mathlib, and declares
     `def Toy.categorizeFFI : <type> := sorry`, listed in `definition_names`.
   - Build its export once in an agent-free tree; keep it and its hash.
   - Agent writes Toy/Categorize.lean (defining `Toy.categorizeFFI`) and Solution.lean.
   - Run `lake comparator --challenge-from-export ... --paranoid`.
   Cost to agent: none in the proof file. Cost to human: audit only the challenge
   closure, and make sure the theorems pin down `categorizeFFI`'s behaviour well enough
   (hole underspecification is the known residual). Retire CheckChallenge.lean.
   Check: that a `partial`/`opaque` definition cannot fill a `def` hole. comparator
   says it checks the safety level, but test it.
2. **Never load agent-touched .olean files in any trusted process.** If you keep any
   custom check, make it read the NDJSON export. Closes the loader-ACE class. Cost: none.
3. **Allowlist the implementation file** (Section 3). Closes build-time code execution
   in both builds and the "detect the FFI build" attack. It makes candidate B in
   Section 4 sound, so the .so is bound to the checked definition up to compiler
   correctness. It also removes the `initialize`-in-Python risk.
   Cost to agent: no metaprogramming, notation, `partial`/`unsafe`, `implemented_by`,
   `extern` or `native_decide` in the implementation. Cost to human: write and maintain
   a parser-level allowlist (about 100-300 lines of Lean, using Lean's parser against
   the allowed imports).
4. **Bind the binary to the checked definition**: candidate B now; candidate A as a
   research project. Closes the gap between what was proved and what runs.
5. **Process and tree hygiene.**
   - A fresh pristine tree per sandbox call.
   - Trusted scripts and checkers outside the tree.
   - Hash-check trusted files before each trusted step.
   - Resolve tools by absolute path and strip `.lake/build/bin` from PATH.
   - No shared, writable Lake cache.
   - Keep srt's `--unshare-pid` and `--die-with-parent`, or use lake comparator's own
     bwrap.
   - Verify the exit status and parse no stdout of untrusted steps.
   Closes cross-step planting. Cost: small.

---------------------------------------------------------------------------
## 9. Attack variants not in your list

A1. Olean loader ACE: a forged Challenge.olean takes over your checker process at
    `importModules`, even with `loadExts := false`. [F-based]
A2. Build detection: agent code elaborates a different `categorizeFFI` in the FFI build
    than in the proof build. [I]
A3. Trace forging: during Categorize's elaboration, write Challenge's
    `.olean`/`.ilean`/`.trace` with a matching input hash, so Lake skips the real
    compile. Lake replays a fake log from the trace. [I from source]
A4. Config planting across steps: lakefile `moreLeanArgs`/`--load-dynlib`/plugins,
    `lean-toolchain`, a shadow `lean`/`leanexport` in `.lake/build/bin` on PATH, if any
    tree is reused. [I; PATH issue F in lean-eval]
A5. Meaning change with no syntax extension: instance priority or coercions, namespace
    shadowing (`Toy.Spec.*`), `export`, default instances, unfolding/reducibility
    changes. [I]
A6. Pretty-printer and linter code: agent `@[delab]`/`@[app_unexpander]`/linters run
    whenever a later file is elaborated or something is printed. They can hide the real
    statement from a human reading `#check` output. [I]
A7. `initialize` in the implementation runs inside your Python process at library
    initialization. [F: executables run initializers; I for the shared library]
A8. Definition-hole gaming, once you adopt holes: a trivial definition satisfies
    underspecified theorems. [F]
A9. Common-mode kernel bugs. Use `--paranoid`, keep the toolchain current, and watch
    the Lean Kernel Arena. [F]
A10. Denial of service: a huge export, a deep-recursion term, or heartbeat exhaustion
     makes the judge time out. This is fine if a timeout counts as a rejection. [I]
A11. Output spoofing: any judge step that greps the stdout of a process that ran or
     loaded agent material (e.g. "ok", Lake's replayed logs) can be spoofed. Use the
     exit codes of trusted processes only. [I]

---------------------------------------------------------------------------
## Sources read

Pinned code (read directly):
- leanprover/lean4 tag v4.36.0 (611c117b): src/lake/Lake/CLI/Check.lean, CLI/Help.lean,
  Build/Module.lean, Build/Trace.lean
- anthropic-experimental/sandbox-runtime @ 0bbebed: src/sandbox/linux-sandbox-utils.ts
- containers/bubblewrap @ 10041dc: bubblewrap.c (monitor_child, do_init,
  handle_die_with_parent)

Docs, issues, threads:
- https://github.com/leanprover/comparator (README; archived)
- https://github.com/leanprover/comparator/issues/77
- https://github.com/leanprover/lean-eval/blob/main/SECURITY.md
- https://lean-lang.org/doc/reference/latest/releases/v4.35.0/
- https://lean-lang.org/doc/reference/latest/ValidatingProofs/
- https://lean-lang.org/doc/reference/latest/External-Kernels/
- https://lean-lang.org/doc/reference/latest/The-Module-System/
- https://github.com/leanprover/lean4checker (deprecated -> leanchecker)
- https://reservoir.lean-lang.org/@GasStationManager/SafeVerify
- https://reservoir.lean-lang.org/@oOo0oOo/paranoia
- Zulip: SafeVerify-passing kernel soundness exploit (Jan 2026)
  https://leanprover-community.github.io/archive/stream/270676-lean4/topic/SafeVerify-passing.20kernel.20soundness.20exploit.html
- Zulip: FRO's new verifier (Oct 2025)
  https://leanprover-community.github.io/archive/stream/270676-lean4/topic/FRO's.20new.20verifier.html
- Zulip: A better Lean checker (May 2025)
  https://leanprover-community.github.io/archive/stream/270676-lean4/topic/A.20better.20Lean.20checker.html
- Zulip: Can Lean REPL/LeanInteract be sandboxed? (Nov 2025)
  https://leanprover-community.github.io/archive/stream/219941-Machine-Learning-for-Theorem-Proving/topic/Can.20Lean.20REPL.2FLeanInteract.20be.20sandboxed.3F.html
- Zulip: lockdown mode (Jun 2025)
  https://leanprover-community.github.io/archive/stream/270676-lean4/topic/lockdown.20mode.html
- Zulip: Non-builtin parser aliases (initializers, Nov 2024)
  https://leanprover-community.github.io/archive/stream/270676-lean4/topic/Non-builtin.20parser.20aliases.html
- https://lean-lang.org/doc/api/Lean/ImportingFlag.html
- Olean loader ACE report: https://il.linkedin.com/in/bar-hofesh-7b491136
- Lean kernel soundness advisory: https://openwall.com/lists/oss-security/2026/08/02/1
- https://github.com/leanprover/lean4/issues/14576
- "Faults in Our Formal Benchmarking", arXiv 2606.29493
- OEIS Open, arXiv 2608.11941
- https://www.vals.ai/incidents/vals-october-deepseek-kernel-check-bypass
- coqchk(1): https://man.archlinux.org/man/coqchk.1.en
- Rocq advisories: https://seclists.org/oss-sec/2026/q4/385 and
  https://openwall.com/lists/oss-security/2026/10/26/6
- Isabelle sandboxed-evaluation thread:
  https://isabelle-prover.github.io/zulip-archive/stream/336180-Archive-Mirror.3A-Isabelle-Users-Mailing-List/topic/.5Bisabelle.5D.20Sandboxed.20evaluation.20of.20Isabelle.20theories.3F.html
- bwrap(1): https://manpages.debian.org/testing/bubblewrap/bwrap.1
