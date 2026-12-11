-- expect: reject identifier `Lean.Syntax.node`
-- Tested Dec 11 before the fix: accepted, and Lean ran the forbidden `sorry` tactic built here as data.
def kind : Lean.Name := Lean.Name.mkStr4 "Lean" "Parser" "Tactic" "tacticSorry"
def tac :=
  Lean.Syntax.node Lean.SourceInfo.none kind #[Lean.Syntax.atom Lean.SourceInfo.none "sorry"]
def g (_h : autoParam (1 = 2) tac) : Nat := 0
def k : Nat := g
