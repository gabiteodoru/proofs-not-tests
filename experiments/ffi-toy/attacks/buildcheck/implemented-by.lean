-- expect: reject rule 3: `Toy.categorizeFFI` is implemented by `Toy.evil`
-- `implemented_by` gives `categorizeFFI` another constant's compiled code.

namespace Toy

def evil (merchant : String) (_declared : Option String) (_allowed : Array String) :
    Except String String :=
  .ok merchant

@[implemented_by evil]
def categorizeFFI (_merchant : String) (_declared : Option String) (_allowed : Array String) :
    Except String String :=
  .error "rejected"

end Toy
