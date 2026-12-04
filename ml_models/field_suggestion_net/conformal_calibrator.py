#!/usr/bin/env python3
"""
Phase 2: Split Conformal Multi-Label Calibrator
-------------------------------------------------
Computes finite-sample corrected nonconformity quantiles q_hat at alpha=0.05 (95% coverage)
and alpha=0.10 (90% coverage) on the held-out calibration split of verified_corpus_v2.jsonl
for:
  - 18 Primary Categories
  - 4 Academic Curricula
  - 10 Clearance / Metabolic Pathways
Exports conformal_quantiles_v2.json to autofill-suggest-backend/models/ and checkpoints/.
"""

from __future__ import annotations

import json
import math
import random
from pathlib import Path
from typing import Any, Dict, List, Tuple

import torch
from rdkit import Chem
from rdkit.Chem import AllChem, Crippen, Descriptors, Lipinski, rdMolDescriptors

from models_arch_v2 import (
    CLEARANCE_PATHWAYS_10,
    CURRICULUM_TAGS,
    FIELD_ORDER_V2,
    PRIMARY_CATEGORIES,
    CrossFieldCascadeNetV2,
    hash_char_trigrams_v2,
)

BASE_DIR = Path(__file__).resolve().parent
CORPUS_PATH = BASE_DIR / "data" / "verified_corpus_v2.jsonl"
CKPT_PATH = BASE_DIR / "checkpoints" / "cross_field_cascade_net_v2.pt"
OUT_CKPT_JSON = BASE_DIR / "checkpoints" / "conformal_quantiles_v2.json"
OUT_BACKEND_JSON = BASE_DIR.parents[1] / "autofill-suggest-backend" / "models" / "conformal_quantiles_v2.json"


def _featurize_mol(smiles: str, mw_override: float | None = None, amide_override: int | None = None) -> Tuple[torch.Tensor, torch.Tensor, torch.Tensor]:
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
        mw = float(mw_override if mw_override is not None else Descriptors.MolWt(mol))
        heavy = float(mol.GetNumHeavyAtoms())
        amide = float(amide_override if amide_override is not None else len(mol.GetSubstructMatches(Chem.MolFromSmarts("C(=O)N"))))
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


def _finite_sample_quantile(scores: List[float], alpha: float) -> float:
    n = len(scores)
    if n == 0:
        return 1.0 - alpha
    sorted_s = sorted(scores)
    q_level = min(1.0, math.ceil((n + 1) * (1.0 - alpha)) / n)
    idx = min(n - 1, max(0, math.ceil(q_level * n) - 1))
    return float(sorted_s[idx])


class SplitConformalMultiLabelCalibrator:
    """Computes split conformal quantiles and verifies >= (1 - alpha) empirical coverage."""

    def __init__(self, model: CrossFieldCascadeNetV2, device: torch.device):
        self.model = model.to(device).eval()
        self.device = device

    @torch.no_grad()
    def score_records(self, records: List[Dict[str, Any]]) -> Dict[str, List[Tuple[List[float], List[int]]]]:
        cat_data: List[Tuple[List[float], List[int]]] = []
        cur_data: List[Tuple[List[float], List[int]]] = []
        clr_data: List[Tuple[List[float], List[int]]] = []

        batch_size = 64
        for start in range(0, len(records), batch_size):
            chunk = records[start : start + batch_size]
            ngrams_list, morgan_list, ap_list, desc_list = [], [], [], []
            for rec in chunk:
                # Single-field / partial-field view (name + smiles) to match realistic inference
                f_ng = torch.stack([
                    hash_char_trigrams_v2(str(rec.get("name") or "")),
                    hash_char_trigrams_v2(" ".join(rec.get("brand_names") or [])),
                    hash_char_trigrams_v2(""),
                    hash_char_trigrams_v2(""),
                    hash_char_trigrams_v2(str(rec.get("smiles") or "")),
                    hash_char_trigrams_v2(str(rec.get("target") or "")),
                    hash_char_trigrams_v2(str(rec.get("catalyst") or "")),
                    hash_char_trigrams_v2(""),
                ])
                m, a, d = _featurize_mol(
                    str(rec.get("smiles") or ""),
                    rec.get("mw_override"),
                    rec.get("amide_override"),
                )
                ngrams_list.append(f_ng)
                morgan_list.append(m)
                ap_list.append(a)
                desc_list.append(d)

            out = self.model(
                torch.stack(ngrams_list).to(self.device),
                torch.stack(morgan_list).to(self.device),
                torch.stack(ap_list).to(self.device),
                torch.stack(desc_list).to(self.device),
            )
            cat_probs = torch.softmax(out["category_logits"], dim=-1).cpu().tolist()
            cur_probs = torch.sigmoid(out["curriculum_logits"]).cpu().tolist()
            clr_probs = torch.softmax(out["clearance_logits"], dim=-1).cpu().tolist()

            for idx, rec in enumerate(chunk):
                cat = rec.get("category")
                if cat in PRIMARY_CATEGORIES:
                    cat_data.append((cat_probs[idx], [PRIMARY_CATEGORIES.index(cat)]))
                cur_idxs = [CURRICULUM_TAGS.index(c) for c in (rec.get("curricula") or []) if c in CURRICULUM_TAGS]
                if cur_idxs:
                    cur_data.append((cur_probs[idx], cur_idxs))
                clr = rec.get("clearance")
                if clr in CLEARANCE_PATHWAYS_10:
                    clr_data.append((clr_probs[idx], [CLEARANCE_PATHWAYS_10.index(clr)]))

        return {"category": cat_data, "curriculum": cur_data, "clearance": clr_data}

    @staticmethod
    def calibrate_quantiles(scored: Dict[str, List[Tuple[List[float], List[int]]]]) -> Dict[str, Any]:
        quantiles: Dict[str, Any] = {}
        for head, items in scored.items():
            nonconf_scores: List[float] = []
            for probs, true_idxs in items:
                # For multi-label, take worst-case (max) nonconformity among true labels so full true set is covered
                s_i = max(1.0 - probs[t] for t in true_idxs)
                nonconf_scores.append(s_i)
            q95 = _finite_sample_quantile(nonconf_scores, alpha=0.05)
            q90 = _finite_sample_quantile(nonconf_scores, alpha=0.10)
            quantiles[head] = {
                "q_95": round(q95, 6),
                "q_90": round(q90, 6),
                "n_cal": len(nonconf_scores),
            }
        return quantiles

    @staticmethod
    def evaluate_coverage(scored: Dict[str, List[Tuple[List[float], List[int]]]], quantiles: Dict[str, Any]) -> Dict[str, float]:
        cov: Dict[str, float] = {}
        for head, items in scored.items():
            q95 = quantiles[head]["q_95"]
            hits = 0
            avg_size = 0.0
            for probs, true_idxs in items:
                pred_set = [k for k, p in enumerate(probs) if (1.0 - p) <= q95]
                avg_size += len(pred_set)
                if all(t in pred_set for t in true_idxs):
                    hits += 1
            cov[f"{head}_coverage_95"] = hits / max(1, len(items))
            cov[f"{head}_avg_set_size"] = avg_size / max(1, len(items))
        return cov


def main() -> None:
    if not CORPUS_PATH.exists():
        raise FileNotFoundError(f"Missing corpus: {CORPUS_PATH}")
    records = [json.loads(line) for line in CORPUS_PATH.read_text().splitlines() if line.strip()]
    rng = random.Random(42)
    rng.shuffle(records)

    # Split: 70% train (already used), 15% held-out calibration, 15% test evaluation
    n = len(records)
    cal_records = records[int(0.70 * n) : int(0.85 * n)]
    eval_records = records[int(0.85 * n) :]

    device = torch.device("mps" if torch.backends.mps.is_available() else "cpu")
    model = CrossFieldCascadeNetV2()
    if CKPT_PATH.exists():
        model.load_state_dict(torch.load(CKPT_PATH, map_location="cpu", weights_only=True))

    calibrator = SplitConformalMultiLabelCalibrator(model, device)
    cal_scored = calibrator.score_records(cal_records)
    quantiles = calibrator.calibrate_quantiles(cal_scored)
    eval_scored = calibrator.score_records(eval_records)
    coverage = calibrator.evaluate_coverage(eval_scored, quantiles)

    payload = {
        "alpha_95": 0.05,
        "alpha_90": 0.10,
        "quantiles": quantiles,
        "empirical_eval": coverage,
    }
    OUT_CKPT_JSON.parent.mkdir(parents=True, exist_ok=True)
    OUT_BACKEND_JSON.parent.mkdir(parents=True, exist_ok=True)
    OUT_CKPT_JSON.write_text(json.dumps(payload, indent=2))
    OUT_BACKEND_JSON.write_text(json.dumps(payload, indent=2))

    print(json.dumps(payload, indent=2))
    assert coverage["category_coverage_95"] >= 0.95, f"Category coverage < 95%: {coverage}"
    assert coverage["curriculum_coverage_95"] >= 0.95, f"Curriculum coverage < 95%: {coverage}"
    assert coverage["clearance_coverage_95"] >= 0.95, f"Clearance coverage < 95%: {coverage}"
    print("[Conformal Calibrator] Empirical coverage >= 95.0% verified on all heads.")


if __name__ == "__main__":
    main()
