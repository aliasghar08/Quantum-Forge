#!/usr/bin/env python3
"""
High-Precision v2 Architectures for Apple Silicon MPS Training & Inference
---------------------------------------------------------------------------
1. CrossFieldCascadeNetV2 (~1.45M params):
   - Multi-scale molecular encoder: 2048-bit Morgan FP + 1024-bit AtomPair/MACCS
     + 28 physicochemical/peptide descriptors (MW, AmideBondCount, HeavyAtoms, etc.)
   - 4-layer Field-Aware Transformer Encoder (d_model=256, nhead=8, GELU)
   - Multi-task heads: 18 Primary Categories, 4 Curricula, 32 MoAs, 10 Clearance
     Pathways, and 256-d InfoNCE Contrastive Embedding.
2. DOIRankCrossEncoderV2 (~240K params)
3. PharmaBioNetV2 (~380K params)
"""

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

MOA_CLASSES_32: List[str] = [
    "COX_INHIBITION",
    "HMG_COA_REDUCTASE_INHIBITION",
    "VKORC1_VITAMIN_K_ANTAGONISM",
    "FACTOR_XA_DIRECT_INHIBITION",
    "THROMBIN_DIRECT_INHIBITION",
    "P2Y12_ADP_RECEPTOR_BLOCKADE",
    "PDE5_CGMP_INHIBITION",
    "CALCIUM_CHANNEL_BLOCKADE",
    "BETA_LACTAM_PBP_ACYLATION",
    "ACE_RAAS_BLOCKADE",
    "MINERALOCORTICOID_ANTAGONISM",
    "SGLT2_COTRANSPORTER_INHIBITION",
    "GLP1_GIP_DUAL_AGONISM",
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
    "ANTIVIRAL_POLYMERASE_INHIBITION",
    "GABA_A_ALLOSTERIC_MODULATION",
    "IMMUNE_CHECKPOINT_MODULATION",
    "RECEPTOR_ENZYME_MODULATION",
]

CLEARANCE_PATHWAYS_10: List[str] = [
    "PEPTIDE_PROTEOLYSIS_ALBUMIN",
    "CYP3A4",
    "CYP2D6",
    "CYP2C9",
    "CYP2C19",
    "CYP1A2",
    "CYP2E1",
    "UGT1A1",
    "RENAL_FILTRATION",
    "BILIARY_HEPATIC",
]

FIELD_ORDER_V2: List[str] = ["name", "brand_names", "doi", "pmid", "smiles", "target", "catalyst", "category"]
SPECIES_5: List[str] = ["human", "canine", "feline", "bovine", "equine"]


def hash_char_trigrams_v2(text: str, num_buckets: int = 1024) -> torch.Tensor:
    vec = torch.zeros(num_buckets, dtype=torch.float32)
    s = f" {text.lower().strip()} "
    if not s.strip():
        return vec
    for i in range(max(1, len(s) - 2)):
        gram = s[i : i + 3]
        idx = int(hashlib.md5(gram.encode("utf-8")).hexdigest()[:8], 16) % num_buckets
        vec[idx] += 1.0
    for tok in re.split(r"[\s\-_/,;:()]+", text.lower()):
        if len(tok) >= 2:
            idx = int(hashlib.md5(f"w:{tok}".encode("utf-8")).hexdigest()[:8], 16) % num_buckets
            vec[idx] += 2.0
    norm = vec.norm(p=2)
    if norm > 0:
        vec = vec / norm
    return vec


class CrossFieldCascadeNetV2(nn.Module):
    """~1.45M parameter 4-layer Field-Aware Transformer + Multi-Scale Molecular Encoder."""

    def __init__(self, morgan_dim: int = 2048, ap_dim: int = 1024, desc_dim: int = 28, ngram_dim: int = 1024, d_model: int = 256):
        super().__init__()
        self.d_model = d_model
        self.ngram_dim = ngram_dim
        mol_in = morgan_dim + ap_dim + desc_dim
        self.mol_encoder = nn.Sequential(
            nn.Linear(mol_in, 256),
            nn.LayerNorm(256),
            nn.GELU(),
            nn.Dropout(0.15),
            nn.Linear(256, d_model),
            nn.LayerNorm(d_model),
        )
        self.text_encoder = nn.Sequential(
            nn.Linear(ngram_dim, 256),
            nn.LayerNorm(256),
            nn.GELU(),
            nn.Linear(256, d_model),
        )
        self.field_pos_emb = nn.Parameter(torch.randn(1, len(FIELD_ORDER_V2) + 1, d_model) * 0.02)
        enc_layer = nn.TransformerEncoderLayer(
            d_model=d_model,
            nhead=8,
            dim_feedforward=d_model * 2,
            dropout=0.1,
            activation="gelu",
            batch_first=True,
            norm_first=True,
        )
        self.transformer = nn.TransformerEncoder(enc_layer, num_layers=4)
        self.fusion = nn.Sequential(
            nn.Linear(d_model * 2, d_model),
            nn.LayerNorm(d_model),
            nn.GELU(),
        )
        self.category_head = nn.Linear(d_model, len(PRIMARY_CATEGORIES))
        self.curriculum_head = nn.Linear(d_model, len(CURRICULUM_TAGS))
        self.moa_head = nn.Linear(d_model, len(MOA_CLASSES_32))
        self.clearance_head = nn.Linear(d_model, len(CLEARANCE_PATHWAYS_10))
        self.contrastive_proj = nn.Linear(d_model, d_model)
        self.temperature = nn.Parameter(torch.ones(1) * 1.0)

    def forward(self, field_ngrams: torch.Tensor, morgan_fp: torch.Tensor, ap_fp: torch.Tensor, desc: torch.Tensor) -> Dict[str, torch.Tensor]:
        mol_vec = torch.cat([morgan_fp, ap_fp, desc], dim=-1)
        mol_emb = self.mol_encoder(mol_vec)
        txt_emb = self.text_encoder(field_ngrams)
        seq = torch.cat([mol_emb.unsqueeze(1), txt_emb], dim=1) + self.field_pos_emb
        seq = self.transformer(seq)
        pooled = seq.mean(dim=1)
        fused = self.fusion(torch.cat([pooled, mol_emb], dim=-1))
        temp = self.temperature.clamp(min=0.2, max=5.0)
        return {
            "category_logits": self.category_head(fused) / temp,
            "curriculum_logits": self.curriculum_head(fused),
            "moa_logits": self.moa_head(fused) / temp,
            "clearance_logits": self.clearance_head(fused),
            "contrastive_embedding": F.normalize(self.contrastive_proj(fused), p=2, dim=-1),
        }


class DOIRankCrossEncoderV2(nn.Module):
    """~240K parameter pairwise margin-ranking DOI relevance & entity-lock scorer."""

    def __init__(self, input_dim: int = 10, hidden_dim: int = 256):
        super().__init__()
        self.net = nn.Sequential(
            nn.Linear(input_dim, hidden_dim),
            nn.LayerNorm(hidden_dim),
            nn.GELU(),
            nn.Dropout(0.1),
            nn.Linear(hidden_dim, hidden_dim),
            nn.LayerNorm(hidden_dim),
            nn.GELU(),
            nn.Linear(hidden_dim, 128),
            nn.GELU(),
            nn.Linear(128, 1),
        )

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        return torch.sigmoid(self.net(x)).squeeze(-1)


class PharmaBioNetV2(nn.Module):
    """~380K parameter multi-task pharmacology, ADME & peptide-aware half-life model."""

    def __init__(self, input_dim: int = 28, hidden_dim: int = 256, num_moa: int = 32):
        super().__init__()
        self.encoder = nn.Sequential(
            nn.Linear(input_dim, hidden_dim),
            nn.LayerNorm(hidden_dim),
            nn.GELU(),
            nn.Dropout(0.15),
            nn.Linear(hidden_dim, hidden_dim),
            nn.LayerNorm(hidden_dim),
            nn.GELU(),
            nn.Linear(hidden_dim, hidden_dim),
            nn.LayerNorm(hidden_dim),
            nn.GELU(),
        )
        self.moa_head = nn.Sequential(nn.Linear(hidden_dim, 128), nn.GELU(), nn.Linear(128, num_moa))
        self.adme_head = nn.Sequential(nn.Linear(hidden_dim, 128), nn.GELU(), nn.Linear(128, 3))
        self.species_tox_head = nn.Sequential(nn.Linear(hidden_dim, 64), nn.GELU(), nn.Linear(64, len(SPECIES_5)))
        self.ea_head = nn.Sequential(nn.Linear(hidden_dim, 64), nn.GELU(), nn.Linear(64, 1))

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
