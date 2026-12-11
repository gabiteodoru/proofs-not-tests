"""Call the Dafny-generated ChooseAlgorithm with PyJWT-style inputs.

This is the hand-written boundary: it converts Python values to Dafny values
and back. Build first: dafny build --target:py ChooseAlg.dfy -o build/ChooseAlg
"""

import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "build", "ChooseAlg-py"))

import _dafny  # noqa: E402
import ChooseAlg as D  # noqa: E402


def _s(x: str):
    if type(x) is not str:
        raise TypeError(f"expected str, got {type(x).__name__}")
    return _dafny.SeqWithoutIsStrInference(map(_dafny.CodePoint, x))


def choose_algorithm(post_fix: bool, header: dict, jwk_alg: str | None,
                     algorithms: list[str] | None) -> str:
    """Return the algorithm name to verify with, or raise ValueError(error).

    jwk_alg is key.algorithm_name for a PyJWK, None for a raw key.
    """
    v = D.Version_PostFix() if post_fix else D.Version_PreFix()
    h = D.Option_Some(_s(header["alg"])) if "alg" in header else D.Option_None()
    key = D.Key_Jwk(_s(jwk_alg)) if jwk_alg is not None else D.Key_Raw()
    if algorithms is None:
        algs = D.Option_None()
    else:
        if type(algorithms) is not list:  # a str would be a Sequence[str] too
            raise TypeError("algorithms must be a list")
        algs = D.Option_Some(_dafny.SeqWithoutIsStrInference([_s(a) for a in algorithms]))
    r = D.default__.ChooseAlgorithm(v, h, key, algs)
    if r.is_Ok:
        return r.alg.VerbatimString(False)
    raise ValueError(type(r.err).__name__.removeprefix("Error_"))


if __name__ == "__main__":
    cases = [
        ("advisory PoC", {"alg": "RS512"}, "RS256", ["RS512"]),
        ("honest PyJWK", {"alg": "RS256"}, "RS256", ["RS256"]),
        ("label lies, both allowed", {"alg": "RS512"}, "RS256", ["RS256", "RS512"]),
        ("PyJWK, no list", {"alg": "RS256"}, "RS256", None),
        ("raw key", {"alg": "PS256"}, None, ["PS256", "RS256"]),
        ("raw key, alg not allowed", {"alg": "HS256"}, None, ["RS256"]),
        ("no alg", {}, "RS256", ["RS256"]),
        ("empty alg", {"alg": ""}, None, ["RS256"]),
    ]
    for name, header, jwk_alg, algs in cases:
        out = []
        for post in (False, True):
            try:
                out.append("run " + choose_algorithm(post, header, jwk_alg, algs))
            except ValueError as e:
                out.append("reject " + str(e))
        print(f"{name:28} pre: {out[0]:22} post: {out[1]}")
