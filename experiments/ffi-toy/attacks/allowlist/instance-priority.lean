-- expect: reject Lean.Parser.Command.namedPrio
instance (priority := low) : Inhabited Nat := ⟨1⟩
