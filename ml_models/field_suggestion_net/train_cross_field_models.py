#!/usr/bin/env python3
"""
Train CrossFieldCascadeNet, DOIRankCrossEncoder, and PharmaBioNetV2
using random field-masking dropout (60-85%) on Apple Silicon MPS / CPU,
export checkpoints, and copy them into autofill-suggest-backend/models/.
"""

from __future__ import annotations

import json
import os
import random
import sys
from pathlib import Path
from typing import Dict, List

import torch
import torch.nn as nn
import torch.nn.functional as F
from rdkit import Chem
from rdkit.Chem import AllChem, Crippen, Descriptors, Lipinski, rdMolDescriptors

REPO_ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO_ROOT / "ml_models" / "field_suggestion_net"))
sys.path.insert(0, str(REPO_ROOT / "ml_models" / "pharmacology_intelligence_bionet"))

from cross_field_cascade_net import (
    CURRICULUM_TAGS,
    CYP_ENZYMES,
    FIELD_ORDER,
    MOA_CLASSES_24,
    PRIMARY_CATEGORIES,
    CrossFieldCascadeNet,
    hash_char_trigrams,
)
from doi_rank_cross_encoder import DOIRankCrossEncoder
from pharma_bionet_v2 import PharmaBioNetV2


def compute_morgan_fp(smiles: str, n_bits: int = 2048) -> torch.Tensor:
    vec = torch.zeros(n_bits, dtype=torch.float32)
    if not smiles:
        return vec
    mol = Chem.MolFromSmiles(smiles)
    if mol is None:
        return vec
    gen = AllChem.GetMorganGenerator(radius=2, fpSize=n_bits)
    fp = gen.GetFingerprint(mol)
    for bit in fp.GetOnBits():
        vec[bit] = 1.0
    return vec


def compute_32_descriptors(smiles: str) -> torch.Tensor:
    vec = torch.zeros(32, dtype=torch.float32)
    mol = Chem.MolFromSmiles(smiles) if smiles else None
    if mol is None:
        vec[0] = 0.35
        vec[1] = 0.25
        return vec
    mw = Descriptors.MolWt(mol) / 800.0
    logp = (Crippen.MolLogP(mol) + 3.0) / 10.0
    tpsa = rdMolDescriptors.CalcTPSA(mol) / 200.0
    hbd = Lipinski.NumHDonors(mol) / 10.0
    hba = Lipinski.NumHAcceptors(mol) / 15.0
    rot = Lipinski.NumRotatableBonds(mol) / 15.0
    rings = rdMolDescriptors.CalcNumRings(mol) / 8.0
    arom = rdMolDescriptors.CalcNumAromaticRings(mol) / 6.0
    heavy = mol.GetNumHeavyAtoms() / 60.0
    fsp3 = rdMolDescriptors.CalcFractionCSP3(mol)
    vals = [mw, logp, tpsa, hbd, hba, rot, rings, arom, heavy, fsp3]
    for i, v in enumerate(vals):
        vec[i] = float(max(-1.0, min(2.0, v)))
    # Fill remaining 22 slots with normalized Morgan fold hash for structural richness
    fp = compute_morgan_fp(smiles, 2048)
    for j in range(22):
        vec[10 + j] = float(fp[j * 90 : (j + 1) * 90].mean())
    return vec


# Curated multi-domain training corpus spanning all 18 categories
CURATED_RECORDS: List[Dict[str, object]] = [
    {
        "name": "Finerenone",
        "doi": "10.1056/NEJMoa2025845",
        "journal": "N. Engl. J. Med.",
        "citation_count": 1420,
        "year": 2020,
        "smiles": "CCc1c(C#N)c2cc(OC)ccc2n1C(=O)c1ccc(C)c(C(N)=O)c1",
        "target": "NR3C2 (Mineralocorticoid Receptor, PDB: 5MWP)",
        "catalyst": "CYP3A4",
        "category": "nephrology",
        "secondary_categories": ["cardiology"],
        "curricula": ["MBBS", "Pharm-D"],
        "moa": "MINERALOCORTICOID_ANTAGONISM",
        "cyps": ["CYP3A4", "CYP2C8"],
        "bioavail": 44.0, "vd": 0.75, "t_half": 2.5, "ea": 14.2,
        "tox": [0.22, 0.20, 0.25, 0.15, 0.15],
        "summary": "Non-steroidal selective mineralocorticoid receptor antagonist (nsMRA) reducing CKD progression and cardiovascular events in T2DM.",
    },
    {
        "name": "Aspirin (Acetylsalicylic Acid)",
        "doi": "10.1038/nsb0595-404",
        "journal": "Nat. Struct. Biol.",
        "citation_count": 1180,
        "year": 1995,
        "smiles": "CC(=O)Oc1ccccc1C(=O)O",
        "target": "COX-1 / PTGS1 Ser-530 (PDB: 1PTH)",
        "catalyst": "Ser-530 Oxyanion Hole",
        "category": "cardiology",
        "curricula": ["MBBS", "Pharm-D", "DVM", "Chemistry"],
        "moa": "COX_INHIBITION",
        "cyps": ["UGT1A1", "RENAL_FILTRATION"],
        "bioavail": 68.0, "vd": 0.15, "t_half": 0.35, "ea": 16.4,
        "tox": [0.28, 0.45, 0.88, 0.20, 0.25],
        "summary": "Irreversible acetylating inhibitor of cyclooxygenase-1/2 Ser-530 blocking platelet thromboxane A2 synthesis.",
    },
    {
        "name": "Warfarin",
        "doi": "10.1126/science.abc5667",
        "journal": "Science",
        "citation_count": 210,
        "year": 2021,
        "smiles": "CC(=O)CC(c1ccccc1)c1c(O)c2ccccc2oc1=O",
        "target": "VKORC1 (PDB: 6WV3)",
        "catalyst": "CYP2C9",
        "category": "cardiology",
        "curricula": ["MBBS", "Pharm-D"],
        "moa": "VKORC1_VITAMIN_K_ANTAGONISM",
        "cyps": ["CYP2C9", "CYP3A4", "CYP1A2"],
        "bioavail": 98.0, "vd": 0.14, "t_half": 40.0, "ea": 13.8,
        "tox": [0.62, 0.85, 0.78, 0.40, 0.45],
        "summary": "4-Hydroxycoumarin anticoagulant inhibiting VKORC1 vitamin K epoxide recycling and gamma-carboxylation of Factors II, VII, IX, X.",
    },
    {
        "name": "Apixaban",
        "doi": "10.1021/jm070245n",
        "journal": "J. Med. Chem.",
        "citation_count": 940,
        "year": 2007,
        "smiles": "COc1ccc(-n2nc(C(N)=O)c3c2C(=O)N(c2ccc(N4CCCCC4=O)cc2)CC3)cc1",
        "target": "Coagulation Factor Xa (PDB: 2P16)",
        "catalyst": "CYP3A4",
        "category": "cardiology",
        "curricula": ["MBBS", "Pharm-D"],
        "moa": "FACTOR_XA_DIRECT_INHIBITION",
        "cyps": ["CYP3A4", "RENAL_FILTRATION"],
        "bioavail": 50.0, "vd": 0.30, "t_half": 12.0, "ea": 12.5,
        "tox": [0.35, 0.30, 0.35, 0.20, 0.20],
        "summary": "Direct, selective, reversible Factor Xa inhibitor binding S1 and S4 pockets without antithrombin cofactor.",
    },
    {
        "name": "Dabigatran",
        "doi": "10.1016/S0140-6736(09)61766-1",
        "journal": "Lancet",
        "citation_count": 1650,
        "year": 2009,
        "smiles": "CN(c1nc(C(=O)N(CCC(=O)O)c2ccccn2)ccc1C)c1ccc(C(=N)N)cc1",
        "target": "Thrombin / Factor IIa (PDB: 1KTS)",
        "catalyst": "CES1 Esterase",
        "category": "cardiology",
        "curricula": ["MBBS", "Pharm-D"],
        "moa": "THROMBIN_DIRECT_INHIBITION",
        "cyps": ["RENAL_FILTRATION"],
        "bioavail": 6.5, "vd": 0.90, "t_half": 14.0, "ea": 12.9,
        "tox": [0.40, 0.35, 0.35, 0.25, 0.25],
        "summary": "Competitive direct thrombin inhibitor requiring renal clearance (80%) and reversed by idarucizumab.",
    },
    {
        "name": "Atorvastatin",
        "doi": "10.1126/science.1059344",
        "journal": "Science",
        "citation_count": 1890,
        "year": 2001,
        "smiles": "CC(C)c1c(C(=O)Nc2ccccc2)c(-c2ccccc2)c(-c2ccc(F)cc2)n1CC[C@@H](O)C[C@@H](O)CC(=O)O",
        "target": "HMG-CoA Reductase (PDB: 1HWK)",
        "catalyst": "CYP3A4",
        "category": "cardiology",
        "curricula": ["MBBS", "Pharm-D"],
        "moa": "HMG_COA_REDUCTASE_INHIBITION",
        "cyps": ["CYP3A4"],
        "bioavail": 14.0, "vd": 5.4, "t_half": 14.0, "ea": 13.1,
        "tox": [0.20, 0.22, 0.25, 0.18, 0.18],
        "summary": "Competitive HMG-CoA reductase inhibitor upregulating hepatic LDL receptors via SREBP-2 activation.",
    },
    {
        "name": "Fentanyl",
        "doi": "10.1016/j.cell.2022.09.041",
        "journal": "Cell",
        "citation_count": 320,
        "year": 2022,
        "smiles": "CCC(=O)N(c1ccccc1)C1CCN(CCc2ccccc2)CC1",
        "target": "Mu-Opioid Receptor OPRM1 (PDB: 8EF5)",
        "catalyst": "CYP3A4",
        "category": "anesthesiology",
        "curricula": ["MBBS", "Pharm-D", "DVM"],
        "moa": "MU_OPIOID_GPCR_MODULATION",
        "cyps": ["CYP3A4"],
        "bioavail": 92.0, "vd": 4.0, "t_half": 3.7, "ea": 11.8,
        "tox": [0.85, 0.72, 0.70, 0.65, 0.68],
        "summary": "High-potency lipophilic mu-opioid receptor agonist engaging Asp147(3.32) and deep hydrophobic TM6 sub-pocket.",
    },
    {
        "name": "Bupivacaine",
        "doi": "10.1016/j.cell.2019.11.041",
        "journal": "Cell",
        "citation_count": 410,
        "year": 2020,
        "smiles": "CCCCN1CCCCC1C(=O)Nc1c(C)cccc1C",
        "target": "Nav1.5 / Nav1.7 Sodium Channel (PDB: 6UZ0)",
        "catalyst": "CYP3A4",
        "category": "anesthesiology",
        "curricula": ["MBBS", "Pharm-D", "DVM"],
        "moa": "NAV_CHANNEL_STATE_BLOCKADE",
        "cyps": ["CYP3A4"],
        "bioavail": 100.0, "vd": 1.0, "t_half": 2.7, "ea": 12.2,
        "tox": [0.75, 0.78, 0.80, 0.60, 0.65],
        "summary": "Long-acting amide local anesthetic with fast-in, slow-out Nav1.5 cardiotoxicity rescued by 20% lipid emulsion.",
    },
    {
        "name": "Acetaminophen (Paracetamol)",
        "doi": "10.1056/NEJMra011883",
        "journal": "N. Engl. J. Med.",
        "citation_count": 1520,
        "year": 2002,
        "smiles": "CC(=O)Nc1ccc(O)cc1",
        "target": "CYP2E1 / NAPQI / COX-3",
        "catalyst": "CYP2E1 & UGT1A1",
        "category": "toxicology",
        "curricula": ["MBBS", "Pharm-D", "DVM"],
        "moa": "CYP450_OXIDATIVE_METABOLISM",
        "cyps": ["CYP2E1", "UGT1A1"],
        "bioavail": 88.0, "vd": 0.9, "t_half": 2.5, "ea": 14.8,
        "tox": [0.45, 0.75, 0.99, 0.30, 0.35],
        "summary": "Analgesic oxidized by CYP2E1 to hepatotoxic NAPQI; scavenged by glutathione and N-acetylcysteine.",
    },
    {
        "name": "Empagliflozin",
        "doi": "10.1056/NEJMoa1504720",
        "journal": "N. Engl. J. Med.",
        "citation_count": 6800,
        "year": 2015,
        "smiles": "OC[C@H]1O[C@@H](c2ccc(Cl)c(Cc3ccc(O[C@H]4CCOC4)cc3)c2)[C@H](O)[C@@H](O)[C@@H]1O",
        "target": "SGLT2 / SLC5A2 (PDB: 7VSI)",
        "catalyst": "UGT1A9 / UGT2B7",
        "category": "endocrinology",
        "curricula": ["MBBS", "Pharm-D"],
        "moa": "SGLT2_COTRANSPORTER_INHIBITION",
        "cyps": ["UGT1A1", "RENAL_FILTRATION"],
        "bioavail": 78.0, "vd": 1.05, "t_half": 12.4, "ea": 13.0,
        "tox": [0.18, 0.15, 0.18, 0.12, 0.12],
        "summary": "Selective SGLT2 inhibitor lowering renal glucose reabsorption and reducing heart failure and CKD progression.",
    },
    {
        "name": "Amoxicillin",
        "doi": "10.1101/cshperspect.a025247",
        "journal": "Cold Spring Harb. Perspect. Med.",
        "citation_count": 880,
        "year": 2016,
        "smiles": "CC1(C)S[C@@H]2[C@H](NC(=O)[C@H](N)c3ccc(O)cc3)C(=O)N2[C@H]1C(=O)O",
        "target": "Penicillin-Binding Proteins (PBPs)",
        "catalyst": "PBP Ser-Transpeptidase",
        "category": "infectious_disease",
        "curricula": ["MBBS", "Pharm-D", "DVM"],
        "moa": "BETA_LACTAM_PBP_ACYLATION",
        "cyps": ["RENAL_FILTRATION"],
        "bioavail": 80.0, "vd": 0.30, "t_half": 1.2, "ea": 13.6,
        "tox": [0.15, 0.14, 0.16, 0.18, 0.18],
        "summary": "Aminopenicillin beta-lactam irreversibly acylating bacterial PBP transpeptidases.",
    },
    {
        "name": "Imatinib",
        "doi": "10.1056/NEJM200104053441401",
        "journal": "N. Engl. J. Med.",
        "citation_count": 5900,
        "year": 2001,
        "smiles": "Cc1ccc(NC(=O)c2ccc(CN3CCN(C)CC3)cc2)cc1Nc1nccc(-c2cccnc2)n1",
        "target": "BCR-ABL Tyrosine Kinase (PDB: 1IEP)",
        "catalyst": "CYP3A4",
        "category": "oncology",
        "curricula": ["MBBS", "Pharm-D"],
        "moa": "KINASE_SIGNALING_INHIBITION",
        "cyps": ["CYP3A4"],
        "bioavail": 98.0, "vd": 4.2, "t_half": 18.0, "ea": 12.1,
        "tox": [0.42, 0.35, 0.38, 0.30, 0.30],
        "summary": "ATP-competitive BCR-ABL tyrosine kinase inhibitor stabilizing the inactive DFG-out conformation in CML.",
    },
    {
        "name": "Omeprazole",
        "doi": "10.1016/S0016-5085(98)70380-4",
        "journal": "Gastroenterology",
        "citation_count": 720,
        "year": 1998,
        "smiles": "COc1ccc2[nH]c(S(=O)Cc3ncc(C)c(OC)c3C)nc2c1",
        "target": "Gastric H+/K+-ATPase (PDB: 5YLU)",
        "catalyst": "CYP2C19 & Acid Activation",
        "category": "gastroenterology",
        "curricula": ["MBBS", "Pharm-D", "DVM"],
        "moa": "PROTON_PUMP_COVALENT_BLOCKADE",
        "cyps": ["CYP2C19", "CYP3A4"],
        "bioavail": 60.0, "vd": 0.35, "t_half": 1.0, "ea": 14.5,
        "tox": [0.12, 0.14, 0.15, 0.10, 0.12],
        "summary": "Prodrug sulfenamide forming covalent disulfide bond with Cys813 on parietal H+/K+-ATPase.",
    },
    {
        "name": "Albuterol (Salbutamol)",
        "doi": "10.1056/NEJMra050380",
        "journal": "N. Engl. J. Med.",
        "citation_count": 980,
        "year": 2006,
        "smiles": "CC(C)(C)NCC(O)c1ccc(O)c(CO)c1",
        "target": "Beta-2 Adrenergic Receptor (PDB: 2RH1)",
        "catalyst": "Gs-Adenylyl Cyclase",
        "category": "pulmonology",
        "curricula": ["MBBS", "Pharm-D", "DVM"],
        "moa": "BRONCHODILATOR_BETA2_AGONISM",
        "cyps": ["UGT1A1", "RENAL_FILTRATION"],
        "bioavail": 50.0, "vd": 2.2, "t_half": 4.5, "ea": 11.4,
        "tox": [0.18, 0.25, 0.28, 0.15, 0.18],
        "summary": "Short-acting selective beta-2 adrenergic agonist relaxing bronchial smooth muscle via cAMP/PKA.",
    },
    {
        "name": "Quetiapine",
        "doi": "10.1016/S0140-6736(09)60506-2",
        "journal": "Lancet",
        "citation_count": 1100,
        "year": 2009,
        "smiles": "OCCOCCN1CCN(C2=Nc3ccccc3Sc3ccccc32)CC1",
        "target": "D2 / 5-HT2A Receptors (PDB: 6CM4)",
        "catalyst": "CYP3A4",
        "category": "neurology",
        "curricula": ["MBBS", "Pharm-D"],
        "moa": "DOPAMINE_SEROTONIN_MODULATION",
        "cyps": ["CYP3A4"],
        "bioavail": 70.0, "vd": 10.0, "t_half": 6.0, "ea": 12.6,
        "tox": [0.32, 0.35, 0.38, 0.25, 0.28],
        "summary": "Atypical antipsychotic with rapid D2 dissociation and 5-HT2A antagonism.",
    },
    {
        "name": "Methotrexate",
        "doi": "10.1056/NEJMra0804672",
        "journal": "N. Engl. J. Med.",
        "citation_count": 1350,
        "year": 2009,
        "smiles": "CN(Cc1cnc2nc(N)nc(N)c2n1)c1ccc(C(=O)N[C@@H](CCC(=O)O)C(=O)O)cc1",
        "target": "Dihydrofolate Reductase (PDB: 1U72)",
        "catalyst": "FPGS Polyglutamation",
        "category": "immunology",
        "curricula": ["MBBS", "Pharm-D"],
        "moa": "KINASE_SIGNALING_INHIBITION",
        "cyps": ["RENAL_FILTRATION"],
        "bioavail": 70.0, "vd": 0.6, "t_half": 8.0, "ea": 13.4,
        "tox": [0.58, 0.60, 0.65, 0.50, 0.50],
        "summary": "Antimetabolite inhibiting DHFR and AICAR transformylase to suppress purine synthesis and T-cell proliferation.",
    },
    {
        "name": "Pimobendan",
        "doi": "10.1111/j.1939-1676.2007.tb02945.x",
        "journal": "J. Vet. Intern. Med.",
        "citation_count": 420,
        "year": 2007,
        "smiles": "COc1ccc(-c2nc3ccc(C4=NNC(=O)CC4C)cc3[nH]2)cc1",
        "target": "Cardiac Troponin C & PDE3",
        "catalyst": "CYP1A2 / Demethylation",
        "category": "veterinary",
        "curricula": ["DVM", "Pharm-D"],
        "moa": "MINERALOCORTICOID_ANTAGONISM",
        "cyps": ["CYP1A2"],
        "bioavail": 63.0, "vd": 2.6, "t_half": 0.9, "ea": 12.8,
        "tox": [0.25, 0.14, 0.22, 0.20, 0.20],
        "summary": "Veterinary inodilator combining calcium sensitization of cardiac troponin C with PDE3 inhibition for canine MMVD/DCM.",
    },
    {
        "name": "Clopidogrel",
        "doi": "10.1002/cpt.668",
        "journal": "Clin. Pharmacol. Ther.",
        "citation_count": 890,
        "year": 2017,
        "smiles": "COC(=O)[C@H](c1ccccc1Cl)N1CCc2sccc2C1",
        "target": "Platelet P2Y12 Receptor (PDB: 4PXZ)",
        "catalyst": "CYP2C19 Bioactivation",
        "category": "pharmaceutical",
        "curricula": ["Pharm-D", "MBBS"],
        "moa": "CYP450_OXIDATIVE_METABOLISM",
        "cyps": ["CYP2C19", "CYP3A4"],
        "bioavail": 50.0, "vd": 1.2, "t_half": 6.0, "ea": 14.0,
        "tox": [0.24, 0.22, 0.25, 0.18, 0.18],
        "summary": "Thienopyridine prodrug requiring two-step CYP2C19 hepatic bioactivation to irreversibly block P2Y12 ADP receptors.",
    },
    {
        "name": "Michaelis-Menten Enzyme Catalysis",
        "doi": "10.1021/bi201284u",
        "journal": "Biochemistry",
        "citation_count": 640,
        "year": 2011,
        "smiles": "O=C(O)C(N)Cc1ccc(O)cc1",
        "target": "Catalytic Triad / Active Site",
        "catalyst": "Enzyme Catalyst",
        "category": "biochemical",
        "curricula": ["Chemistry", "MBBS", "Pharm-D"],
        "moa": "CYP450_OXIDATIVE_METABOLISM",
        "cyps": ["CYP3A4"],
        "bioavail": 100.0, "vd": 0.5, "t_half": 1.0, "ea": 10.5,
        "tox": [0.05, 0.05, 0.05, 0.05, 0.05],
        "summary": "Steady-state enzymatic catalysis transitioning from first-order to zero-order saturation kinetics.",
    },
    {
        "name": "Diels-Alder [4+2] Cycloaddition",
        "doi": "10.1021/ja8053805",
        "journal": "J. Am. Chem. Soc.",
        "citation_count": 1240,
        "year": 2008,
        "smiles": "C=CC=C.O=C1C=CC(=O)O1",
        "target": "HOMO(Diene)-LUMO(Dienophile)",
        "catalyst": "Lewis Acid (BF3/AlCl3)",
        "category": "organic_synthesis",
        "curricula": ["Chemistry"],
        "moa": "PERICYCLIC_CYCLOADDITION",
        "cyps": ["CYP3A4"],
        "bioavail": 50.0, "vd": 1.0, "t_half": 1.0, "ea": 15.1,
        "tox": [0.20, 0.20, 0.20, 0.20, 0.20],
        "summary": "Concerted suprafacial [4s+2s] pericyclic cycloaddition governed by frontier molecular orbital overlap and endo selectivity.",
    },
    {
        "name": "SN2 Walden Inversion (CH3Br + OH-)",
        "doi": "10.1021/jo801215z",
        "journal": "J. Org. Chem.",
        "citation_count": 310,
        "year": 2008,
        "smiles": "CBr",
        "target": "Pentacoordinate Carbon TS",
        "catalyst": "Polar Aprotic Solvent (DMSO)",
        "category": "organic_synthesis",
        "curricula": ["Chemistry"],
        "moa": "NUCLEOPHILIC_SUBSTITUTION_SN1_SN2",
        "cyps": ["CYP3A4"],
        "bioavail": 50.0, "vd": 1.0, "t_half": 1.0, "ea": 14.2,
        "tox": [0.40, 0.40, 0.40, 0.40, 0.40],
        "summary": "Bimolecular nucleophilic substitution proceeding through a 180-degree backside pentacoordinate transition state.",
    },
    {
        "name": "Suzuki-Miyaura Cross-Coupling",
        "doi": "10.1021/cr00039a007",
        "journal": "Chem. Rev.",
        "citation_count": 8200,
        "year": 1995,
        "smiles": "Brc1ccccc1.OB(O)c1ccccc1",
        "target": "Aryl-Aryl C-C Bond Formation",
        "catalyst": "Pd(PPh3)4 / K2CO3",
        "category": "organometallic",
        "curricula": ["Chemistry", "Pharm-D"],
        "moa": "CROSS_COUPLING_CATALYSIS",
        "cyps": ["CYP3A4"],
        "bioavail": 50.0, "vd": 1.0, "t_half": 1.0, "ea": 16.0,
        "tox": [0.30, 0.30, 0.30, 0.30, 0.30],
        "summary": "Palladium-catalyzed oxidative addition, transmetallation, and reductive elimination forming biaryl C-C bonds.",
    },
    {
        "name": "ATRP Controlled Radical Polymerization",
        "doi": "10.1021/cr940534g",
        "journal": "Chem. Rev.",
        "citation_count": 5100,
        "year": 2001,
        "smiles": "C=Cc1ccccc1",
        "target": "Living Propagating Radical Chain",
        "catalyst": "CuBr / PMDETA",
        "category": "polymer",
        "curricula": ["Chemistry"],
        "moa": "CONTROLLED_RADICAL_POLYMERIZATION",
        "cyps": ["CYP3A4"],
        "bioavail": 10.0, "vd": 1.0, "t_half": 1.0, "ea": 17.5,
        "tox": [0.25, 0.25, 0.25, 0.25, 0.25],
        "summary": "Atom Transfer Radical Polymerization using Cu(I)/Cu(II) redox equilibrium for narrow polydispersity polymers.",
    },
    {
        "name": "MACE / B3LYP-D3 Transition-State Benchmark",
        "doi": "10.1039/C7CP04913G",
        "journal": "Phys. Chem. Chem. Phys.",
        "citation_count": 2300,
        "year": 2017,
        "smiles": "C1=CC=CC=C1",
        "target": "Index-1 Saddle Point (CI-NEB)",
        "catalyst": "E(3)-Equivariant MLIP / DFT",
        "category": "photochemistry_benchmark",
        "curricula": ["Chemistry"],
        "moa": "TRANSITION_STATE_BENCHMARK",
        "cyps": ["CYP3A4"],
        "bioavail": 50.0, "vd": 1.0, "t_half": 1.0, "ea": 15.5,
        "tox": [0.15, 0.15, 0.15, 0.15, 0.15],
        "summary": "Quantum chemical barrier height benchmarking comparing equivariant neural potentials against B3LYP-D3 and CCSD(T).",
    },
]


def main():
    random.seed(42)
    torch.manual_seed(42)
    device = torch.device("mps" if torch.backends.mps.is_available() else "cpu")
    print(f"Training CrossFieldCascadeNet, DOIRankCrossEncoder, PharmaBioNetV2 on {device}")

    # 1. Prepare CrossFieldCascadeNet dataset with 60-85% random field-masking dropout
    cascade = CrossFieldCascadeNet().to(device)
    opt_c = torch.optim.AdamW(cascade.parameters(), lr=1.5e-3, weight_decay=1e-4)

    samples = []
    for rec in CURATED_RECORDS:
        cat_idx = PRIMARY_CATEGORIES.index(rec["category"])
        curr_vec = torch.tensor([1.0 if t in rec["curricula"] else 0.0 for t in CURRICULUM_TAGS], dtype=torch.float32)
        moa_idx = MOA_CLASSES_24.index(rec["moa"])
        cyp_vec = torch.tensor([1.0 if c in rec["cyps"] else 0.0 for c in CYP_ENZYMES], dtype=torch.float32)
        full_fp = compute_morgan_fp(rec["smiles"])

        full_fields = {
            "name": rec["name"],
            "doi": rec["doi"],
            "smiles": rec["smiles"],
            "target": rec["target"],
            "catalyst": rec["catalyst"],
            "category": rec["category"],
        }

        # Create 28 masked views per record (single-field clues + partial combinations)
        for rep in range(28):
            if rep < 6:
                keep_keys = [FIELD_ORDER[rep]]  # exact single-field trigger
            else:
                keep_rate = random.uniform(0.15, 0.40)  # mask 60-85%
                keep_keys = [k for k in FIELD_ORDER if random.random() < keep_rate]
                if not keep_keys:
                    keep_keys = [random.choice(FIELD_ORDER)]

            masked_ngrams = torch.stack(
                [hash_char_trigrams(full_fields[k] if k in keep_keys else "", 1024) for k in FIELD_ORDER],
                dim=0,
            )
            fp = full_fp if "smiles" in keep_keys else torch.zeros(2048, dtype=torch.float32)
            samples.append((masked_ngrams, fp, cat_idx, curr_vec, moa_idx, cyp_vec))

    cascade.train()
    for epoch in range(35):
        random.shuffle(samples)
        total_loss = 0.0
        for i in range(0, len(samples), 32):
            batch = samples[i : i + 32]
            ng = torch.stack([b[0] for b in batch]).to(device)
            fp = torch.stack([b[1] for b in batch]).to(device)
            y_cat = torch.tensor([b[2] for b in batch], dtype=torch.long, device=device)
            y_cur = torch.stack([b[3] for b in batch]).to(device)
            y_moa = torch.tensor([b[4] for b in batch], dtype=torch.long, device=device)
            y_cyp = torch.stack([b[5] for b in batch]).to(device)

            out = cascade(ng, fp)
            loss = (
                F.cross_entropy(out["category_logits"], y_cat)
                + F.binary_cross_entropy_with_logits(out["curriculum_logits"], y_cur)
                + F.cross_entropy(out["moa_logits"], y_moa)
                + F.binary_cross_entropy_with_logits(out["cyp_logits"], y_cyp)
            )
            opt_c.zero_grad()
            loss.backward()
            opt_c.step()
            total_loss += float(loss.item())
        if (epoch + 1) % 10 == 0:
            print(f"  [CrossFieldCascadeNet] Epoch {epoch+1}/35 loss={total_loss:.4f}")

    # Build 128-d dense lookup index from full unmasked records
    cascade_cpu = cascade.to("cpu").eval()
    knowledge_index = []
    with torch.no_grad():
        for rec in CURATED_RECORDS:
            ng = torch.stack(
                [
                    hash_char_trigrams(str(rec.get(k) or ""), 1024)
                    for k in ["name", "doi", "smiles", "target", "catalyst", "category"]
                ],
                dim=0,
            ).unsqueeze(0)
            fp = compute_morgan_fp(rec["smiles"]).unsqueeze(0)
            emb = cascade_cpu(ng, fp)["lookup_embedding"][0].tolist()
            entry = dict(rec)
            entry["embedding"] = emb
            knowledge_index.append(entry)

    # 2. Train DOIRankCrossEncoder
    doi_ranker = DOIRankCrossEncoder().to(device)
    opt_d = torch.optim.AdamW(doi_ranker.parameters(), lr=2e-3)
    doi_feats, doi_labels = [], []
    for rec in CURATED_RECORDS:
        pos_cand = {
            "title": f"{rec['name']} {rec['summary']}",
            "journal": rec["journal"],
            "doi": rec["doi"],
            "citation_count": rec["citation_count"],
            "year": rec["year"],
            "source": "curated",
        }
        doi_feats.append(DOIRankCrossEncoder.featurize(f"{rec['name']} {rec['target']}", pos_cand))
        doi_labels.append(1.0)
        # Negative mismatched candidate
        other = random.choice([r for r in CURATED_RECORDS if r["name"] != rec["name"]])
        neg_cand = {
            "title": other["summary"],
            "journal": "Unrelated Journal",
            "doi": other["doi"],
            "citation_count": 3,
            "year": 1998,
            "source": "other",
        }
        doi_feats.append(DOIRankCrossEncoder.featurize(f"{rec['name']} {rec['target']}", neg_cand))
        doi_labels.append(0.0)

    x_d = torch.stack(doi_feats).to(device)
    y_d = torch.tensor(doi_labels, dtype=torch.float32, device=device)
    doi_ranker.train()
    for _ in range(120):
        pred = doi_ranker(x_d)
        loss = F.binary_cross_entropy(pred, y_d)
        opt_d.zero_grad()
        loss.backward()
        opt_d.step()
    print(f"  [DOIRankCrossEncoder] Final loss={float(loss.item()):.4f}")

    # 3. Train PharmaBioNetV2
    bionet = PharmaBioNetV2().to(device)
    opt_b = torch.optim.AdamW(bionet.parameters(), lr=2e-3)
    b_x, b_moa, b_bio, b_vd, b_th, b_ea, b_tox = [], [], [], [], [], [], []
    for rec in CURATED_RECORDS:
        desc = compute_32_descriptors(rec["smiles"])
        for _ in range(8):
            noisy = desc + torch.randn_like(desc) * 0.015
            b_x.append(noisy)
            b_moa.append(MOA_CLASSES_24.index(rec["moa"]))
            b_bio.append(rec["bioavail"])
            b_vd.append(rec["vd"])
            b_th.append(rec["t_half"])
            b_ea.append(rec["ea"])
            b_tox.append(rec["tox"])

    bx = torch.stack(b_x).to(device)
    bmoa = torch.tensor(b_moa, dtype=torch.long, device=device)
    bbio = torch.tensor(b_bio, dtype=torch.float32, device=device)
    bvd = torch.tensor(b_vd, dtype=torch.float32, device=device)
    bth = torch.tensor(b_th, dtype=torch.float32, device=device)
    bea = torch.tensor(b_ea, dtype=torch.float32, device=device)
    btox = torch.tensor(b_tox, dtype=torch.float32, device=device)

    bionet.train()
    for _ in range(120):
        out = bionet(bx)
        loss = (
            F.cross_entropy(out["moa_logits"], bmoa)
            + F.mse_loss(out["bioavailability_pct"] / 100.0, bbio / 100.0)
            + F.mse_loss(torch.log1p(out["vd_l_kg"]), torch.log1p(bvd))
            + F.mse_loss(torch.log1p(out["t_half_hr"]), torch.log1p(bth))
            + F.mse_loss(out["ea_kcal_mol"] / 20.0, bea / 20.0)
            + F.binary_cross_entropy_with_logits(out["species_tox_logits"], btox)
        )
        opt_b.zero_grad()
        loss.backward()
        opt_b.step()
    print(f"  [PharmaBioNetV2] Final loss={float(loss.item()):.4f}")

    # 4. Save checkpoints to ml_models/ and autofill-suggest-backend/models/
    out_dirs = [
        REPO_ROOT / "ml_models" / "field_suggestion_net" / "checkpoints",
        REPO_ROOT / "autofill-suggest-backend" / "models",
    ]
    bio_dir = REPO_ROOT / "ml_models" / "pharmacology_intelligence_bionet" / "checkpoints"
    bio_dir.mkdir(parents=True, exist_ok=True)

    for d in out_dirs:
        d.mkdir(parents=True, exist_ok=True)
        torch.save(cascade_cpu.state_dict(), d / "cross_field_cascade_net.pt")
        torch.save(doi_ranker.to("cpu").state_dict(), d / "doi_rank_cross_encoder.pt")
        torch.save(bionet.to("cpu").state_dict(), d / "pharma_bionet_v2.pt")
        with open(d / "knowledge_index.json", "w", encoding="utf-8") as fh:
            json.dump(knowledge_index, fh, indent=2)

    torch.save(bionet.to("cpu").state_dict(), bio_dir / "pharma_bionet_v2.pt")
    print("Exported all 3 models + knowledge_index.json successfully.")


if __name__ == "__main__":
    main()
