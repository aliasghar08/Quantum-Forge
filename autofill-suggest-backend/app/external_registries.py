"""
Deterministic Entity-Locked External Scientific Registry Clients
----------------------------------------------------------------
- Bidirectional PMID <-> DOI coupling (NCBI E-Summary + Europe PMC)
- Multi-NDA OpenFDA (limit=25) + NIH RxNorm (tty=BN) Brand Aggregation
- ChEMBL /mechanism.json + PubChem + RCSB PDB
- Clean SPL header stripping & strict sentence-boundary truncation (<=750 chars)
"""

from __future__ import annotations

import asyncio
import re
from typing import Any, Dict, List, Optional
import httpx

from app.clinical_synthesizer import GroundedClinicalSynthesizer
from app.doi_verifier import VerifiedDOIGatekeeper
from app.inchi_anchor import CanonicalStructureAnchor
from app.resilience_cache import cache_get, cache_set, make_cache_key, resilient_request

HEADERS = {"User-Agent": "QuantumForgeAutofill/4.0 (mailto:aliasgharcoolboy28@gmail.com)"}

_STOPWORDS = {
    "the", "and", "for", "with", "from", "that", "this", "into", "through",
    "inhibition", "mechanism", "structural", "basis", "study", "analysis",
    "patients", "chronic", "kidney", "disease", "type", "diabetes", "acid",
    "clinical", "trial", "outcomes", "cardiovascular", "human", "complex",
    "receptor", "enzyme", "synthesis", "reaction", "pathway", "kinetics",
    "acetylation", "prostaglandin", "selective", "nonsteroidal", "binding",
    "effect", "effects", "outcomes", "treatment", "safety", "efficacy",
    "phase", "randomized", "placebo", "versus", "double", "blind",
}


def clean_fda_text(raw_texts: List[str], max_chars: int = 750) -> str:
    """
    Merges text segments across multiple NDAs via GroundedClinicalSynthesizer,
    strips FDA SPL section headers & cross-reference noise, and snaps strictly
    at complete sentence boundaries.
    """
    synthesized = GroundedClinicalSynthesizer.synthesize_clauses(raw_texts, max_chars=max_chars)
    if synthesized:
        return synthesized
    cleaned_parts: List[str] = []
    seen_sentences = set()
    for raw in raw_texts:
        if not raw:
            continue
        t = re.sub(r"^\s*\d+(?:\.\d+)?\s+[A-Z0-9\s,&()/\-]{4,}\b[:\-]?\s*", "", raw.strip())
        t = re.sub(r"\s+", " ", t).strip()
        for sent in re.split(r"(?<=[.!?])\s+", t):
            s = sent.strip()
            if len(s) >= 20 and s[:60].lower() not in seen_sentences:
                seen_sentences.add(s[:60].lower())
                cleaned_parts.append(s)
    if not cleaned_parts:
        return ""
    first = cleaned_parts[0][:max_chars]
    last_space = first.rfind(" ")
    return (first[:last_space] if last_space > 40 else first).rstrip(".,;:") + "."


async def fetch_by_pmid(client: httpx.AsyncClient, pmid: str) -> Optional[Dict[str, Any]]:
    clean_pmid = re.sub(r"\D", "", pmid.strip())
    if not clean_pmid:
        return None
    try:
        esum_task = client.get(
            "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/esummary.fcgi",
            params={"db": "pubmed", "id": clean_pmid, "retmode": "json"},
            headers=HEADERS,
            timeout=4.0,
        )
        epmc_task = client.get(
            "https://www.ebi.ac.uk/europepmc/webservices/rest/search",
            params={"query": f"EXT_ID:{clean_pmid}", "format": "json", "resultType": "core"},
            headers=HEADERS,
            timeout=4.0,
        )
        r_esum, r_epmc = await asyncio.gather(esum_task, epmc_task, return_exceptions=True)

        doi = ""
        title = ""
        journal = ""
        year = 2022
        pdb_ids: List[str] = []

        if not isinstance(r_esum, Exception) and r_esum.status_code == 200:
            doc = (r_esum.json().get("result") or {}).get(clean_pmid) or {}
            title = str(doc.get("title") or "").rstrip(".")
            journal = str(doc.get("fulljournalname") or doc.get("source") or "")
            pubdate = str(doc.get("pubdate") or "2022")
            ym = re.search(r"\b(19|20)\d{2}\b", pubdate)
            if ym:
                year = int(ym.group(0))
            for aid in doc.get("articleids") or []:
                if aid.get("idtype") == "doi":
                    doi = VerifiedDOIGatekeeper.normalize_doi(str(aid.get("value") or ""))

        if not isinstance(r_epmc, Exception) and r_epmc.status_code == 200:
            res = r_epmc.json().get("resultList", {}).get("result", [])
            if res:
                ep = res[0]
                doi = doi or VerifiedDOIGatekeeper.normalize_doi(str(ep.get("doi") or ""))
                title = title or str(ep.get("title") or "")
                journal = journal or str(ep.get("journalTitle") or "")
                db_links = (ep.get("dbCrossReferenceList") or {}).get("dbName") or []
                if isinstance(db_links, list) and "PDB" in db_links:
                    pdb_ids.extend(re.findall(r"\b[0-9][A-Za-z0-9]{3}\b", str(ep)))

        if not doi and not title:
            return None
        return {
            "pmid": clean_pmid,
            "doi": doi,
            "title": title,
            "journal": journal,
            "year": year,
            "pdb_ids": list(dict.fromkeys(pdb_ids)),
            "source": "ncbi_pmid",
        }
    except Exception:
        return None


async def fetch_rxnorm_brands(client: httpx.AsyncClient, drug_name: str) -> List[str]:
    if not drug_name.strip():
        return []
    try:
        r = await client.get(
            "https://rxnav.nlm.nih.gov/REST/rxcui.json",
            params={"name": drug_name.strip()},
            timeout=3.5,
        )
        if r.status_code != 200:
            return []
        ids = (r.json().get("idGroup") or {}).get("rxnormId") or []
        if not ids:
            return []
        rxcui = ids[0]
        r_rel = await client.get(
            f"https://rxnav.nlm.nih.gov/REST/rxcui/{rxcui}/related.json",
            params={"tty": "BN"},
            timeout=3.5,
        )
        if r_rel.status_code != 200:
            return []
        brands: List[str] = []
        for grp in (r_rel.json().get("relatedGroup") or {}).get("conceptGroup") or []:
            for prop in grp.get("conceptProperties") or []:
                nm = str(prop.get("name") or "").strip()
                if nm and nm.lower() != drug_name.strip().lower():
                    brands.append(nm.title())
        return list(dict.fromkeys(brands))[:8]
    except Exception:
        return []


async def fetch_openfda_multi_nda(client: httpx.AsyncClient, drug_name: str) -> Optional[Dict[str, Any]]:
    if not drug_name.strip():
        return None
    clean = drug_name.strip()
    try:
        r = await client.get(
            "https://api.fda.gov/drug/label.json",
            params={
                "search": f'(openfda.generic_name:"{clean}" OR openfda.substance_name:"{clean}" OR openfda.brand_name:"{clean}")',
                "limit": 25,
            },
            timeout=4.5,
        )
        if r.status_code != 200:
            return None
        results = r.json().get("results", [])
        if not results:
            return None

        brands: List[str] = []
        seen_b = set()
        ind_texts: List[str] = []
        moa_texts: List[str] = []
        boxed_texts: List[str] = []

        for doc in results:
            openfda = doc.get("openfda") or {}
            for b in openfda.get("brand_name") or []:
                b_norm = re.sub(r"\s+", " ", str(b).strip()).title()
                if b_norm and b_norm.lower() not in seen_b and b_norm.lower() != clean.lower():
                    seen_b.add(b_norm.lower())
                    brands.append(b_norm)
            for t in doc.get("indications_and_usage") or []:
                ind_texts.append(str(t))
            for t in doc.get("mechanism_of_action") or []:
                moa_texts.append(str(t))
            for t in doc.get("boxed_warning") or []:
                boxed_texts.append(str(t))

        return {
            "brands": brands[:10],
            "indications": clean_fda_text(ind_texts, max_chars=750),
            "mechanism": clean_fda_text(moa_texts, max_chars=600),
            "boxed_warning": clean_fda_text(boxed_texts, max_chars=350),
            "source": "openfda_multi_nda",
        }
    except Exception:
        return None


async def fetch_chembl_target_and_moa(client: httpx.AsyncClient, drug_name: str) -> Optional[Dict[str, Any]]:
    if not drug_name.strip():
        return None
    try:
        r = await client.get(
            "https://www.ebi.ac.uk/chembl/api/data/molecule/search.json",
            params={"q": drug_name.strip(), "limit": 3},
            timeout=4.0,
        )
        if r.status_code != 200:
            return None
        mols = r.json().get("molecules") or []
        if not mols:
            return None
        best = next(
            (m for m in mols if str(m.get("pref_name") or "").lower() == drug_name.strip().lower()),
            mols[0],
        )
        chembl_id = best.get("molecule_chembl_id")
        smiles = (best.get("molecule_structures") or {}).get("canonical_smiles") or ""
        moa_str = ""
        target_name = ""
        if chembl_id:
            rm = await client.get(
                "https://www.ebi.ac.uk/chembl/api/data/mechanism.json",
                params={"molecule_chembl_id": chembl_id},
                timeout=4.0,
            )
            if rm.status_code == 200:
                mechs = rm.json().get("mechanisms") or []
                if mechs:
                    moa_str = str(mechs[0].get("mechanism_of_action") or "")
                    target_name = moa_str
        return {
            "chembl_id": chembl_id,
            "pref_name": str(best.get("pref_name") or "").title(),
            "smiles": smiles,
            "target": target_name,
            "mechanism": moa_str,
            "source": "chembl",
        }
    except Exception:
        return None


async def fetch_rcsb_pdb_ids(client: httpx.AsyncClient, query: str, rows: int = 3) -> List[str]:
    if not query.strip():
        return []
    try:
        payload = {
            "query": {"type": "terminal", "service": "full_text", "parameters": {"value": query.strip()}},
            "return_type": "entry",
            "request_options": {"paginate": {"start": 0, "rows": rows}},
        }
        r = await resilient_request(client, "POST", "https://search.rcsb.org/rcsbsearch/v2/query", json_body=payload, timeout=4.0)
        if not r or r.status_code != 200:
            return []
        return [x.get("identifier") for x in r.json().get("result_set", []) if x.get("identifier")]
    except Exception:
        return []


async def fetch_rcsb_pdb_by_inchikey(
    client: httpx.AsyncClient,
    full_inchikey: str,
    connectivity_inchikey: str = "",
    rows: int = 3,
) -> List[str]:
    """3-Way InChIKey <-> RCSB PDB query using rcsb_chem_comp_descriptor.inchikey."""
    for ik in (full_inchikey, connectivity_inchikey):
        if not ik:
            continue
        try:
            payload = {
                "query": {
                    "type": "terminal",
                    "service": "text_chem",
                    "parameters": {
                        "attribute": "rcsb_chem_comp_descriptor.inchikey",
                        "operator": "exact_match",
                        "value": ik,
                    },
                },
                "return_type": "entry",
                "request_options": {"paginate": {"start": 0, "rows": rows}},
            }
            r = await resilient_request(client, "POST", "https://search.rcsb.org/rcsbsearch/v2/query", json_body=payload, timeout=4.0)
            if r and r.status_code == 200:
                ids = [x.get("identifier") for x in r.json().get("result_set", []) if x.get("identifier")]
                if ids:
                    return ids
        except Exception:
            continue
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


async def _fetch_crossref_work(client: httpx.AsyncClient, doi: str) -> Optional[Dict[str, Any]]:
    try:
        r = await client.get(f"https://api.crossref.org/works/{doi}", headers=HEADERS, timeout=4.0)
        return r.json().get("message", {}) if r.status_code == 200 else None
    except Exception:
        return None


async def _fetch_openalex_work(client: httpx.AsyncClient, doi: str) -> Optional[Dict[str, Any]]:
    try:
        r = await client.get(f"https://api.openalex.org/works/https://doi.org/{doi}", headers=HEADERS, timeout=4.0)
        return r.json() if r.status_code == 200 else None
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


async def discover_entity_locked_dois(client: httpx.AsyncClient, entity_query: str) -> List[Dict[str, Any]]:
    """Queries Europe PMC + OpenAlex + CrossRef and requires strict entity overlap."""
    if not entity_query.strip():
        return []
    q = entity_query.strip()
    epmc_task = client.get(
        "https://www.ebi.ac.uk/europepmc/webservices/rest/search",
        params={"query": f'TITLE:"{q}" OR "{q}"', "format": "json", "pageSize": 5},
        headers=HEADERS,
        timeout=4.0,
    )
    oa_task = client.get(
        "https://api.openalex.org/works",
        params={"search": q, "per-page": 5},
        headers=HEADERS,
        timeout=4.0,
    )
    cr_task = client.get(
        "https://api.crossref.org/works",
        params={"query.title": q, "rows": 5},
        headers=HEADERS,
        timeout=4.0,
    )
    r_ep, r_oa, r_cr = await asyncio.gather(epmc_task, oa_task, cr_task, return_exceptions=True)

    cands: List[Dict[str, Any]] = []
    if not isinstance(r_ep, Exception) and r_ep.status_code == 200:
        for item in r_ep.json().get("resultList", {}).get("result", []):
            doi = VerifiedDOIGatekeeper.normalize_doi(item.get("doi") or "")
            title = item.get("title") or ""
            journal = item.get("journalTitle") or ""
            vr = VerifiedDOIGatekeeper.verify(doi=doi, title=title, publisher=journal, journal=journal, expected_hint=q)
            if vr.verified:
                cands.append({
                    "doi": doi, "title": title, "journal": journal, "publisher": journal,
                    "pmid": str(item.get("pmid") or ""), "citation_count": int(item.get("citedByCount") or 0),
                    "year": int(item.get("pubYear") or 2020), "publisher_verified": True, "source": "europepmc",
                })
    if not isinstance(r_oa, Exception) and r_oa.status_code == 200:
        for w in r_oa.json().get("results", []):
            doi = VerifiedDOIGatekeeper.normalize_doi(w.get("doi") or "")
            title = w.get("title") or ""
            src = (w.get("primary_location") or {}).get("source") or {}
            journal = src.get("display_name") or ""
            pub = src.get("host_organization_name") or ""
            concepts = [str(c.get("display_name") or "") for c in (w.get("concepts") or [])]
            vr = VerifiedDOIGatekeeper.verify(doi=doi, title=title, publisher=pub, journal=journal, expected_hint=q, concepts=concepts)
            if vr.verified:
                cands.append({
                    "doi": doi, "title": title, "journal": journal, "publisher": pub,
                    "citation_count": int(w.get("cited_by_count") or 0),
                    "year": int(w.get("publication_year") or 2020), "publisher_verified": True, "source": "openalex",
                })
    if not isinstance(r_cr, Exception) and r_cr.status_code == 200:
        for msg in r_cr.json().get("message", {}).get("items", []):
            doi = VerifiedDOIGatekeeper.normalize_doi(msg.get("DOI") or "")
            title = (msg.get("title") or [""])[0]
            journal = (msg.get("container-title") or [""])[0]
            pub = msg.get("publisher") or ""
            vr = VerifiedDOIGatekeeper.verify(doi=doi, title=title, publisher=pub, journal=journal, crossref_msg=msg, expected_hint=q)
            if vr.verified:
                yr = ((msg.get("published-print") or msg.get("published-online") or {}).get("date-parts") or [[2020]])[0][0]
                cands.append({
                    "doi": doi, "title": title, "journal": journal, "publisher": pub,
                    "citation_count": int(msg.get("is-referenced-by-count") or 0),
                    "year": int(yr), "publisher_verified": True, "source": "crossref",
                })

    seen = set()
    unique = []
    for c in cands:
        dl = c["doi"].lower()
        if dl not in seen:
            seen.add(dl)
            unique.append(c)
    return unique


async def fetch_everything_from_doi(doi: str, mode: str = "medication", expected_hint: Optional[str] = None) -> Dict[str, Any]:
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
        title = (cr_msg.get("title") or [""])[0] if cr_msg else ""
        journal = (cr_msg.get("container-title") or [""])[0] if cr_msg else ""
        publisher = (cr_msg.get("publisher") or "") if cr_msg else ""
        citations = int(cr_msg.get("is-referenced-by-count") or 0) if cr_msg else 0
        year = int(((cr_msg.get("published-print") or cr_msg.get("published-online") or {}).get("date-parts") or [[2020]])[0][0]) if cr_msg else 2020

        concepts, mesh_terms = [], []
        if oa_work:
            title = title or (oa_work.get("title") or "")
            src = (oa_work.get("primary_location") or {}).get("source") or {}
            journal = journal or (src.get("display_name") or "")
            publisher = publisher or (src.get("host_organization_name") or "")
            citations = max(citations, int(oa_work.get("cited_by_count") or 0))
            year = int(oa_work.get("publication_year") or year)
            concepts = [str(c.get("display_name") or "") for c in (oa_work.get("concepts") or []) if c.get("display_name")]
            mesh_terms = [str(m.get("descriptor_name") or "") for m in (oa_work.get("mesh") or []) if m.get("descriptor_name")]

        pmid, pmcid, pdb_ids = "", "", []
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
            doi=norm_doi, title=title, publisher=publisher, journal=journal,
            crossref_msg=cr_msg, expected_hint=expected_hint, concepts=concepts + mesh_terms,
        )
        if not vr.verified:
            return {"verified": False, "verification_error": vr.reason, "doi": norm_doi}

        entity_cands: List[str] = []
        if expected_hint and expected_hint.strip():
            entity_cands.append(expected_hint.strip())
        if epmc:
            for ch in ((epmc.get("chemicalList") or {}).get("chemical") or []):
                nm = str(ch.get("name") or "").strip()
                if nm and len(nm) >= 3:
                    entity_cands.append(nm)
        for m in mesh_terms:
            if m and len(m) >= 3 and m.lower() not in _STOPWORDS:
                entity_cands.append(m)
        for tok in re.findall(r"[A-Za-z][A-Za-z0-9\-]{3,}", title):
            if tok.lower() not in _STOPWORDS:
                entity_cands.append(tok)

        primary_entity = entity_cands[0] if entity_cands else ""
        pubchem_res = None
        for cand in entity_cands[:3]:
            pubchem_res = await fetch_pubchem_compound(client, cand, is_smiles=False)
            if pubchem_res:
                primary_entity = cand
                break

        openfda_res, rx_brands, chembl_res = await asyncio.gather(
            fetch_openfda_multi_nda(client, primary_entity) if (mode == "medication" and primary_entity) else asyncio.sleep(0, result=None),
            fetch_rxnorm_brands(client, primary_entity) if (mode == "medication" and primary_entity) else asyncio.sleep(0, result=[]),
            fetch_chembl_target_and_moa(client, primary_entity) if primary_entity else asyncio.sleep(0, result=None),
        )
        if not pdb_ids and primary_entity:
            pdb_ids = await fetch_rcsb_pdb_ids(client, primary_entity, rows=2)

        merged_brands = list(dict.fromkeys(((openfda_res or {}).get("brands") or []) + (rx_brands or [])))
        if openfda_res:
            openfda_res["brands"] = merged_brands

        meta = VerifiedDOIGatekeeper.sanitize_metadata(
            doi=norm_doi, title=title, journal=journal, publisher=publisher,
            year=year, citation_count=citations, concepts=concepts,
            mesh_terms=mesh_terms, pdb_ids=pdb_ids, pmid=pmid, pmcid=pmcid,
        )

        verified_sources: List[Dict[str, Any]] = [
            {
                "id": f"src_doi_{norm_doi.replace('/', '_')}",
                "title": meta["title"], "journalOrSource": meta["journal"] or meta["publisher"],
                "doi": norm_doi, "url": f"https://doi.org/{norm_doi}",
                "repositoryType": "crossref", "authorityTier": "tier1RegulatoryPeerReviewed",
                "publicationYear": meta["year"], "isPeerReviewed": True, "citationCount": meta["citation_count"],
            },
            {
                "id": f"src_oa_{norm_doi.replace('/', '_')}",
                "title": f"{meta['title']} (OpenAlex Concept Graph)",
                "journalOrSource": meta["journal"] or "OpenAlex",
                "doi": norm_doi, "url": f"https://openalex.org/works/https://doi.org/{norm_doi}",
                "repositoryType": "openAlex", "authorityTier": "tier1RegulatoryPeerReviewed",
                "publicationYear": meta["year"], "isPeerReviewed": True,
            },
        ]
        if pmid:
            verified_sources.append({
                "id": f"src_pmid_{pmid}", "title": f"{meta['title']} (PubMed)",
                "journalOrSource": "NCBI PubMed", "pmid": pmid, "doi": norm_doi,
                "url": f"https://pubmed.ncbi.nlm.nih.gov/{pmid}/",
                "repositoryType": "pubmed", "authorityTier": "tier1RegulatoryPeerReviewed",
                "publicationYear": meta["year"], "isPeerReviewed": True,
            })
        if pdb_ids:
            verified_sources.append({
                "id": f"src_pdb_{pdb_ids[0]}", "title": f"RCSB PDB Structure {', '.join(pdb_ids[:2])}",
                "journalOrSource": "RCSB Protein Data Bank",
                "url": f"https://www.rcsb.org/structure/{pdb_ids[0]}",
                "repositoryType": "rcsbPdb", "authorityTier": "tier1RegulatoryPeerReviewed",
                "publicationYear": meta["year"], "isPeerReviewed": True,
            })
        if openfda_res:
            verified_sources.append({
                "id": f"src_openfda_{primary_entity.lower().replace(' ', '_')}",
                "title": f"{primary_entity} FDA Multi-NDA Structured Product Label",
                "journalOrSource": "U.S. FDA / OpenFDA",
                "url": f"https://api.fda.gov/drug/label.json?search=openfda.generic_name:{primary_entity}",
                "repositoryType": "fdaAccessData", "authorityTier": "tier1RegulatoryPeerReviewed",
                "publicationYear": meta["year"], "isPeerReviewed": True,
            })
        if pubchem_res and pubchem_res.get("cid"):
            verified_sources.append({
                "id": f"src_pubchem_{pubchem_res['cid']}",
                "title": f"{primary_entity} PubChem Compound CID {pubchem_res['cid']}",
                "journalOrSource": "NIH PubChem",
                "url": f"https://pubchem.ncbi.nlm.nih.gov/compound/{pubchem_res['cid']}",
                "repositoryType": "pubchem", "authorityTier": "tier1RegulatoryPeerReviewed",
                "publicationYear": meta["year"], "isPeerReviewed": True,
            })

        return {
            "verified": True,
            "metadata": meta,
            "primary_entity": primary_entity,
            "pubchem": pubchem_res,
            "openfda": openfda_res,
            "chembl": chembl_res,
            "verified_sources": verified_sources,
        }


async def gather_entity_locked_evidence(
    name: str = "",
    brand_names: str = "",
    doi: str = "",
    pmid: str = "",
    smiles: str = "",
    target: str = "",
    catalyst: str = "",
    mode: str = "medication",
) -> Dict[str, Any]:
    san = CanonicalStructureAnchor.sanitize_input(name)
    sanitized_name = san["sanitized_name"] or name.strip()
    cache_key = make_cache_key(
        "ev4",
        f"{mode}|{sanitized_name}|{brand_names.strip()}|{doi.strip()}|{pmid.strip()}|{smiles.strip()}|{target.strip()}",
    )
    cached = cache_get(cache_key, ttl_seconds=86400 * 7)
    if cached is not None:
        return cached

    async with httpx.AsyncClient() as client:
        # 1. If PMID is entered, deterministically couple PMID -> DOI first
        pmid_res = await fetch_by_pmid(client, pmid) if pmid.strip() else None
        entity_name = sanitized_name or brand_names.strip()

        tasks: Dict[str, Any] = {}
        if entity_name:
            tasks["pubchem"] = fetch_pubchem_compound(client, entity_name, is_smiles=False)
            tasks["chembl"] = fetch_chembl_target_and_moa(client, entity_name)
            if mode == "medication":
                tasks["openfda"] = fetch_openfda_multi_nda(client, entity_name)
                tasks["rxnorm_brands"] = fetch_rxnorm_brands(client, entity_name)
            tasks["pdb_ids"] = fetch_rcsb_pdb_ids(client, f"{entity_name} {target}".strip(), rows=3)
            if not pmid_res:
                tasks["discovered_dois"] = discover_entity_locked_dois(client, entity_name)
        elif smiles.strip():
            tasks["pubchem"] = fetch_pubchem_compound(client, smiles, is_smiles=True)
        elif target.strip() or catalyst.strip():
            tasks["discovered_dois"] = discover_entity_locked_dois(client, f"{target} {catalyst}".strip())
            tasks["pdb_ids"] = fetch_rcsb_pdb_ids(client, target.strip(), rows=2)

        results = await asyncio.gather(*tasks.values(), return_exceptions=True) if tasks else []
        out: Dict[str, Any] = {
            "sanitized_name": sanitized_name,
            "stripped_salt": san["stripped_salt"],
        }
        for k, val in zip(tasks.keys(), results):
            if not isinstance(val, Exception) and val is not None:
                out[k] = val
        if pmid_res:
            out["pmid_resolved"] = pmid_res

        # 2. Compute Standard InChIKey + UniChem 2.0 + 3-way RCSB PDB InChIKey triangulation
        resolved_smiles = smiles.strip() or (out.get("pubchem") or {}).get("smiles") or (out.get("chembl") or {}).get("smiles") or ""
        if resolved_smiles:
            anchor = await CanonicalStructureAnchor.anchor(raw_name=entity_name, smiles=resolved_smiles, client=client)
            out["anchor"] = {
                "sanitized_name": anchor.sanitized_name,
                "stripped_salt": anchor.stripped_salt,
                "canonical_smiles": anchor.canonical_smiles,
                "full_inchikey": anchor.full_inchikey,
                "connectivity_inchikey": anchor.connectivity_inchikey,
                "is_organometallic": anchor.is_organometallic,
                "unichem_ids": anchor.unichem_ids,
            }
            if anchor.full_inchikey:
                ik_pdbs = await fetch_rcsb_pdb_by_inchikey(client, anchor.full_inchikey, anchor.connectivity_inchikey, rows=3)
                merged_pdbs = list(dict.fromkeys(ik_pdbs + (out.get("pdb_ids") or []) + (anchor.unichem_ids.get("pdb") or [])))
                if merged_pdbs:
                    out["pdb_ids"] = merged_pdbs[:5]

        cache_set(cache_key, out)
        return out
