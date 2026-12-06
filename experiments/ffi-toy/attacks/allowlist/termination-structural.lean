-- expect: reject keyword or symbol `structural`
-- Harmless, but an atom not on the list.
def f : Nat → Nat
  | 0 => 0
  | n + 1 => f n
termination_by structural n => n
