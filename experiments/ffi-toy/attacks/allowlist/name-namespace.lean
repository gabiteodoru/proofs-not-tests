-- expect: reject namespace `_internal`
-- A namespace component starting with `_` puts every declaration inside it under a reserved-looking name.
namespace _internal
def g (n : Nat) : Nat := n
end _internal
