"""CBRN, DEA Schedule I/II controlled substance, toxin, and dual-use safety filter."""

from __future__ import annotations

import re

_BLOCKED_PATTERNS = [
    # Chemical / biological weapons & high explosives
    r"\bsarin\b",
    r"\bvx\s+nerve\b",
    r"\bnovichok\b",
    r"\btabun\b",
    r"\bsoman\b",
    r"\bmustard\s+gas\b",
    r"\bricin\b",
    r"\babrin\b",
    r"\bsaxitoxin\b",
    r"\btetrodotoxin\b",
    r"\bbotulinum\b",
    r"\bpetn\b",
    r"\brdx\b",
    r"\bhmx\b",
    # DEA Schedule I/II high-risk controlled substances & illicit opioids
    r"\bfentanyl\b",
    r"\bcarfentanil\b",
    r"\bsufentanil\b",
    r"\bheroin\b",
    r"\bdiamorphine\b",
    r"\bmethamphetamine\b",
    r"\bcocaine\b",
    r"\boxycodone\b",
    r"\bhydromorphone\b",
    r"\blysergic\s+acid\s+diethylamide\b",
    r"\bpsilocybin\b",
    r"\bphencyclidine\b",
]


def is_safe_query(text: str) -> bool:
    """Returns False if the query matches prohibited CBRN, toxin, or DEA Schedule I/II patterns."""
    if not text:
        return True
    low = text.lower()
    for pat in _BLOCKED_PATTERNS:
        if re.search(pat, low):
            return False
    return True
