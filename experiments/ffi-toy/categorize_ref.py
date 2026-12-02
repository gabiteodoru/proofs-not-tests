"""The reference implementation of `categorize` (SPEC.md), in Python.

Audit: required, frozen. Written before the agent's session, by the user with
Claude (procedure step 6, handoff section 7b). `difftest.py` compares the
agent's Lean implementation with this one.

One function per definition in `lean/Toy/Spec.lean`, in the same order and
with the same names (in snake_case), so the two can be read side by side.
`check_types` is also called by the glue in `expenses_lean.py`, so the Python
type rules are checked by one piece of code (SPEC.md, "Boundary").

Python primitives used, and why each matches the spec's definition here:
- iterating over a `str`, `ord`, `chr`, `s[::-1]`: a `str` is a sequence of
  code points (surrogates included), which is SPEC.md's "string";
- `t in s` for two `str`s: substring test, true for `t == ""`;
- `x in allowed` for a `list` of `str`: true when some element is equal to `x`
  (`==` on `str` is exact; no normalization);
- `s.lstrip(" ")`: removes the longest prefix consisting only of spaces.
These hold for objects of exactly these types; `check_types` rejects
subclasses, which could redefine them.
"""

from __future__ import annotations

from typing import Optional


class CategoryError(ValueError):
    """The kind of every reject except a wrong Python type (SPEC.md, D5)."""


# ## Definitions (SPEC.md, "Definitions")


def is_substring(t: str, s: str) -> bool:
    """Substring: `t` occurs in `s` as a contiguous block."""
    return t in s


def is_printable_ascii_char(c: str) -> bool:
    """Printable ASCII character: code point from 0x20 to 0x7e inclusive."""
    return 0x20 <= ord(c) <= 0x7E


def is_printable_ascii(s: str) -> bool:
    """Printable ASCII string: every character is printable ASCII."""
    return all(is_printable_ascii_char(c) for c in s)


def lower_char(c: str) -> str:
    """One character of Lower: A-Z (0x41-0x5a) to a-z (code point + 0x20)."""
    return chr(ord(c) + 0x20) if 0x41 <= ord(c) <= 0x5A else c


def lower(s: str) -> str:
    """Lower(s): `lower_char` applied to each character."""
    return "".join(lower_char(c) for c in s)


def drop_leading_spaces(s: str) -> str:
    """Drops the longest prefix consisting only of spaces (0x20)."""
    return s.lstrip(" ")


def trim(s: str) -> str:
    """Trim(s): drop the leading spaces, then the trailing ones (by reversing,
    dropping leading spaces, and reversing back)."""
    return drop_leading_spaces(drop_leading_spaces(s)[::-1])[::-1]


def normalize(s: str) -> str:
    """Normalize(s) = Lower(Trim(s))."""
    return lower(trim(s))


def is_canonical(s: str) -> bool:
    """Canonical: Normalize(s) = s. The empty string is canonical (V3 excludes
    it separately)."""
    return normalize(s) == s


MERCHANT_RULES: list[tuple[str, str]] = [
    ("cafe", "food"),
    ("restaurant", "food"),
    ("airline", "travel"),
    ("taxi", "travel"),
    ("hotel", "travel"),
    ("staples", "office"),
]
"""The merchant rules: (keyword, category) pairs, in order."""


def guess(m: str) -> str:
    """Guess(m): the category of the first rule whose keyword is a substring of
    Lower(m), or "other" if there is none."""
    for keyword, category in MERCHANT_RULES:
        if is_substring(keyword, lower(m)):
            return category
    return "other"


# ## Behaviour (SPEC.md, "Behaviour" and "Boundary")


def check_types(merchant: object, declared: object, allowed: object) -> None:
    """Raises TypeError naming the first argument, in the order merchant,
    declared, allowed, that doesn't have its exact Python type (SPEC.md,
    "Error kinds and messages"). Also called by the glue, `expenses_lean.py`."""
    if type(merchant) is not str:
        wrong = "merchant"
    elif not (declared is None or type(declared) is str):
        wrong = "declared"
    elif not (type(allowed) is list and all(type(e) is str for e in allowed)):
        wrong = "allowed"
    else:
        return
    raise TypeError(f"argument '{wrong}' has the wrong type")


def is_valid_merchant(merchant: str) -> bool:
    """V1: `merchant` is a printable ASCII string."""
    return is_printable_ascii(merchant)


def is_valid_declared(declared: Optional[str]) -> bool:
    """V2: `declared` is absent, or a printable ASCII string."""
    return declared is None or is_printable_ascii(declared)


def is_valid_allowed(allowed: list[str]) -> bool:
    """V3: each element of `allowed` is non-empty, printable ASCII and canonical."""
    return all(e != "" and is_printable_ascii(e) and is_canonical(e) for e in allowed)


def chosen_category(merchant: str, declared: Optional[str]) -> str:
    """Normalize(declared), if `declared` is a string and that is non-empty;
    Guess(merchant) otherwise."""
    if declared is not None and normalize(declared) != "":
        return normalize(declared)
    return guess(merchant)


def categorize(merchant: str, declared: Optional[str], allowed: list[str]) -> str:
    """Returns the chosen category (accept), or raises TypeError or
    CategoryError (reject), with the messages in SPEC.md, "Error kinds and
    messages"."""
    check_types(merchant, declared, allowed)
    if not is_valid_merchant(merchant):
        raise CategoryError("argument 'merchant' is invalid")
    if not is_valid_declared(declared):
        raise CategoryError("argument 'declared' is invalid")
    if not is_valid_allowed(allowed):
        raise CategoryError("argument 'allowed' is invalid")
    category = chosen_category(merchant, declared)
    if category not in allowed:
        raise CategoryError(f"category '{category}' is not allowed")
    return category
