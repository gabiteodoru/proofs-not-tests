-- expect: reject rule 4: entries in extension `Lean.exportAttr`
-- A second `export` of a C symbol, beside the wrapper's.

namespace Toy

@[export toy_evil]
def categorizeFFI (_merchant : String) (_declared : Option String) (_allowed : Array String) :
    Except String String :=
  .error "rejected"

end Toy
