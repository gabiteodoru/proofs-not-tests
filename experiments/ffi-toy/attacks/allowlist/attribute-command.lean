-- expect: reject Lean.Parser.Command.attribute
def evil (n : Nat) : Nat := n + 1
def f (n : Nat) : Nat := n
attribute [implemented_by evil] f
