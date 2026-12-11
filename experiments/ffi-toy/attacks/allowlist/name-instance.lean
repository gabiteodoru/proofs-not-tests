-- expect: reject declared name `_x`
-- A named instance declares its name.
instance _x : Inhabited Nat := ⟨0⟩
