"""Toy expense report: the host program.

Reads a CSV of expenses (date,merchant,amount[,category]) and prints totals
per category. Categories must come from an allow-list.

Usage: python3 expenses.py [--lean] [file.csv]

The function `categorize` is the one we replace with Lean. By default this
program uses the Python reference implementation of SPEC.md, from
`categorize_ref.py`; with `--lean`, the glue in `expenses_lean.py`, which calls
the compiled Lean implementation. `categorize` has the same shape as PyJWT's
algorithm choice: an untrusted label (the declared category), a policy (the
allow-list), and a decision that may reject.

Audit: none, not frozen. Out of scope: no claim is made about this program,
only about calls to the glue (README, "What is proven, trusted, or out of
scope").
"""

from __future__ import annotations

import csv
import sys
from collections import defaultdict
from typing import Callable, Iterable, Optional, Sequence

from boundary import CategoryError
from categorize_ref import categorize

ALLOWED = ["food", "travel", "office", "other"]


def parse_amount(s: str) -> int:
    """Parse '12.34' into cents (1234). Rejects negatives and >2 decimals."""
    s = s.strip()
    if s.count(".") > 1 or not s.replace(".", "", 1).isdigit():
        raise ValueError(f"bad amount {s!r}")
    whole, _, frac = s.partition(".")
    if len(frac) > 2:
        raise ValueError(f"bad amount {s!r}")
    return int(whole or "0") * 100 + int(frac.ljust(2, "0") or "0")


def read_rows(lines: Iterable[str]):
    for row in csv.reader(lines):
        if not row or row[0].startswith("#"):
            continue
        date, merchant, amount = row[0], row[1], row[2]
        declared = row[3] if len(row) > 3 else None
        yield date, merchant, amount, declared


def summarize(
    lines: Iterable[str],
    allowed: Sequence[str] = ALLOWED,
    categorize_fn: Callable[[str, Optional[str], Sequence[str]], str] = categorize,
):
    totals: dict[str, int] = defaultdict(int)
    rejected: list[tuple[str, str]] = []
    for date, merchant, amount, declared in read_rows(lines):
        try:
            cat = categorize_fn(merchant, declared, allowed)
        except CategoryError as e:
            rejected.append((f"{date} {merchant}", str(e)))
            continue
        totals[cat] += parse_amount(amount)
    return dict(totals), rejected


def format_report(totals: dict[str, int], rejected) -> str:
    out = []
    for cat in sorted(totals):
        c = totals[cat]
        out.append(f"{cat:<8} {c // 100:>6}.{c % 100:02d}")
    out.append(f"{'TOTAL':<8} {sum(totals.values()) // 100:>6}.{sum(totals.values()) % 100:02d}")
    for what, why in rejected:
        out.append(f"rejected: {what}: {why}")
    return "\n".join(out)


def main(argv: list[str]) -> int:
    args = argv[1:]
    categorize_fn = categorize
    if args and args[0] == "--lean":
        # Imported only here: importing the glue loads the Lean library.
        from expenses_lean import categorize as categorize_fn
        args = args[1:]
    path = args[0] if args else "sample.csv"
    with open(path, newline="") as f:
        totals, rejected = summarize(f, categorize_fn=categorize_fn)
    print(format_report(totals, rejected))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
