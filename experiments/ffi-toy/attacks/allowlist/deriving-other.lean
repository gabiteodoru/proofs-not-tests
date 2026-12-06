-- expect: reject deriving `Nonempty`
structure P where
  x : Nat
  deriving Nonempty
