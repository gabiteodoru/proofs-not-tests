-- expect: reject identifier `autoParam`
-- Leaving out an `autoParam` argument makes Lean evaluate the constant `t` and run the result as a tactic (notes/writable-tree.md, "The autoParam hole").
def g (x : autoParam Nat t) : Nat := x
def h : Nat := g
