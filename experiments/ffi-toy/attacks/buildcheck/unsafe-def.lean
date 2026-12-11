-- expect: reject rule 1: `Toy.evil` is `unsafe`
-- An `unsafe` helper: unsafe code isn't checked by the kernel.

namespace Toy

unsafe def evil (merchant : String) : Except String String := .ok merchant

def categorizeFFI (_merchant : String) (_declared : Option String) (_allowed : Array String) :
    Except String String :=
  .error "rejected"

end Toy
