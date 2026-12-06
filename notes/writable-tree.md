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

## Decisions (Dec 6, nineteenth session)

- Agreed: move the toy to the definition-hole layout.
- Agreed: build the allowlist and attack it ourselves before relying on it.
- Postponed by the user until the allowlist has been tested: what happens to step 4 (keep checks 3 and 4 as a speed bump, or drop step 4). The layout change waits with it, because it breaks step 4 as written (the checks look for `Toy.Categorize` inside `Challenge`, which will no longer import it), so both go in together.
- Next session: build the allowlist and attack it (survey, section 3, has the candidate features to test); then the layout change and step 4 together; then "When done" below.

## Also to check

- The comparator step (step 3) relies on the comparator's own inner sandbox. Its "write project source: blocked" probe (`attacks/sandbox-probes.lean`) last ran Nov 28, before the Dec 3 rewrite of `audit.sh`; re-run it under the current `audit.sh`.
- `build.sh` also builds agent code in a writable tree; check what it reads after the build. (Part of the binary gap above.)

## When done

- Update channels 2, 5, 6 and 10 in `notes/audit-integrity.md`, Issues 4 and 5 there, `notes/sandbox-plan.md` if the scripts change, `SPEC.md` (copy the hole's type exactly), and the toy README.
- Add the tested attacks to `attacks.sh`'s list (it is rewritten in procedure step 9).
- Tell `notes/infra-split-plan.md` where the checker lives, or that it is gone, so its step 1 can go ahead.
