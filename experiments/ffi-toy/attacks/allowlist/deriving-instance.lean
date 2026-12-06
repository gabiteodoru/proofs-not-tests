-- expect: reject Lean.Parser.Command.deriving
structure P where
  x : Nat
deriving instance BEq for P
