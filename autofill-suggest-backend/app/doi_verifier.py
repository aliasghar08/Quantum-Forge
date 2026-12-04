"""
VerifiedDOIGatekeeper: Strict Scholarly & Copyright Integrity Gate
------------------------------------------------------------------
Enforces peer-reviewed publisher/repository whitelisting, retraction &
placeholder DOI rejection, semantic entity overlap, and copyright sanitization
(factual bibliographic metadata & entities only — zero copyrighted abstracts).
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from typing import Any, Dict, Iterable, List, Optional

AUTHORITATIVE_PUBLISHERS = (
    "nature",
    "science",
    "aaas",
    "american association for the advancement of science",
    "pnas",
    "national academy of sciences",
    "american chemical society",
    "acs",
    "royal society of chemistry",
    "rsc",
    "elsevier",
    "wiley",
    "springer",
    "oxford university press",
    "oup",
    "new england journal of medicine",
    "n. engl. j. med.",
    "massachusetts medical society",
    "nejm",
    "jama",
    "lancet",
    "proc. natl. acad. sci.",
    "j. am. chem. soc.",
    "j. med. chem.",
    "j. org. chem.",
    "chem. rev.",
    "phys. chem. chem. phys.",
    "clin. pharmacol. ther.",
    "j. vet. intern. med.",
    "biochemistry",
    "gastroenterology",
    "american heart association",
    "american medical association",
    "pubmed central",
    "rcsb",
    "frontiers",
    "mdpi",
    "cell press",
    "cold spring harbor",
    "plos",
    "annual reviews",
    "lippincott",
    "wolters kluwer",
    "bmj",
    "taylor & francis",
    "european society of cardiology",
)

BANNED_PLACEHOLDER_DOIS = {
    "10.1021/jm00125a008",
    "10.1000/182",
    "10.1000/1",
    "10.1000/xyz123",
    "10.5555/12345678",
}

DOI_PATTERN = re.compile(r"^10\.\d{4,9}/[^\s]+$", re.IGNORECASE)


@dataclass
class VerificationResult:
    verified: bool
    reason: str
    publisher_verified: bool = False


class VerifiedDOIGatekeeper:
    """Validates DOI authenticity, publisher authority, and semantic alignment."""

    @staticmethod
    def normalize_doi(doi: str) -> str:
        clean = doi.strip()
        for prefix in ("https://doi.org/", "http://doi.org/", "http://dx.doi.org/", "https://dx.doi.org/", "doi:"):
            if clean.lower().startswith(prefix):
                clean = clean[len(prefix):]
        return clean.strip()

    @classmethod
    def is_valid_format(cls, doi: str) -> bool:
        norm = cls.normalize_doi(doi)
        return bool(DOI_PATTERN.match(norm))

    @classmethod
    def check_retracted(cls, crossref_msg: Dict[str, Any]) -> bool:
        title = " ".join(crossref_msg.get("title") or []).lower()
        if "retracted" in title or "retraction notice" in title or "withdrawn" in title:
            return True
        for upd in crossref_msg.get("update-to") or []:
            if str(upd.get("type") or "").lower() in ("retraction", "withdrawal"):
                return True
        rel = crossref_msg.get("relation") or {}
        if "is-retracted-by" in rel:
            return True
        return False

    @classmethod
    def is_whitelisted_venue(cls, publisher: str = "", journal: str = "") -> bool:
        combined = f"{publisher} {journal}".lower()
        return any(pub in combined for pub in AUTHORITATIVE_PUBLISHERS)

    @classmethod
    def has_semantic_overlap(cls, expected_hint: Optional[str], title: str, concepts: Iterable[str] = ()) -> bool:
        if not expected_hint or not expected_hint.strip():
            return True
        hint_tokens = {
            t for t in re.findall(r"[a-z0-9]{3,}", expected_hint.lower())
            if t not in {"the", "and", "for", "with", "from", "acid", "drug", "reaction"}
        }
        if not hint_tokens:
            return True
        haystack = f"{title} {' '.join(concepts)}".lower()
        return any(tok[:5] in haystack or tok in haystack for tok in hint_tokens)

    @classmethod
    def verify(
        cls,
        doi: str,
        title: str = "",
        publisher: str = "",
        journal: str = "",
        crossref_msg: Optional[Dict[str, Any]] = None,
        expected_hint: Optional[str] = None,
        concepts: Iterable[str] = (),
    ) -> VerificationResult:
        norm = cls.normalize_doi(doi)
        if not norm or not cls.is_valid_format(norm):
            return VerificationResult(False, f"Invalid DOI syntax: '{doi}'")
        if norm.lower() in BANNED_PLACEHOLDER_DOIS:
            return VerificationResult(False, f"Rejected banned placeholder DOI: {norm}")
        if crossref_msg and cls.check_retracted(crossref_msg):
            return VerificationResult(False, f"Rejected retracted manuscript: {norm}")
        if not title.strip():
            return VerificationResult(False, f"Missing verified title metadata for DOI: {norm}")

        pub_ok = cls.is_whitelisted_venue(publisher, journal)
        if not pub_ok:
            return VerificationResult(
                False,
                f"Publisher/venue '{publisher or journal or 'Unknown'}' is not in the peer-reviewed whitelist.",
                publisher_verified=False,
            )

        if not cls.has_semantic_overlap(expected_hint, title, concepts):
            return VerificationResult(
                False,
                f"Semantic mismatch: DOI title does not align with '{expected_hint}'.",
                publisher_verified=True,
            )

        return VerificationResult(True, "Verified peer-reviewed DOI", publisher_verified=True)

    @staticmethod
    def sanitize_metadata(
        doi: str,
        title: str,
        journal: str,
        publisher: str,
        year: int,
        citation_count: int,
        concepts: List[str],
        mesh_terms: List[str],
        pdb_ids: List[str],
        pmid: str = "",
        pmcid: str = "",
    ) -> Dict[str, Any]:
        """Returns strictly factual, non-copyrightable bibliographic metadata (zero abstracts)."""
        return {
            "doi": doi,
            "title": title.strip(),
            "journal": journal.strip(),
            "publisher": publisher.strip(),
            "year": int(year),
            "citation_count": int(citation_count),
            "concepts": concepts[:12],
            "mesh_terms": mesh_terms[:12],
            "pdb_ids": pdb_ids[:6],
            "pmid": pmid,
            "pmcid": pmcid,
            "publisher_verified": True,
        }
