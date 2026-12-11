-- expect: accept
-- Names starting with `_` that declare nothing stay allowed: arguments, local `let`s, `_` in patterns.
def k (_m : Nat) : Nat :=
  let _y := 1
  _y
def z : Nat → Nat
  | 0 => 0
  | _ => 1
