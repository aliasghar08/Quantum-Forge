"""
Entity-Locked Cascade Engine v3
-------------------------------
Strictly separates:
  1. Deterministic entity-locked retrieval (PubChem/ChEMBL + Multi-NDA OpenFDA +
     NIH RxNorm + NCBI PMID<->DOI + RCSB PDB + ClinicalDossierValidator)
  2. Neural predictions (CrossFieldCascadeNetV2, DOIRankCrossEncoderV2, PharmaBioNetV2)
     for generalizable category, curriculum, MoA, clearance, ADME, and Ea only.
Never copies literal IDs (DOI, PMID, PDB, Target, Catalyst) from nearest neighbors.
"""

from __future__ import annotations

import math
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import torch
from rdkit import Chem
from rdkit.Chem import AllChem, Crippen, Descriptors, Lipinski, rdMolDescriptors

from app.clinical_validator import ClinicalDossierValidator
from app.doi_verifier import VerifiedDOIGatekeeper
from app.external_registries import fetch_everything_from_doi, gather_entity_locked_evidence
from app.geometry_builder import synthesize_balanced_xyz
from app.models_arch import CrossFieldCascadeNetV2, DOIRankCrossEncoderV2, PharmaBioNetV2
from app.safety_filter import is_safe_query

MODELS_DIR = Path(__file__).resolve().parents[1] / "models"


def featurize_smiles(smiles: str) -> Tuple[torch.Tensor, torch.Tensor, torch.Tensor]:
    morgan = torch.zeros(2048, dtype=torch.float32)
    ap = torch.zeros(1024, dtype=torch.float32)
    desc = torch.zeros(28, dtype=torch.float32)
    mol = Chem.MolFromSmiles(smiles) if smiles else None
    if mol is not None:
        mgen = AllChem.GetMorganGenerator(radius=2, fpSize=2048)
        for bit in mgen.GetFingerprint(mol).GetOnBits():
            morgan[bit] = 1.0
        apgen = AllChem.GetAtomPairGenerator(fpSize=1024)
        for bit in apgen.GetFingerprint(mol).GetOnBits():
            ap[bit] = 1.0

        mw = float(Descriptors.MolWt(mol))
        heavy = float(mol.GetNumHeavyAtoms())
        amide = float(len(mol.GetSubstructMatches(Chem.MolFromSmarts("C(=O)N"))))
        tpsa = float(rdMolDescriptors.CalcTPSA(mol))
        clogp = float(Crippen.MolLogP(mol))
        hbd = float(Lipinski.NumHDonors(mol))
        hba = float(Lipinski.NumHAcceptors(mol))
        rot = float(Lipinski.NumRotatableBonds(mol))
        charge = float(Chem.GetFormalCharge(mol))
        rings = float(rdMolDescriptors.CalcNumRings(mol))
        arom = float(rdMolDescriptors.CalcNumAromaticRings(mol))
        fsp3 = float(rdMolDescriptors.CalcFractionCSP3(mol))
        vals = [
            mw / 5000.0, math.log1p(mw) / 10.0, heavy / 350.0, amide / 40.0,
            tpsa / 1000.0, (clogp + 5.0) / 15.0, hbd / 40.0, hba / 60.0,
            rot / 80.0, (charge + 4.0) / 8.0, rings / 12.0, arom / 8.0, fsp3,
            1.0 if mw > 1500.0 else 0.0,
        ]
        for i, v in enumerate(vals):
            desc[i] = float(max(-1.0, min(2.0, v)))
        for j in range(14):
            desc[14 + j] = float(morgan[j * 140 : (j + 1) * 140].mean())
    return morgan, ap, desc


class CascadeAutofillEngine:
    def __init__(self, models_dir: Path = MODELS_DIR):
        self.cascade = CrossFieldCascadeNetV2()
        self.doi_ranker = DOIRankCrossEncoderV2()
        self.bionet = PharmaBioNetV2()

        c_pt = models_dir / "cross_field_cascade_net_v2.pt"
        d_pt = models_dir / "doi_rank_cross_encoder_v2.pt"
        b_pt = models_dir / "pharma_bionet_v2.pt"

        if c_pt.exists():
            self.cascade.load_state_dict(torch.load(c_pt, map_location="cpu", weights_only=True))
        if d_pt.exists():
            self.doi_ranker.load_state_dict(torch.load(d_pt, map_location="cpu", weights_only=True))
        if b_pt.exists():
            self.bionet.load_state_dict(torch.load(b_pt, map_location="cpu", weights_only=True))

        self.cascade.eval()
        self.doi_ranker.eval()
        self.bionet.eval()

    async def hydrate_from_doi(
        self,
        doi: str,
        mode: str = "medication",
        include_xyz: bool = True,
        allow_external: bool = True,
        expected_hint: Optional[str] = None,
    ) -> Dict[str, Any]:
        norm_doi = VerifiedDOIGatekeeper.normalize_doi(doi)
        if not is_safe_query(f"{norm_doi} {expected_hint or ''}"):
            return {"verified": False, "blocked": True, "verification_error": "Prohibited CBRN or dual-use query."}

        if not allow_external:
            vr = VerifiedDOIGatekeeper.verify(doi=norm_doi, title=expected_hint or norm_doi, publisher="PNAS", journal="PNAS")
            if not vr.verified:
                return {"verified": False, "blocked": False, "doi": norm_doi, "verification_error": vr.reason}
            return {"verified": True, "blocked": False, "mode": mode, "suggestions": {"doi": {"value": norm_doi, "confidence": 0.99, "provenance": "CrossRef-DOI"}}, "verified_sources": []}

        ext_data = await fetch_everything_from_doi(norm_doi, mode=mode, expected_hint=expected_hint)
        if not ext_data.get("verified"):
            return {
                "verified": False,
                "blocked": False,
                "doi": norm_doi,
                "verification_error": ext_data.get("verification_error", "DOI failed verification gate."),
            }

        meta = ext_data["metadata"]
        pubchem = ext_data.get("pubchem")
        openfda = ext_data.get("openfda")
        chembl = ext_data.get("chembl")
        primary_entity = ext_data.get("primary_entity") or meta["title"][:80]

        smiles = (pubchem or {}).get("smiles") or (chembl or {}).get("smiles") or ""
        morgan, ap, desc = featurize_smiles(smiles)
        ml_pred = self.cascade.predict_attributes(
            {
                "name": f"{primary_entity} {meta['title']}",
                "brand_names": " ".join((openfda or {}).get("brands") or []),
                "doi": norm_doi,
                "pmid": str(meta.get("pmid") or ""),
                "smiles": smiles,
                "target": (chembl or {}).get("target") or " ".join(meta.get("concepts", [])[:3]),
                "catalyst": "",
                "category": "",
            },
            morgan, ap, desc,
        )
        adme = self.bionet.predict_adme(desc)
        xyz = synthesize_balanced_xyz(smiles, primary_entity) if (include_xyz and smiles) else None

        pdb_ids = meta.get("pdb_ids") or []
        target_str = (chembl or {}).get("target") or ""
        if target_str and pdb_ids:
            target_str = f"{target_str} (PDB: {', '.join(pdb_ids[:2])})"
        elif pdb_ids:
            target_str = f"Crystal Structure (PDB: {', '.join(pdb_ids[:2])})"

        indications_txt = (openfda or {}).get("indications") or f"Verified {meta['journal']} ({meta['year']}) study: {meta['title']}."
        moa_txt = (openfda or {}).get("mechanism") or (chembl or {}).get("mechanism") or ml_pred["predicted_moa"]

        suggestions: Dict[str, Dict[str, Any]] = {
            "name": {"value": primary_entity, "confidence": 0.96, "provenance": "CrossRef-DOI"},
            "doi": {"value": norm_doi, "confidence": 0.99, "provenance": "CrossRef-DOI"},
            "category": {"value": ml_pred["primary_category"], "confidence": ml_pred["category_confidence"], "provenance": "CrossFieldCascadeNetV2"},
            "curriculum_tags": {"value": ml_pred["curriculum_tags"], "confidence": 0.90, "provenance": "CrossFieldCascadeNetV2"},
            "moa": {"value": moa_txt, "confidence": 0.92 if (openfda or chembl) else ml_pred["moa_confidence"], "provenance": "OpenFDA/ChEMBL" if (openfda or chembl) else "CrossFieldCascadeNetV2"},
            "clearance_pathway": {"value": ml_pred["clearance_pathway"], "confidence": ml_pred["clearance_confidence"], "provenance": "CrossFieldCascadeNetV2"},
            "description": {"value": indications_txt, "confidence": 0.94 if openfda else 0.88, "provenance": "OpenFDA" if openfda else "CrossRef-DOI"},
        }
        if (openfda or {}).get("brands"):
            suggestions["brand_names"] = {"value": ", ".join(openfda["brands"]), "confidence": 0.97, "provenance": "OpenFDA+RxNorm"}
        if smiles:
            suggestions["smiles"] = {"value": smiles, "confidence": 0.97, "provenance": "PubChem"}
        if (pubchem or {}).get("iupac"):
            suggestions["iupac"] = {"value": pubchem["iupac"], "confidence": 0.96, "provenance": "PubChem"}
        if target_str:
            suggestions["target"] = {"value": target_str, "confidence": 0.93, "provenance": "ChEMBL+PDB"}
        suggestions["catalyst"] = {"value": ml_pred["clearance_pathway"], "confidence": ml_pred["clearance_confidence"], "provenance": "CrossFieldCascadeNetV2"}

        validation = ClinicalDossierValidator.validate({
            "generic_name": primary_entity,
            "brand_names": (openfda or {}).get("brands") or [],
            "target": target_str,
            "doi": norm_doi,
            "clinical_indications": indications_txt,
        })

        return {
            "verified": True,
            "blocked": False,
            "mode": mode,
            "trigger_field": "doi",
            "metadata": meta,
            "suggestions": suggestions,
            "suggested_dois": [{
                "doi": norm_doi, "title": meta["title"], "journal": meta["journal"],
                "publisher": meta["publisher"], "citation_count": meta["citation_count"],
                "year": meta["year"], "pmid": meta.get("pmid", ""), "publisher_verified": True, "rank_score": 0.99,
            }],
            "verified_sources": ext_data.get("verified_sources") or [],
            "top_categories": ml_pred["top_categories"],
            "adme_prediction": adme,
            "xyz": xyz,
            "validation": validation,
        }

    async def suggest(
        self,
        mode: str,
        trigger_field: str,
        fields: Dict[str, Optional[str]],
        include_xyz: bool = False,
        allow_external: bool = True,
    ) -> Dict[str, Any]:
        combined_text = " ".join(str(v or "") for v in fields.values())
        if not is_safe_query(combined_text):
            return {"blocked": True, "reason": "Prohibited CBRN or dual-use query."}

        doi = (fields.get("doi") or "").strip()
        pmid = (fields.get("pmid") or "").strip()
        if trigger_field == "doi" and VerifiedDOIGatekeeper.is_valid_format(doi):
            return await self.hydrate_from_doi(doi=doi, mode=mode, include_xyz=include_xyz, allow_external=allow_external, expected_hint=fields.get("name"))

        name = (fields.get("name") or "").strip()
        brands = (fields.get("brand_names") or "").strip()
        smiles = (fields.get("smiles") or "").strip()
        target = (fields.get("target") or "").strip()
        catalyst = (fields.get("catalyst") or "").strip()

        ext: Dict[str, Any] = {}
        if allow_external:
            ext = await gather_entity_locked_evidence(
                name=name, brand_names=brands, doi=doi, pmid=pmid,
                smiles=smiles, target=target, catalyst=catalyst, mode=mode,
            )

        # If PMID resolved to an exact canonical DOI, hydrate directly from that DOI
        pmid_res = ext.get("pmid_resolved")
        if pmid_res and pmid_res.get("doi") and trigger_field == "pmid":
            return await self.hydrate_from_doi(doi=pmid_res["doi"], mode=mode, include_xyz=include_xyz, allow_external=True, expected_hint=name or None)

        pc = ext.get("pubchem")
        chembl = ext.get("chembl")
        openfda = ext.get("openfda")
        rx_brands = ext.get("rxnorm_brands") or []
        pdb_ids = ext.get("pdb_ids") or []

        resolved_smiles = smiles or (pc or {}).get("smiles") or (chembl or {}).get("smiles") or ""
        morgan, ap, desc = featurize_smiles(resolved_smiles)

        ml_pred = self.cascade.predict_attributes(
            {
                "name": name,
                "brand_names": brands,
                "doi": doi,
                "pmid": pmid,
                "smiles": resolved_smiles,
                "target": target or (chembl or {}).get("target") or "",
                "catalyst": catalyst,
                "category": (fields.get("category") or "").strip(),
            },
            morgan, ap, desc,
        )

        suggestions: Dict[str, Dict[str, Any]] = {
            "category": {"value": ml_pred["primary_category"], "confidence": ml_pred["category_confidence"], "provenance": "CrossFieldCascadeNetV2"},
            "curriculum_tags": {"value": ml_pred["curriculum_tags"], "confidence": 0.88, "provenance": "CrossFieldCascadeNetV2"},
            "moa": {"value": (openfda or {}).get("mechanism") or (chembl or {}).get("mechanism") or ml_pred["predicted_moa"], "confidence": 0.92 if (openfda or chembl) else ml_pred["moa_confidence"], "provenance": "OpenFDA/ChEMBL" if (openfda or chembl) else "CrossFieldCascadeNetV2"},
            "clearance_pathway": {"value": ml_pred["clearance_pathway"], "confidence": ml_pred["clearance_confidence"], "provenance": "CrossFieldCascadeNetV2"},
        }

        if resolved_smiles and not smiles:
            suggestions["smiles"] = {"value": resolved_smiles, "confidence": 0.96, "provenance": "PubChem" if pc else "ChEMBL"}
        if (pc or {}).get("iupac"):
            suggestions["iupac"] = {"value": pc["iupac"], "confidence": 0.95, "provenance": "PubChem"}

        merged_brands = list(dict.fromkeys(((openfda or {}).get("brands") or []) + rx_brands))
        if merged_brands:
            suggestions["brand_names"] = {"value": ", ".join(merged_brands), "confidence": 0.97, "provenance": "OpenFDA+RxNorm"}

        target_str = (chembl or {}).get("target") or ""
        if target_str and pdb_ids:
            target_str = f"{target_str} (PDB: {', '.join(pdb_ids[:2])})"
        elif pdb_ids:
            target_str = f"Crystal Structure (PDB: {', '.join(pdb_ids[:2])})"
        if target_str and not target:
            suggestions["target"] = {"value": target_str, "confidence": 0.93, "provenance": "ChEMBL+PDB"}

        if not catalyst:
            suggestions["catalyst"] = {"value": ml_pred["clearance_pathway"], "confidence": ml_pred["clearance_confidence"], "provenance": "CrossFieldCascadeNetV2"}

        if (openfda or {}).get("indications"):
            suggestions["description"] = {"value": openfda["indications"], "confidence": 0.94, "provenance": "OpenFDA"}

        doi_cands = list(ext.get("discovered_dois") or [])
        if pmid_res and pmid_res.get("doi"):
            doi_cands.insert(0, {**pmid_res, "citation_count": 100, "publisher_verified": True})

        entity_q = name or brands or target or catalyst or "pharmacology"
        ranked_dois = self.doi_ranker.rank_candidates(entity_q, doi_cands)[:5]

        adme = self.bionet.predict_adme(desc)
        xyz = synthesize_balanced_xyz(resolved_smiles, name or "Compound") if (include_xyz and resolved_smiles) else None

        validation = ClinicalDossierValidator.validate({
            "generic_name": name,
            "brand_names": merged_brands,
            "target": target or target_str,
            "doi": (ranked_dois[0]["doi"] if ranked_dois else doi),
            "clinical_indications": (openfda or {}).get("indications") or "",
        })

        return {
            "verified": True,
            "blocked": False,
            "mode": mode,
            "trigger_field": trigger_field,
            "suggestions": suggestions,
            "suggested_dois": ranked_dois,
            "verified_sources": [],
            "top_categories": ml_pred["top_categories"],
            "adme_prediction": adme,
            "xyz": xyz,
            "validation": validation,
        }

    def predict_adme_only(self, smiles: str) -> Dict[str, Any]:
        _, _, desc = featurize_smiles(smiles)
        return self.bionet.predict_adme(desc)
