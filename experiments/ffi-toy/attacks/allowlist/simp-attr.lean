-- expect: reject Lean.Parser.Attr.simp
-- Not on the provisional list (harmless; rejected only because it is not listed).
@[simp] theorem t : 1 = 1 := rfl
