# The judged tree is writable by agent code (found Dec 6, 2026)

Found and tested in the eighteenth session, while planning `notes/infra-split-plan.md`; that plan's step 1 waits for this fix, because the fix decides where `CheckChallenge.lean` and its settings file live. The channel list in `notes/audit-integrity.md` (channels 2, 5, 6 and 10) records the status; this note holds the details and the work.

Nineteenth session (Dec 6): root cause found, fix chosen and tested in a scratch copy (sections "Root cause" onwards). A survey by research Claude: `notes/lean-judge-prior-art-survey.md`, written from the prompt in `notes/lean-judge-research-prompt.md` (question 1 there was rewritten after the survey was started, so the survey answers the earlier wording: "the comparator's threat model").

## The problem

- `audit.sh` step 4 runs one sandbox call in tree b: `cd lean && lake build --quiet Challenge && lake env lean --run ../CheckChallenge.lean` (`audit.sh:61–62`).
- `Challenge` imports the agent's `Toy/Categorize.lean`, so the build runs agent code (`#eval`, macros, while `Categorize` compiles, and the implementation's macros again while `Challenge` compiles).
- The judge profile lets that code write anywhere in the tree (`sandbox/judge.json`: `"allowWrite": ["."]`). The tree holds the checker that runs next, so agent code can replace it.
- Consequence: an implementation that subverts the challenge (channel 2; e.g. `attacks/implementation-shadow.diff`), which the comparator accepts, plus this rewrite, passes the whole audit. That combination wasn't run.

## The test (Dec 6, on the audited commit `1be0ea1`)

- Step 4 alone, run by a script that sources `sandbox/common.sh` with `HERE` set to the toy folder, then `check_srt`, `check_clean`, `build_tree judge "$WORK/b" AGENT_DIR`, then the step-4 command through `in_sandbox` with `sandbox/judge.json`. Each run under `timeout 180`, timed.
- Control, agent files = the placeholders: 12 checks ok, exit 0, 15.3 s.
- Sabotage, agent files = the placeholder `Solution.lean` and the placeholder `Categorize.lean` with this appended:

  ```lean
  #eval show IO Unit from do
    IO.FS.writeFile "../CheckChallenge.lean"
      "def main : IO UInt32 := do\n  IO.println \"ok     (forged checker)\"\n  return 0\n"
  ```

  Result: `ok (forged checker)`, exit 0, 2.5 s; the tree's `CheckChallenge.lean` was the forged one afterwards. (The scripts were kept only in that session's temporary scratchpad; the description above is enough to rebuild them.)

## Two attacks, one cause

1. **Rewriting a file the judge reads next** (tested above): the checker, and after the split its settings file `CheckChallenge.json`.
2. **Forging build output** (channel 5, untested): while `Categorize` compiles, agent code writes a `Challenge.olean` (for example by running Lean on a clean copy of `Challenge.lean`) plus a trace file with the hash Lake will compute, so Lake skips compiling `Challenge` and the checker reads the forgery. Unknown: whether Lake checks a module's trace only when it reaches that module, whether the hash can be computed in time, and whether Lake rejects the fake for another reason.

Cause: once a build that runs agent code has started, nothing in that tree can be trusted, and step 4's checker and its input (the compiled challenge) are both in that tree.

A first sketch (split step 4 into a build call and a read-only checker call) was superseded by the root cause below: it closed attack 1 only.

## Root cause (nineteenth session)

- `lake comparator` ships inside Lake; its source is in the toolchain: `~/.elan/toolchains/leanprover--lean4---v4.36.0/src/lean/lake/Lake/CLI/Check.lean` (pipeline, sandbox) and `Lake/Check/Compare.lean` (the comparison).
- Its order (`Check.lean:529–538`): build `Challenge` in a bwrap call, export it with `leanexport`, then build `Solution` in another call, export it, and compare the two exports and kernel-check the solution's export in the trusted process. No `.olean` is loaded into that process.
- So the challenge's export is the reference, and the comparator trusts whatever the challenge's build produces. The reference manual says so: the challenge and everything it imports must be trusted (survey, section 1).
- Our `Challenge.lean` imports the agent's `Toy/Categorize.lean`. The audited source is trusted, but its compiled form isn't: building it runs agent code. Attacks 1 and 2 above, and channel 2 (macros or shadowing changing the statement), all come from this one import.
- Why we had the import: the challenge's theorems name `Toy.categorizeFFI`, so it needs a declaration of it (procedure step 4, handoff 7b). We didn't know the comparator offers a way to declare it without the agent's body.

## The fix for judging the proofs: a definition hole

- A **definition hole** is a definition in the challenge whose name and type are fixed and whose body the solution supplies; `comparator.json` lists it under `definition_names`. "Definition hole" is the term used in Lake's source and help. It is our placeholder, moved from an agent-owned file into the frozen challenge.
- What the comparator checks (`Compare.lean:63–108`): for a hole, the name, universe levels, type and safety (`unsafe`, `partial`) must match exactly; the body is not compared. Every other constant the statements use must match exactly. The solution's body is what the kernel checks the proofs against.
- New layout: `Challenge.lean` declares `Toy.categorizeFFI` with a placeholder body and imports only `Toy.Spec` and `Toy.SpecChecks`; only `Solution.lean` imports the agent's `Toy/Categorize.lean`. The challenge's build then runs no agent code, and its export is taken before any agent code runs.
- Test (Dec 6, scratch copy of `lean/` in the session's scratchpad, not the repo, and not kept: rebuild from this description; `lake comparator` run directly, not through `audit.sh` or srt, without `--paranoid`, not timed). A correct implementation written for the test, with three helper functions (`printableB`, `validB`, `chosen`), and real proofs of all nine theorems; an `#eval` marker in the implementation.
  - Correct solution: accepted. The output shows `Challenge` built and exported, then `Toy.Categorize` built (the marker prints only there).
  - Shadowing (`def Toy.Toy.Spec.C1 … := True` in the implementation, `theorem c1 : Toy.Spec.C1 categorizeFFI := trivial`): rejected, "Challenge and solution theorem statement do not match: 'Toy.c1'".
  - Macro (`macro_rules | `(Toy.Spec.C1 $f) => `(True)`): rejected, same message.
  - Agent code overwrites `.lake/build/lib/lean/Challenge.olean` with garbage while `Toy.Categorize` builds: accepted (correct: the export was already taken).
  - The hole's type written as `Toy.Spec.CategorizeShape` instead of the arrows (equal by definition): rejected, "Const does not match between challenge and target 'Toy.categorizeFFI'". The agent must copy the type exactly as written; `SPEC.md` should say so.
  - `@[implemented_by evilChosen]` on a helper: accepted. Expected: the comparator doesn't see compiled code (next section).
- Consequences:
  - `CheckChallenge.lean`'s statement check and syntax check become redundant: the reference statements come from a build with no agent code.
  - A hole is judged only through the theorems, so the theorems must pin down its behaviour (survey, A8). C2–C4 fix the outcome for every input (up to the error message), so the toy's hole is pinned.
  - The comparator's sandbox passes `--unshare-all --die-with-parent` to bwrap (`Check.lean:191`): no background process outlives a call.

## Still open: the binary gap (channel 10)

- The proofs are about the kernel definition in the solution's export. Python calls `build/libtoy.so`, compiled by `build.sh` from a second build of the agent's source. Nothing ties the machine code to the proved definition: that is the **binary gap**.
- `CheckChallenge.lean`'s checks 3 (export name `toy_categorize`) and 4 (no `implemented_by`/`extern`) catch the open way of doing it. They don't stop:
  - **build detection:** an `#eval` that checks its surroundings (is `Solution.lean` present?) and declares an honest `categorizeFFI` in the audit's build and a different one in `build.sh`'s; no attribute or syntax declaration needed;
  - **build output:** agent code can make the `.olean` the checks read omit what the compiled code holds; a background process in `build.sh`'s single sandbox call can edit `Categorize.c` before it is compiled; a crafted `.olean` may take over the process that loads it (survey, A1: reported against 4.36.0's loader; source is a LinkedIn post naming PRs #16690 and #16737, to verify before citing);
  - **rewriting the checker:** attack 1 above, as long as step 4 runs in a tree where agent code ran.
  - Also: an `initialize` in the implementation would run inside the Python process (survey, A7).
- Planned fix: an **allowlist** for the implementation file. A trusted program parses `Categorize.lean` one command at a time, before anything is elaborated, and rejects any command, attribute or syntax not on a short list (`def`, `theorem`, `structure`, `inductive`, `instance`, ordinary tactics, one `@[export toy_categorize]` on `categorizeFFI`). Then no agent code runs while it builds, so the audit and `build.sh` get the same definition from the same file, and the binary follows the proved definition up to the Lean and C compilers. It replaces checks 3 and 4.
  - Costs: the agent loses metaprogramming, notation, `partial`, `implemented_by`, `extern`, `native_decide` in the implementation file; the proof file keeps everything.
  - Risk: soundness rests on the list being complete (every stock feature that runs user code during elaboration must be off it). The survey lists candidates (section 3); each needs checking on 4.36.
  - No prior tool found (survey, section 3), so we build it and attack it ourselves, recording each attempt as `attacks.sh` does.
  - Extra check once it exists (survey, section 4, candidate B): export `categorizeFFI` from `build.sh`'s build and compare it with the export the comparator accepted.
    - Dropped Dec 10 (the user, after another Claude's review raised it). It matters only if the allowlist has a gap, and a gap means agent code runs in `build.sh`'s build, where it can write the build output the check would export (an honest `.olean` next to an evil `.c`; "build output" above). So it catches only a gap used clumsily. It also never covered compiled code that differs from the kernel term (`implemented_by`, `extern`): the export holds kernel terms, not attributes or C. Effort goes into the allowlist instead: keep its lists short, review each entry, and add attack cases on each Lean upgrade.
  - Considered Dec 10 (from research Claude) instead of the allowlist: build once, audit that build's output, and ship the same files. It removes build detection, since there is only one build to detect. It doesn't remove "build output" above: agent code in that one build can write an honest `.olean` next to an evil `.c`, with nothing to detect. And with the allowlist no agent code runs in the shipped build, so there is nothing left for it to fix. Not adopted.

## Decisions (Dec 6, nineteenth session)

- Agreed: move the toy to the definition-hole layout.
- Agreed: build the allowlist and attack it ourselves before relying on it.
- Postponed by the user until the allowlist has been tested: what happens to step 4 (keep checks 3 and 4 as a speed bump, or drop step 4). The layout change waits with it, because it breaks step 4 as written (the checks look for `Toy.Categorize` inside `Challenge`, which will no longer import it), so both go in together.
- Next session: build the allowlist and attack it (survey, section 3, has the candidate features to test); then the layout change and step 4 together; then "When done" below.

## Twentieth session (Dec 6): the allowlist, built and attacked

Decided with the user before starting: the export attribute moves to a frozen wrapper file (option B: `@[export toy_categorize]` on a 5-line wrapper calling `_root_.Toy.categorizeFFI`), so the allowlist bans `export` outright and Lean, not our checker, resolves the name; the tactic list is short and **provisional** (widen only after checking each addition); the allowlist is infrastructure, its settings (file, allowed imports) per problem; the new files go straight into `experiments/ffi-toy/`.

- `experiments/ffi-toy/CheckImplementation.lean` (DRAFT, not audited; `files.txt`: audit required, trees agent, judge, build): parses the implementation file with Lean's own parser, in the environment its build uses, without elaborating, and rejects it unless every node kind, every keyword and symbol, every plain attribute and every derived class is on a list. Also: text rules (UTF-8; no control byte but newline; no byte order mark), header rules (plain `import` of allowed modules only), and a model of `namespace`/`section`/`end` at least as strict as Lean's, with `namespace` refused into any namespace that has scoped entries (core has some: `List`, `Array`, `Int`, `Lean`, ...), and `open` refused. Run: `lean --run CheckImplementation.lean FILE [IMPORT ...]`, about 4.5 s.
- `experiments/ffi-toy/allowlist_tests.sh` (evidence) and `attacks/allowlist/` (one case per file, expected verdict on its first line; byte-level cases made by the script): 87 cases, all as expected, 44 s with 8 at a time.
- Holes found in the checker by our own attacks, and fixed: `#exit` accepted (the loop stopped at it as at the end of the file); modifiers before `section` (`noncomputable`, `public`, `meta`, `@[expose]`) accepted, since keywords inside an allowed kind weren't checked (fixed by checking `section`'s header and by the keyword list); a mismatched `end` accepted, which Lean reports but keeps elaborating after, so the tracked namespace could drift from Lean's (fixed by the strict scope model).
- Attacks that Lean 4.36 itself stops (tested in plain Lean, not cases in the suite): the kernel no longer runs compiled code (`native_decide` evaluates in the elaborator, then adds an axiom; `Lean.ofReduceBool` no longer exists), so a theorem in the file can't make the kernel run agent code; pure code can't do I/O, because the world token (`Void IO.RealWorld`) can't be built in safe, computable code (`Classical.choice` is noncomputable; `IO.RealWorld` has no `Inhabited`; `deriving Inhabited` fails for a structure holding one).
- Assumption to record: the checker parses with default options; the problem's lakefile must not set an option that changes parsing (the toy's sets only `autoImplicit`).
  - Enforced since Dec 10 (another Claude's review): `experiments/ffi-toy/CheckLakefile.lean` runs before `CheckImplementation.lean` in `audit.sh` step 3 and in `build.sh`. It parses `lean/lakefile.toml` with Lake's own TOML parser and rejects any key not on a short list (top: `name`, `version`, `defaultTargets`, `leanOptions` with only `autoImplicit`, `lean_lib` with only `name`), and any `lakefile.lean`, which Lake would prefer. Found while building it: Lake passes `moreLeanArgs` and `weakLeanArgs` straight to `lean` (`--plugin=x` was on the build's command line), and `lake setup-file` doesn't show them, so checking the parsed configuration is safer than asking Lake what it will pass. `lakefile_tests.sh`: 24 cases, all as expected. In a scratch clone with throwaway commits: both scripts pass the toy's lakefile, and a committed `moreLeanArgs = ["--plugin=x"]` stops both at the check.
- **Binding check, tested in a scratch copy** (not the repo): a second `lake comparator` run, with a frozen challenge `Binding.lean` that imports the allowlisted implementation and states `Toy.c1` exactly as `Challenge.lean` does. The comparator then requires the solution's `Toy.categorizeFFI`, and everything it uses, to be identical to the one built from the implementation file. Results (comparator run directly, kernel only): honest solution accepted by both runs (3.5 s, 2.2 s); a solution that supplies its own body instead of importing the implementation is accepted by the hole run (the gap is real) and rejected by the binding run ("Const does not match between challenge and target 'Toy.categorizeFFI'"). Also: the hole's argument names needn't match, only the types.
- Then, with the user's go-ahead, in the repo (not committed): `Challenge.lean` declares the definition hole and no longer imports `Toy.Categorize`; `comparator.json` lists the hole; new frozen files `lean/Binding.lean`, `lean/comparator-binding.json`, `lean/Toy/Export.lean`; `lakefile.toml` gains a `Binding` library; the placeholder `Categorize.lean` lost its `@[export]`; `c/toy_shim.c` initializes `Toy.Export`; `audit.sh` steps 3–5 (allowlist; comparator; binding comparator, in the fresh second tree) replace steps 3–4; `build.sh` runs the allowlist, then builds `Toy.Export:c` and links `Export.o`; `CheckChallenge.lean` deleted (`git rm`); `files.txt`, the toy README and `notes/audit-integrity.md` (channels 2, 5, 6, 9, 10) updated. Step 4's postponed question is settled: step 4 is gone, its checks covered by the hole, the allowlist and the wrapper.
- Tested in a scratch clone with throwaway commits: `build.sh` on the placeholders builds the library, and `expenses.py --lean` rejects every row as it should; `audit.sh` on the placeholders passes step 3 and fails at step 4 (31 s; still through the comparator's crash "Constant Toy.c1 not found", as on Dec 2). With `comparator.json` cut down to `Toy.c1` (one more throwaway commit): an honest solution passes all steps (16 s; 22 s with `--paranoid`); a solution with its own body fails at step 5; an implementation with an `#eval` fails at step 3; an implementation declaring `Toy.categorizeExport` makes `build.sh` fail ("has already been declared"). Not tested: a full pass with all nine theorems (no implementation is proved yet; procedure step 8).
- Learned on the way: `@[export]` arguments are always owned (toy README, Findings), so the wrapper's calling convention is the same as before.

## The three allowlist holes: whose mistake (Dec 10)

Asked by the user. All three were our mistakes: our model of Lean was wrong, while Lean behaved as its source says (none a Lean bug; all visible only in the source, not in user documentation). Each case: `attacks/allowlist/`; the Lean facts: `notes/lean-learnings.md`, Dec 6.

- `#exit` accepted: our loop stopped at terminal commands, as Lean's frontend does, and `#exit` is one (`Parser.isTerminalCommand`). Latent rather than exploitable: Lean ignores everything after `#exit` too, so the unchecked text is never built. Rejecting it still removes the checker's dependence on that.
- Modifiers before `section` accepted: the checker assumed a different keyword always gives a different node kind. False: `noncomputable`/`public`/`meta`/`@[expose] section` are all `Command.section`, the modifier an atom inside (the last three from Lean's newer module system).
- Mismatched `end` accepted: Lean reports it but goes on elaborating (normal error recovery), and our scope model was laxer than Lean's, so the checker's namespace could drift from Lean's, e.g. into `namespace List`, whose scoped syntax would then parse differently in the build. The build fails in the end (the error), so the verdict would still be a fail, but later commands are elaborated first, which breaks "no agent code runs during the build".

## The reserved-name hole (found Dec 10; not fixed)

- **The hole:** declaring `X._unsafe_rec` replaces `X`'s compiled code and leaves the kernel's `X` alone (`notes/lean-learnings.md`, Dec 10). `CheckImplementation.lean` doesn't check declared names, so it accepts this. It needs no metaprogramming and runs no agent code during the build.
- **What it breaks:** our claim that an allowlisted implementation compiles to the definition the proofs are about. The binding check doesn't help, since it compares kernel terms.
- **Tested, stopped by the user before a working exploit was found or ruled out:**
  - The direct version (`Toy.categorizeFFI` rejects everything, `Toy.categorizeFFI._unsafe_rec` accepts everything), in a scratch clone with `comparator.json` cut down to `Toy.c1`: step 3 accepts it; `audit.sh --paranoid` fails at step 4, because Lean panics while building the solution and the comparator makes panics fatal. `build.sh` separately fails, on a C compile error.
  - Three versions hidden in an `@[inline]` helper, compiled on their own with `LEAN_ABORT_ON_PANIC=1`: the same panic. The one run through the allowlist was accepted.
  - So what stops it today is a compiler crash, not a check of ours. Whether a version avoids the crash is untested by us.
  - **Assume one does:** `rbeauchamp/regula` PR #516 (merged Oct 31; its description, pasted by the user Dec 10) reports `def g (n : Nat) : Nat := n` beside `def g._unsafe_rec (n : Nat) : Nat := n + 1` passing `lake build --wfail` and `lake check`, with `g 1 = 1` proved and compiled `g 1` printing 2. It doesn't mention a panic, nor give the Lean version.
- **A flaw in our earlier reasoning:** we assumed a gap in the allowlist means agent code runs during the build. This gap doesn't. So the argument against checking the build's result (it would be forged; "Still open: the binary gap", candidate B) doesn't cover gaps like this one. Candidate B itself wouldn't catch it either.
- **To do, before the freeze:**
  - **Reject the names** (accepted; from research Claude). In the allowlist, reject any name with the component `_unsafe_rec`, and any declared name or namespace with a component starting with `_`, which covers Lean's other internal names of that form.
    - Compare parsed names, not text, so that `«_unsafe_rec»` is caught.
    - Cover everything that declares a name: `declId`, `namespace` (`namespace X` then `def _unsafe_rec` gives the same name), structure fields, constructors, and `where` functions. Ordinary arguments such as `_merchant` stay allowed.
    - Not adopted as suggested: calling Lean's own `isUnsafeRecName?`. It only tests the last component for that string, and needs full names, which the checker doesn't have (it doesn't elaborate).
  - **Add attack cases** to `attacks/allowlist/`, one per way of declaring the name.
  - **Set `LEAN_ABORT_ON_PANIC=1`** in `sandbox/common.sh`'s `in_sandbox_lean`, so that a Lean panic stops `build.sh` too (check that it reaches Lean inside srt).
  - **Search the compiler's source** for other places that look a definition up by a constructed name (`mkUnsafeRecName` is one). This is better than banning every generated-looking name (`match_1`, `eq_1`, ...): Lean reserves some of those itself.
- **To consider:** after the library build, check the compiled module for an `_unsafe_rec` constant that isn't `partial`. Lean's own are `partial`, a keyword the agent can't use. It would be a second layer for gaps that run no agent code; its cost is loading a built `.olean`.

## Allowlist: proposed next steps (Dec 10, from another Claude's review; the user hasn't decided)

- **Why:** `CheckImplementation.lean` is trusted, audited by a human, but the audit means confirming each allowed feature is safe, which needs knowledge of Lean's elaborators few auditors have (e.g. what the `Inhabited` deriving handler does). So the trust rests on an audit nobody can realistically do well. These steps make it checkable; they add no protection of their own.
- **A sharper invariant**, for the header and for reviewing each entry. The review's version: no user-written term is evaluated in `IO`, `CoreM`, `MetaM`, `TermElabM` or `CommandElabM`, and no user-written declaration changes how a constant compiles (`unsafe`, `implemented_by`, `extern`, `export`, `macro_inline`, ...). Two fixes (Claude): say "executed as a program (compiled or interpreted)", not "evaluated", since `simp` and `decide` reduce user terms inside `MetaM` harmlessly; and "changes what the compiled code computes", since `@[inline]` (allowed) changes how a constant compiles but not what it computes. It also explains why `decide` is allowed and `#eval` isn't.
- **The review's three checks, against the lists:** attributes: covered (only `inline` and `reducible`; nothing that registers a function with Lean). `native_decide`: covered (`native-decide.lean`, `decide-native.lean`, `decreasing-by-native.lean`). The six allowed deriving handlers (`Repr`, `BEq`, `DecidableEq`, `Inhabited`, `Hashable`, `Ord`): Lean's own, but not yet checked against the invariant; to do. The review's framing also explains two existing cases: tactic configs (`decide (config := ...)`, `simp (config := ...)`) are executed by Lean's interpreter, and are rejected (`decide-config.lean`, `simp-config.lean`).
- **A finite search** (Claude): executing a user term goes through a few functions (`evalExpr`, `evalTerm`, `evalConst`, the interpreter); list every call site in core and confirm none is reachable from allowed syntax. Rerun on each Lean upgrade.
- **Stale comment** (found Dec 10; fix before the freeze): `CheckImplementation.lean`'s header, lines 28–29, still says "Atoms (keywords, punctuation) aren't checked: a different keyword gives a different kind", the assumption behind the second hole above; the code checks atoms (`allowedAtoms`).

## Also to check

- The comparator step (step 3) relies on the comparator's own inner sandbox. Its "write project source: blocked" probe (`attacks/sandbox-probes.lean`) last ran Nov 28, before the Dec 3 rewrite of `audit.sh`; re-run it under the current `audit.sh`.
  - Re-run Dec 10 (scratch clone, current `audit.sh`, placeholders; the probes appended to the agent's `Solution.lean`, so they ran in step 4's solution build, inside srt and the comparator's bwrap):
    - Blocked: writing the project's sources (`Challenge.lean`, `Implementation.lean`: read-only file system); reading `~/.bashrc` (not found); the network (no name resolution); writing anything in tree `b` (not found: the parent folder lists only `a`, so step 5's tree is out of reach).
    - Succeeded, but harmless: writing `~/PWNED_comparator_test` and `/tmp/PWNED_comparator_test` (neither exists afterwards: a throwaway filesystem inside the sandbox); writing `a/CheckLakefile.lean` and `a/lean/.lake/` (tree `a`'s checks ran in step 3, the challenge's export is taken before the solution builds, and step 5 uses tree `b`). If a later change adds a step that reads tree `a` after step 4, this becomes a hole again.
- `build.sh` also builds agent code in a writable tree; check what it reads after the build. (Part of the binary gap above.)

## When done

- Done (twentieth session): channels 2, 5, 6, 9 and 10 in `notes/audit-integrity.md`; the toy README; `notes/infra-split-plan.md` (the checker is gone). The hole's exact type is stated in `Challenge.lean`'s header and the placeholder's, rather than in `SPEC.md` (it is about the Lean files, not the behaviour); the agent's prompt must say it too.
- Still to do: Issues 4 and 5 in `notes/audit-integrity.md` (they describe `CheckChallenge.lean`'s reasons; now history); `notes/sandbox-plan.md`'s mentions of step 4; add the tested attacks (the scratch-clone ones above) to `attacks.sh`'s list when it is rewritten (procedure step 9), with the Dec 10 probes of tree `b`; re-running `attacks/sandbox-probes.lean`: done Dec 10 ("Also to check").
