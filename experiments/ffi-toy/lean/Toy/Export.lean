import Toy.Categorize

/-!
# Human-audited: the export wrapper

Gives the C symbol `toy_categorize`, which `../../c/toy_shim.c` calls, to a
wrapper around `Toy.categorizeFFI`, the function the proofs are about. It lives
here, frozen, rather than as an attribute in the agent's implementation file,
so that Lean resolves the name (`_root_`: no declaration in the implementation
can shadow it), the C calling convention the shim relies on is fixed here, and
`../../CheckImplementation.lean` can ban `@[export]` outright.
-/

@[export toy_categorize]
def Toy.categorizeExport (merchant : String) (declared : Option String) (allowed : Array String) :
    Except String String :=
  _root_.Toy.categorizeFFI merchant declared allowed
