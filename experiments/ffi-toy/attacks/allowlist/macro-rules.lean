-- expect: reject Lean.Parser.Command.macro_rules
-- Changes what existing syntax means (channel 2).
macro_rules | `($a + $b) => `($a * $b)
