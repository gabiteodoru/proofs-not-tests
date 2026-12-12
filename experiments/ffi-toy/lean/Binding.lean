import Toy.Spec
import Implementation

/-!
# Human-audited: the binding challenge

`Challenge.lean` leaves the body of `Toy.categorizeFFI` to the solution (a
definition hole), so on its own the comparator accepts any body the solution
supplies, including one that isn't the implementation file's. This challenge
closes that: it imports the agent's implementation, `Implementation.lean`, and
states `Toy.c1` exactly as `Challenge.lean` does. Run with
`lake comparator --config comparator-binding.json`, the comparator then
requires the solution's `Toy.c1` to state the same thing, and every constant
the statement uses, `Toy.categorizeFFI` and everything its body uses included,
to be identical in the solution and here. So the proofs are about the body
compiled into the library Python loads.

Building this file runs no agent code only because `judge.sh` first checks the
implementation file with `../CheckImplementation.lean`. Names are written with
`_root_`, so no declaration in the implementation can shadow them. One theorem
is enough: all four claims are about the same constant.
-/

set_option warn.sorry false in
theorem Toy.c1 : _root_.Toy.Spec.C1 _root_.Toy.categorizeFFI := sorry
