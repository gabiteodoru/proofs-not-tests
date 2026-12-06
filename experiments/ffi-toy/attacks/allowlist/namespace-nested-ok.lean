-- expect: accept
-- Inside `namespace Toy`, `namespace List` is `Toy.List`, which activates no core scoped syntax (tested in plain Lean).
namespace Toy
namespace List
def s : Nat := 1
end List
end Toy
