"""
Comprehensive CPIC / PharmGKB / FDA Clinical Reference Validation Test Suite
Tests multi-omic diplotypes, coupled parent/metabolite ODE kinetics, DDI phenoconversion,
inflammatory IL-6 suppression, and gut microbiome reactivation in Quantum Forge.
"""

import pytest
from fastapi.testclient import TestClient
from main import app
from pharmacogenomics_engine import (
    PharmacogenomicsEvaluateRequest,
    evaluate_multi_omic_pgx,
    CPIC_PRESETS
)

client = TestClient(app)


def test_cpic_presets_endpoint():
    """Verify CPIC benchmark presets endpoint returns all required clinical scenarios."""
    response = client.get("/api/pharmacogenomics/cpic-presets")
    assert response.status_code == 200
    data = response.json()
    assert "presets" in data
    assert len(data["presets"]) >= 7
    preset_ids = list(data["presets"].keys())
    assert "warfarin_cyp2c9_vkorc1" in preset_ids
    assert "clopidogrel_cyp2c19" in preset_ids
    assert "codeine_cyp2d6_urm" in preset_ids
    assert "simvastatin_slco1b1" in preset_ids
    assert "abacavir_hla_b5701" in preset_ids
    assert "acetaminophen_cyp2e1_ugt" in preset_ids
    assert "irinotecan_ugt1a1_microbiome" in preset_ids


def test_warfarin_cyp2c9_vkorc1_narrow_therapeutic_index():
    """CPIC Guideline for Warfarin: CYP2C9*2/*3 + VKORC1 -1639G>A (A/A).
    Must demonstrate >75% clearance reduction, >3.5x parent AUC increase,
    and 60-80% CPIC recommended dose reduction.
    """
    req = PharmacogenomicsEvaluateRequest(
        compound="Warfarin",
        gene="CYP2C9",
        maternal_allele="*2",
        paternal_allele="*3",
        vkorc1_genotype="A/A",
        dose_mg=5.0
    )
    result = evaluate_multi_omic_pgx(req)

    # 1. Diplotype and Activity Score
    diplo = result["diplotype_interpretation"]
    assert diplo["activity_score"] == 0.5  # *2(0.5) + *3(0.0) = 0.5
    assert diplo["metabolizer_status"] == "Poor Metabolizer (PM)"

    # 2. Clearance and Half-Life
    assert result["clearance_percent"] <= 25.0  # >75% reduction
    assert result["mutated_halflife_hours"] >= result["baseline_halflife_hours"] * 3.5

    # 3. Coupled PK & AUC
    pk = result["coupled_pharmacokinetics"]
    auc_ratio = pk["auc_parent_mutated"] / max(0.001, pk["auc_parent_normal"])
    assert auc_ratio >= 3.5

    # 4. CPIC Recommendation
    cpic = result["cpic_recommendation"]
    assert cpic["dose_adjustment_percent"] <= -60.0
    assert "Bleeding" in cpic["clinical_risk"] or "Hemorrhage" in cpic["clinical_risk"] or "Narrow Therapeutic Index" in cpic["clinical_risk"]

    # 5. SaMD Legal Shield
    assert "Educational Simulation Only" in result["fda_disclaimer"]


def test_clopidogrel_cyp2c19_prodrug_inactivation():
    """CPIC Guideline for Clopidogrel: CYP2C19*2/*2 Poor Metabolizer.
    Being an inactive prodrug, impaired biotransformation must decrease active thiol metabolite Cmax
    by >65% and prompt recommendation for Prasugrel/Ticagrelor.
    """
    req = PharmacogenomicsEvaluateRequest(
        compound="Clopidogrel",
        gene="CYP2C19",
        maternal_allele="*2",
        paternal_allele="*2",
        dose_mg=75.0
    )
    result = evaluate_multi_omic_pgx(req)

    diplo = result["diplotype_interpretation"]
    assert diplo["activity_score"] == 0.0
    assert diplo["metabolizer_status"] == "Poor Metabolizer (PM)"

    pk = result["coupled_pharmacokinetics"]
    assert pk["is_prodrug"] is True
    assert "Active Thiol Metabolite" in pk["active_entity"]

    # Active metabolite formation must drop by >65%
    cmax_normal_metabolite = max(pk["metabolite_curve_extensive"])
    cmax_mutated_metabolite = max(pk["metabolite_curve_mutated"])
    assert cmax_mutated_metabolite <= cmax_normal_metabolite * 0.35

    cpic = result["cpic_recommendation"]
    assert "Prasugrel" in cpic["alternative_drug"] or "Ticagrelor" in cpic["alternative_drug"]


def test_codeine_cyp2d6_um_and_ddi_phenoconversion():
    """CPIC Guideline for Codeine:
    Part A: CYP2D6*1/*2xN Ultra-Rapid Metabolizer causes dangerous morphine surge.
    Part B: CYP2D6*1/*1 Normal Metabolizer + Fluoxetine (strong 2D6 inhibitor) phenoconverts to PM (AS drops 2.0 -> 0.0).
    """
    # Part A: Ultra-Rapid Metabolizer
    req_um = PharmacogenomicsEvaluateRequest(
        compound="Codeine",
        gene="CYP2D6",
        maternal_allele="*1",
        paternal_allele="*2xN",
        dose_mg=30.0
    )
    result_um = evaluate_multi_omic_pgx(req_um)
    diplo_um = result_um["diplotype_interpretation"]
    assert diplo_um["metabolizer_status"] == "Ultra-rapid Metabolizer (UM)"

    pk_um = result_um["coupled_pharmacokinetics"]
    cmax_morphine_um = max(pk_um["metabolite_curve_mutated"])
    cmax_morphine_wt = max(pk_um["metabolite_curve_extensive"])
    assert cmax_morphine_um > cmax_morphine_wt * 1.5
    assert "Respiratory Depression" in result_um["cpic_recommendation"]["clinical_risk"]

    # Part B: Phenoconversion with Fluoxetine
    req_ddi = PharmacogenomicsEvaluateRequest(
        compound="Codeine",
        gene="CYP2D6",
        maternal_allele="*1",
        paternal_allele="*1",
        co_prescribed_inhibitors=["Fluoxetine"],
        dose_mg=30.0
    )
    result_ddi = evaluate_multi_omic_pgx(req_ddi)
    pheno = result_ddi["phenoconversion"]
    assert pheno["baseline_activity_score"] == 2.0
    assert pheno["effective_activity_score"] == 0.0
    assert pheno["phenoconverted_status"] == "Poor Metabolizer (PM)"
    assert pheno["inhibitor_applied"] == "Fluoxetine"


def test_simvastatin_slco1b1_hepatic_transporter_impairment():
    """CPIC Guideline for Simvastatin: SLCO1B1*5/*5 (c.521T>C, p.Val174Ala).
    Impaired hepatic uptake transporter leads to systemic simvastatin acid accumulation (>2.5x AUC),
    elevating myopathy/rhabdomyolysis risk.
    """
    req = PharmacogenomicsEvaluateRequest(
        compound="Simvastatin",
        gene="SLCO1B1",
        maternal_allele="*5",
        paternal_allele="*5",
        dose_mg=40.0
    )
    result = evaluate_multi_omic_pgx(req)

    diplo = result["diplotype_interpretation"]
    assert diplo["metabolizer_status"] == "Poor Metabolizer (PM)"
    assert diplo["activity_score"] == 0.0

    pk = result["coupled_pharmacokinetics"]
    auc_ratio = pk["auc_parent_mutated"] / max(0.001, pk["auc_parent_normal"])
    assert auc_ratio >= 2.5

    cpic = result["cpic_recommendation"]
    assert "Rhabdomyolysis" in cpic["clinical_risk"] or "Myopathy" in cpic["clinical_risk"]
    assert cpic["dose_adjustment_percent"] <= -50.0


def test_abacavir_hla_b5701_immunologic_contraindication():
    """FDA / CPIC Guideline for Abacavir: HLA-B*57:01 Positive.
    Presents absolute 100% Negative Predictive Value contraindication due to fatal hypersensitivity.
    """
    req = PharmacogenomicsEvaluateRequest(
        compound="Abacavir",
        gene="HLA-B*57:01",
        maternal_allele="Positive",
        paternal_allele="Positive",
        dose_mg=300.0
    )
    result = evaluate_multi_omic_pgx(req)
    cpic = result["cpic_recommendation"]
    assert cpic["dose_adjustment_percent"] == -100.0
    assert "CONTRAINDICATED" in cpic["guideline_action"]
    assert "Stevens-Johnson" in cpic["clinical_risk"] or "Fatal Multi-Organ Hypersensitivity" in cpic["clinical_risk"]


def test_irinotecan_microbiome_reactivation():
    """CPIC Guideline for Irinotecan: UGT1A1*28/*28 Poor Glucuronidator + Gut Microbiome Reactivation.
    Active metabolite SN-38 clearance is reduced, and bacterial beta-glucuronidase reactivates luminal SN-38G.
    """
    req = PharmacogenomicsEvaluateRequest(
        compound="Irinotecan",
        gene="UGT1A1",
        maternal_allele="*28",
        paternal_allele="*28",
        gut_microbiome_reactivation=True,
        dose_mg=180.0
    )
    result = evaluate_multi_omic_pgx(req)
    assert result["gut_microbiomics"]["luminal_reactivation_active"] is True
    assert "Severe Late-Onset Diarrhea" in result["cpic_recommendation"]["clinical_risk"] or "Neutropenia" in result["cpic_recommendation"]["clinical_risk"]


def test_legacy_backward_compatibility_endpoint():
    """Verify that old mobile/web clients passing legacy PharmacogenomicsRequest payload continue to receive valid responses."""
    legacy_payload = {
        "enzyme": "CYP2C9",
        "allele_variant": "*2/*3",
        "metabolizer_status": "poor",
        "compound": "Warfarin",
        "baseline_ea": 17.5,
        "baseline_halflife": 4.0,
        "dose_mg": 10.0
    }
    response = client.post("/api/pharmacogenomics/evaluate", json=legacy_payload)
    assert response.status_code == 200
    data = response.json()
    assert "plasma_curve_extensive" in data
    assert "plasma_curve_mutated" in data
    assert "time_points" in data
    assert len(data["time_points"]) == 97
    assert "accumulation_risk" in data
    assert "fda_disclaimer" in data
