# Lean learnings from experiments

What Claude didn't know about Lean, or got wrong, and found out by running something. Each entry says what was run, so it can be repeated. Lean 4.36.0.

## Nov 27, 2026: name-shadowing demos on the toy's audit

Run on throwaway copies of `experiments/ffi-toy/lean/` in a scratchpad. The repo wasn't changed. The security consequences (open hole (1) and the fix) belong in handoff section 7b and in step 3 of its plan; this file records only the Lean facts.

### Things Claude didn't know, or predicted wrongly

- **`#print axioms` prints the full name it resolved, so `#guard_msgs` on its output also checks which declaration was found.**
  - Claude predicted that a fake `Toy.Audit.Toy.accepted_is_allowed` would get past check 2 of `Audit.lean`, just as it got past checks 1 and 3. It didn't: the message read `'Toy.Audit.Toy.accepted_is_allowed' depends on axioms: [...]`, not the expected `'Toy.accepted_is_allowed' ...`.
  - Confirmed by making the fake use the same three axioms: the build still failed, and the name was the only difference.
  - Limit: this protects only names that appear in a guarded message. In the planned layout, the attacker shadows the claim (`Toy.Spec.C1`), not the theorem, and check 2 prints the real theorem's real name. That attack passed every check.
- **A small proof can depend on no axioms at all.**
  - The fake proof `intro _ _ _ _ h; cases h` (`h : .error "no" = .ok c`, two different constructors) gave "does not depend on any axioms".
  - The real proof depends on `[propext, Classical.choice, Quot.sound]`. The axioms come from the tactics it uses (`by_cases`, `simp_all`), not from the theorem's statement. So the expected axiom list in check 2 is a fact about *this* proof: a different correct proof of the same claim could fail check 2.
  - To give the fake the same three axioms, `have _ := Classical.em True` (propext, Classical.choice) and `have _ : (fun x : Nat => x) = id := funext fun _ => rfl` (Quot.sound) were enough.
- **Building the modules didn't reject two functions with the same `@[export]` name.**
  - The real `Toy.categorizeFFI` and the fake `Toy.Audit.Toy.categorizeFFI` both had `@[export toy_categorize]`. Building `Toy.Audit` gave no error about it, and check 3 (`getExportNameFor?`) accepted the fake.
  - Not tested: whether linking both into one shared library fails with a duplicate symbol. It probably does, but the audit build doesn't link, so that wouldn't help the audit.

### Things Claude expected and confirmed

- **Redeclaring a name in a file that can see the original fails:** "`Toy.Spec.guess` has already been declared".
- **The same full name declared in two files that don't import each other:**
  - each file builds on its own;
  - any file importing both fails at the import line: "import Toy.Categorize failed, environment already contains 'Toy.Spec.guess' from Toy.Spec".
- **Inside `namespace A`, the name `B.x` is resolved as `A.B.x` first, if that exists.** So a declaration placed in another file under `Toy.Audit.Toy.…` takes the place of `Toy.…` everywhere in `Audit.lean`: in terms (check 1) and in double-backtick names (`` ``Toy.categorizeFFI ``, check 3).
- **`_root_.` turns off that lookup.** `_root_.Toy.Spec.C1` always means the top-level `Toy.Spec.C1`. With it, the claim-shadowing attack failed with "Type mismatch".
- **Code that refers to a module by name isn't affected by shadowing.** Check 4 looks up the module `` `Toy.Categorize `` and lists its declarations, so fakes in other modules don't change what it sees.
- **The kernel checker (`leanchecker`) doesn't catch shadowing.** It checks that every proof is valid, and the fakes are valid proofs of what they state. Shadowing changes *which* statement a human-readable line refers to; the kernel never sees that line as text.

## Nov 27, 2026: `lake comparator` on the toy

Run on a scratch copy of `experiments/ffi-toy/lean/`; the repo wasn't changed. Setup:
- `Challenge.lean` imports `Toy.Spec` and `Toy.Categorize` and states `theorem Toy.c1 : Toy.Spec.C1 Toy.categorizeFFI := sorry`.
- `Solution.lean` imports the same two modules plus `Toy.Proof`, and proves `Toy.c1` with `Toy.accepted_is_allowed`.
- `comparator.json` names the two modules, `"theorem_names": ["Toy.c1"]`, and permits the three standard axioms.
- Each module is a `[[lean_lib]]` in `lakefile.toml`.

### Things Claude didn't know

- **Lean 4.36 has the comparator built in, as `lake comparator` (and `lake check`).** It sandboxes with `bwrap` (bubblewrap), not `landrun` as the older standalone README says. `--paranoid` adds five external kernels: `leanchecker-paranoid`, `lean4lean`, `nanoda`, `con-leche`, `con-ron`. All five are in the toolchain's `bin/`.
- **The solution may import shared modules.** Challenge and solution both importing `Toy.Spec` and `Toy.Categorize` works, so the DRY layout survives.
- **By default the challenge is built from the project being judged, so editing a shared module gets through.** Changing `C1` to `True` in `Toy/Spec.lean` and proving it with `trivial` was accepted, because the challenge and the solution both saw the edited file. Building the challenge from the agent's checkout gives no protection.
  - Fix, confirmed: export the challenge from a trusted copy and judge against that export. With it, the same edit fails with "Const does not match between challenge and target 'Toy.Spec.C1'".
    - Export: `lake build Challenge`, then `lake env leanexport Challenge -- <names>`.
    - Judge: `lake comparator --challenge-from-export=<file>`.
  - The export must list the same names the comparator exports (it prints them as "Exporting #[...]"). Exporting only `Toy.c1` failed the honest solution with "Const not found in challenge 'semiOutParam'".
- **Inside the sandbox:**
  - the project source is read-only;
  - the real home directory is hidden, so reading `~/.bashrc` fails;
  - writes to home succeed but land on a throwaway filesystem, and nothing reached the real disk;
  - there is no network.
  - `#eval` in the solution runs during its build, inside the sandbox.
- **Timing:** about 12 s for the default kernel, about 35 s with `--paranoid` (each external kernel checked about 5,200 declarations).

### Attacks, and what stopped them (all with the trusted export)

- `sorry` in the solution: "Illegal axiom detected: 'sorryAx'".
- `axiom cheat : False`: "Illegal axiom detected: 'cheat'".
- Claim shadowing (a fake `Evil.Toy.Spec.C1 := True` inside `namespace Evil`): "Challenge and solution theorem statement do not match: 'Toy.c1'". No `_root_` needed: names are compared after resolution.
- The solution defines its own `Toy.categorizeFFI` that always rejects, making C1 trivially true: "Const does not match between challenge and target 'Toy.categorizeFFI'".
- Editing the shared `Toy/Spec.lean`: caught only with the trusted export (see above).

### Nov 28: the challenge's own imports can subvert it

Tested with a prototype's `run-attacks.sh` (in git history, removed Nov 28). Every attack in this section now runs through the toy's whole audit in `experiments/ffi-toy/attacks.sh`.

- **A macro in the implementation changes the challenge's statement.** One line appended to `Categorize.lean`, ``macro_rules | `(Toy.Spec.C1 $f) => `(True)``, made the challenge's `Toy.c1` state `True`, and the comparator accepted a trivial proof. It needed no `import Lean`: `macro_rules` is available from Lean's prelude.
- **`theorem Toy.c1 : …` reads its signature inside namespace `Toy`.** So `Toy.Spec.C1` in the signature resolves to `Toy.Toy.Spec.C1` if the implementation defines one. Tested: the statement became `Toy.Toy.Spec.C1 Toy.categorizeFFI`, and the comparator accepted. `_root_.` would stop this case, but not the macro.
- **Why the comparator can't catch these:** it checks that the solution proves the challenge's statement, whatever the challenge compiled to. A subverted challenge is still a consistent challenge.
- **A check that inspects the compiled challenge as data catches both.** A `lean --run` script that imports only `Lean`, and loads the challenge with `importModules #[{ module := `Challenge }] {} (loadExts := false)`, parses no source while the implementation's macros are active and runs no initializers. Then:
  - compare `(env.find? `Toy.c1).type` with `mkApp (mkConst `Toy.Spec.C1) (mkConst `Toy.categorizeFFI)`, using single-backtick names, which are literal names that are never resolved;
  - list the implementation module's constants (`env.header.moduleData[idx].constants`) whose type's head is `ParserDescr`, `TrailingParserDescr`, `Macro`, `Elab.Term.TermElab`, `Elab.Command.CommandElab`, `Elab.Tactic.Tactic`, `Parser.Parser` or `Parser.TrailingParser`.
  - Seen in tests: `macro_rules` creates `_aux_<Module>___macroRules_<...>` (type `Macro`); `notation` creates a `ParserDescr` plus a macro; `elab` creates a `ParserDescr` plus `_aux_…_elabRules_…` (type `TermElab`).
  - Now in the toy's audit: `experiments/ffi-toy/CheckChallenge.lean`.

### Not covered by the comparator

It checks kernel declarations only. `@[export]`, `@[implemented_by]` and `@[extern]` aren't part of them, so the toy's checks 3 and 4, and "the library Python loads is built from the challenge's implementation", are still needed. They can run on the trusted challenge alone, where shadowing from the solution can't reach them.
- Tested Nov 28: `getExportNameFor? env` and `Compiler.getImplementedBy? env` / `isExtern env` work on an environment loaded with `importModules … (loadExts := false)`. They returned `toy_categorize` and `[]` on the honest copy, and `toy_other` and `[Toy.guess]` on the toy's two implementation sabotages. The comparator accepted both sabotages.

## Nov 28, 2026: silencing the `sorry` warning for one declaration

- **`set_option warn.sorry false in` before a declaration turns off its "declaration uses `sorry`" warning, and only its.** Tested in a scratch file with three theorems proven by `sorry`, the option on the middle one: `lean` warned for the first and the third only.
- **The `sorry` is still recorded.** `#print axioms` on the silenced theorem printed `[sorryAx]`. So the option can't hide a `sorry` from the comparator's axiom check; it only removes the message.
- Used in the toy's `Challenge.lean`, where the `sorry` proofs are expected.
- Repeat: put `theorem a : 1 = 1 := sorry`, then `set_option warn.sorry false in` and `theorem b : 2 = 2 := sorry`, then `theorem c : 3 = 3 := sorry` and `#print axioms b` in a file, and run `lean` on it.

## Nov 28, 2026: limits for experiments, and `List.IsInfix`

- **Proving facts about string literals with `decide` can blow up.** In the sixth session, a scratch file proving five facts like `IsPrintableAscii "Blue Cafe"` by `decide` ran for over two minutes, then froze WSL. Cause not confirmed (probably the kernel evaluating `String.toList` on literals). Don't repeat it without the limits below.
- **Memory limits: `prlimit --as` works for one `lean` run, not for `lake build`.**
  - `timeout 60 prlimit --as=4000000000 lake env lean F.lean` fails at once with "failed to create thread: Resource temporarily unavailable", even with `-j1`. Lean reserves more than 4 GB of address space up front.
  - `--as=8000000000` works (machine: 11 GB of RAM under WSL).
  - `lake build` under `--as=8000000000` aborts with the same thread error: the cap applies to each process's address space, and `lake` starts many threads. Use `timeout` alone for builds, and the memory limit for single-file experiments.
  - **Superseded Dec 2 (tenth session): don't use `prlimit` at all; use `timeout` alone.** In the ninth session a single-file run under `--as=8000000000` crashed at startup with the same thread error, and the user reports it never worked reliably in past sessions. See Dec 2 below for choosing the timeout.
- **`List.IsInfix l₁ l₂` is defined as `∃ s t, s ++ l₁ ++ t = l₂`, and has a `Decidable` instance** (`List.instDecidableIsInfixOfDecidableEq`, needs `DecidableEq` on the elements). Notation: `l₁ <:+: l₂`.
  - Used in the toy's `Spec.lean` to define `IsSubstring` without a hand-written proof. It's declared with `abbrev` so that `decide (IsSubstring t s)` finds the library's instance; whether a plain `def` would also work wasn't tested.
  - Repeat: `#print List.IsInfix` and `#synth Decidable (['a'] <:+: ['b','a'])` in a file, run with `lean`.

## Dec 2, 2026: `#guard` in an imported file, timing runs, stale imports

Tested on a scratch copy of the toy (`lean/` copied to the scratchpad, with a `Toy/SpecChecks.lean` imported by `Challenge.lean`). Lean 4.36.0.

- **A `#guard` in a file the challenge imports is evaluated when the challenge is built, and a failing one fails the build.** `lake build Challenge` with `#guard trim "  food  " = "WRONG"` in the imported file: "Expression `decide (trim "  food  " = "WRONG")` did not evaluate to `true`", "build failed", exit code 1. A passing `#guard` printed nothing.
- **A `#guard` adds no declarations.** A script importing `Lean` and the file counted the constants whose module is `Toy.SpecChecks`: 0 with only a `#guard`; 1 (`guardTestControl`) after adding one `def`, as a control. So a `#guard` can't change what any statement means; its only effect on a verdict is to make a build fail.
  - Repeat: in a file importing `Lean` and the module, `#eval` in `CoreM`: `env.getModuleIdx? `Mod`, then filter `env.constants.map₁.toList` by `env.getModuleIdxFor? c == some idx`.
- **`control` is already a name in Lean's core library**, so `def control …` fails with "has already been declared". Use a distinctive name for scratch definitions.
- **Time every run, with `timeout`, and print the exit code.** `timeout` prints nothing when it kills a process; the only sign is exit code 124. A run killed this way looked like a run that printed nothing.
- **A cold `import Lean` takes over 10 s on this machine; warm, about 1–3 s.** After dropping the Linux page cache (`sync; echo 3 | sudo tee /proc/sys/vm/drop_caches`), the counting script was killed by `timeout 10` (exit 124), with only 0.04 s of CPU time: it was waiting for the disk, reading Lean's own `.olean` files. The run right after took 3.4 s; once fully warm, 1.3 s. The page cache is the kernel's, for all programs; it is not Lake's `.lake/build` cache, which dropping it doesn't touch.
- **Timings with a warm cache:** `lake env lean Toy/Spec.lean` 0.3 s (3.8 s earlier the same day, probably partly cold); `lake build` of the toy with nothing to rebuild 0.5 s, after the `SpecChecks.lean` move 1.0 s. The user's rule: base timeouts on observed runtimes; 10 s for these runs. Scripts that import `Lean` may need more when the cache is cold.
- **`lake env lean F.lean` doesn't rebuild F's imports.** After moving five `def`s out of `Toy/Spec.lean`, checking the file they moved to gave "`Toy.Spec.C2_reachable` has already been declared": it used the old compiled `Toy.Spec`. After `lake build`, the same check passed. Run `lake build` first when an imported file has changed.

## Dec 2, 2026: `lake comparator` when the solution lacks a theorem

- **A solution missing a challenge theorem makes the comparator crash, not report.** With the toy's placeholders (procedure step 4, handoff section 7b), `Solution.lean` proves none of the nine theorems. In a scratch clone with `AUDITED_COMMIT` set to its own HEAD, `./judge.sh` (no `--paranoid`) ended with `PANIC at LeanExport.dumpConstant LeanExport.Basic:254:48: Constant Toy.c1 not found in environment.` and `error: Child exited with 134`, exit 1, after 19.5 s. It fails closed (the audit rejects), but the message comes from a crash in the export tool, not a check. `judge.sh`'s `set -e` stops there, so `CheckChallenge.lean` doesn't run.
- Repeat: `git clone -q . /tmp/x && cd /tmp/x/experiments/ffi-toy && git rev-parse HEAD > AUDITED_COMMIT && git -c user.name=t -c user.email=t@invalid commit -qam scratch && time timeout 120 ./judge.sh` (at commit `e696fb5`).

## Dec 6, 2026: parsing without elaborating, and what the allowlist relies on

Found while building `experiments/ffi-toy/CheckImplementation.lean` (`notes/writable-tree.md`, twentieth session). All on 4.36.0.

- **Parsing a file command by command needs the imports' extensions loaded.** `importModules … (loadExts := true)`, which needs `enableInitializersExecution` first (so `main` must be `unsafe`). With the default `loadExts := false`, syntax defined in `Init` by `syntax`/`macro` (e.g. `if … then … else`) doesn't parse. API: `Parser.parseHeader`, then `Parser.parseCommand` in a loop with a `ParserModuleContext` holding the environment. A cold run of such a program with `lean --run` takes about 16 s (loading `Lean`), warm about 3–5 s.
- **`#exit` counts as a terminal command** (`Parser.isTerminalCommand`), like the end of the file. A loop that stops at terminal commands silently skips everything after `#exit`; stop at `Command.eoi` only.
- **Keywords inside a kind are atoms, not kinds.** `noncomputable section`, `public section`, `meta section`, `@[expose] section` all parse as `Command.section` with the modifier as an atom in its `sectionHeader`; `termination_by structural` likewise. A kind allowlist alone misses them.
- **Core has scoped syntax**, activated by `namespace X` (each component's full name, `X`, then `X.Y`) or `open X`: in `Int`, `List`, `Array`, `Vector`, `Rat`, `BitVec`, `Lean`, `Lean.Order`, `Lean.Parser.Tactic` (and `.Conv`, `.Grind`), `String.Internal`. `namespace List` makes `a <+ b` parse; inside `namespace Toy`, `namespace List` is `Toy.List` and doesn't.
- **Lean reports a bad `end` as an error and goes on elaborating** (e.g. `end A` closing an unnamed section). So a build that fails can still have run later commands. Lean's rules: `Lean/Elab/BuiltinCommand.lean`, `addScopes`, `elabSection`, `elabEnd`.
- **The kernel no longer runs compiled code.** `native_decide` evaluates in the elaborator (`Lean/Meta/Native.lean`, `nativeEqTrue`) and then adds an axiom; `Lean.ofReduceBool` doesn't exist.
- **Pure code can't do I/O.** `IO` is `Void IO.RealWorld → …`; building a `Void IO.RealWorld` needs an `IO.RealWorld`, which has only `Nonempty` (so `Classical.choice`, noncomputable), no `Inhabited`; `deriving Inhabited` fails for a structure holding one.
- **A definition hole's argument names needn't match**, only its type (written the same way: `Toy.Spec.CategorizeShape` for the arrows is rejected, Dec 6 nineteenth session).
- **`doc.verso` is off by default**, so doc comments are plain text, not elaborated.
- Repeat: the scripts are the allowlist's own tests, `experiments/ffi-toy/allowlist_tests.sh`; the scoped-syntax list came from reading `parserExtension.ext.getState env |>.scopedEntries.map` after `importModules #[{module := `Init}] {} (loadExts := true)`.

## Dec 10, 2026: elan and Lake settings that reach `lean`

Found while pinning the toolchain and building `experiments/ffi-toy/CheckLakefile.lean` (`notes/infra-split-plan.md`, step 3; `notes/writable-tree.md`). elan 4.4.0, Lean 4.36.0.

- **`ELAN_TOOLCHAIN` overrides elan's folder lookup and its default.** Without it, elan reads `lean-toolchain` in the current folder and its parents only, so a command run from a tree's root, above `lean/`, gets the default (`stable`). Here `stable` was also 4.36.0, which is why running from the wrong folder never showed.
- **Version strings:** `lean --version` prints `Lean (version 4.36.0, x86_64-unknown-linux-gnu, commit …, Release)`; `lake --version` prints `Lake version 5.0.0-src+611c117 (Lean version 4.36.0)`; `leanc --version` prints only its clang version (23.1.1), so check `leanc` by path: `elan which leanc` should be `$(lean --print-prefix)/bin/leanc`.
- **With an uninstalled pin and no network**, elan prints "could not check for elan self-update" and "Read-only file system", and `lean --version` prints nothing.
- **Lake passes `moreLeanArgs` and `weakLeanArgs` straight to `lean`**, package-level and per library. `lake build -v` showed `lean -DmaxHeartbeats=7 -DmaxRecDepth=7 --plugin=x … Implementation.lean` for a lakefile setting them. A `--plugin` loads native code into the compiler.
- **`lake setup-file FILE` doesn't show them.** It printed `{"dynlibs":[],…,"options":{"autoImplicit":false,"pp.all":true,"relaxedAutoImplicit":false},…,"plugins":[]}`: `leanOptions` merged across the package and the library, plus `moreServerOptions` (server only), but neither `moreLeanArgs` nor `weakLeanArgs`. So asking Lake what it will pass is incomplete; checking the configuration is safer.
- **`lakefile.lean` wins over `lakefile.toml`** when both exist (Lake logs "both present; using lakefile.lean": `Lake/Load/Package.lean`, around line 114).
- **Lake's TOML parser is usable from a script:** `import Lake.Toml.Load`, then `Lake.Toml.loadToml (Parser.mkInputContext text name)`, which returns a `Table` (`NameDict Value`; `Value` is `string | integer | float | boolean | dateTime | array | table`). Duplicate keys fail to parse. `lean --run` with it takes about 4 s.
- Repeat: `experiments/ffi-toy/lakefile_tests.sh`; for the command lines, a scratch Lake project with those settings and `lake build -v`.

## Dec 10, 2026: `_unsafe_rec`, a name that replaces a function's compiled code

Found while checking whether Lean compiles recursive functions from the kernel's term. Lean 4.36.0. What it means for the toy: `notes/writable-tree.md`, "The reserved-name hole".

- **Recursive functions: the kernel and the compiler get different terms.** The kernel gets a translation (`Nat.brecOn` for structural recursion, `WellFounded.Nat.fix` for `termination_by`); the compiler gets the definition as written, stored as a second, `partial` definition named `f._unsafe_rec`. Read in the source (`Lean/Elab/PreDefinition/Basic.lean`, `addAndCompilePartialRec`) and seen in `#print f`, `#print f._unsafe_rec` and the generated C. Lean also proves the written equation about the kernel's version (`f.eq_1`).
- **The compiler finds that second definition by name alone, whoever declared it.** `Lean/Compiler/LCNF/ToDecl.lean`, `getDeclInfo?`: `env.find? (mkUnsafeRecName declName) <|> env.find? declName`. A non-recursive `f` has no `f._unsafe_rec` of its own, so a user can declare one, and it becomes `f`'s code:

  ```lean
  def good._unsafe_rec (_n : Nat) : Nat := 666
  def good (n : Nat) : Nat := n + 1
  theorem good_spec (n : Nat) : good n = n + 1 := rfl
  #print axioms good_spec   -- does not depend on any axioms
  #eval good 1              -- 666
  ```

  The C generated by `lean -c` also returns 666. Declaring it after `good` works too.
- **Lean panics while doing it, but exits 0.** Both definitions are compiled under the name `good`, which fails an internal check (`PANIC at Lean.Compiler.LCNF.getImpureDeclIndices … assertion violation`). By default Lean prints that, goes on, writes the C and exits 0. With `LEAN_ABORT_ON_PANIC=1` it stops with exit code 134. `lake comparator` sets that variable in its sandbox (`Lake/CLI/Check.lean:285`); a plain `lake build` doesn't.
- **For a recursive `good`, Lean refuses:** "constant has already been declared", since it declares `good._unsafe_rec` itself.
- In our view a Lean bug (a user's source shouldn't trigger a failed assertion, nor compile to code that contradicts the kernel's definition). Not reported by us. Already public: `rbeauchamp/regula` PR #516 (merged Oct 31) describes the same thing (details: `notes/writable-tree.md`). No report of it in Lean's tracker (research Claude; confirmed with `gh` Dec 11), but #16435, the same kind of bug with other compiler names, was closed as not planned (handoff section 7b). Research Claude also found other checkers that handle the name (SafeVerify, others); those we haven't checked.
- Repeat: the example above, with `lean FILE` and `lean -c out.c FILE`.
