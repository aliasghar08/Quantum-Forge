#!/usr/bin/env python3
"""
PharmaBioNet-v2: Upgraded Multi-Task Pharmacology, ADME & Activation Barrier Model
--------------------------------------------------------------------------------
Extends PharmaBioNet-v1 (32 physicochemical/RDKit descriptors) to ~185K params
predicting:
  1. 24 Mechanism-of-Action (MoA) classes
  2. Quantitative ADME: bioavailability (%), Vd (L/kg), half-life t1/2 (hr)
  3. 5-Species Toxicity Risk [Human, Canine, Feline, Bovine, Equine]
  4. Baseline Activation Barrier Ea (kcal/mol)
"""

from __future__ import annotations

from typing import Dict, List
import torch
import torch.nn as nn
import torch.nn.functional as F

SPECIES_5: List[str] = ["human", "canine", "feline", "bovine", "equine"]


class PharmaBioNetV2(nn.Module):
    """~185K parameter multi-task pharmacology & ADME predictor."""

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
        self.moa_head = nn.Sequential(
            nn.Linear(hidden_dim, 96),
            nn.SiLU(),
            nn.Linear(96, num_moa),
        )
        # ADME outputs: [bioavailability_pct (0..100), vd_l_kg (0.05..20), t_half_hr (0.1..120)]
        self.adme_head = nn.Sequential(
            nn.Linear(hidden_dim, 96),
            nn.SiLU(),
            nn.Linear(96, 3),
        )
        self.species_tox_head = nn.Sequential(
            nn.Linear(hidden_dim, 64),
            nn.SiLU(),
            nn.Linear(64, len(SPECIES_5)),
        )
        self.ea_head = nn.Sequential(
            nn.Linear(hidden_dim, 64),
            nn.SiLU(),
            nn.Linear(64, 1),
        )

    def forward(self, x: torch.Tensor) -> Dict[str, torch.Tensor]:
        h = self.encoder(x)
        adme_raw = self.adme_head(h)
        bioavail = torch.sigmoid(adme_raw[:, 0]) * 100.0
        vd = F.softplus(adme_raw[:, 1]) + 0.05
        t_half = F.softplus(adme_raw[:, 2]) + 0.2
        ea = F.softplus(self.ea_head(h).squeeze(-1)) + 4.0

        return {
            "moa_logits": self.moa_head(h),
            "bioavailability_pct": bioavail,
            "vd_l_kg": vd,
            "t_half_hr": t_half,
            "species_tox_logits": self.species_tox_head(h),
            "ea_kcal_mol": ea,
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
            "species_toxicity_risks": {
                sp: round(float(p), 3) for sp, p in zip(SPECIES_5, tox_probs)
            },
        }
