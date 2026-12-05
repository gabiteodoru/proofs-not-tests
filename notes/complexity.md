# Running time and memory: can Lean bound them, and would it help here?

From a discussion with the user, Dec 5, 2026. Nothing here was tested; claims marked "from memory" or "unverified" are unchecked. Decision: running time and memory stay out of scope for the toy (toy README, "What is proven, trusted, or out of scope") and for PyJWT.

## Terms

- **Complexity bound:** a claim that a function finishes within some number of steps (time) or uses at most some amount of memory (space), as a function of its input size, e.g. "at most 10·n steps for an input of n characters".
- **Cost model:** a definition of what counts as one step. Lean's logic has none built in: to Lean, a function is its input-to-output relation, and "how long it takes" isn't something a claim can mention.
- **Slowdown attack:** an attack on availability, not correctness. The attacker chooses an input that makes the program take too long or use too much memory, so honest requests are refused or delayed. ("Denial of service" is the usual name, for the attack and its effect.)

## What Lean gives, and what it doesn't

- **Termination comes free.** A non-`partial` `def` must be shown to terminate or Lean rejects it. A `partial def`'s body is hidden from proofs, so claims like the toy's C1–C4 should become unprovable for one (believed, untested). If so, the toy's audit already enforces, indirectly, the termination half of `SPEC.md`'s "fate" rule, for the Lean definition.
- **Termination is not a bound.** "Terminates" allows a call that takes a year.
- **Bounds need a cost model written by hand.** The usual way: write the function so that each basic operation adds one tick to a counter, then prove that ticks ≤ a bound. Libraries have pieces for this (from memory: CSLib has a `TimeM` monad; unverified).
- **The bound is about the model, not the machine.** Wall-clock time also depends on Lean's compiler, reference counting, memory allocation and the glue, so "fast in practice" becomes one more trusted bridge, like "the glue passes data unchanged".
- **Memory bounds are harder still**, and constant time (no timing leaks, e.g. for HMAC comparison) is essentially out of reach through Lean's compiler and runtime.
- **Tests are the cheap alternative:** time calls at growing input sizes, or fuzz for slow inputs. That is evidence, not proof, which may be the right trade for a property ranked below correctness (next section).

## Keeping the counter out of the compiled code

- **Two definitions don't work.** Write the plain `f` (compiled, exported) and a counted `fCost`, and prove that they return the same results. Equal results don't mean equal cost: the agent could make `f` exponential and `fCost` linear, every proof passes, and the bound says nothing about `f`.
  - The compiler-substitution attributes have the same gap. `@[csimp]` proves that two definitions are equal in value, not in cost. `@[implemented_by]` proves nothing (it is in the toy's trusted base already).
- **No C-style `#ifdef DEBUG`.** Lean has no preprocessor. A macro reading an option could imitate one, but a flag that removes the counter makes two definitions, and the proof covers only the one with the counter: the case above again. In C too, testing the debug build tells nothing certain about the release build.
- **Dafny and Verus do this safely, with ghost variables:** code checked by the verifier, guaranteed not to affect the real code, and erased by the compiler. Lean has no ghost variables. Its compiler erases proofs and types, not ordinary data like a counter.
- **What works in Lean: define the real function from the counted one.** `fCost x` returns the pair (result, steps), and `f x := (fCost x).1`. Then `f` is `fCost`, so the bound covers the algorithm that runs. What's left:
  - the counter may still run in the compiled code (the compiler may remove the unused count as dead code; unverified); one addition per tick, usually negligible;
  - **tick placement is trusted:** someone decides where the `+1`s go, and an agent could undercount, so the counting rules belong in the frozen, audited files;
  - steps are not seconds (above).

## Fit with this project's problems

- **PyJWT CVE-2026-48523: no.** The decision logic is a few comparisons plus `alg in algorithms`, and the bug is about correctness.
- **CVE-2026-48526 (key parsing): no known complexity angle.**
- **The toy: a small fit.** A bound would strengthen "every call must terminate" into, roughly, "terminates within a constant times (length of merchant + length of `declared` + total length of `allowed`) steps".
  - The relevant point: **the agent writes the implementation, and nothing stops it writing a slow one.** Every proof passes as long as the outputs are right.
  - The parts that scan input are the merchant-keyword search in `guess` (six fixed keywords, each searched for as a substring of `Lower(merchant)`), `Normalize` and the canonical check (one pass each), and the allow-list lookup (`normalize d ∈ allowed`, one string comparison per entry). Done naively, all are linear in their input; a careless implementation could make them quadratic (e.g. rebuilding a list in each step of a loop).
  - Memory: the spec works on `List Char` (`String.toList`). An implementation that does the same uses, from memory, about 24 bytes per character (one list cell each) instead of 1, so a 1 MB merchant becomes tens of MB. Linear, but a large constant; unverified.
  - The merchant comes from a CSV file, which an attacker may write; `allowed` comes from the calling program.
- **Ranking:** section 6 of the handoff ("Critical properties get their own short claim") ranks "a valid request refused or slowed down" below "an attacker gets in". So a complexity bound would be a secondary claim at best.
- **Where it would be the headline: bugs that exist to slow the program down.** Candidates, all from memory and unchecked:
  - **PBES2 iteration count in JWE.** A JWE token encrypted with a password-based algorithm (PBES2) carries `p2c`, the number of PBKDF2 iterations, in its header, which the attacker writes. A library that honours any `p2c` runs billions of iterations for one token. Reported against several JOSE libraries (e.g. panva's `jose` for Node.js, CVE-2022-36083, unverified). This is the best fit: a JWT-family bug, a loop count the attacker controls, and a short claim ("verification takes at most k·(token length) steps, for a fixed k"), which the fix (a cap on `p2c`) meets. PyJWT doesn't do JWE, so it would need another library.
  - **Decompression bombs in JWE** (`zip: DEF`): a small token that inflates to gigabytes (e.g. python-jose, CVE-2024-33664, unverified). A memory bound, so harder.
  - **Regex backtracking (ReDoS):** a backtracking regex engine takes exponential time on some inputs.
- **Recommendation:** out of scope now. If a complexity example is wanted, pick a slowdown-attack bug as a separate target, not an extra claim on the toy or PyJWT. Check the CVE IDs above first.

## A different cost: checking proofs

The time Lean takes to *check* a proof is a separate issue, already hit: `decide` on string literals froze WSL (`notes/lean-learnings.md`, Nov 28). Worth a sentence in the write-up as a practical limit; it says nothing about the implementation's speed.
