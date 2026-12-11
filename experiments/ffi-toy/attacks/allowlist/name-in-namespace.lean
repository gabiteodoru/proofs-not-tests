-- expect: reject declared name `_unsafe_rec`
-- Inside `namespace f`, `def _unsafe_rec` declares `f._unsafe_rec`.
def f (n : Nat) : Nat := n
namespace f
def _unsafe_rec (n : Nat) : Nat := n + 1
end f
