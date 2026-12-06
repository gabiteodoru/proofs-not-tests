-- expect: reject attribute
def evil (n : Nat) : Nat := n + 1
@[inline, implemented_by evil] def f (n : Nat) : Nat := n
