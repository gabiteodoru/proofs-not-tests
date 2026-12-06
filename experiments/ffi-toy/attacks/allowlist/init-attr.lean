-- expect: reject attribute
def i : IO Unit := pure ()
@[init i] def f : Unit := ()
