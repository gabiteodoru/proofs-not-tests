-- expect: reject Lean.Parser.Term.dbgTrace
def f (n : Nat) : Nat := dbg_trace "x"; n
