-- expect: reject Lean.Parser.Tactic.nativeDecide
theorem t : 2 + 2 = 4 := by native_decide
