-- expect: reject rule 1: `Toy.loop._unsafe_rec` isn't the compiled form of a definition
-- A `partial` helper: the kernel sees an opaque constant, the compiler the body
-- (in `loop._unsafe_rec`, whose base `loop` is opaque, not a definition).

namespace Toy

partial def loop (n : Nat) : Nat := if n > 100 then n else loop (n + 1)

def categorizeFFI (_merchant : String) (_declared : Option String) (_allowed : Array String) :
    Except String String :=
  .error (toString (loop 0))

end Toy
