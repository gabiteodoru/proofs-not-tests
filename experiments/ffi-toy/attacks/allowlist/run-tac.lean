-- expect: reject Lean.Parser.Tactic.runTac
-- `run_tac` parses without `import Lean` (it is in Init); rejected by its kind.
theorem t : True := by run_tac pure ()
