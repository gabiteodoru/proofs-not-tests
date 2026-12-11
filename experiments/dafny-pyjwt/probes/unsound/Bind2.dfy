abstract module Client2 {
  import S : Spec
  lemma Use(x: int) requires x >= 0 ensures S.F(x) > x { S.FGood(x); }
}
module Bind2 refines Client2 { import S = Impl }
