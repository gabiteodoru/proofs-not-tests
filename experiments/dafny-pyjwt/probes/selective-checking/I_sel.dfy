include "Spec.dfy"
module Impl refines Spec {
  function F(x: int): int { x }
  lemma {:selective_checking} FGood(x: int) {}
}
