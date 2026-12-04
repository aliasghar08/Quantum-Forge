"""
Phase 3: Per-Registry Circuit Breakers, Jitter Retries & Firestore Read-Through Cache
-------------------------------------------------------------------------------------
Protects upstream registries (PubChem, ChEMBL, OpenFDA, RxNorm, UniChem, RCSB PDB,
CrossRef, OpenAlex, Europe PMC, NCBI) with per-host circuit breakers, exponential
jitter retries (max_retries=2), and a Firestore read-through cache (_autofill_cache)
plus _autofill_feedback logging.
"""

from __future__ import annotations

import asyncio
import hashlib
import random
import time
from typing import Any, Dict, Optional
from urllib.parse import urlparse

import httpx

try:
    from google.cloud import firestore  # type: ignore
except Exception:  # pragma: no cover
    firestore = None


class HostCircuitBreaker:
    """Simple per-host circuit breaker: opens after N consecutive failures for cooldown_s."""

    def __init__(self, failure_threshold: int = 4, cooldown_s: float = 45.0):
        self.failure_threshold = failure_threshold
        self.cooldown_s = cooldown_s
        self._failures: Dict[str, int] = {}
        self._open_until: Dict[str, float] = {}

    def is_open(self, host: str) -> bool:
        until = self._open_until.get(host, 0.0)
        if until and time.monotonic() < until:
            return True
        if until and time.monotonic() >= until:
            self._open_until.pop(host, None)
            self._failures[host] = 0
        return False

    def record_success(self, host: str) -> None:
        self._failures[host] = 0
        self._open_until.pop(host, None)

    def record_failure(self, host: str) -> None:
        cnt = self._failures.get(host, 0) + 1
        self._failures[host] = cnt
        if cnt >= self.failure_threshold:
            self._open_until[host] = time.monotonic() + self.cooldown_s


_CIRCUIT = HostCircuitBreaker()
_LOCAL_CACHE: Dict[str, tuple[float, Any]] = {}
_LOCAL_FEEDBACK: list[Dict[str, Any]] = []
_FS_CLIENT: Any = None


def _get_firestore_client():
    global _FS_CLIENT
    if _FS_CLIENT is not None:
        return _FS_CLIENT
    if firestore is None:
        return None
    try:
        _FS_CLIENT = firestore.Client()
        return _FS_CLIENT
    except Exception:
        return None


def make_cache_key(prefix: str, raw: str) -> str:
    digest = hashlib.sha256(f"{prefix}:{raw}".encode("utf-8")).hexdigest()[:24]
    return f"{prefix}_{digest}"


def cache_get(cache_key: str, ttl_seconds: int = 86400) -> Optional[Any]:
    now = time.time()
    hit = _LOCAL_CACHE.get(cache_key)
    if hit and (now - hit[0]) < ttl_seconds:
        return hit[1]
    db = _get_firestore_client()
    if db is not None:
        try:
            snap = db.collection("_autofill_cache").document(cache_key).get()
            if snap.exists:
                data = snap.to_dict() or {}
                ts = float(data.get("ts") or 0.0)
                if (now - ts) < ttl_seconds and "payload" in data:
                    _LOCAL_CACHE[cache_key] = (ts, data["payload"])
                    return data["payload"]
        except Exception:
            pass
    return None


def cache_set(cache_key: str, payload: Any) -> None:
    now = time.time()
    _LOCAL_CACHE[cache_key] = (now, payload)
    if len(_LOCAL_CACHE) > 512:
        # Evict oldest entry
        oldest = min(_LOCAL_CACHE.items(), key=lambda kv: kv[1][0])[0]
        _LOCAL_CACHE.pop(oldest, None)
    db = _get_firestore_client()
    if db is not None:
        try:
            db.collection("_autofill_cache").document(cache_key).set(
                {"ts": now, "payload": payload},
                merge=True,
            )
        except Exception:
            pass


def log_autofill_feedback(entry: Dict[str, Any]) -> Dict[str, Any]:
    record = {**entry, "ts": time.time()}
    _LOCAL_FEEDBACK.append(record)
    if len(_LOCAL_FEEDBACK) > 500:
        _LOCAL_FEEDBACK.pop(0)
    db = _get_firestore_client()
    stored_firestore = False
    if db is not None:
        try:
            db.collection("_autofill_feedback").add(record)
            stored_firestore = True
        except Exception:
            pass
    return {"recorded": True, "stored_firestore": stored_firestore}


async def resilient_request(
    client: httpx.AsyncClient,
    method: str,
    url: str,
    *,
    params: Optional[Dict[str, Any]] = None,
    json_body: Optional[Dict[str, Any]] = None,
    timeout: float = 10.0,
    max_retries: int = 2,
) -> Optional[httpx.Response]:
    host = urlparse(url).netloc.lower()
    if _CIRCUIT.is_open(host):
        return None
    for attempt in range(max_retries + 1):
        try:
            if method.upper() == "POST":
                resp = await client.post(url, params=params, json=json_body, timeout=timeout)
            else:
                resp = await client.get(url, params=params, timeout=timeout)
            if resp.status_code < 500 and resp.status_code != 429:
                _CIRCUIT.record_success(host)
                return resp
            _CIRCUIT.record_failure(host)
        except Exception:
            _CIRCUIT.record_failure(host)
        if attempt < max_retries:
            await asyncio.sleep((0.25 * (2**attempt)) + random.uniform(0.02, 0.12))
    return None
