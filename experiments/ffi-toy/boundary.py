"""The Python side of the boundary (SPEC.md, "Boundary"): the type check that
the glue and the reference implementation share.

Audit: required, frozen. Part of the trusted glue: `expenses_lean.py` calls
`check_types` before calling the Lean implementation. `categorize_ref.py` calls
it too, so the rule is written once (SPEC-NOTES.md, D5); as a result
`difftest.py` can't catch a mistake here, and reading this file is the check.
"""


def check_types(merchant: object, declared: object, allowed: object) -> None:
    """Raises TypeError naming the first argument, in the order merchant,
    declared, allowed, that doesn't have its exact Python type (SPEC.md,
    "Error kinds and messages")."""
    if type(merchant) is not str:
        wrong = "merchant"
    elif not (declared is None or type(declared) is str):
        wrong = "declared"
    elif not (type(allowed) is list and all(type(e) is str for e in allowed)):
        wrong = "allowed"
    else:
        return
    raise TypeError(f"argument '{wrong}' has the wrong type")
