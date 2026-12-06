-- expect: reject Lean.Parser.Term.letPosOpt
def f : Nat := let +nondep x := 1; x
