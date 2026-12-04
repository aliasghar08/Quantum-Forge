"""Unit & regression tests for Entity-Locked v3 autofill-suggest-backend."""

import sys
from pathlib import Path

from fastapi.testclient import TestClient

BACKEND_DIR = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BACKEND_DIR))

from main import app

client = TestClient(app)


def test_health_endpoint():
    r = client.get("/api/autofill/health")
    assert r.status_code == 200
    data = r.json()
    assert data["status"] == "ok"
    assert data["service"] == "quantum-forge-autofill"
    assert data["entity_locked"] is True
    assert data["doi_first_verified"] is True


def test_tirzepatide_zero_bleed_multi_brand_and_clean_indications():
    r = client.post(
        "/api/autofill/suggest",
        json={
            "mode": "medication",
            "trigger_field": "name",
            "fields": {"name": "Tirzepatide"},
            "include_xyz": False,
            "allow_external": True,
        },
    )
    assert r.status_code == 200
    data = r.json()
    sugg = data["suggestions"]
    assert sugg["category"]["value"] == "endocrinology"
    # Multi-NDA + RxNorm brands must include both Mounjaro and Zepbound
    brands = sugg.get("brand_names", {}).get("value", "").lower()
    assert "mounjaro" in brands and "zepbound" in brands
    # Clean sentence-boundary indications (no raw SPL header)
    desc = sugg.get("description", {}).get("value", "")
    assert not desc.startswith("1 INDICATIONS")
    assert desc.endswith((".", "!", "?"))
    # Zero Warfarin/Clopidogrel leakage
    target = sugg.get("target", {}).get("value", "").lower()
    assert "p2y12" not in target and "vkorc1" not in target
    dois = [d["doi"] for d in data.get("suggested_dois", [])]
    assert "10.1002/cpt.668" not in dois
    assert data["validation"]["is_valid"] is True


def test_reverse_pmid_35333651_hydrates_tirzepatide_doi():
    r = client.post(
        "/api/autofill/suggest",
        json={
            "mode": "medication",
            "trigger_field": "pmid",
            "fields": {"pmid": "35333651"},
            "include_xyz": False,
            "allow_external": True,
        },
    )
    assert r.status_code == 200
    data = r.json()
    assert data["verified"] is True
    assert data["metadata"]["doi"].lower() == "10.1073/pnas.2116506119"
    assert len(data["verified_sources"]) >= 3


def test_from_doi_live_aspirin_and_finerenone():
    for doi in ("10.1073/pnas.72.8.3073", "10.1056/NEJMoa2025845"):
        r = client.post(
            "/api/autofill/from-doi",
            json={"doi": doi, "mode": "medication", "include_xyz": True, "allow_external": True},
        )
        assert r.status_code == 200
        data = r.json()
        assert data["verified"] is True
        assert data["metadata"]["publisher_verified"] is True
        assert "abstract" not in data["metadata"]
        assert len(data["verified_sources"]) >= 3


def test_banned_placeholder_doi_rejected():
    r = client.post(
        "/api/autofill/from-doi",
        json={"doi": "10.1021/jm00125a008", "mode": "medication", "allow_external": True},
    )
    assert r.status_code == 200
    data = r.json()
    assert data["verified"] is False


def test_clinical_validator_flags_warfarin_on_tirzepatide():
    r = client.post(
        "/api/autofill/validate",
        json={
            "generic_name": "Tirzepatide",
            "brand_names": ["Mounjaro", "Zepbound"],
            "target": "Platelet P2Y12 Receptor",
            "doi": "10.1002/cpt.668",
        },
    )
    assert r.status_code == 200
    data = r.json()
    assert data["is_valid"] is False
    assert len(data["warnings"]) >= 2
