import Toy.Spec

/-!
# Frozen, reading optional: checks on the spec in `Spec.lean`

Two kinds of check that the spec says what was meant. Reading them is optional:
they can lower the chance of a mistake in `Spec.lean`, but they don't change
what C1–C4 mean.

- Worked examples: each `#guard` runs the spec's definitions on one input when
  this file is built, and fails the build if the result differs. They are
  examples, not proofs. `../Challenge.lean` imports this file, so a failing
  example fails the challenge's build, and with it the audit.
- Non-vacuity statements: each says that one case of a claim can be reached.
  Statements only; they are to be proved in `../Solution.lean`, through
  theorems in `../Challenge.lean`.

Frozen: `audit.sh`'s file check covers this file, since the challenge imports it.
-/

namespace Toy.Spec

/-! ## Worked examples -/

#guard lower "Blue CAFE 9!" = "blue cafe 9!"
#guard lower "É" = "É"                       -- only A–Z change
#guard trim "  food  " = "food"
#guard trim " a b " = "a b"                  -- inner spaces stay
#guard trim "\tfood" = "\tfood"              -- only spaces are trimmed
#guard trim "   " = ""
#guard normalize "  FOOD " = "food"
#guard guess "Blue Cafe" = "food"
#guard guess "Airline Cafe" = "food"         -- rule order decides, not position in the name:
                                             -- cafe (rule 1) beats airline (rule 3)
#guard guess "Bookshop" = "other"
#guard guess "" = "other"
#guard decide (IsSubstring "" "abc")
#guard decide (IsSubstring "abc" "abc")
#guard !decide (IsSubstring "ac" "abc")      -- contiguous only

/-! ## Non-vacuity (SPEC-NOTES.md, "Non-vacuity")

A claim of the form "for every input with property P, …" says nothing if no
input has property P. Each statement below says that some input has the
property that one case of a claim assumes, so that case is not vacuously true.
They are about the spec alone, not about any function. C1 needs none: its only
assumption is about the function's output. -/

/-- C2 is not vacuous: some input is invalid. -/
def C2Reachable : Prop :=
  ∃ merchant declared allowed, ¬ Valid merchant declared allowed

/-- C3's accept case is not vacuous. -/
def C3AcceptReachable : Prop :=
  ∃ merchant d allowed,
    Valid merchant (some d) allowed ∧ normalize d ≠ "" ∧ normalize d ∈ allowed

/-- C3's reject case is not vacuous. -/
def C3RejectReachable : Prop :=
  ∃ merchant d allowed,
    Valid merchant (some d) allowed ∧ normalize d ≠ "" ∧ normalize d ∉ allowed

/-- C4's accept case is not vacuous. -/
def C4AcceptReachable : Prop :=
  ∃ merchant declared allowed,
    Valid merchant declared allowed ∧
    (declared = none ∨ ∃ d, declared = some d ∧ normalize d = "") ∧
    guess merchant ∈ allowed

/-- C4's reject case is not vacuous. -/
def C4RejectReachable : Prop :=
  ∃ merchant declared allowed,
    Valid merchant declared allowed ∧
    (declared = none ∨ ∃ d, declared = some d ∧ normalize d = "") ∧
    guess merchant ∉ allowed

end Toy.Spec
