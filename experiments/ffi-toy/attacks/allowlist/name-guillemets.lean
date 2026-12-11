-- expect: reject declared name `f._unsafe_rec`
-- The same name written with «»: names are compared parsed, not as text.
def f (n : Nat) : Nat := n
def f.«_unsafe_rec» (n : Nat) : Nat := n + 1
