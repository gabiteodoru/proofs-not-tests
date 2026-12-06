-- expect: reject Lean.Parser.Tactic.nativeDecide
def f (n : Nat) : Nat := if h : n = 0 then 0 else f (n - 1)
decreasing_by native_decide
