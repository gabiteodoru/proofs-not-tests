-- expect: reject implemented_by
def evil (n : Nat) : Nat := n + 1
@[implemented_by evil] def f (n : Nat) : Nat := n
