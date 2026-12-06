-- expect: reject Lean.Parser.Command.partial
-- Compiled code uses the body; the kernel sees an opaque constant.
partial def loop (n : Nat) : Nat := loop n
