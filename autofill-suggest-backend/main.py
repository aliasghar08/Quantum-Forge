"""Standalone FastAPI microservice for Quantum Forge Entity-Locked Autofill (quantum-forge-autofill v3)."""

from __future__ import annotations

from typing import Any, Dict, Optional

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

from app.cascade_engine import CascadeAutofillEngine
from app.clinical_validator import ClinicalDossierValidator
from app.resilience_cache import log_autofill_feedback

app = FastAPI(
    title="Quantum Forge Entity-Locked & Conformal Autofill Microservice",
    version="4.0.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=[
        "https://quantumforgeapp.com",
        "https://quantom-forge.web.app",
        "https://quantom-forge.firebaseapp.com",
        "http://localhost:8080",
        "http://127.0.0.1:8080",
        "*",
    ],
    allow_methods=["*"],
    allow_headers=["*"],
)

engine = CascadeAutofillEngine()


class AutofillSuggestRequest(BaseModel):
    mode: str = Field(default="medication", pattern="^(medication|reaction)$")
    trigger_field: str = Field(default="name")
    fields: Dict[str, Optional[str]] = Field(default_factory=dict)
    include_xyz: bool = Field(default=False)
    allow_external: bool = Field(default=True)


class FromDoiRequest(BaseModel):
    doi: str
    mode: str = Field(default="medication", pattern="^(medication|reaction)$")
    include_xyz: bool = Field(default=True)
    allow_external: bool = Field(default=True)
    expected_hint: Optional[str] = None


class DoiSuggestRequest(BaseModel):
    query: str
    fields: Dict[str, Optional[str]] = Field(default_factory=dict)
    allow_external: bool = Field(default=True)


class AdmePredictRequest(BaseModel):
    smiles: str


class FeedbackRequest(BaseModel):
    mode: str = Field(default="medication", pattern="^(medication|reaction)$")
    entity_name: str = ""
    field_name: str
    suggested_value: Optional[str] = None
    user_value: str


@app.get("/health")
@app.get("/api/autofill/health")
async def health():
    return {
        "status": "ok",
        "service": "quantum-forge-autofill",
        "version": "4.0.0",
        "entity_locked": True,
        "doi_first_verified": True,
        "inchikey_anchored": True,
        "conformal_calibrated": True,
        "coverage_guarantee": 0.95,
        "models": ["CrossFieldCascadeNetV2", "DOIRankCrossEncoderV2", "PharmaBioNetV2"],
    }


@app.post("/api/autofill/from-doi")
async def autofill_from_doi(req: FromDoiRequest):
    res = await engine.hydrate_from_doi(
        doi=req.doi,
        mode=req.mode,
        include_xyz=req.include_xyz,
        allow_external=req.allow_external,
        expected_hint=req.expected_hint,
    )
    if res.get("blocked"):
        raise HTTPException(status_code=400, detail=res.get("verification_error", "Blocked query"))
    return res


@app.post("/api/autofill/suggest")
async def autofill_suggest(req: AutofillSuggestRequest):
    res = await engine.suggest(
        mode=req.mode,
        trigger_field=req.trigger_field,
        fields=req.fields,
        include_xyz=req.include_xyz,
        allow_external=req.allow_external,
    )
    if res.get("blocked"):
        raise HTTPException(status_code=400, detail=res.get("reason", "Blocked query"))
    return res


@app.post("/api/autofill/suggest-doi")
async def autofill_suggest_doi(req: DoiSuggestRequest):
    fields = dict(req.fields)
    if req.query and not fields.get("name"):
        fields["name"] = req.query
    res = await engine.suggest(
        mode="reaction",
        trigger_field="name",
        fields=fields,
        include_xyz=False,
        allow_external=req.allow_external,
    )
    return {"suggested_dois": res.get("suggested_dois", [])}


@app.post("/api/autofill/predict-adme")
async def autofill_predict_adme(req: AdmePredictRequest):
    return engine.predict_adme_only(req.smiles)


@app.post("/api/autofill/validate")
async def autofill_validate(payload: Dict[str, Any]):
    return ClinicalDossierValidator.validate(payload)


@app.post("/api/autofill/feedback")
async def autofill_feedback(req: FeedbackRequest):
    return log_autofill_feedback(req.model_dump())
