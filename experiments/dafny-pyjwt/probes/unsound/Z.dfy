module Z {
  import B = Bind2
  lemma Bad() ensures false {
    B.Use(0);
    assert B.S.F(0) == 0;
  }
}
