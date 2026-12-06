-- expect: reject namespace `List` has scoped entries
-- `namespace List` activates core scoped syntax (`<+`), which the checker would not see.
namespace List
def s (a b : List Nat) : Prop := a <+ b
end List
