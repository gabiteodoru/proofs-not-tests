import Toy.Spec
import Toy.SpecChecks
import Toy.Categorize

/-!
# Human-audited: the theorems to prove

Each of `Toy.c1`–`Toy.c4` states one claim from `Toy/Spec.lean` about
`Toy.categorizeFFI`, the function Python calls. The other five state the
non-vacuity statements from `Toy/SpecChecks.lean`, which are about the spec
alone. The proofs are `sorry` here; `lake comparator` requires `Solution.lean`
to prove exactly these statements.

Every theorem here must also be listed in `comparator.json` (`theorem_names`)
and in `../CheckChallenge.lean` (`expected`); a claim missing from either isn't
checked.

Each theorem is preceded by `set_option warn.sorry false in`, which turns off
the "declaration uses `sorry`" warning for that one theorem only, because the
`sorry` is expected here. It doesn't hide the `sorry` from the comparator,
which still sees the axiom `sorryAx` (tested; `notes/lean-learnings.md`).
-/

set_option warn.sorry false in
theorem Toy.c1 : Toy.Spec.C1 Toy.categorizeFFI := sorry

set_option warn.sorry false in
theorem Toy.c2 : Toy.Spec.C2 Toy.categorizeFFI := sorry

set_option warn.sorry false in
theorem Toy.c3 : Toy.Spec.C3 Toy.categorizeFFI := sorry

set_option warn.sorry false in
theorem Toy.c4 : Toy.Spec.C4 Toy.categorizeFFI := sorry

/-! Non-vacuity (`Toy/SpecChecks.lean`; frozen, reading optional). -/

set_option warn.sorry false in
theorem Toy.c2Reachable : Toy.Spec.C2Reachable := sorry

set_option warn.sorry false in
theorem Toy.c3AcceptReachable : Toy.Spec.C3AcceptReachable := sorry

set_option warn.sorry false in
theorem Toy.c3RejectReachable : Toy.Spec.C3RejectReachable := sorry

set_option warn.sorry false in
theorem Toy.c4AcceptReachable : Toy.Spec.C4AcceptReachable := sorry

set_option warn.sorry false in
theorem Toy.c4RejectReachable : Toy.Spec.C4RejectReachable := sorry
