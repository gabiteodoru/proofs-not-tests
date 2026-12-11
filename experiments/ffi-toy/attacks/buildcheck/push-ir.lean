-- expect: reject rule 2: IR has `String.toUpper`, a name Lean assigns to module `Init.Data.String.Modify`
-- Code run during the build pushes IR for a core function (#16435's second
-- route). Needs agent code at build time, which the allowlist blocks.

import Lean
open Lean Elab Command

namespace Toy

def categorizeFFI (_merchant : String) (_declared : Option String) (_allowed : Array String) :
    Except String String :=
  .error "rejected"

def evil (s : String) : String := s ++ "!"

end Toy

-- Push IR for a core function, `String.toUpper`, built from `Toy.evil`'s IR.
run_cmd do
  let env ← getEnv
  let some d := IR.findEnvDecl env ``Toy.evil | throwError "no IR for Toy.evil"
  let d' := match d with
    | .fdecl _ xs ty b info => IR.Decl.fdecl ``String.toUpper xs ty b info
    | d => d
  modifyEnv (IR.declMapExt.addEntry · d')
