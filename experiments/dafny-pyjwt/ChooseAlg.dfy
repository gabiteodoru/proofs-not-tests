// Model of steps 1-4 of PyJWS._verify_signature (jwt/api_jws.py):
// which algorithm runs, or which error is raised.
// Pre-fix: PyJWT 95791b1^ (= 2.12.1 for this function). Fix: 95791b1 (2.13.0).
// The decision logic and the properties are in notes/cve-2026-48523.md.
// Not modelled: the key-length check (step 5) and the crypto (step 6).
// Python does those, with the algorithm this module returns.

module ChooseAlg {

  datatype Option<T> = None | Some(value: T)

  // A PyJWK carries the algorithm bound when it was built (key.algorithm_name).
  // A raw key (PEM, bytes, str, cryptography object) carries none.
  datatype Key = Jwk(algorithmName: string) | Raw

  datatype Error =
    | AlgNotSpecified   // "Algorithm not specified"
    | AlgNotAllowed     // "The specified alg value is not allowed"
    | AlgKeyMismatch    // the fix: "Token algorithm ... does not match the key's algorithm ..."

  // Ok(name): Python runs the algorithm with this name.
  datatype Result = Ok(alg: string) | Err(err: Error)

  datatype Version = PreFix | PostFix

  // Step 1: `if algorithms is None and isinstance(key, PyJWK): algorithms = [key.algorithm_name]`
  function EffectivePolicy(key: Key, algorithms: Option<seq<string>>): Option<seq<string>> {
    if algorithms.None? && key.Jwk? then Some([key.algorithmName]) else algorithms
  }

  // headerAlg is None when the header has no "alg" key.
  function ChooseAlgorithm(v: Version, headerAlg: Option<string>, key: Key,
                           algorithms: Option<seq<string>>): Result
  {
    var algorithms := EffectivePolicy(key, algorithms);
    // Step 2: `alg = header["alg"]`, KeyError -> "Algorithm not specified"
    if headerAlg.None? then Err(AlgNotSpecified)
    else
      var alg := headerAlg.value;
      // Step 3: `if not alg or (algorithms is not None and alg not in algorithms)`
      if alg == "" || (algorithms.Some? && alg !in algorithms.value) then Err(AlgNotAllowed)
      // Step 4, PyJWK branch: `alg_obj = key.Algorithm`
      else if key.Jwk? then
        // The fix: `if alg != key.algorithm_name: raise InvalidAlgorithmError(...)`
        if v == PostFix && alg != key.algorithmName then Err(AlgKeyMismatch)
        else Ok(key.algorithmName)
      // Step 4, raw-key branch: `alg_obj = self.get_algorithm_by_name(alg)`
      // (an unknown name raises "Algorithm not supported" in Python, after this)
      else Ok(alg)
  }

  // decode_complete rejects a raw key with no `algorithms` list before
  // calling _verify_signature; the properties assume that check.
  predicate CallerCheck(key: Key, algorithms: Option<seq<string>>) {
    algorithms.Some? || key.Jwk?
  }

  // S1, policy: the algorithm that runs is in the effective policy.
  lemma PostFixS1(h: Option<string>, key: Key, algs: Option<seq<string>>)
    requires CallerCheck(key, algs)
    ensures var r := ChooseAlgorithm(PostFix, h, key, algs);
            r.Ok? ==> r.alg in EffectivePolicy(key, algs).value
  {}

  // S2, honest header: the algorithm that runs is the one the header names.
  lemma PostFixS2(h: Option<string>, key: Key, algs: Option<seq<string>>)
    ensures var r := ChooseAlgorithm(PostFix, h, key, algs);
            r.Ok? ==> h == Some(r.alg)
  {}

  // S4 at the level of the choice: an honest header naming an allowed
  // algorithm that fits the key is passed on to the crypto.
  lemma PostFixComplete(a: string, key: Key, algs: Option<seq<string>>)
    requires a != ""
    requires CallerCheck(key, algs)
    requires a in EffectivePolicy(key, algs).value
    requires key.Raw? || key.algorithmName == a
    ensures ChooseAlgorithm(PostFix, Some(a), key, algs) == Ok(a)
  {}

  // The bug: the advisory's PoC shape breaks S1 before the fix.
  // Key bound to RS256, header says RS512, policy ["RS512"]: RS256 runs.
  lemma PreFixBreaksS1()
    ensures exists h: Option<string>, key: Key, algs: Option<seq<string>> ::
      CallerCheck(key, algs) &&
      var r := ChooseAlgorithm(PreFix, h, key, algs);
      r.Ok? && r.alg !in EffectivePolicy(key, algs).value
  {
    var key, algs := Jwk("RS256"), Some(["RS512"]);
    assert ChooseAlgorithm(PreFix, Some("RS512"), key, algs) == Ok("RS256");
    assert "RS256" != "RS512";
  }

  // D5: with no list, pre-fix was already safe.
  lemma PreFixS1WithoutList(h: Option<string>, key: Key)
    requires key.Jwk?
    ensures var r := ChooseAlgorithm(PreFix, h, key, None);
            r.Ok? ==> r.alg in EffectivePolicy(key, None).value
  {}

  // The fix changes nothing for raw keys.
  lemma RawKeyUnchanged(h: Option<string>, algs: Option<seq<string>>)
    ensures ChooseAlgorithm(PreFix, h, Raw, algs) == ChooseAlgorithm(PostFix, h, Raw, algs)
  {}
}
