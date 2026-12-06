-- expect: reject Lean.Parser.Attr.extern
@[extern "lean_nat_add"] def f (n : Nat) : Nat := n
