-- expect: reject identifier `Lean.Syntax`
-- Tested Dec 11 before the fix: accepted, and building it printed the message (agent code run during the build).
def foo : Lean.Syntax := dbgTrace "AGENT CODE RAN AT BUILD TIME" fun _ => Lean.Syntax.missing
def g (x : autoParam Nat foo) : Nat := x
def h : Nat := g
