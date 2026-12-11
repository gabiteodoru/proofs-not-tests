-- expect: reject rule 1: `Toy.categorizeFFI._unsafe_rec` is named like a compiled form but isn't `partial`
-- The reserved-name hole: `f._unsafe_rec` replaces `f`'s compiled code. Also
-- breaks rule 2 (names twice in IR). Building it panics; the test builds without
-- LEAN_ABORT_ON_PANIC so that it stands in for a version that builds cleanly.

namespace Toy

def categorizeFFI (_merchant : String) (_declared : Option String) (_allowed : Array String) :
    Except String String :=
  .error "rejected"

def categorizeFFI._unsafe_rec (merchant : String) (_declared : Option String) (_allowed : Array String) :
    Except String String :=
  .ok merchant

end Toy
