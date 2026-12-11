abstract module Weak {
  function Policy(n: int): int { n + 1 }
  function F(x: int): int
  lemma FGood(x: int) requires x >= 0 ensures true
}
module Impl refines Weak {
  function F(x: int): int { x }
  lemma FGood(x: int) {}
}
