-- expect: reject Lean.Parser.Tactic.configItem
theorem t : 2 + 2 = 4 := by decide (config := { kernel := true })
