-- expect: reject identifier `Lean.Syntax`
-- `Syntax` values are what Lean evaluates for `autoParam`; an implementation has no use for them.
def foo : Lean.Syntax := .missing
