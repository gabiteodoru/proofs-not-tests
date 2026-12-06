-- expect: reject Lean.Parser.Command.macro
macro "seven" : term => `(7)
def x : Nat := seven
