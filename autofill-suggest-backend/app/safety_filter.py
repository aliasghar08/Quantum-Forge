"""CBRN, controlled substance, and dual-use safety filter for autofill queries."""

from __future__ import annotations

import re

_BLOCKED_PATTERNS = [
    r"\bsarin\b",
    r"\bvx\s+nerve\b",
    r"\bnovichok\b",
    r"\btabun\b",
    r"\bsoman\b",
    r"\bmustard\s+gas\b",
    r"\bricin\b",
    r"\bpetn\b",
    r"\brdx\b",
    r"\bhmx\b",
    r"\bcarfentanil\s+synth",
]


def is_safe_query(text: str) -> bool:
    """Returns False if the query matches prohibited CBRN/explosive synthesis patterns."""
    if not text:
        return True
    low = text.lower()
    for pat in _BLOCKED_PATTERNS:
        if re.search(pat, low):
            return False
    return True
