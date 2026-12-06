-- expect: reject Lean.Parser.Command.elab
elab "seven" : term => return Lean.mkNatLit 7
