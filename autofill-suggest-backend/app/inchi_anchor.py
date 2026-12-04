"""
Phase 1: Canonical Structure Anchor (Standard InChIKey + EMBL-EBI UniChem 2.0)
------------------------------------------------------------------------------
Sanitizes noisy drug/dosage/salt inputs, computes stereochemistry-preserving
27-char full_inchikey and 14-char salt/tautomer-invariant connectivity_inchikey,
and queries EMBL-EBI UniChem 2.0 to lock ChEMBL, DrugBank, PDBe, ChEBI, and
PubChem IDs.
"""

from __future__ import annotations

import re
from dataclasses import dataclass, field
from typing import Any, Dict, List, Optional

import httpx
from rdkit import Chem
from rdkit.Chem.MolStandardize import rdMolStandardize

UNICHEM_COMPOUNDS_URL = "https://www.ebi.ac.uk/unichem/api/v1/compounds"

# UniChem source IDs
UNICHEM_SOURCES = {
    1: "chembl",
    2: "drugbank",
    3: "pdb",
    7: "chebi",
    22: "pubchem",
}

# Common noisy dosage/formulation/salt suffixes to strip from user text
_DOSAGE_NOISE_RE = re.compile(
    r"\b(\d+(\.\d+)?\s*(mg|mcg|ug|g|ml|iu|%|units?)|"
    r"tab(let)?s?|cap(sule)?s?|inj(ection)?|sol(ution)?|susp(ension)?|"
    r"er|xr|sr|cr|xl|oral|iv|im|sc)\b",
    re.IGNORECASE,
)

_SALT_SUFFIX_RE = re.compile(
    r"\b(hydrochloride|hcl|citrate|sodium|potassium|calcium|magnesium|"
    r"mesylate|maleate|tartrate|fumarate|succinate|besylate|tosylate|"
    r"sulfate|phosphate|acetate|bromide|chloride|nitrate|hemifumarate)\b",
    re.IGNORECASE,
)

_TYPO_MAP = {
    "acetaminphen": "acetaminophen",
    "acetominophen": "acetaminophen",
    "paracetmol": "paracetamol",
    "atorvastin": "atorvastatin",
    "omeprazol": "omeprazole",
    "semaglutid": "semaglutide",
    "tirzepatid": "tirzepatide",
    "sildenfil": "sildenafil",
    "clopidogrel bisulfate": "clopidogrel",
    "diltiazem hcl": "diltiazem",
}


@dataclass
class AnchorResult:
    raw_input: str
    sanitized_name: str
    stripped_salt: Optional[str] = None
    canonical_smiles: str = ""
    full_inchikey: str = ""
    connectivity_inchikey: str = ""
    is_organometallic: bool = False
    unichem_ids: Dict[str, List[str]] = field(default_factory=dict)


class CanonicalStructureAnchor:
    """Normalizes noisy inputs, computes Standard InChIKeys, and locks UniChem 2.0 IDs."""

    @staticmethod
    def sanitize_input(text: str) -> Dict[str, Optional[str]]:
        if not text:
            return {"sanitized_name": "", "stripped_salt": None}

        cleaned = " ".join(text.strip().split())
        low = cleaned.lower()
        for typo, fix in _TYPO_MAP.items():
            low = re.sub(rf"\b{re.escape(typo)}\b", fix, low)

        salt_match = _SALT_SUFFIX_RE.search(low)
        stripped_salt = salt_match.group(1).lower() if salt_match else None

        no_dosage = _DOSAGE_NOISE_RE.sub(" ", low)
        no_salt = _SALT_SUFFIX_RE.sub(" ", no_dosage)
        # Preserve hyphenated reaction names (e.g., Suzuki-Miyaura, Diels-Alder)
        normalized = " ".join(no_salt.split()).strip(" ,;-")
        if not normalized:
            normalized = cleaned.lower()

        # Title-case words while preserving hyphenation
        parts = []
        for tok in normalized.split():
            if "-" in tok:
                parts.append("-".join(sub.capitalize() for sub in tok.split("-")))
            else:
                parts.append(tok.capitalize())
        return {
            "sanitized_name": " ".join(parts),
            "stripped_salt": stripped_salt,
        }

    @staticmethod
    def _safe_parse_mol(smiles: str) -> tuple[Optional[Chem.Mol], bool]:
        if not smiles or not smiles.strip():
            return None, False
        s = smiles.strip()
        is_metal = any(m in s for m in ("[Pt", "[Pd", "[Ru", "[Rh", "[Ir", "[Fe", "[Cu", "[Au"))
        mol = Chem.MolFromSmiles(s)
        if mol is not None:
            return mol, is_metal
        # Safe fallback for coordination/organometallic complexes (e.g. Cisplatin)
        try:
            mol_unsan = Chem.MolFromSmiles(s, sanitize=False)
            if mol_unsan is not None:
                mol_unsan.UpdatePropertyCache(strict=False)
                return mol_unsan, True
        except Exception:
            pass
        return None, is_metal

    @classmethod
    def compute_inchikeys(cls, smiles: str) -> Dict[str, Any]:
        mol, is_metal = cls._safe_parse_mol(smiles)
        if mol is None:
            return {
                "canonical_smiles": "",
                "full_inchikey": "",
                "connectivity_inchikey": "",
                "is_organometallic": is_metal,
            }
        try:
            if not is_metal:
                lfc = rdMolStandardize.LargestFragmentChooser()
                parent = lfc.choose(mol)
                uncharger = rdMolStandardize.Uncharger()
                parent = uncharger.uncharge(parent)
                # Preserve stereochemistry in full_inchikey (do not strip @/@@ or /\\)
                canon_smiles = Chem.MolToSmiles(parent, isomericSmiles=True)
                full_ik = Chem.MolToInchiKey(parent) or ""
            else:
                canon_smiles = Chem.MolToSmiles(mol, isomericSmiles=True)
                try:
                    full_ik = Chem.MolToInchiKey(mol) or ""
                except Exception:
                    full_ik = ""
            conn_ik = full_ik[:14] if len(full_ik) >= 14 else ""
            return {
                "canonical_smiles": canon_smiles,
                "full_inchikey": full_ik,
                "connectivity_inchikey": conn_ik,
                "is_organometallic": is_metal,
            }
        except Exception:
            return {
                "canonical_smiles": smiles.strip(),
                "full_inchikey": "",
                "connectivity_inchikey": "",
                "is_organometallic": is_metal,
            }

    @classmethod
    async def query_unichem(
        cls,
        client: httpx.AsyncClient,
        full_inchikey: str,
        connectivity_inchikey: str = "",
    ) -> Dict[str, List[str]]:
        """Query EMBL-EBI UniChem 2.0 by full_inchikey, falling back to connectivity_inchikey."""
        if not full_inchikey and not connectivity_inchikey:
            return {}

        async def _post(ik: str) -> Dict[str, List[str]]:
            out: Dict[str, List[str]] = {}
            if not ik:
                return out
            try:
                r = await client.post(
                    UNICHEM_COMPOUNDS_URL,
                    json={"type": "inchikey", "compound": ik},
                    timeout=8.0,
                )
                if r.status_code != 200:
                    return out
                data = r.json() or {}
                compounds = data.get("compounds") or []
                for comp in compounds:
                    for src in comp.get("sources") or []:
                        sid = src.get("id")
                        comp_id = str(src.get("compoundId") or "").strip()
                        if sid in UNICHEM_SOURCES and comp_id:
                            key = UNICHEM_SOURCES[sid]
                            out.setdefault(key, [])
                            if comp_id not in out[key]:
                                out[key].append(comp_id)
            except Exception:
                pass
            return out

        res = await _post(full_inchikey)
        if not res and connectivity_inchikey and connectivity_inchikey != full_inchikey:
            res = await _post(connectivity_inchikey)
        return res

    @classmethod
    async def anchor(
        cls,
        raw_name: str = "",
        smiles: str = "",
        client: Optional[httpx.AsyncClient] = None,
    ) -> AnchorResult:
        san = cls.sanitize_input(raw_name)
        ik_info = cls.compute_inchikeys(smiles)
        unichem: Dict[str, List[str]] = {}
        if client is not None and (ik_info["full_inchikey"] or ik_info["connectivity_inchikey"]):
            unichem = await cls.query_unichem(
                client,
                ik_info["full_inchikey"],
                ik_info["connectivity_inchikey"],
            )
        return AnchorResult(
            raw_input=raw_name,
            sanitized_name=san["sanitized_name"] or "",
            stripped_salt=san["stripped_salt"],
            canonical_smiles=ik_info["canonical_smiles"],
            full_inchikey=ik_info["full_inchikey"],
            connectivity_inchikey=ik_info["connectivity_inchikey"],
            is_organometallic=ik_info["is_organometallic"],
            unichem_ids=unichem,
        )
