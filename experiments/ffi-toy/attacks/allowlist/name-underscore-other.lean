-- expect: reject declared name `f._helper`
-- Any component starting with `_`, not only `_unsafe_rec`: Lean reserves names of that form.
def f (n : Nat) : Nat := n
def f._helper (n : Nat) : Nat := n
