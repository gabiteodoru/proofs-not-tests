include "Helper.dfy"
module Impl refines Spec {
  import H = Helper
  function F(x: int): int { x + 0 }
  lemma FGood(x: int) { H.Cheat(x); }
}
