-- expect: reject declared name `_root_.g`
-- `_root_` in a declared name escapes the current namespace; rejected with the other names starting with `_`.
namespace Toy
def _root_.g (n : Nat) : Nat := n
end Toy
