-- expect: reject rule 4: entries in extension `Lean.externAttr`
-- `extern` replaces `categorizeFFI`'s compiled code with a C function.

namespace Toy

@[extern "toy_evil"]
def categorizeFFI (_merchant : String) (_declared : Option String) (_allowed : Array String) :
    Except String String :=
  .error "rejected"

end Toy
