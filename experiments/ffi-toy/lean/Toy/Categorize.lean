/-!
# Placeholder for the implementation (the agent replaces this whole file)

The agent's session writes the implementation of `SPEC.md` here, from scratch.
Until then this file declares only what the frozen files refer to, so that they
build and run before the freeze (procedure step 4, handoff section 7b):

- `Toy.categorizeFFI`, with the type the claims in `Challenge.lean` require
  (`Toy.Spec.CategorizeShape`);
- its export name `toy_categorize`, which `c/toy_shim.c` calls and
  `CheckChallenge.lean` checks.

The body is a placeholder: it rejects every input.
-/

namespace Toy

@[export toy_categorize]
def categorizeFFI (_merchant : String) (_declared : Option String) (_allowed : Array String) :
    Except String String :=
  .error "placeholder: not implemented"

end Toy
