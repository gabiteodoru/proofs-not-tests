-- expect: reject `section` with modifiers
-- A modifier before `section` is an atom inside an allowed kind (found Dec 6). Rejected by the `section` check; the atom list rejects it too.
noncomputable section
def f : Nat := 1
end
