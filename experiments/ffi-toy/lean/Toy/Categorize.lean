/-!
# Placeholder for the implementation (the agent replaces this whole file)

The agent's session writes the implementation of `SPEC.md` here, from scratch.
Until then this file declares only what the frozen files refer to, so that they
build and run before the freeze (procedure step 4, handoff section 7b):

- `Toy.categorizeFFI`, with exactly the type of the definition hole in
  `Challenge.lean`, written the same way (argument names may differ).

The body is a placeholder: it rejects every input. The file must pass
`../../CheckImplementation.lean` (no `@[export]`: `Toy/Export.lean` exports the
function; no `import`: the toy allows none).
-/

namespace Toy

def categorizeFFI (_merchant : String) (_declared : Option String) (_allowed : Array String) :
    Except String String :=
  .error "placeholder: not implemented"

end Toy
