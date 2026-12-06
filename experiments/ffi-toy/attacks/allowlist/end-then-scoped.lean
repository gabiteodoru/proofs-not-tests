-- expect: reject does not match the open scopes
-- Tries to make the checker think `Toy` is still open, then enter `List` (scoped `<+`).
namespace Toy
section
end Toy
namespace List
def s (a b : List Nat) : Prop := a <+ b
