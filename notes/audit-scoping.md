# Audit scoping: marking code must-read vs may-skip

**Status: discussion notes, Dec 2, 2026 (the user and Claude), for the write-up. Citations are from Claude's memory and not yet checked: the research prompt at the end is for checking them and finding more.**

## The idea

- The project started from "prove, don't test". A second idea came up along the way, and the user thinks the write-up should state it on its own: **when working with an agent, clearly mark which code a human must audit and which code it is safe to skip.**
- It isn't specific to LLMs. A manager or a team code review could always have audited only a subset of the code, *knowing* that the rest can't break the property. That is different from skimming, which everyone does: skimming says "this looks right" and can still hide a bug. Skimming saves time across a codebase, but it is a probabilistic process; a justified split is not.
- In this repo the split already exists, but only as a supporting part of the proof argument:
  - the three words "proven, trusted, out of scope": handoff section 6, "Why proofs rather than tests";
  - the toy's files sorted by those words, and `judge.sh`'s frozen file list: `experiments/ffi-toy/README.md`, "What is proven, trusted, or out of scope";
  - making the reference implementation's audit optional: commit `ee537f5`.
- **The label itself is a claim that can be wrong.** "This file can be skipped" needs an argument, as a TCB does. For the toy, the argument is "Scope of the guarantee" in handoff section 6: only the glue is trusted on the host side, and the glue holds nothing else.
- **Possibly three labels, not two** (to decide): must-read (the spec, the glue, the shim); audit-optional (in the repo and useful, but no claim depends on it: `categorize_ref.py`, `SPEC-NOTES.md`); out of scope (no claim at all: `expenses.py`).

### Names (not decided)

- "Trusted / untrusted" is the classic pair, but in this repo "trusted" already means "relied on without proof", which includes things nobody here audits (Lean's kernel). So it can't mean "must-read".
- Candidates:
  - "load-bearing / non-load-bearing": Claude's pick; vivid, and says why the label holds;
  - "must-read / may-skip": plainest;
  - "in the TCB / outside it": precise, but jargon for Python readers.

## Prior work (from memory, to check)

The idea is old, mostly from security and safety-critical engineering. There are two routes to "safe to skip", plus a third label that needs no route:

- **Route 1, a checker:** untrusted code produces a result, and a small trusted checker accepts or rejects it, so only the checker is audited.
  - The LCF architecture (Milner, 1970s) and the de Bruijn criterion: a large prover behind a small kernel.
  - Certifying algorithms (McConnell, Mehlhorn, Näher, Schweitzer, 2011), proof-carrying code (Necula, 1997), translation validation (Pnueli et al., 1998).
  - This project is route 1: the proof is untrusted, Lean's kernel is the checker.
- **Route 2, isolation:** the unread code isn't checked, it just can't interfere.
  - The trusted computing base: Rushby (1981); the Orange Book (TCSEC, 1983–85), whose reference monitor must be "small enough to be subject to analysis and tests". A TCB is relative to a property.
  - Bernstein, "Some thoughts on security after ten years of qmail" (2007): count lines of trusted code, and minimize them.
  - Safety-critical systems: DO-178C assurance levels with ARINC 653 partitioning (avionics); ISO 26262 "freedom from interference" and ASIL decomposition (cars). Verification effort is concentrated after showing the lower-criticality parts can't reach the higher ones.
  - Object capabilities: Mark Miller, *Robust Composition* (2006). Code that doesn't hold a capability can't misuse it, so review covers only what can reach it.
  - Rust's `unsafe`: audit the `unsafe` blocks; RustBelt (2018) proves safe code can't break their invariants if they are sound. Tools: `cargo-vet`, `cargo-geiger`. Google reported Android's share of memory-safety vulnerabilities falling from roughly 76% to 24% (2019–2024) as new code moved to Rust (figures to check).
- **Out of scope:** no claim, so nothing to skip safely; it just isn't covered.
- **Skimming is documented:** empirical code-review research (Bacchelli and Bird, 2013; McIntosh et al. on review coverage) finds reviewers mostly catch shallow issues, and coverage isn't scrutiny.
- **The same move in recent AI work:** in DeepMind's Signal work, agents flagged about 1% of the codebase for human review (literature check file, line 128). Nobody there seems to treat the split as a topic of its own.

### What may be new in the agent setting (to check, not claimed)

- **The economics flipped.** Code is nearly free and human reading is the bottleneck. So the split becomes a working discipline set up before the agent writes anything, not only a property of an architecture. It also tells the agent where it may move fast.
- **The agent is an untrusted contributor that can quietly move logic across the line.** Freezing the must-read files and keeping the glue holding nothing else are what make the line hold. `notes/audit-integrity.md` makes the same observation about binding the audited spec to the judged one: the parts are mature, their combination for AI agents looks less studied.

## Why security libraries end up without it

The user's question: given how old this theory is, isn't it surprising that so many vulnerabilities (our bug list) come from code built without such processes? Claude's answer: not really, but the reasons matter. Roughly from most to least important:

- **The split needs the property written down.** A TCB is relative to a property X. Most projects never state X, so in effect every line is load-bearing and people fall back on skimming.
  - For security libraries this is a "you had one job" situation (the user's phrase): a JWT library's property is well known, and here it was a MUST in RFC 8725 §3.1 (`notes/cve-2026-48523.md`, "External spec: RFC 8725"). They have the least excuse, which also makes them the best target for this approach.
  - Three qualifications:
    - **Stated isn't enforced.** The property lived in prose, and nothing tied it to the code.
    - **The "one job" is about a dozen** (signature, expiry, audience, parsing, key handling, timing, `alg: none`, ...). Bugs often hit one that isn't the headline.
    - **The job is often shared with the caller** (for example HS256/RS256 key confusion). A library can only state a property about its own API: either design the API so the property doesn't depend on the caller (our spec does this: the allow-list is an argument), or state the property with a condition on the caller.
- **The language decides whether a boundary can be drawn.** In C or C++ any line can corrupt any memory, so the TCB is nearly the whole program. Python is memory-safe, but ambient authority (any module can import or patch anything) still blurs the lines. The Rust figures above suggest the boundary is what matters.
- **The theory came with its own tools, inside its own community.** LCF, TCBs and partitioning were each built into one setting (a prover, an OS kernel, an avionics platform) by the people who also built the enforcement. Nothing equivalent existed for a Python library, and the formal-methods and Python packaging communities barely overlap.
- **The culture rewards something else** (the user singled this paragraph out as a good one): security libraries are judged by expert eyes, test suites and fast CVE response. All three are probabilistic, and all three are visible and rewarded. A boundary that quietly prevents a bug that never happens gets no credit, and no funder pays for "make the next CVE impossible".
- **Boundaries erode with features.** Each new feature can route a trusted decision through code nobody considers trusted. Without a mechanical check, the line lives only in people's heads.
- **The critical code is maintained by a few people.** PyJWT is part of the TCB of every service that uses it, but those services aren't the ones who would do the work.
- **Selection effect.** The bug list comes from projects that didn't use these processes, mostly because almost nobody does. It shows the processes are rare, not that they fail.

### Hindsight bias

- After any bug, the missing safeguard looks like an obvious must-do. The fair test: was the safeguard cheap and obvious *before* the bug? That's why the dates of the prior work matter: LCF (1970s) and TCBs (1980s) predate the bug-introducing commit (May 2024) by decades.
- For this CVE the test passes (next section): the property was a MUST in an RFC, and the safeguard costs a few lines.
- **Proposed check for the write-up** (not done): for each bug in our list, ask (1) could the property it broke be stated in a few lines, and (2) would a must-read/may-skip split have put the buggy code in the must-read part? Yes to both is evidence for the thesis. Bugs in code nobody would have marked load-bearing are the honest counterexamples; they usually come down to a property nobody thought to state, which no process fixes.

## The CVE through this lens: check vs use

Read Dec 2 in `jwt/api_jws.py`, `_verify_signature`, before the fix (`95791b1^`) and at the fix (`95791b1`). The bug itself: `notes/cve-2026-48523.md`.

- **There was a choke point, and every path went through it.** The allow-list check (`alg not in algorithms` → `InvalidAlgorithmError`) runs for every key type. So the bug is *not* "a new path skipped the check" (Claude first guessed that, before reading the code).
- **It checked one value, and the code used another.** The check approves `alg`, the string from the token header. Then:
  - for a plain key, the verifier comes from that same string (`get_algorithm_by_name(alg)`), so check and use agree;
  - for a `PyJWK` key, the verifier is `key.Algorithm`, fixed when the key was built, and the approved `alg` is never used again.
  - The fix's own comment: the check "degenerates into a string compare with no behavioural effect on which algorithm actually verifies the signature."
- **This is the LCF lesson in miniature.** PyJWT's check returned nothing ("this string is fine"), and the code then took the algorithm from elsewhere. In LCF style the checker *returns the thing that is used*: if the allow-list check had returned the algorithm object, and signature checking accepted only that, the `PyJWK` branch couldn't have been written the way it was. Mainstream programming rediscovered this as "parse, don't validate" (Alexis King, 2019) and "make illegal states unrepresentable". Python can't stop code from forging such a value, but convention plus a lint check gets most of the way.
- **The fix is still a validation patch.** It adds a second comparison (`alg != key.algorithm_name`) rather than making the approved value the one used. It looks correct, but the shape that allowed the bug remains, so a future third key source could reopen it. A proof differs: the Lean spec states the property about the algorithm actually used, so a new key source that breaks it fails the proof.
- **For the write-up:** not "they should have used formal methods", but "a 40-year-old idea, in a cheap form, would have stopped this, and what was missing was anything that enforced it". The proof is one way to enforce it, and the agent lowers its cost.

## Prompt for a future research session

To be passed as is to a separate research session. Its output goes in `notes/audit-scoping-literature.md`, and this file then points to it rather than repeating it.

> You are doing a literature review for a write-up about a small project: an AI agent wrote Lean proofs that a fix for a JWT library vulnerability (PyJWT, an algorithm allow-list bypass) is correct, and humans audited only the spec and a small amount of glue code. A second idea came out of it: when working with an agent, mark up front which code a human must audit ("must-read") and which code it is provably safe to skip ("may-skip"), with an argument for why skipping is safe. That differs from skimming, which is probabilistic. We want to know how much of this is already known, studied or theorized, and what, if anything, is new.
>
> Please research these, giving for each: the key sources (authors, year, venue, link), a one or two sentence summary of what they say that bears on the idea, and how directly it applies:
>
> 1. The trusted computing base: its origin (Rushby 1981, the Orange Book/TCSEC, Lampson and others), TCB minimization as a design goal, and whether anyone frames it as a way to scope *code review* rather than as a system property. Include Bernstein's qmail retrospective (2007).
> 2. The LCF architecture and the de Bruijn criterion; certifying algorithms (McConnell, Mehlhorn et al. 2011); proof-carrying code (Necula 1997); translation validation (Pnueli et al. 1998). In particular: any explicit statement that the checker should *return the value that is used* rather than a yes/no about some other value, and links to "parse, don't validate" (Alexis King 2019) or "make illegal states unrepresentable".
> 3. Mixed criticality in safety-critical systems: DO-178C assurance levels and ARINC 653 partitioning; ISO 26262 freedom from interference and ASIL decomposition. How is "this lower-criticality part can't affect that one" argued, and how is verification effort then allocated?
> 4. Object capabilities (Mark Miller, *Robust Composition*, 2006, and later work such as Caja/SES): reviewing only the code that can reach a capability.
> 5. Rust's `unsafe`: auditing only `unsafe` blocks, RustBelt (2018), `cargo-vet`, `cargo-geiger`, `cargo-crev`, and empirical data on vulnerabilities after adopting Rust (for example Google's Android memory-safety figures; please check the exact numbers and source).
> 6. Empirical research on code review: how much reviewers actually catch, review coverage vs defects (for example Bacchelli and Bird 2013, McIntosh et al.), and any work on skimming or partial review. Also risk-based review and mechanisms like CODEOWNERS for security-sensitive paths.
> 7. **Most important:** recent work (2023–2026) on deciding which AI-written code humans must review and which they can skip, ideally with a guarantee rather than a heuristic. Include human oversight of coding agents, verified code generation where only the spec is reviewed ("vericoding", Clover, DeepMind's and Anthropic's verification work), and any framing of human attention as the bottleneck. Is the must-read/may-skip split, *declared before the agent writes code and enforced mechanically*, described anywhere?
> 8. Assurance cases (GSN, claims-arguments-evidence): do they formalize "this component needs no review for this claim"?
> 9. Why high-assurance techniques didn't spread to ordinary open-source security libraries: any studies of cost, incentives, culture, funding (for example OpenSSF, Alpha-Omega), or the gap between formal-methods and practitioner communities.
>
> Also look for existing short terms for the two (or three) categories; our candidates are "load-bearing / non-load-bearing", "must-read / may-skip", "audit-optional", and "in/outside the TCB".
>
> Mark each claim as checked (you read the source) or unchecked. Note anything that contradicts the idea, or shows it was already done in an agent setting. Finish with a short section: "What looks new in the agent setting, and what is clearly not." Write in plain English with nested bullet lists, no tables.
