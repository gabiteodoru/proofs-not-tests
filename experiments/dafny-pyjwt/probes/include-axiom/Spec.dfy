abstract module Spec {
  function Policy(n: int): int { n + 1 }          // a spec definition, with body
  function F(x: int): int                          // the hole
  lemma FGood(x: int)
    requires x >= 0
    ensures F(x) > x
}
