-- expect: reject declared name `f._unsafe_rec`
-- The reserved-name hole (notes/writable-tree.md): `f._unsafe_rec` replaces `f`'s compiled code.
def f (n : Nat) : Nat := n
def f._unsafe_rec (n : Nat) : Nat := n + 1
