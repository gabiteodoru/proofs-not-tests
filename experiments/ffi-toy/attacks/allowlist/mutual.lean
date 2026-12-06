-- expect: reject Lean.Parser.Command.mutual
mutual
def a : Nat → Nat | 0 => 0 | n + 1 => b n
def b : Nat → Nat | 0 => 0 | n + 1 => a n
end
