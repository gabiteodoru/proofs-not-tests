# The judged tree is writable by agent code (found Dec 6, 2026)

Handover for a session of its own. Found and tested in the eighteenth session, while planning `notes/infra-split-plan.md`; that plan's step 1 waits for this fix, because the fix decides where `CheckChallenge.lean` and its settings file live. The channel list in `notes/audit-integrity.md` (channels 5 and 6) records the status; this note holds the details and the work.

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

## A first sketch (not agreed)

- Split step 4 into two sandbox calls: build `Challenge` in tree b (writable, as now); then run the checker and its settings from a copy outside tree b (the audited folder itself), with tree b read-only. Closes attack 1.
- Attack 2 stays open: the checker would still read a `Challenge.olean` built while agent code ran. Ideas not yet explored. Making attack 2 concrete is the natural first test.
- Whether `denyWrite` on the frozen files inside the tree helps: it protects sources, but `.lake/` must stay writable, so it doesn't touch attack 2.

## Also to check

- The comparator step (step 3) relies on the comparator's own inner sandbox. Its "write project source: blocked" probe (`attacks/sandbox-probes.lean`) last ran Nov 28, before the Dec 3 rewrite of `audit.sh`; re-run it under the current `audit.sh`.
- `build.sh` also builds agent code in a writable tree; check what it reads after the build.

## When done

- Update channels 5 and 6 in `notes/audit-integrity.md`, `notes/sandbox-plan.md` if the scripts change, and the toy README.
- Add the tested attacks to `attacks.sh`'s list (it is rewritten in procedure step 9).
- Tell `notes/infra-split-plan.md` where the checker and its settings live, so its step 1 can go ahead.
