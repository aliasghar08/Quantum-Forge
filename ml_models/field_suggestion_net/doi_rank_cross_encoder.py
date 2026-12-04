#!/usr/bin/env python3
"""
DOIRankCrossEncoder: Lightweight Pairwise DOI Relevance & Authority Scorer
---------------------------------------------------------------------------
Scores candidate DOIs from CrossRef, OpenAlex, and Europe PMC against partial
user query fields using lexical/semantic overlap, journal impact tier, and
log(1 + citation_count).
"""

from __future__ import annotations

import math
import re
from typing import Dict, List
import torch
import torch.nn as nn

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


class DOIRankCrossEncoder(nn.Module):
    """~65K parameter MLP scoring candidate DOI metadata relevance."""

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
