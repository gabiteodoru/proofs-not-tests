# To do: why the infrastructure's requirements suffice

Status: planned Dec 12, with the user; not started. For its own session. It comes before the rest of the user's audit of `SPEC-infrastructure.md` (procedure step 7, handoff 7b), because it may add or change requirements.

## The problem

- `SPEC-infrastructure.md` argues only one way: each requirement says which guarantee it is "Needed for". Nothing argues the other way, that for each guarantee (G1.1–G1.4, G2, G3) the requirements and the trusted items (T1–T6) are enough. So a missing requirement would go unnoticed.
- "The checks" (K1–K3) is a list, not a category whose completeness can be argued: they are grouped by where they come from (Lean programs we wrote), not by what they do. The channels are closed by many kinds of mechanism: the comparator, the definition hole, the sandbox, F2, the pinned tools, trust. So the question to answer is not "are three checks enough?" but "do the requirements and the trusted items imply the guarantees?"
- The closest thing today, `notes/audit-integrity.md`, "Channels", was brainstormed and says itself it "isn't proven complete".

## Two layers

1. **Our plumbing:** which processes read agent files, where their outputs go, and what guards each one. This is our own code (`judge.sh`, `build.sh`, `run_agent.sh`, `sandbox/common.sh`), small enough to argue completely, relative to the trusted items. Most holes found so far were here or in the layout (the writable tree, the challenge importing the implementation, the judge in the commit it judges, the judge's environment).
2. **The leaf claims about Lean,** mainly: the features on `CheckImplementation.lean`'s lists run no code during the build and don't change the compiled code. Lean's compiler isn't built to resist adversarial input (Lean issue #16435; handoff section 6), and the allowlist has had five holes. This layer is stated as an assumption with its evidence, not argued. Out of scope here.
   - For the write-up (Dec 12, the user agreeing): this is a symptom of a higher-level problem. The thing checked (the kernel's definitions) isn't the thing that runs (compiled code), and the path between them goes through a compiler that also runs user code. The smallest fix is not a new compiler but a trusted path from kernel-checked terms to running code: compile from the checked export, with a small compiler or interpreter that runs no user code (our dropped "Candidate B", recompile the export and compare, was a step that way; a verified compiler in the CakeML style is the strong form; making Lean's own pipeline adversary-safe is the expensive route). A recommendation, not something we'd build.
   - Why the layer-1 argument is still worth writing: it confines the incompleteness to named assumptions, so the write-up can say "everything else follows; the remaining gap is exactly this" instead of "we suspect the compiler".

## The rule for third-party tools (the user, Dec 12)

Don't establish properties of trusted third-party tools by experiment, or by reading their source: they can look safer than they are, and the write-up would then claim more than is true. Each tool property the argument needs goes in one of three classes:

1. **Documented by the provider** (documentation, help text, README): the trusted item states it and cites the document. Only this class supports the write-up's claim.
2. **Not documented, but avoidable:** change the design so the property isn't needed (for example, no step uses the outputs of a sandbox call that ran agent code, so child processes outliving the call don't matter). Proposed to the user as a requirement change; frozen files change only with their go-ahead.
3. **Not documented and not avoidable:** listed openly as an assumption the provider doesn't promise; the write-up names it as a weakness.

Our tests (`sandbox_tests.sh`, `attacks.sh`, the `*_tests.sh`) stay evidence that we looked for failures and found none. They never move a property into class 1.

## Steps

1. **List every process that reads an agent file**, from the four scripts. Expected, about ten:
   - `judge.sh`: K2 and K1 (read the implementation as text); the comparator's build of `Challenge` (no agent file); its build of `Solution` (runs agent code); its export, comparison and kernel check, and the five checkers with `--paranoid`; J5, the same on the binding module.
   - `build.sh`: K2, K1; `lake build` of the implementation; `CheckBuild.lean`; `leanc` and the C compiler; the copy out.
   - `run_agent.sh`: the agent's session; the listing of files it changed.
2. **For each process:** what it reads; what it can affect (its outputs, the files it can write, the processes it can start and whether they outlive it); which later step uses that; and what keeps it from making the verdict or the library wrong, as a requirement (F, S, J, K, R, P) or a trusted item (T), with the item's class. Where the answer is "nothing", a requirement is missing.
3. **For each tool property the argument needs, find the provider's documented claim** (Lean's reference manual and Lake's help for `lake comparator`; srt's README; bubblewrap's documentation) and put it in class 1, 2 or 3. Known questions:
   - can a process started inside an srt call outlive it, and change files a later step uses?
   - what Lake reads besides `lakefile.toml` (the manifest, the toolchain file, environment variables, `.lake` traces)?
   - what the comparator promises: the challenge built and exported before any agent code runs, no `.olean` loaded into its trusted process, a build's child processes killed when it ends.
4. **Propose design changes for class 2** to the user.
5. **Write "Why the requirements suffice" (informative) in `SPEC-infrastructure.md`,** guarantee by guarantee, walking the processes each depends on. Restate T4 and T5 as the documented claims only; list the class 3 assumptions separately; end by naming the assumption not argued (layer 2) and pointing to its evidence (the tests, the five holes, issue #16435). Report any gap found as a proposed requirement or an open item; don't fix it silently.
6. **Check what we already claim:** search the READMEs, the spec and the trusted lists for anything resting on our own tests or on reading a provider's source, and downgrade it. First candidate: `notes/writable-tree.md`, "no background process outlives a call", from the comparator's source (`Check.lean:191`).
7. **Optional, the user to decide:** a generic definition of "check" (a step that reads something and either lets the script go on or stops it, changing nothing), so F2's check, S1's and S4's version checks and the comparator are all checks, with K1–K3 renamed "the Lean checks".

## Expected findings, to confirm or refute

- In `build.sh` almost everything rests on K1 (if no agent code runs, there is nothing to guard against); in `judge.sh`, where the solution's code does run, everything rests on the comparator's isolation (T4). Nothing states these two dependencies in one place today.
