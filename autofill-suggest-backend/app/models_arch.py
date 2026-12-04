"""Self-contained PyTorch architectures for CrossFieldCascadeNet, DOIRankCrossEncoder, and PharmaBioNetV2."""

from __future__ import annotations

import hashlib
import math
import re
from typing import Dict, List, Optional

import torch
import torch.nn as nn
import torch.nn.functional as F

PRIMARY_CATEGORIES: List[str] = [
    "cardiology",
    "neurology",
    "nephrology",
    "oncology",
    "infectious_disease",
    "endocrinology",
    "gastroenterology",
    "pulmonology",
    "immunology",
    "toxicology",
    "anesthesiology",
    "veterinary",
    "pharmaceutical",
    "biochemical",
    "organic_synthesis",
    "polymer",
    "organometallic",
    "photochemistry_benchmark",
]

CURRICULUM_TAGS: List[str] = ["MBBS", "Pharm-D", "DVM", "Chemistry"]

MOA_CLASSES_24: List[str] = [
    "COX_INHIBITION",
    "HMG_COA_REDUCTASE_INHIBITION",
    "VKORC1_VITAMIN_K_ANTAGONISM",
    "FACTOR_XA_DIRECT_INHIBITION",
    "THROMBIN_DIRECT_INHIBITION",
    "BETA_LACTAM_PBP_ACYLATION",
    "ACE_RAAS_BLOCKADE",
    "MINERALOCORTICOID_ANTAGONISM",
    "SGLT2_COTRANSPORTER_INHIBITION",
    "GLP1_INCRETIN_AGONISM",
    "MU_OPIOID_GPCR_MODULATION",
    "NAV_CHANNEL_STATE_BLOCKADE",
    "HERG_KV11_1_CHANNEL_BLOCKADE",
    "DOPAMINE_SEROTONIN_MODULATION",
    "KINASE_SIGNALING_INHIBITION",
    "PROTON_PUMP_COVALENT_BLOCKADE",
    "BRONCHODILATOR_BETA2_AGONISM",
    "CYP450_OXIDATIVE_METABOLISM",
    "NUCLEOPHILIC_SUBSTITUTION_SN1_SN2",
    "PERICYCLIC_CYCLOADDITION",
    "CROSS_COUPLING_CATALYSIS",
    "CONTROLLED_RADICAL_POLYMERIZATION",
    "PHOTOCHEMICAL_EXCITED_STATE",
    "TRANSITION_STATE_BENCHMARK",
]

CYP_ENZYMES: List[str] = [
    "CYP3A4",
    "CYP2D6",
    "CYP2C9",
    "CYP2C19",
    "CYP1A2",
    "CYP2E1",
    "UGT1A1",
    "RENAL_FILTRATION",
]

FIELD_ORDER: List[str] = ["name", "doi", "smiles", "target", "catalyst", "category"]
SPECIES_5: List[str] = ["human", "canine", "feline", "bovine", "equine"]
HIGH_TIER_JOURNALS = {
    "nature",
    "science",
    "cell",
    "the new england journal of medicine",
    "n. engl. j. med.",
    "nejm",
    "lancet",
    "jama",
    "journal of the american chemical society",
    "j. am. chem. soc.",
    "angewandte chemie",
    "chemical reviews",
    "journal of medicinal chemistry",
    "circulation",
    "kidney international",
    "clinical pharmacology & therapeutics",
}


def hash_char_trigrams(text: str, num_buckets: int = 1024) -> torch.Tensor:
    vec = torch.zeros(num_buckets, dtype=torch.float32)
    s = f" {text.lower().strip()} "
    if not s.strip():
        return vec
    for i in range(max(1, len(s) - 2)):
        gram = s[i : i + 3]
        idx = int(hashlib.md5(gram.encode("utf-8")).hexdigest()[:8], 16) % num_buckets
        vec[idx] += 1.0
    for tok in text.lower().replace("-", " ").replace("_", " ").split():
        if len(tok) >= 2:
            idx = int(hashlib.md5(f"w:{tok}".encode("utf-8")).hexdigest()[:8], 16) % num_buckets
            vec[idx] += 1.5
    norm = vec.norm(p=2)
    if norm > 0:
        vec = vec / norm
    return vec


class CrossFieldCascadeNet(nn.Module):
    def __init__(self, fp_dim: int = 2048, ngram_dim: int = 1024, d_model: int = 128, num_heads: int = 4):
        super().__init__()
        self.fp_dim = fp_dim
        self.ngram_dim = ngram_dim
        self.d_model = d_model

        self.fp_encoder = nn.Sequential(
            nn.Linear(fp_dim, 160),
            nn.LayerNorm(160),
            nn.SiLU(),
            nn.Dropout(0.15),
            nn.Linear(160, d_model),
            nn.LayerNorm(d_model),
        )
        self.text_encoder = nn.Sequential(
            nn.Linear(ngram_dim, 128),
            nn.LayerNorm(128),
            nn.SiLU(),
            nn.Linear(128, d_model),
        )
        self.field_pos_emb = nn.Parameter(torch.randn(1, len(FIELD_ORDER) + 1, d_model) * 0.02)
        self.attn = nn.MultiheadAttention(embed_dim=d_model, num_heads=num_heads, dropout=0.1, batch_first=True)
        self.norm1 = nn.LayerNorm(d_model)
        self.ffn = nn.Sequential(
            nn.Linear(d_model, d_model * 2),
            nn.SiLU(),
            nn.Dropout(0.1),
            nn.Linear(d_model * 2, d_model),
        )
        self.norm2 = nn.LayerNorm(d_model)
        self.fusion = nn.Sequential(
            nn.Linear(d_model * 2, d_model),
            nn.LayerNorm(d_model),
            nn.SiLU(),
        )
        self.category_head = nn.Linear(d_model, len(PRIMARY_CATEGORIES))
        self.curriculum_head = nn.Linear(d_model, len(CURRICULUM_TAGS))
        self.moa_head = nn.Linear(d_model, len(MOA_CLASSES_24))
        self.cyp_head = nn.Linear(d_model, len(CYP_ENZYMES))
        self.lookup_proj = nn.Linear(d_model, d_model)

    def forward(self, field_ngrams: torch.Tensor, morgan_fp: torch.Tensor) -> Dict[str, torch.Tensor]:
        fp_emb = self.fp_encoder(morgan_fp)
        txt_emb = self.text_encoder(field_ngrams)
        seq = torch.cat([fp_emb.unsqueeze(1), txt_emb], dim=1) + self.field_pos_emb
        attn_out, _ = self.attn(seq, seq, seq)
        seq = self.norm1(seq + attn_out)
        seq = self.norm2(seq + self.ffn(seq))
        pooled = seq.mean(dim=1)
        fused = self.fusion(torch.cat([pooled, fp_emb], dim=-1))
        return {
            "category_logits": self.category_head(fused),
            "curriculum_logits": self.curriculum_head(fused),
            "moa_logits": self.moa_head(fused),
            "cyp_logits": self.cyp_head(fused),
            "lookup_embedding": F.normalize(self.lookup_proj(fused), p=2, dim=-1),
        }

    @torch.no_grad()
    def predict_fields(self, fields: Dict[str, Optional[str]], morgan_fp_vec: Optional[torch.Tensor] = None) -> Dict[str, object]:
        self.eval()
        ngrams = torch.stack(
            [hash_char_trigrams(fields.get(k) or "", self.ngram_dim) for k in FIELD_ORDER],
            dim=0,
        ).unsqueeze(0)
        if morgan_fp_vec is None:
            morgan_fp_vec = torch.zeros(1, self.fp_dim, dtype=torch.float32)
        elif morgan_fp_vec.dim() == 1:
            morgan_fp_vec = morgan_fp_vec.unsqueeze(0)

        out = self.forward(ngrams, morgan_fp_vec)
        cat_probs = F.softmax(out["category_logits"], dim=-1)[0]
        top_cats = sorted(
            [(PRIMARY_CATEGORIES[i], round(float(cat_probs[i]), 4)) for i in range(len(PRIMARY_CATEGORIES))],
            key=lambda x: x[1],
            reverse=True,
        )
        curr_probs = torch.sigmoid(out["curriculum_logits"])[0]
        curricula = [CURRICULUM_TAGS[i] for i in range(len(CURRICULUM_TAGS)) if float(curr_probs[i]) >= 0.45] or ["Chemistry"]
        moa_probs = F.softmax(out["moa_logits"], dim=-1)[0]
        moa_idx = int(torch.argmax(moa_probs).item())
        cyp_probs = torch.sigmoid(out["cyp_logits"])[0]
        cyps = [{"enzyme": CYP_ENZYMES[i], "prob": round(float(cyp_probs[i]), 4)} for i in range(len(CYP_ENZYMES)) if float(cyp_probs[i]) >= 0.40]
        return {
            "primary_category": top_cats[0][0],
            "category_confidence": top_cats[0][1],
            "top_categories": [{"category": c, "confidence": p} for c, p in top_cats[:3]],
            "curriculum_tags": curricula,
            "predicted_moa": MOA_CLASSES_24[moa_idx],
            "moa_confidence": round(float(moa_probs[moa_idx]), 4),
            "predicted_cyps": cyps,
            "lookup_embedding": out["lookup_embedding"][0],
        }


class DOIRankCrossEncoder(nn.Module):
    def __init__(self, input_dim: int = 8, hidden_dim: int = 128):
        super().__init__()
        self.net = nn.Sequential(
            nn.Linear(input_dim, hidden_dim),
            nn.LayerNorm(hidden_dim),
            nn.SiLU(),
            nn.Dropout(0.1),
            nn.Linear(hidden_dim, hidden_dim),
            nn.SiLU(),
            nn.Linear(hidden_dim, 64),
            nn.SiLU(),
            nn.Linear(64, 1),
        )

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        return torch.sigmoid(self.net(x)).squeeze(-1)

    @staticmethod
    def featurize(query_text: str, candidate: Dict[str, object]) -> torch.Tensor:
        q_tokens = set(re.findall(r"[a-z0-9]{2,}", query_text.lower()))
        title = str(candidate.get("title") or "").lower()
        journal = str(candidate.get("journal") or "").lower()
        doi = str(candidate.get("doi") or "").lower()
        t_tokens = set(re.findall(r"[a-z0-9]{2,}", f"{title} {journal}"))

        overlap = len(q_tokens & t_tokens) / max(1, len(q_tokens))
        exact_substr = 1.0 if (query_text.strip().lower() in title and len(query_text.strip()) >= 3) else 0.0
        citations = float(candidate.get("citation_count") or 0.0)
        log_cit = min(1.0, math.log1p(max(0.0, citations)) / 10.0)
        year = float(candidate.get("year") or 2020)
        recency = max(0.0, min(1.0, (year - 1970.0) / 60.0))
        is_high_tier = 1.0 if any(j in journal for j in HIGH_TIER_JOURNALS) else 0.0
        has_valid_doi = 1.0 if doi.startswith("10.") and "/" in doi else 0.0
        title_len_norm = min(1.0, len(title) / 180.0)
        source_bonus = 1.0 if candidate.get("source") in ("curated", "crossref", "openalex") else 0.6
        return torch.tensor(
            [overlap, exact_substr, log_cit, recency, is_high_tier, has_valid_doi, title_len_norm, source_bonus],
            dtype=torch.float32,
        )

    @torch.no_grad()
    def rank_candidates(self, query_text: str, candidates: List[Dict[str, object]]) -> List[Dict[str, object]]:
        if not candidates:
            return []
        self.eval()
        feats = torch.stack([self.featurize(query_text, c) for c in candidates], dim=0)
        scores = self.forward(feats).tolist()
        ranked = []
        for cand, sc in zip(candidates, scores):
            item = dict(cand)
            item["rank_score"] = round(float(sc), 4)
            ranked.append(item)
        ranked.sort(key=lambda x: x["rank_score"], reverse=True)
        return ranked


class PharmaBioNetV2(nn.Module):
    def __init__(self, input_dim: int = 32, hidden_dim: int = 192, num_moa: int = 24):
        super().__init__()
        self.encoder = nn.Sequential(
            nn.Linear(input_dim, hidden_dim),
            nn.LayerNorm(hidden_dim),
            nn.SiLU(),
            nn.Dropout(0.15),
            nn.Linear(hidden_dim, hidden_dim),
            nn.LayerNorm(hidden_dim),
            nn.SiLU(),
            nn.Linear(hidden_dim, hidden_dim),
            nn.LayerNorm(hidden_dim),
            nn.SiLU(),
        )
        self.moa_head = nn.Sequential(nn.Linear(hidden_dim, 96), nn.SiLU(), nn.Linear(96, num_moa))
        self.adme_head = nn.Sequential(nn.Linear(hidden_dim, 96), nn.SiLU(), nn.Linear(96, 3))
        self.species_tox_head = nn.Sequential(nn.Linear(hidden_dim, 64), nn.SiLU(), nn.Linear(64, len(SPECIES_5)))
        self.ea_head = nn.Sequential(nn.Linear(hidden_dim, 64), nn.SiLU(), nn.Linear(64, 1))

    def forward(self, x: torch.Tensor) -> Dict[str, torch.Tensor]:
        h = self.encoder(x)
        adme_raw = self.adme_head(h)
        return {
            "moa_logits": self.moa_head(h),
            "bioavailability_pct": torch.sigmoid(adme_raw[:, 0]) * 100.0,
            "vd_l_kg": F.softplus(adme_raw[:, 1]) + 0.05,
            "t_half_hr": F.softplus(adme_raw[:, 2]) + 0.2,
            "species_tox_logits": self.species_tox_head(h),
            "ea_kcal_mol": F.softplus(self.ea_head(h).squeeze(-1)) + 4.0,
        }

    @torch.no_grad()
    def predict_adme(self, desc_vec: torch.Tensor) -> Dict[str, object]:
        self.eval()
        if desc_vec.dim() == 1:
            desc_vec = desc_vec.unsqueeze(0)
        out = self.forward(desc_vec)
        tox_probs = torch.sigmoid(out["species_tox_logits"])[0].tolist()
        return {
            "bioavailability_pct": round(float(out["bioavailability_pct"][0]), 1),
            "vd_l_kg": round(float(out["vd_l_kg"][0]), 2),
            "t_half_hr": round(float(out["t_half_hr"][0]), 1),
            "baseline_ea_kcal_mol": round(float(out["ea_kcal_mol"][0]), 2),
            "species_toxicity_risks": {sp: round(float(p), 3) for sp, p in zip(SPECIES_5, tox_probs)},
        }
