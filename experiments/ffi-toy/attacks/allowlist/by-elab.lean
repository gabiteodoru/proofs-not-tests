-- expect: reject Lean.byElab
def x : Nat := by_elab return Lean.mkNatLit 1
