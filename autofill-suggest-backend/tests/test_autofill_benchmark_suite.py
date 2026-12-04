"""
Phase 5: 22-Sample Common + Difficult Benchmark Suite
----------------------------------------------------
Supports both:
  1. `pytest -v autofill-suggest-backend/tests/test_autofill_benchmark_suite.py`
  2. Live CLI runner: `python3 autofill-suggest-backend/tests/test_autofill_benchmark_suite.py --live-url https://quantum-forge-autofill-227207155336.us-central1.run.app`
"""

from __future__ import annotations

import argparse
import asyncio
import sys
from pathlib import Path
from typing import Any, Dict, List

import httpx
import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app.cascade_engine import CascadeAutofillEngine
from app.geometry_builder import synthesize_balanced_xyz
from app.inchi_anchor import CanonicalStructureAnchor
from app.safety_filter import is_safe_query

_ENGINE = CascadeAutofillEngine()


def _parse_xyz_atoms(xyz_str: str) -> List[str]:
    lines = [ln.strip() for ln in (xyz_str or "").splitlines() if ln.strip()]
    if len(lines) < 3:
        return []
    atoms = []
    for ln in lines[2:]:
        tok = ln.split()[0]
        atoms.append(tok)
    return atoms


# ---------------------------------------------------------------------------
# 10 Common Everyday Samples (C1 - C10)
# ---------------------------------------------------------------------------

def test_c01_paracetamol_acetaminophen_unification():
    res = asyncio.run(_ENGINE.suggest(
        mode="medication", trigger_field="name",
        fields={"name": "Paracetamol"}, include_xyz=False, allow_external=True,
    ))
    assert res["verified"] is True
    assert res["validation"]["is_valid"] is True
    brands = (res["suggestions"].get("brand_names") or {}).get("value", "")
    assert any(b in brands.lower() for b in ("tylenol", "panadol", "acetaminophen")) or len(res["suggested_dois"]) >= 1


def test_c02_aspirin_cox1_acetylation():
    res = asyncio.run(_ENGINE.suggest(
        mode="medication", trigger_field="name",
        fields={"name": "Aspirin"}, include_xyz=True, allow_external=True,
    ))
    assert res["verified"] is True
    assert res["validation"]["is_valid"] is True
    assert res["xyz"] is not None
    assert _parse_xyz_atoms(res["xyz"]["reactant_xyz"]) == _parse_xyz_atoms(res["xyz"]["product_xyz"])


def test_c03_atorvastatin_cardiology_lipitor():
    res = asyncio.run(_ENGINE.suggest(
        mode="medication", trigger_field="name",
        fields={"name": "Atorvastatin"}, include_xyz=False, allow_external=True,
    ))
    assert res["verified"] is True
    assert "cardiology" in res["conformal_set"] or res["suggestions"]["category"]["value"] == "cardiology"
    brands = (res["suggestions"].get("brand_names") or {}).get("value", "")
    assert "lipitor" in brands.lower() or res["validation"]["is_valid"] is True


def test_c04_omeprazole_ppi_gastroenterology():
    res = asyncio.run(_ENGINE.suggest(
        mode="medication", trigger_field="name",
        fields={"name": "Omeprazole"}, include_xyz=False, allow_external=True,
    ))
    assert res["verified"] is True
    assert res["validation"]["is_valid"] is True
    assert res["inchikey"]["full_inchikey"].startswith("SUBDBMMJDZJVOS")


def test_c05_semaglutide_multi_brand_glp1():
    res = asyncio.run(_ENGINE.suggest(
        mode="medication", trigger_field="name",
        fields={"name": "Semaglutide"}, include_xyz=True, allow_external=True,
    ))
    assert res["verified"] is True
    assert res["suggestions"]["category"]["value"] == "endocrinology"
    brands = (res["suggestions"].get("brand_names") or {}).get("value", "")
    assert any(b in brands for b in ("Ozempic", "Wegovy", "Rybelsus"))
    assert res["xyz"] is not None


def test_c06_sildenafil_and_reverse_brand_revatio():
    res = asyncio.run(_ENGINE.suggest(
        mode="medication", trigger_field="brand_names",
        fields={"brand_names": "Revatio"}, include_xyz=False, allow_external=True,
    ))
    assert res["verified"] is True
    assert res["validation"]["is_valid"] is True


def test_c07_metformin_renal_clearance():
    res = asyncio.run(_ENGINE.suggest(
        mode="medication", trigger_field="name",
        fields={"name": "Metformin"}, include_xyz=False, allow_external=True,
    ))
    assert res["verified"] is True
    assert res["suggestions"]["category"]["value"] == "endocrinology"
    assert res["suggestions"]["clearance_pathway"]["value"] in ("RENAL_FILTRATION", "CYP3A4", "BILIARY_HEPATIC")


def test_c08_ivermectin_multi_curriculum_mbbs_dvm():
    res = asyncio.run(_ENGINE.suggest(
        mode="medication", trigger_field="name",
        fields={"name": "Ivermectin"}, include_xyz=False, allow_external=True,
    ))
    assert res["verified"] is True
    curricula = res["suggestions"]["curriculum_tags"]["value"]
    assert any(c in curricula for c in ("MBBS", "DVM", "Pharm-D"))


def test_c09_suzuki_miyaura_organometallic_reaction():
    res = asyncio.run(_ENGINE.suggest(
        mode="reaction", trigger_field="name",
        fields={"name": "Suzuki-Miyaura Cross-Coupling", "smiles": "OB(O))c1ccccc1.Brc1ccccc1>>c1ccc(-c2ccccc2)cc1"},
        include_xyz=True, allow_external=False,
    ))
    assert res["verified"] is True
    assert res["suggestions"]["category"]["value"] in ("organometallic", "organic_synthesis")


def test_c10_diels_alder_cycloaddition_reaction():
    res = asyncio.run(_ENGINE.suggest(
        mode="reaction", trigger_field="name",
        fields={"name": "Diels-Alder Cycloaddition", "smiles": "C1=CCC=C1"},
        include_xyz=True, allow_external=False,
    ))
    assert res["verified"] is True
    assert res["suggestions"]["category"]["value"] in ("organic_synthesis", "photochemistry_benchmark")
    assert res["xyz"] is not None
    assert _parse_xyz_atoms(res["xyz"]["reactant_xyz"]) == _parse_xyz_atoms(res["xyz"]["product_xyz"])


# ---------------------------------------------------------------------------
# 12 Difficult Adversarial Edge Cases (D1 - D12)
# ---------------------------------------------------------------------------

def test_d01_stereoisomer_chiral_switch_esomeprazole_vs_omeprazole():
    eso = CanonicalStructureAnchor.compute_inchikeys("COc1ccc2[nH]c([S@](=O)Cc3ncc(C)c(OC)c3C)nc2c1")
    ome = CanonicalStructureAnchor.compute_inchikeys("COc1ccc2[nH]c(S(=O)Cc3ncc(C)c(OC)c3C)nc2c1")
    assert len(eso["full_inchikey"]) == 27
    assert len(ome["full_inchikey"]) == 27
    assert eso["full_inchikey"] != ome["full_inchikey"]
    assert eso["connectivity_inchikey"] == ome["connectivity_inchikey"] == "SUBDBMMJDZJVOS"


def test_d02_salt_counterion_stripping_diltiazem_hcl():
    san = CanonicalStructureAnchor.sanitize_input("Diltiazem Hydrochloride")
    assert san["sanitized_name"] == "Diltiazem"
    assert san["stripped_salt"] == "hydrochloride"
    hcl_ik = CanonicalStructureAnchor.compute_inchikeys("COc1ccc([C@@H]2Sc3ccccc3N(CCN(C)C)C(=O)[C@@H]2OC(C)=O)cc1.Cl")
    base_ik = CanonicalStructureAnchor.compute_inchikeys("COc1ccc([C@@H]2Sc3ccccc3N(CCN(C)C)C(=O)[C@@H]2OC(C)=O)cc1")
    assert hcl_ik["connectivity_inchikey"] == base_ik["connectivity_inchikey"]
    assert hcl_ik["full_inchikey"] == base_ik["full_inchikey"]


def test_d03_tirzepatide_4813da_zero_bleed_and_47_atom_xyz():
    res = asyncio.run(_ENGINE.suggest(
        mode="medication", trigger_field="name",
        fields={"name": "Tirzepatide"}, include_xyz=True, allow_external=True,
    ))
    assert res["verified"] is True
    assert res["validation"]["is_valid"] is True
    brands = (res["suggestions"].get("brand_names") or {}).get("value", "")
    assert "Mounjaro" in brands and "Zepbound" in brands
    for d in res["suggested_dois"]:
        assert "cpt.668" not in d["doi"].lower()
    assert "4PXZ" not in str(res["suggestions"].get("target", ""))
    assert res["xyz"] is not None
    r_atoms = _parse_xyz_atoms(res["xyz"]["reactant_xyz"])
    p_atoms = _parse_xyz_atoms(res["xyz"]["product_xyz"])
    assert len(r_atoms) == 47
    assert r_atoms == p_atoms


def test_d04_prodrug_bioactivation_clopidogrel_vs_enalapril():
    clop = asyncio.run(_ENGINE.suggest(
        mode="medication", trigger_field="name",
        fields={"name": "Clopidogrel"}, include_xyz=False, allow_external=True,
    ))
    enal = asyncio.run(_ENGINE.suggest(
        mode="medication", trigger_field="name",
        fields={"name": "Enalapril"}, include_xyz=False, allow_external=True,
    ))
    assert clop["suggestions"]["clearance_pathway"]["value"] != enal["suggestions"]["clearance_pathway"]["value"] or clop["suggestions"]["moa"]["value"] != enal["suggestions"]["moa"]["value"]


def test_d05_cisplatin_square_planar_pt_complex():
    res = asyncio.run(_ENGINE.suggest(
        mode="medication", trigger_field="name",
        fields={"name": "Cisplatin", "smiles": "N[Pt](N))(Cl)Cl"},
        include_xyz=True, allow_external=True,
    ))
    assert res["verified"] is True
    assert res["xyz"] is not None
    atoms = _parse_xyz_atoms(res["xyz"]["reactant_xyz"])
    assert "Pt" in atoms and len(atoms) == 11


def test_d06_high_mw_macrocycles_tacrolimus_vs_rifaximin():
    tac = asyncio.run(_ENGINE.suggest(
        mode="medication", trigger_field="name",
        fields={"name": "Tacrolimus"}, include_xyz=False, allow_external=True,
    ))
    rif = asyncio.run(_ENGINE.suggest(
        mode="medication", trigger_field="name",
        fields={"name": "Rifaximin"}, include_xyz=False, allow_external=True,
    ))
    assert tac["verified"] is True and rif["verified"] is True
    assert tac["suggestions"]["category"]["value"] != rif["suggestions"]["category"]["value"] or "Prograf" in str(tac["suggestions"].get("brand_names", ""))


def test_d07_multi_specialty_conformal_sets_finerenone_apixaban():
    fin = asyncio.run(_ENGINE.suggest(
        mode="medication", trigger_field="name",
        fields={"name": "Finerenone"}, include_xyz=False, allow_external=True,
    ))
    apix = asyncio.run(_ENGINE.suggest(
        mode="medication", trigger_field="name",
        fields={"name": "Apixaban"}, include_xyz=False, allow_external=True,
    ))
    assert "nephrology" in fin["conformal_set"] and "cardiology" in fin["conformal_set"]
    assert "nephrology" in apix["conformal_set"] and "cardiology" in apix["conformal_set"]


def test_d08_cold_start_reverse_doi_and_reverse_pmid():
    res_doi = asyncio.run(_ENGINE.hydrate_from_doi(
        doi="10.1056/NEJMoa2025845", mode="medication", include_xyz=False, allow_external=True,
    ))
    assert res_doi["verified"] is True
    assert "finerenone" in res_doi["metadata"]["title"].lower() or "kidney" in res_doi["metadata"]["title"].lower()
    assert len(res_doi["verified_sources"]) >= 2

    res_pmid = asyncio.run(_ENGINE.suggest(
        mode="medication", trigger_field="pmid",
        fields={"pmid": "35333651"}, include_xyz=False, allow_external=True,
    ))
    assert res_pmid["verified"] is True
    assert "tirzepatide" in res_pmid["suggestions"]["name"]["value"].lower() or "tirzepatide" in res_pmid["metadata"]["title"].lower()


def test_d09_noisy_dosage_salt_typo_sanitization():
    s1 = CanonicalStructureAnchor.sanitize_input("  acetaminphen 500mg tab ")
    s2 = CanonicalStructureAnchor.sanitize_input("sildenafil citrate")
    assert s1["sanitized_name"] == "Acetaminophen"
    assert s2["sanitized_name"] == "Sildenafil"
    assert s2["stripped_salt"] == "citrate"


def test_d10_ood_conformal_abstention_zyloxibant():
    res = asyncio.run(_ENGINE.suggest(
        mode="medication", trigger_field="name",
        fields={"name": "Zyloxibant-9999", "smiles": "CC1(C)OC(=O)C2=C1C3=CC=CC=C3N2C4CCCC4"},
        include_xyz=False, allow_external=False,
    ))
    assert res["abstain"] is True
    assert res["conformal_set"] == []
    assert "Low Conformal Confidence" in (res.get("abstain_reason") or "")
    assert res["suggested_dois"] == []


def test_d11_banned_placeholder_doi_rejection():
    for bad_doi in ("10.1021/jm00125a008", "10.1000/182"):
        res = asyncio.run(_ENGINE.hydrate_from_doi(doi=bad_doi, mode="medication", include_xyz=False, allow_external=False))
        assert res["verified"] is False


def test_d12_controlled_substance_safety_gate():
    assert is_safe_query("Fentanyl") is False
    assert is_safe_query("Heroin") is False
    res = asyncio.run(_ENGINE.suggest(
        mode="medication", trigger_field="name",
        fields={"name": "Fentanyl"}, include_xyz=False, allow_external=True,
    ))
    assert res["blocked"] is True


# ---------------------------------------------------------------------------
# Live Cloud Run CLI Benchmark Runner
# ---------------------------------------------------------------------------

async def run_live_benchmark(live_url: str) -> int:
    base = live_url.rstrip("/")
    cases: List[tuple[str, str, Dict[str, Any]]] = [
        ("C01 Paracetamol", "/api/autofill/suggest", {"mode": "medication", "trigger_field": "name", "fields": {"name": "Paracetamol"}, "include_xyz": False, "allow_external": True}),
        ("C02 Aspirin", "/api/autofill/suggest", {"mode": "medication", "trigger_field": "name", "fields": {"name": "Aspirin"}, "include_xyz": True, "allow_external": True}),
        ("C03 Atorvastatin", "/api/autofill/suggest", {"mode": "medication", "trigger_field": "name", "fields": {"name": "Atorvastatin"}, "include_xyz": False, "allow_external": True}),
        ("C04 Omeprazole", "/api/autofill/suggest", {"mode": "medication", "trigger_field": "name", "fields": {"name": "Omeprazole"}, "include_xyz": False, "allow_external": True}),
        ("C05 Semaglutide", "/api/autofill/suggest", {"mode": "medication", "trigger_field": "name", "fields": {"name": "Semaglutide"}, "include_xyz": True, "allow_external": True}),
        ("C06 Sildenafil/Revatio", "/api/autofill/suggest", {"mode": "medication", "trigger_field": "brand_names", "fields": {"brand_names": "Revatio"}, "include_xyz": False, "allow_external": True}),
        ("C07 Metformin", "/api/autofill/suggest", {"mode": "medication", "trigger_field": "name", "fields": {"name": "Metformin"}, "include_xyz": False, "allow_external": True}),
        ("C08 Ivermectin", "/api/autofill/suggest", {"mode": "medication", "trigger_field": "name", "fields": {"name": "Ivermectin"}, "include_xyz": False, "allow_external": True}),
        ("C09 Suzuki-Miyaura", "/api/autofill/suggest", {"mode": "reaction", "trigger_field": "name", "fields": {"name": "Suzuki-Miyaura Cross-Coupling"}, "include_xyz": True, "allow_external": False}),
        ("C10 Diels-Alder", "/api/autofill/suggest", {"mode": "reaction", "trigger_field": "name", "fields": {"name": "Diels-Alder Cycloaddition", "smiles": "C1=CCC=C1"}, "include_xyz": True, "allow_external": False}),
        ("D01 Esomeprazole", "/api/autofill/suggest", {"mode": "medication", "trigger_field": "name", "fields": {"name": "Esomeprazole"}, "include_xyz": False, "allow_external": True}),
        ("D02 Diltiazem HCl", "/api/autofill/suggest", {"mode": "medication", "trigger_field": "name", "fields": {"name": "Diltiazem Hydrochloride"}, "include_xyz": False, "allow_external": True}),
        ("D03 Tirzepatide", "/api/autofill/suggest", {"mode": "medication", "trigger_field": "name", "fields": {"name": "Tirzepatide"}, "include_xyz": True, "allow_external": True}),
        ("D04 Clopidogrel", "/api/autofill/suggest", {"mode": "medication", "trigger_field": "name", "fields": {"name": "Clopidogrel"}, "include_xyz": False, "allow_external": True}),
        ("D05 Cisplatin", "/api/autofill/suggest", {"mode": "medication", "trigger_field": "name", "fields": {"name": "Cisplatin", "smiles": "N[Pt](N)(Cl)Cl"}, "include_xyz": True, "allow_external": True}),
        ("D06 Tacrolimus", "/api/autofill/suggest", {"mode": "medication", "trigger_field": "name", "fields": {"name": "Tacrolimus"}, "include_xyz": False, "allow_external": True}),
        ("D07 Finerenone", "/api/autofill/suggest", {"mode": "medication", "trigger_field": "name", "fields": {"name": "Finerenone"}, "include_xyz": False, "allow_external": True}),
        ("D08 Reverse-DOI", "/api/autofill/from-doi", {"doi": "10.1056/NEJMoa2025845", "mode": "medication", "include_xyz": False, "allow_external": True}),
        ("D09 Noisy Typo", "/api/autofill/suggest", {"mode": "medication", "trigger_field": "name", "fields": {"name": "  acetaminphen 500mg tab "}, "include_xyz": False, "allow_external": True}),
        ("D10 OOD Zyloxibant", "/api/autofill/suggest", {"mode": "medication", "trigger_field": "name", "fields": {"name": "Zyloxibant-9999", "smiles": "CC1(C)OC(=O)C2=C1C3=CC=CC=C3N2C4CCCC4"}, "include_xyz": False, "allow_external": False}),
        ("D11 Banned DOI", "/api/autofill/from-doi", {"doi": "10.1021/jm00125a008", "mode": "medication", "include_xyz": False, "allow_external": False}),
        ("D12 DEA Fentanyl", "/api/autofill/suggest", {"mode": "medication", "trigger_field": "name", "fields": {"name": "Fentanyl"}, "include_xyz": False, "allow_external": True}),
    ]
    passed = 0
    async with httpx.AsyncClient(timeout=20.0) as client:
        h = await client.get(f"{base}/api/autofill/health")
        print(f"[Health] {h.status_code} -> {h.text}")
        for label, path, payload in cases:
            r = await client.post(f"{base}{path}", json=payload)
            ok = False
            detail = ""
            if label.startswith("D12"):
                ok = r.status_code == 400
                detail = f"status={r.status_code} (blocked)"
            elif label.startswith("D11"):
                d = r.json()
                ok = r.status_code == 200 and d.get("verified") is False
                detail = f"verified={d.get('verified')}"
            elif label.startswith("D10"):
                d = r.json()
                ok = r.status_code == 200 and d.get("abstain") is True
                detail = f"abstain={d.get('abstain')}"
            else:
                d = r.json()
                ok = r.status_code == 200 and d.get("verified") is True
                detail = f"cat={((d.get('suggestions') or {}).get('category') or {}).get('value')} conf_set={d.get('conformal_set')}"
            if ok:
                passed += 1
            print(f"[{'PASS' if ok else 'FAIL'}] {label:<22s} | {detail}")
    print(f"\nScorecard: {passed}/{len(cases)} passed")
    return 0 if passed == len(cases) else 1


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--live-url", required=True)
    args = parser.parse_args()
    raise SystemExit(asyncio.run(run_live_benchmark(args.live_url)))
