-- expect: reject Lean.Parser.Term.set_option
def x : Nat := set_option maxRecDepth 100 in 1
