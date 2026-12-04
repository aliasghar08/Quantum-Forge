#!/usr/bin/env python3
"""
CrossFieldCascadeNet: Bidirectional Cross-Field Suggestion & Classification Model
--------------------------------------------------------------------------------
Encodes any partial subset of modal fields:
  (name, doi, smiles, target, catalyst, category)
using:
  1. 2048-bit RDKit Morgan Fingerprint encoder
  2. Hashed character 3-gram & clinical subword token encoder with cross-field
     multi-head self-attention
Multi-task heads:
  1. 18 Primary Categories
  2. 4 Multi-Curriculum Tags (MBBS, Pharm-D, DVM, Chemistry)
  3. 24 Mechanism-of-Action (MoA) classes
  4. 8 Primary CYP450 / Clearance pathways
  5. 128-d L2-normalized dense lookup embedding
"""

from __future__ import annotations

import hashlib
from typing import Dict, List, Optional
import torch
import torch.nn as nn
import torch.nn.functional as F

PRIMARY_CATEGORIES: List[str] = [
    # Clinical Specialties (11)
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
    # Veterinary & Pharmaceutical (2)
    "veterinary",
    "pharmaceutical",
    # Chemical & Computational Sciences (5)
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


def hash_char_trigrams(text: str, num_buckets: int = 1024) -> torch.Tensor:
    """Computes an L2-normalized hashed character 3-gram + word-prefix bag vector."""
    vec = torch.zeros(num_buckets, dtype=torch.float32)
    s = f" {text.lower().strip()} "
    if len(s.strip()) == 0:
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
    """~480K parameter multi-task cross-field attention network."""

    def __init__(
        self,
        fp_dim: int = 2048,
        ngram_dim: int = 1024,
        d_model: int = 128,
        num_heads: int = 4,
    ):
        super().__init__()
        self.fp_dim = fp_dim
        self.ngram_dim = ngram_dim
        self.d_model = d_model

        # 2048-bit Morgan FP encoder
        self.fp_encoder = nn.Sequential(
            nn.Linear(fp_dim, 160),
            nn.LayerNorm(160),
            nn.SiLU(),
            nn.Dropout(0.15),
            nn.Linear(160, d_model),
            nn.LayerNorm(d_model),
        )

        # Hashed 3-gram subword encoder shared across 6 field slots
        self.text_encoder = nn.Sequential(
            nn.Linear(ngram_dim, 128),
            nn.LayerNorm(128),
            nn.SiLU(),
            nn.Linear(128, d_model),
        )
        self.field_pos_emb = nn.Parameter(torch.randn(1, len(FIELD_ORDER) + 1, d_model) * 0.02)
        self.attn = nn.MultiheadAttention(
            embed_dim=d_model, num_heads=num_heads, dropout=0.1, batch_first=True
        )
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

        # Multi-task heads
        self.category_head = nn.Linear(d_model, len(PRIMARY_CATEGORIES))
        self.curriculum_head = nn.Linear(d_model, len(CURRICULUM_TAGS))
        self.moa_head = nn.Linear(d_model, len(MOA_CLASSES_24))
        self.cyp_head = nn.Linear(d_model, len(CYP_ENZYMES))
        self.lookup_proj = nn.Linear(d_model, d_model)

    def forward(self, field_ngrams: torch.Tensor, morgan_fp: torch.Tensor) -> Dict[str, torch.Tensor]:
        """
        Args:
            field_ngrams: (B, 6, 1024) hashed 3-gram vectors for the 6 fields
            morgan_fp:    (B, 2048) RDKit Morgan fingerprint (zeros if SMILES absent)
        """
        bsz = field_ngrams.shape[0]
        fp_emb = self.fp_encoder(morgan_fp)  # (B, d_model)
        txt_emb = self.text_encoder(field_ngrams)  # (B, 6, d_model)

        # Prepend FP token as slot 0 so attention fuses structure + partial text
        seq = torch.cat([fp_emb.unsqueeze(1), txt_emb], dim=1) + self.field_pos_emb
        attn_out, _ = self.attn(seq, seq, seq)
        seq = self.norm1(seq + attn_out)
        seq = self.norm2(seq + self.ffn(seq))

        # Pool across non-zero text tokens + structure token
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
    def predict_fields(
        self,
        fields: Dict[str, Optional[str]],
        morgan_fp_vec: Optional[torch.Tensor] = None,
    ) -> Dict[str, object]:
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
        curricula = [
            CURRICULUM_TAGS[i]
            for i in range(len(CURRICULUM_TAGS))
            if float(curr_probs[i]) >= 0.45
        ] or ["Chemistry"]

        moa_probs = F.softmax(out["moa_logits"], dim=-1)[0]
        moa_idx = int(torch.argmax(moa_probs).item())

        cyp_probs = torch.sigmoid(out["cyp_logits"])[0]
        cyps = [
            {"enzyme": CYP_ENZYMES[i], "prob": round(float(cyp_probs[i]), 4)}
            for i in range(len(CYP_ENZYMES))
            if float(cyp_probs[i]) >= 0.40
        ]

        return {
            "primary_category": top_cats[0][0],
            "category_confidence": top_cats[0][1],
            "top_categories": [{"category": c, "confidence": p} for c, p in top_cats[:3]],
            "curriculum_tags": curricula,
            "predicted_moa": MOA_CLASSES_24[moa_idx],
            "moa_confidence": round(float(moa_probs[moa_idx]), 4),
            "predicted_cyps": cyps,
            "lookup_embedding": out["lookup_embedding"][0].tolist(),
        }
