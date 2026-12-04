"""Unit & integration tests for standalone autofill-suggest-backend."""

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
    assert data["indexed_records"] >= 20


def test_drug_name_triggers_cross_field_suggestions_and_xyz():
    r = client.post(
        "/api/autofill/suggest",
        json={
            "mode": "medication",
            "trigger_field": "name",
            "fields": {"name": "Finerenone"},
            "include_xyz": True,
            "allow_external": False,
        },
    )
    assert r.status_code == 200
    data = r.json()
    sugg = data["suggestions"]
    assert sugg["category"]["value"] == "nephrology"
    assert "NR3C2" in sugg["target"]["value"]
    assert any(d["doi"] == "10.1056/NEJMoa2025845" for d in data["suggested_dois"])
    assert data["xyz"] is not None
    assert "reactant_xyz" in data["xyz"] and "product_xyz" in data["xyz"]
    assert data["adme_prediction"]["bioavailability_pct"] > 0


def test_reverse_doi_hydrates_name_and_category():
    r = client.post(
        "/api/autofill/suggest",
        json={
            "mode": "medication",
            "trigger_field": "doi",
            "fields": {"doi": "10.1056/NEJMoa2025845"},
            "include_xyz": False,
            "allow_external": False,
        },
    )
    assert r.status_code == 200
    data = r.json()
    sugg = data["suggestions"]
    assert "Finerenone" in sugg["name"]["value"]
    assert sugg["category"]["value"] == "nephrology"


def test_target_or_catalyst_triggers_substrates_and_dois():
    r = client.post(
        "/api/autofill/suggest",
        json={
            "mode": "reaction",
            "trigger_field": "catalyst",
            "fields": {"catalyst": "Pd(PPh3)4"},
            "include_xyz": False,
            "allow_external": False,
        },
    )
    assert r.status_code == 200
    data = r.json()
    sugg = data["suggestions"]
    assert sugg["category"]["value"] == "organometallic"
    assert len(data["suggested_dois"]) >= 1
