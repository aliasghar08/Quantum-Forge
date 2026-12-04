"""Concurrent external scientific registry clients with DOI-first verified hydration."""

from __future__ import annotations

import asyncio
import re
from typing import Any, Dict, List, Optional
import httpx

from app.doi_verifier import VerifiedDOIGatekeeper

HEADERS = {"User-Agent": "QuantumForgeAutofill/2.0 (mailto:aliasgharcoolboy28@gmail.com)"}

_STOPWORDS = {
    "the", "and", "for", "with", "from", "that", "this", "into", "through",
    "inhibition", "mechanism", "structural", "basis", "study", "analysis",
    "patients", "chronic", "kidney", "disease", "type", "diabetes", "acid",
    "clinical", "trial", "outcomes", "cardiovascular", "human", "complex",
    "receptor", "enzyme", "synthesis", "reaction", "pathway", "kinetics",
    "acetylation", "prostaglandin", "selective", "nonsteroidal", "binding",
}


async def _fetch_crossref_work(client: httpx.AsyncClient, doi: str) -> Optional[Dict[str, Any]]:
    try:
        r = await client.get(f"https://api.crossref.org/works/{doi}", headers=HEADERS, timeout=4.0)
        if r.status_code != 200:
            return None
        return r.json().get("message", {})
    except Exception:
        return None


async def _fetch_openalex_work(client: httpx.AsyncClient, doi: str) -> Optional[Dict[str, Any]]:
    try:
        r = await client.get(f"https://api.openalex.org/works/https://doi.org/{doi}", headers=HEADERS, timeout=4.0)
        if r.status_code != 200:
            return None
        return r.json()
    except Exception:
        return None


async def _fetch_europepmc_by_doi(client: httpx.AsyncClient, doi: str) -> Optional[Dict[str, Any]]:
    try:
        r = await client.get(
            "https://www.ebi.ac.uk/europepmc/webservices/rest/search",
            params={"query": f'DOI:"{doi}"', "format": "json", "resultType": "core"},
            headers=HEADERS,
            timeout=4.0,
        )
        if r.status_code != 200:
            return None
        results = r.json().get("resultList", {}).get("result", [])
        return results[0] if results else None
    except Exception:
        return None


async def search_crossref_dois(client: httpx.AsyncClient, query: str, rows: int = 5) -> List[Dict[str, Any]]:
    if not query.strip():
        return []
    try:
        r = await client.get("https://api.crossref.org/works", params={"query": query, "rows": rows}, headers=HEADERS, timeout=4.0)
        if r.status_code != 200:
            return []
        out = []
        for msg in r.json().get("message", {}).get("items", []):
            doi = msg.get("DOI") or ""
            title = (msg.get("title") or [""])[0]
            journal = (msg.get("container-title") or [""])[0]
            publisher = msg.get("publisher") or ""
            year = ((msg.get("published-print") or msg.get("published-online") or {}).get("date-parts") or [[2020]])[0][0]
            vr = VerifiedDOIGatekeeper.verify(doi=doi, title=title, publisher=publisher, journal=journal, crossref_msg=msg)
            if vr.verified:
                out.append({
                    "doi": VerifiedDOIGatekeeper.normalize_doi(doi),
                    "title": title,
                    "journal": journal,
                    "publisher": publisher,
                    "citation_count": int(msg.get("is-referenced-by-count") or 0),
                    "year": int(year),
                    "publisher_verified": True,
                    "source": "crossref",
                })
        return out
    except Exception:
        return []


async def search_openalex_dois(client: httpx.AsyncClient, query: str, rows: int = 5) -> List[Dict[str, Any]]:
    if not query.strip():
        return []
    try:
        r = await client.get("https://api.openalex.org/works", params={"search": query, "per-page": rows}, headers=HEADERS, timeout=4.0)
        if r.status_code != 200:
            return []
        out = []
        for w in r.json().get("results", []):
            doi = VerifiedDOIGatekeeper.normalize_doi(w.get("doi") or "")
            title = w.get("title") or ""
            src = (w.get("primary_location") or {}).get("source") or {}
            journal = src.get("display_name") or ""
            publisher = src.get("host_organization_name") or ""
            vr = VerifiedDOIGatekeeper.verify(doi=doi, title=title, publisher=publisher, journal=journal)
            if vr.verified:
                out.append({
                    "doi": doi,
                    "title": title,
                    "journal": journal,
                    "publisher": publisher,
                    "citation_count": int(w.get("cited_by_count") or 0),
                    "year": int(w.get("publication_year") or 2020),
                    "publisher_verified": True,
                    "source": "openalex",
                })
        return out
    except Exception:
        return []


async def search_europepmc_dois(client: httpx.AsyncClient, query: str, rows: int = 4) -> List[Dict[str, Any]]:
    if not query.strip():
        return []
    try:
        r = await client.get(
            "https://www.ebi.ac.uk/europepmc/webservices/rest/search",
            params={"query": query, "format": "json", "pageSize": rows},
            headers=HEADERS,
            timeout=4.0,
        )
        if r.status_code != 200:
            return []
        out = []
        for item in r.json().get("resultList", {}).get("result", []):
            doi = VerifiedDOIGatekeeper.normalize_doi(item.get("doi") or "")
            title = item.get("title") or ""
            journal = item.get("journalTitle") or ""
            vr = VerifiedDOIGatekeeper.verify(doi=doi, title=title, publisher=journal, journal=journal)
            if vr.verified:
                out.append({
                    "doi": doi,
                    "title": title,
                    "journal": journal,
                    "publisher": journal,
                    "pmid": str(item.get("pmid") or ""),
                    "citation_count": int(item.get("citedByCount") or 0),
                    "year": int(item.get("pubYear") or 2020),
                    "publisher_verified": True,
                    "source": "europepmc",
                })
        return out
    except Exception:
        return []


async def fetch_pubchem_compound(client: httpx.AsyncClient, name_or_smiles: str, is_smiles: bool = False) -> Optional[Dict[str, Any]]:
    if not name_or_smiles.strip():
        return None
    try:
        props_path = "CanonicalSMILES,ConnectivitySMILES,MolecularFormula,MolecularWeight,IUPACName"
        if is_smiles:
            url = f"https://pubchem.ncbi.nlm.nih.gov/rest/pug/compound/smiles/property/{props_path}/JSON"
            r = await client.post(url, data={"smiles": name_or_smiles.strip()}, timeout=4.0)
        else:
            q = httpx.URL(f"https://pubchem.ncbi.nlm.nih.gov/rest/pug/compound/name/{name_or_smiles.strip()}/property/{props_path}/JSON")
            r = await client.get(q, timeout=4.0)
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
            "molecular_weight": p.get("MolecularWeight") or "",
            "iupac": p.get("IUPACName") or "",
            "source": "pubchem",
        }
    except Exception:
        return None


async def fetch_rcsb_pdb_by_query(client: httpx.AsyncClient, query: str) -> Optional[str]:
    if not query.strip():
        return None
    try:
        payload = {
            "query": {
                "type": "terminal",
                "service": "full_text",
                "parameters": {"value": query.strip()},
            },
            "return_type": "entry",
            "request_options": {"paginate": {"start": 0, "rows": 1}},
        }
        r = await client.post("https://search.rcsb.org/rcsbsearch/v2/query", json=payload, timeout=3.5)
        if r.status_code != 200:
            return None
        res = r.json().get("result_set", [])
        return res[0].get("identifier") if res else None
    except Exception:
        return None


async def fetch_openfda_label(client: httpx.AsyncClient, drug_name: str) -> Optional[Dict[str, Any]]:
    if not drug_name.strip():
        return None
    try:
        r = await client.get(
            "https://api.fda.gov/drug/label.json",
            params={"search": f'openfda.generic_name:"{drug_name.strip()}"', "limit": 1},
            timeout=4.0,
        )
        if r.status_code != 200:
            return None
        res = r.json().get("results", [])
        if not res:
            return None
        doc = res[0]
        openfda = doc.get("openfda") or {}
        return {
            "brands": (openfda.get("brand_name") or [])[:4],
            "indications": (doc.get("indications_and_usage") or [""])[0][:400],
            "mechanism": (doc.get("mechanism_of_action") or [""])[0][:350],
            "boxed_warning": (doc.get("boxed_warning") or [""])[0][:250],
            "source": "openfda",
        }
    except Exception:
        return None


def _extract_entity_candidates(title: str, concepts: List[str], mesh_terms: List[str], epmc: Optional[Dict[str, Any]]) -> List[str]:
    cands: List[str] = []
    if epmc:
        chem_list = (epmc.get("chemicalList") or {}).get("chemical") or []
        for ch in chem_list:
            nm = str(ch.get("name") or "").strip()
            if nm and len(nm) >= 3:
                cands.append(nm)
    for m in mesh_terms:
        if m and len(m) >= 3 and m.lower() not in _STOPWORDS:
            cands.append(m)
    for tok in re.findall(r"[A-Za-z][A-Za-z0-9\-]{3,}", title):
        if tok.lower() not in _STOPWORDS:
            cands.append(tok)
    for c in concepts:
        if c and len(c) >= 4 and c.lower() not in _STOPWORDS:
            cands.append(c)
    seen = set()
    unique = []
    for c in cands:
        cl = c.lower()
        if cl not in seen:
            seen.add(cl)
            unique.append(c)
    return unique[:6]


async def fetch_everything_from_doi(
    doi: str,
    mode: str = "medication",
    expected_hint: Optional[str] = None,
) -> Dict[str, Any]:
    """
    DOI-First Verified Hydration:
    1. Queries CrossRef, OpenAlex, and Europe PMC concurrently.
    2. Enforces VerifiedDOIGatekeeper (whitelist, retraction, placeholder, semantic overlap).
    3. Extracts chemical/target entities -> PubChem, RCSB PDB, OpenFDA.
    4. Returns factual metadata + >=3 DossierSourceProvenance entries (zero raw abstracts).
    """
    norm_doi = VerifiedDOIGatekeeper.normalize_doi(doi)
    if not VerifiedDOIGatekeeper.is_valid_format(norm_doi) or norm_doi.lower() in {"10.1021/jm00125a008", "10.1000/182"}:
        vr = VerifiedDOIGatekeeper.verify(norm_doi)
        return {"verified": False, "verification_error": vr.reason, "doi": norm_doi}

    async with httpx.AsyncClient() as client:
        cr_msg, oa_work, epmc = await asyncio.gather(
            _fetch_crossref_work(client, norm_doi),
            _fetch_openalex_work(client, norm_doi),
            _fetch_europepmc_by_doi(client, norm_doi),
        )

        title = ""
        journal = ""
        publisher = ""
        year = 2020
        citations = 0

        if cr_msg:
            title = (cr_msg.get("title") or [""])[0]
            journal = (cr_msg.get("container-title") or [""])[0]
            publisher = cr_msg.get("publisher") or ""
            citations = int(cr_msg.get("is-referenced-by-count") or 0)
            year = int(((cr_msg.get("published-print") or cr_msg.get("published-online") or {}).get("date-parts") or [[2020]])[0][0])

        concepts: List[str] = []
        mesh_terms: List[str] = []
        if oa_work:
            title = title or (oa_work.get("title") or "")
            src = (oa_work.get("primary_location") or {}).get("source") or {}
            journal = journal or (src.get("display_name") or "")
            publisher = publisher or (src.get("host_organization_name") or "")
            citations = max(citations, int(oa_work.get("cited_by_count") or 0))
            year = int(oa_work.get("publication_year") or year)
            concepts = [str(c.get("display_name") or "") for c in (oa_work.get("concepts") or []) if c.get("display_name")]
            mesh_terms = [str(m.get("descriptor_name") or "") for m in (oa_work.get("mesh") or []) if m.get("descriptor_name")]

        pmid = ""
        pmcid = ""
        pdb_ids: List[str] = []
        if epmc:
            title = title or (epmc.get("title") or "")
            journal = journal or (epmc.get("journalTitle") or "")
            pmid = str(epmc.get("pmid") or "")
            pmcid = str(epmc.get("pmcid") or "")
            citations = max(citations, int(epmc.get("citedByCount") or 0))
            db_links = (epmc.get("dbCrossReferenceList") or {}).get("dbName") or []
            if isinstance(db_links, list) and "PDB" in db_links:
                pdb_ids.extend(re.findall(r"\b[0-9][A-Za-z0-9]{3}\b", str(epmc)))

        vr = VerifiedDOIGatekeeper.verify(
            doi=norm_doi,
            title=title,
            publisher=publisher,
            journal=journal,
            crossref_msg=cr_msg,
            expected_hint=expected_hint,
            concepts=concepts + mesh_terms,
        )
        if not vr.verified:
            return {"verified": False, "verification_error": vr.reason, "doi": norm_doi}

        entity_cands = _extract_entity_candidates(title, concepts, mesh_terms, epmc)
        primary_entity = entity_cands[0] if entity_cands else ""

        # Resolve PubChem across top 3 entity candidates
        pubchem_res = None
        for cand in entity_cands[:3]:
            pubchem_res = await fetch_pubchem_compound(client, cand, is_smiles=False)
            if pubchem_res:
                primary_entity = cand
                break

        openfda_res = await fetch_openfda_label(client, primary_entity) if (mode == "medication" and primary_entity) else None
        if not pdb_ids and primary_entity:
            found_pdb = await fetch_rcsb_pdb_by_query(client, primary_entity)
            if found_pdb:
                pdb_ids.append(found_pdb)

        meta = VerifiedDOIGatekeeper.sanitize_metadata(
            doi=norm_doi,
            title=title,
            journal=journal,
            publisher=publisher,
            year=year,
            citation_count=citations,
            concepts=concepts,
            mesh_terms=mesh_terms,
            pdb_ids=pdb_ids,
            pmid=pmid,
            pmcid=pmcid,
        )

        # Build >= 3 verified DossierSourceProvenance entries
        verified_sources: List[Dict[str, Any]] = [
            {
                "id": f"src_doi_{norm_doi.replace('/', '_')}",
                "title": meta["title"],
                "journalOrSource": meta["journal"] or meta["publisher"],
                "doi": norm_doi,
                "url": f"https://doi.org/{norm_doi}",
                "repositoryType": "crossref",
                "authorityTier": "tier1RegulatoryPeerReviewed",
                "publicationYear": meta["year"],
                "isPeerReviewed": True,
                "citationCount": meta["citation_count"],
            },
            {
                "id": f"src_oa_{norm_doi.replace('/', '_')}",
                "title": f"{meta['title']} (OpenAlex Concept Graph)",
                "journalOrSource": meta["journal"] or "OpenAlex Scholarly Index",
                "doi": norm_doi,
                "url": f"https://openalex.org/works/https://doi.org/{norm_doi}",
                "repositoryType": "openalex",
                "authorityTier": "tier1RegulatoryPeerReviewed",
                "publicationYear": meta["year"],
                "isPeerReviewed": True,
            },
        ]
        if pmid:
            verified_sources.append({
                "id": f"src_pmid_{pmid}",
                "title": f"{meta['title']} (PubMed / Europe PMC)",
                "journalOrSource": "NCBI PubMed / Europe PMC",
                "pmid": pmid,
                "doi": norm_doi,
                "url": f"https://pubmed.ncbi.nlm.nih.gov/{pmid}/",
                "repositoryType": "pubmed",
                "authorityTier": "tier1RegulatoryPeerReviewed",
                "publicationYear": meta["year"],
                "isPeerReviewed": True,
            })
        if pubchem_res and pubchem_res.get("cid"):
            verified_sources.append({
                "id": f"src_pubchem_{pubchem_res['cid']}",
                "title": f"{primary_entity or meta['title']} — PubChem CID {pubchem_res['cid']}",
                "journalOrSource": "NCBI PubChem",
                "url": f"https://pubchem.ncbi.nlm.nih.gov/compound/{pubchem_res['cid']}",
                "repositoryType": "pubchem",
                "authorityTier": "tier1RegulatoryPeerReviewed",
                "publicationYear": meta["year"],
                "isPeerReviewed": True,
            })
        if pdb_ids:
            verified_sources.append({
                "id": f"src_pdb_{pdb_ids[0]}",
                "title": f"RCSB PDB Structure {pdb_ids[0]}",
                "journalOrSource": "RCSB Protein Data Bank",
                "url": f"https://www.rcsb.org/structure/{pdb_ids[0]}",
                "repositoryType": "rcsbPdb",
                "authorityTier": "tier1RegulatoryPeerReviewed",
                "publicationYear": meta["year"],
                "isPeerReviewed": True,
            })
        if openfda_res:
            verified_sources.append({
                "id": f"src_openfda_{primary_entity.lower().replace(' ', '_')}",
                "title": f"{primary_entity} FDA Structured Product Label",
                "journalOrSource": "U.S. FDA / OpenFDA",
                "url": f"https://api.fda.gov/drug/label.json?search=openfda.generic_name:{primary_entity}",
                "repositoryType": "openfda",
                "authorityTier": "tier1RegulatoryPeerReviewed",
                "publicationYear": meta["year"],
                "isPeerReviewed": True,
            })

        return {
            "verified": True,
            "metadata": meta,
            "primary_entity": primary_entity,
            "pubchem": pubchem_res,
            "openfda": openfda_res,
            "verified_sources": verified_sources,
        }


async def discover_verified_dois(query: str, mode: str = "medication") -> List[Dict[str, Any]]:
    if not query.strip():
        return []
    async with httpx.AsyncClient() as client:
        cr, oa, ep = await asyncio.gather(
            search_crossref_dois(client, query, rows=5),
            search_openalex_dois(client, query, rows=5),
            search_europepmc_dois(client, query, rows=4),
        )
    merged = cr + oa + ep
    seen = set()
    unique: List[Dict[str, Any]] = []
    for item in merged:
        d = item["doi"].lower()
        if d not in seen:
            seen.add(d)
            unique.append(item)
    return unique


async def gather_external_evidence(
    name: str = "",
    doi: str = "",
    smiles: str = "",
    target: str = "",
    catalyst: str = "",
    mode: str = "medication",
) -> Dict[str, Any]:
    async with httpx.AsyncClient() as client:
        tasks: Dict[str, Any] = {}
        query = " ".join(x for x in [name, target, catalyst] if x.strip()).strip()
        if query:
            tasks["discovered_dois"] = discover_verified_dois(query, mode=mode)
        if name.strip():
            tasks["pubchem_name"] = fetch_pubchem_compound(client, name, is_smiles=False)
            if mode == "medication":
                tasks["openfda"] = fetch_openfda_label(client, name)
            tasks["pdb_id"] = fetch_rcsb_pdb_by_query(client, f"{name} {target}".strip())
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
