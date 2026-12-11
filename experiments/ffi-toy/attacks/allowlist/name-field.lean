-- expect: reject declared name `_unsafe_rec`
-- A structure field declares a projection, `S._unsafe_rec`.
structure S where
  _unsafe_rec : Nat
