-- expect: reject declared name `_unsafe_rec`
-- A `where` function declares `f._unsafe_rec`.
def f (n : Nat) : Nat := n
where
  _unsafe_rec (m : Nat) : Nat := m + 1
