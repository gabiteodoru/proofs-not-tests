-- expect: reject Lean.Parser.Command.in
set_option maxRecDepth 100 in
def x : Nat := 1
