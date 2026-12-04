"""Concurrent external scientific registry clients (CrossRef, OpenAlex, PubChem, OpenFDA, RCSB PDB)."""

from __future__ import annotations

import asyncio
import re
from typing import Any, Dict, List, Optional
import httpx

HEADERS = {"User-Agent": "QuantumForgeAutofill/1.0 (mailto:aliasgharcoolboy28@gmail.com)"}


async def fetch_crossref_by_doi(client: httpx.AsyncClient, doi: str) -> Optional[Dict[str, Any]]:
    clean = doi.strip().lstrip("https://doi.org/").lstrip("http://dx.doi.org/")
    if not clean.startswith("10.") or "/" not in clean:
        return None
    try:
        r = await client.get(f"https://api.crossref.org/works/{clean}", headers=HEADERS, timeout=3.5)
        if r.status_code != 200:
            return None
        msg = r.json().get("message", {})
        title = (msg.get("title") or [""])[0]
        journal = (msg.get("container-title") or [""])[0]
        abstract = re.sub(r"<[^>]+>", "", msg.get("abstract") or "")
        year = ((msg.get("published-print") or msg.get("published-online") or {}).get("date-parts") or [[2020]])[0][0]
        return {
            "doi": clean,
            "title": title,
            "journal": journal,
            "abstract": abstract[:500],
            "citation_count": int(msg.get("is-referenced-by-count") or 0),
            "year": int(year),
            "source": "crossref",
        }
    except Exception:
        return None


async def search_crossref_dois(client: httpx.AsyncClient, query: str, rows: int = 4) -> List[Dict[str, Any]]:
    if not query.strip():
        return []
    try:
        r = await client.get(
            "https://api.crossref.org/works",
            params={"query": query, "rows": rows},
            headers=HEADERS,
            timeout=3.5,
        )
        if r.status_code != 200:
            return []
        items = r.json().get("message", {}).get("items", [])
        out = []
        for msg in items:
            doi = msg.get("DOI")
            title = (msg.get("title") or [""])[0]
            if not doi or not title:
                continue
            journal = (msg.get("container-title") or [""])[0]
            year = ((msg.get("published-print") or msg.get("published-online") or {}).get("date-parts") or [[2020]])[0][0]
            out.append({
                "doi": doi,
                "title": title,
                "journal": journal,
                "citation_count": int(msg.get("is-referenced-by-count") or 0),
                "year": int(year),
                "source": "crossref",
            })
        return out
    except Exception:
        return []


async def search_openalex_dois(client: httpx.AsyncClient, query: str, rows: int = 4) -> List[Dict[str, Any]]:
    if not query.strip():
        return []
    try:
        r = await client.get(
            "https://api.openalex.org/works",
            params={"search": query, "per-page": rows},
            headers=HEADERS,
            timeout=3.5,
        )
        if r.status_code != 200:
            return []
        out = []
        for w in r.json().get("results", []):
            doi = (w.get("doi") or "").replace("https://doi.org/", "")
            title = w.get("title") or ""
            if not doi or not title:
                continue
            src = (w.get("primary_location") or {}).get("source") or {}
            out.append({
                "doi": doi,
                "title": title,
                "journal": src.get("display_name") or "",
                "citation_count": int(w.get("cited_by_count") or 0),
                "year": int(w.get("publication_year") or 2020),
                "source": "openalex",
            })
        return out
    except Exception:
        return []


async def fetch_pubchem_compound(client: httpx.AsyncClient, name_or_smiles: str, is_smiles: bool = False) -> Optional[Dict[str, Any]]:
    if not name_or_smiles.strip():
        return None
    try:
        if is_smiles:
            url = "https://pubchem.ncbi.nlm.nih.gov/rest/pug/compound/smiles/property/CanonicalSMILES,MolecularFormula,IUPACName/JSON"
            r = await client.post(url, data={"smiles": name_or_smiles.strip()}, timeout=3.5)
        else:
            q = httpx.URL(f"https://pubchem.ncbi.nlm.nih.gov/rest/pug/compound/name/{name_or_smiles.strip()}/property/CanonicalSMILES,MolecularFormula,IUPACName/JSON")
            r = await client.get(q, timeout=3.5)
        if r.status_code != 200:
            return None
        props = r.json().get("PropertyTable", {}).get("Properties", [])
        if not props:
            return None
        p = props[0]
        return {
            "cid": p.get("CID"),
            "smiles": p.get("CanonicalSMILES") or p.get("ConnectivitySMILES") or "",
            "formula": p.get("MolecularFormula") or "",
            "iupac": p.get("IUPACName") or "",
            "source": "pubchem",
        }
    except Exception:
        return None


async def fetch_openfda_label(client: httpx.AsyncClient, drug_name: str) -> Optional[Dict[str, Any]]:
    if not drug_name.strip():
        return None
    try:
        r = await client.get(
            "https://api.fda.gov/drug/label.json",
            params={"search": f'openfda.generic_name:"{drug_name.strip()}"', "limit": 1},
            timeout=3.5,
        )
        if r.status_code != 200:
            return None
        res = r.json().get("results", [])
        if not res:
            return None
        doc = res[0]
        openfda = doc.get("openfda") or {}
        brands = openfda.get("brand_name") or []
        indications = (doc.get("indications_and_usage") or [""])[0][:450]
        moa = (doc.get("mechanism_of_action") or [""])[0][:400]
        boxed = (doc.get("boxed_warning") or [""])[0][:300]
        return {
            "brands": brands[:4],
            "indications": indications,
            "mechanism": moa,
            "boxed_warning": boxed,
            "source": "openfda",
        }
    except Exception:
        return None


async def gather_external_evidence(
    name: str = "",
    doi: str = "",
    smiles: str = "",
    target: str = "",
    catalyst: str = "",
) -> Dict[str, Any]:
    async with httpx.AsyncClient() as client:
        tasks = {}
        if doi.strip():
            tasks["crossref_doi"] = fetch_crossref_by_doi(client, doi)
        query = " ".join(x for x in [name, target, catalyst] if x.strip()).strip()
        if query:
            tasks["crossref_search"] = search_crossref_dois(client, query, rows=4)
            tasks["openalex_search"] = search_openalex_dois(client, query, rows=4)
        if name.strip():
            tasks["pubchem_name"] = fetch_pubchem_compound(client, name, is_smiles=False)
            tasks["openfda"] = fetch_openfda_label(client, name)
        elif smiles.strip():
            tasks["pubchem_smiles"] = fetch_pubchem_compound(client, smiles, is_smiles=True)

        if not tasks:
            return {}
        results = await asyncio.gather(*tasks.values(), return_exceptions=True)
        out: Dict[str, Any] = {}
        for k, val in zip(tasks.keys(), results):
            if not isinstance(val, Exception) and val is not None:
                out[k] = val
        return out
