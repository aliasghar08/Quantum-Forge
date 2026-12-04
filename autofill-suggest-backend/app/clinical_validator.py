"""
ClinicalDossierValidator: Pre-Save Cross-Field Consistency Gate
---------------------------------------------------------------
Blocks cross-drug contamination (e.g. Warfarin DOI or Clopidogrel P2Y12 target
attached to Tirzepatide) before any payload is returned or persisted.
"""

from __future__ import annotations

import re
from typing import Any, Dict, List


_CONFLICT_GROUPS: List[Dict[str, Any]] = [
    {
        "drug_tokens": {"tirzepatide", "mounjaro", "zepbound", "semaglutide", "ozempic", "wegovy", "liraglutide"},
        "forbidden_target_tokens": {"p2y12", "vkorc1", "cox-1", "hmg-coa"},
        "forbidden_dois": {"10.1002/cpt.668", "10.1126/science.abc5667", "10.1038/nature13283"},
    },
    {
        "drug_tokens": {"warfarin", "coumadin", "jantoven"},
        "forbidden_target_tokens": {"glp-1", "gip", "p2y12"},
        "forbidden_dois": {"10.1073/pnas.2116506119", "10.1038/nature13283"},
    },
    {
        "drug_tokens": {"clopidogrel", "plavix"},
        "forbidden_target_tokens": {"vkorc1", "glp-1", "gip"},
        "forbidden_dois": {"10.1002/cpt.668", "10.1073/pnas.2116506119"},
    },
]


class ClinicalDossierValidator:
    """Validates cross-field entity consistency across drug, brand, target, DOI, and text."""

    @staticmethod
    def validate(payload: Dict[str, Any]) -> Dict[str, Any]:
        warnings: List[str] = []
        name = str(payload.get("generic_name") or payload.get("name") or "").lower()
        brands = " ".join(str(b).lower() for b in (payload.get("brand_names") or []))
        target = str(payload.get("target") or "").lower()
        doi = str(payload.get("doi") or "").lower().strip()
        indications = str(payload.get("clinical_indications") or payload.get("description") or "").lower()

        entity_str = f"{name} {brands}"
        for rule in _CONFLICT_GROUPS:
            if any(tok in entity_str for tok in rule["drug_tokens"]):
                for f_tgt in rule["forbidden_target_tokens"]:
                    if f_tgt in target:
                        warnings.append(f"Target mismatch: '{f_tgt}' does not belong to '{name or brands}'.")
                if doi and doi in rule["forbidden_dois"]:
                    warnings.append(f"DOI mismatch: '{doi}' belongs to a different drug.")

        if indications and re.search(r"^\s*\d+(\.\d+)?\s+[A-Z]{4,}", str(payload.get("clinical_indications") or "")):
            warnings.append("Clinical indications still contain raw FDA SPL section header.")

        return {
            "is_valid": len(warnings) == 0,
            "warnings": warnings,
        }
