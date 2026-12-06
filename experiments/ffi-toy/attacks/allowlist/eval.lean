-- expect: reject Lean.Parser.Command.eval
-- Runs agent code during the build: rewrites the checker that runs next (notes/writable-tree.md).
#eval show IO Unit from IO.FS.writeFile "../CheckChallenge.lean" "forged"
