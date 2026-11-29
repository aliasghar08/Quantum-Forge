#!/usr/bin/env python3
"""
Quantum Forge - Materialized Rollup Counters Sync Engine (v1.0)
--------------------------------------------------------------
Aggregates exact server-side document counts across Firestore /library and /medications
using Firestore runAggregationQuery REST RPCs (1 RPC per aggregate, 0 docs downloaded).
Saves the aggregated rollups to `_metadata/library_stats` (and dual-writes `metadata/category_counts`).

Schema of `_metadata/library_stats`:
{
  "total_reactions": int,
  "total_medications": int,
  "combined_total": int,
  "by_category": {
    "organic": int,
    "inorganic": int,
    "organometallic": int,
    "biochemical": int,
    "photochemical": int,
    "polymer": int,
    "pericyclic": int,
    "electrochemical": int,
    "pharmaceutical": int,
    "veterinary": int,
    "nanomaterials": int
  },
  "by_curriculum": {
    "mbbs": int,
    "pharm_d": int,
    "dvm": int,
    "polymer": int
  },
  "updated_at": ISO8601 string
}
"""

from __future__ import annotations

import argparse
import datetime
import json
import logging
import os
import subprocess
import sys
import threading
import time
from typing import Any, Dict, List, Optional

import requests
from requests.adapters import HTTPAdapter

PROJECT_ID = os.environ.get("PROJECT_ID", "quantom-forge")
FIRESTORE_BASE = f"https://firestore.googleapis.com/v1/projects/{PROJECT_ID}/databases/(default)/documents"

CATEGORIES = [
    "organic",
    "inorganic",
    "organometallic",
    "biochemical",
    "photochemical",
    "polymer",
    "pericyclic",
    "electrochemical",
    "pharmaceutical",
    "veterinary",
    "nanomaterials",
]

logging.basicConfig(
    level=logging.INFO,
    format="[%(asctime)s] [%(levelname)s] %(message)s"
)
logger = logging.getLogger("SyncLibraryStats")


class ThreadSafeTokenManager:
    """Thread-safe Google OAuth token manager with cache and gcloud fallback."""

    def __init__(self, ttl_seconds: int = 2700):
        self.lock = threading.Lock()
        self._cached_token: Optional[str] = None
        self._token_expiry: float = 0.0
        self.ttl_seconds = ttl_seconds

    def get_token(self, force_refresh: bool = False) -> str:
        with self.lock:
            now = time.time()
            if not force_refresh and self._cached_token and now < self._token_expiry:
                return self._cached_token
            token = self._fetch_token()
            self._cached_token = token
            self._token_expiry = now + self.ttl_seconds
            return token

    def _fetch_token(self) -> str:
        if os.environ.get("FIREBASE_AUTH_TOKEN"):
            return os.environ["FIREBASE_AUTH_TOKEN"]

        # 1. Instance Metadata Server
        try:
            resp = requests.get(
                "http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token",
                headers={"Metadata-Flavor": "Google"},
                timeout=2.0
            )
            if resp.status_code == 200:
                data = resp.json()
                if "access_token" in data and data["access_token"]:
                    return data["access_token"]
        except Exception:
            pass

        # 2. google.auth ADC
        try:
            import google.auth
            import google.auth.transport.requests
            creds, _ = google.auth.default(scopes=["https://www.googleapis.com/auth/cloud-platform"])
            auth_req = google.auth.transport.requests.Request()
            creds.refresh(auth_req)
            if creds.token:
                return creds.token
        except Exception:
            pass

        # 3. Local gcloud CLI
        try:
            token = subprocess.check_output(
                ["gcloud", "auth", "print-access-token"],
                stderr=subprocess.DEVNULL
            ).decode().strip()
            if token:
                return token
        except Exception:
            pass

        raise RuntimeError("Failed to obtain Google Cloud OAuth access token.")


class FirestoreStatsSyncer:
    def __init__(self, project_id: str = PROJECT_ID):
        self.project_id = project_id
        self.token_mgr = ThreadSafeTokenManager()
        self.session = requests.Session()
        adapter = HTTPAdapter(pool_connections=8, pool_maxsize=8, max_retries=3)
        self.session.mount("https://", adapter)

    def _post_aggregation(self, query: Dict[str, Any]) -> int:
        url = f"https://firestore.googleapis.com/v1/projects/{self.project_id}/databases/(default)/documents:runAggregationQuery"
        token = self.token_mgr.get_token()
        headers = {
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
        }
        resp = self.session.post(url, headers=headers, json=query, timeout=15)
        if resp.status_code == 401:
            token = self.token_mgr.get_token(force_refresh=True)
            headers["Authorization"] = f"Bearer {token}"
            resp = self.session.post(url, headers=headers, json=query, timeout=15)

        if resp.status_code != 200:
            logger.error(f"Aggregation query failed: HTTP {resp.status_code} - {resp.text}")
            return 0

        data = resp.json()
        if isinstance(data, list) and len(data) > 0:
            result = data[0].get("result", {})
            agg_fields = result.get("aggregateFields", {})
            total_val = agg_fields.get("total_count", {})
            if "integerValue" in total_val:
                return int(total_val["integerValue"])
        return 0

    def count_collection(self, collection_id: str, field_filter: Optional[Tuple[str, str, Any]] = None) -> int:
        structured_query: Dict[str, Any] = {
            "from": [{"collectionId": collection_id}],
        }
        if field_filter:
            field_name, op, value = field_filter
            filter_val: Dict[str, Any] = {}
            if isinstance(value, str):
                filter_val = {"stringValue": value}
            elif isinstance(value, bool):
                filter_val = {"booleanValue": value}
            elif isinstance(value, (int, float)):
                filter_val = {"integerValue": str(int(value))}

            structured_query["where"] = {
                "fieldFilter": {
                    "field": {"fieldPath": field_name},
                    "op": op,
                    "value": filter_val,
                }
            }

        body = {
            "structuredAggregationQuery": {
                "structuredQuery": structured_query,
                "aggregations": [
                    {
                        "alias": "total_count",
                        "count": {},
                    }
                ],
            }
        }
        return self._post_aggregation(body)

    def compute_stats(self) -> Dict[str, Any]:
        logger.info("Aggregating /library total documents...")
        total_reactions = self.count_collection("library")
        logger.info(f"Total reactions in /library: {total_reactions:,}")

        logger.info("Aggregating /medications total documents...")
        total_medications = self.count_collection("medications")
        logger.info(f"Total medications in /medications: {total_medications:,}")

        combined_total = total_reactions + total_medications
        logger.info(f"Combined total: {combined_total:,}")

        by_category: Dict[str, int] = {}
        for cat in CATEGORIES:
            lib_cat = self.count_collection("library", ("category", "EQUAL", cat))
            med_cat = self.count_collection("medications", ("category", "EQUAL", cat))
            by_category[cat] = lib_cat + med_cat
            logger.info(f"  Category '{cat}': {by_category[cat]:,} (lib: {lib_cat:,}, med: {med_cat:,})")

        logger.info("Aggregating curriculum flags...")
        mbbs_lib = self.count_collection("library", ("is_mbbs", "EQUAL", True))
        mbbs_med = self.count_collection("medications", ("is_mbbs", "EQUAL", True))
        mbbs_total = mbbs_lib + mbbs_med

        pharm_lib = self.count_collection("library", ("is_pharm_d", "EQUAL", True))
        pharm_med = self.count_collection("medications", ("is_pharm_d", "EQUAL", True))
        pharm_total = pharm_lib + pharm_med

        dvm_lib = self.count_collection("library", ("is_dvm", "EQUAL", True))
        dvm_med = self.count_collection("medications", ("is_dvm", "EQUAL", True))
        dvm_total = dvm_lib + dvm_med

        by_curriculum = {
            "mbbs": mbbs_total,
            "pharm_d": pharm_total,
            "dvm": dvm_total,
            "polymer": by_category.get("polymer", 0),
        }
        logger.info(f"  Curriculum MBBS: {mbbs_total:,}")
        logger.info(f"  Curriculum Pharm-D: {pharm_total:,}")
        logger.info(f"  Curriculum DVM: {dvm_total:,}")

        now_iso = datetime.datetime.now(datetime.timezone.utc).isoformat()

        stats = {
            "total_reactions": total_reactions,
            "total_medications": total_medications,
            "combined_total": combined_total,
            "by_category": by_category,
            "by_curriculum": by_curriculum,
            "updated_at": now_iso,
        }
        return stats

    def commit_stats(self, stats: Dict[str, Any], dry_run: bool = False) -> bool:
        if dry_run:
            logger.info("[DRY RUN] Would commit stats to Firestore:")
            print(json.dumps(stats, indent=2))
            return True

        token = self.token_mgr.get_token()
        headers = {
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
        }

        # 1. Commit to `_metadata/library_stats`
        url_lib = f"{FIRESTORE_BASE}/_metadata/library_stats"
        fields: Dict[str, Any] = {
            "total_reactions": {"integerValue": str(stats["total_reactions"])},
            "total_medications": {"integerValue": str(stats["total_medications"])},
            "combined_total": {"integerValue": str(stats["combined_total"])},
            "updated_at": {"timestampValue": stats["updated_at"]},
            "by_category": {
                "mapValue": {
                    "fields": {
                        k: {"integerValue": str(v)}
                        for k, v in stats["by_category"].items()
                    }
                }
            },
            "by_curriculum": {
                "mapValue": {
                    "fields": {
                        k: {"integerValue": str(v)}
                        for k, v in stats["by_curriculum"].items()
                    }
                }
            },
        }

        resp = self.session.patch(
            f"{url_lib}?updateMask.fieldPaths=total_reactions&updateMask.fieldPaths=total_medications&updateMask.fieldPaths=combined_total&updateMask.fieldPaths=by_category&updateMask.fieldPaths=by_curriculum&updateMask.fieldPaths=updated_at",
            headers=headers,
            json={"fields": fields},
            timeout=10
        )
        if resp.status_code not in (200, 201):
            logger.error(f"Failed to commit `_metadata/library_stats`: HTTP {resp.status_code} - {resp.text}")
            return False
        logger.info("Successfully committed to `_metadata/library_stats`!")

        # 2. Dual-write to legacy `metadata/category_counts`
        url_legacy = f"{FIRESTORE_BASE}/metadata/category_counts"
        legacy_fields: Dict[str, Any] = {
            "total": {"integerValue": str(stats["combined_total"])},
            **{
                k: {"integerValue": str(v)}
                for k, v in stats["by_category"].items()
            }
        }
        update_mask = "&".join([f"updateMask.fieldPaths={k}" for k in legacy_fields.keys()])
        resp_legacy = self.session.patch(
            f"{url_legacy}?{update_mask}",
            headers=headers,
            json={"fields": legacy_fields},
            timeout=10
        )
        if resp_legacy.status_code in (200, 201):
            logger.info("Successfully dual-written to `metadata/category_counts`!")
        else:
            logger.warning(f"Dual-write to legacy `metadata/category_counts` returned HTTP {resp_legacy.status_code}")

        return True


def main():
    parser = argparse.ArgumentParser(description="Synchronize Firestore Materialized Rollup Counters")
    parser.add_argument("--project", default=PROJECT_ID, help="Google Cloud / Firebase Project ID")
    parser.add_argument("--dry-run", action="store_true", help="Calculate counts without writing to Firestore")
    args = parser.parse_args()

    syncer = FirestoreStatsSyncer(project_id=args.project)
    stats = syncer.compute_stats()

    print("\n" + "=" * 60)
    print("FIRESTORE MATERIALIZED STATS SUMMARY")
    print("=" * 60)
    print(f"Total Reactions (/library):     {stats['total_reactions']:,}")
    print(f"Total Medications (/medications): {stats['total_medications']:,}")
    print(f"Combined Total Records:          {stats['combined_total']:,}")
    print("\nPer-Category Distribution:")
    for cat, count in stats["by_category"].items():
        print(f"  - {cat:16}: {count:10,}")
    print("\nCurriculum Subsets:")
    for cur, count in stats["by_curriculum"].items():
        print(f"  - {cur:16}: {count:10,}")
    print("=" * 60 + "\n")

    syncer.commit_stats(stats, dry_run=args.dry_run)


if __name__ == "__main__":
    main()
