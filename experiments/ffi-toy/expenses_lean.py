"""The glue: `categorize`, backed by the compiled Lean implementation.

Audit: required, frozen. Glue only: `categorize` checks the Python types
(SPEC.md, "Boundary") with `check_types` from `boundary.py`, then passes the
arguments to the Lean function `Toy.categorizeFFI` through the C shim in
`c/toy_shim.c`, and passes its result back. Proven: `Toy.categorizeFFI` meets
`Spec.lean`. Trusted (audited, not proven): this file, `boundary.py` and the
shim. The program that calls this glue (`expenses.py --lean`) is out of scope
(README, "What is proven, trusted, or out of scope").
"""

from __future__ import annotations

import ctypes
from pathlib import Path
from typing import Optional, Sequence

from boundary import CategoryError, check_types

_LIB_PATH = Path(__file__).resolve().parent / "build" / "libtoy.so"
_lib = ctypes.CDLL(str(_LIB_PATH))

_lib.toy_init.restype = ctypes.c_int
_lib.toy_categorize_c.restype = ctypes.c_int
_lib.toy_categorize_c.argtypes = [
    ctypes.c_char_p, ctypes.c_size_t,                    # merchant
    ctypes.c_char_p, ctypes.c_size_t,                    # declared (NULL = None)
    ctypes.POINTER(ctypes.c_char_p),                     # allowed
    ctypes.POINTER(ctypes.c_size_t),                     # allowed lengths
    ctypes.c_size_t,                                     # number allowed
    ctypes.POINTER(ctypes.c_void_p),                     # out
    ctypes.POINTER(ctypes.c_size_t),                     # out length
]
_lib.toy_free.argtypes = [ctypes.c_void_p]
_lib.toy_free.restype = None

if _lib.toy_init() != 0:
    raise RuntimeError("Lean runtime initialization failed")


def _utf8(s: str) -> bytes:
    # A surrogate (0xD800-0xDFFF) can't be encoded as UTF-8, and a Lean String
    # can't contain one. Each is replaced with U+FFFD, which, like a surrogate,
    # is not printable ASCII, so no argument's validity changes and the Lean
    # implementation gives the same outcome (SPEC.md, "Boundary").
    return "".join(
        "�" if 0xD800 <= ord(c) <= 0xDFFF else c for c in s
    ).encode("utf-8")


def categorize(merchant: str, declared: Optional[str], allowed: Sequence[str]) -> str:
    check_types(merchant, declared, allowed)
    m = _utf8(merchant)
    d = None if declared is None else _utf8(declared)
    enc = [_utf8(a) for a in allowed]
    arr = (ctypes.c_char_p * len(enc))(*enc)
    lens = (ctypes.c_size_t * len(enc))(*[len(b) for b in enc])
    out = ctypes.c_void_p()
    out_len = ctypes.c_size_t()
    rc = _lib.toy_categorize_c(
        m, len(m), d, 0 if d is None else len(d),
        arr, lens, len(enc), ctypes.byref(out), ctypes.byref(out_len),
    )
    try:
        text = ctypes.string_at(out.value, out_len.value).decode("utf-8")
    finally:
        _lib.toy_free(out)
    if rc == 0:
        return text
    raise CategoryError(text)
