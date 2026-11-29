"""
NeuroLab Hemodynamics & Electrophysiology Backend — FastAPI Microservice
========================================================================
Google Cloud Run High-Performance Neurovascular, CSF & Computational Neuroscience Server.
Coupled Circle of Willis Windkessel Autoregulation, Monro-Kellie ICP Compliance,
500 Hz Multi-Channel Telemetry (Dual EEG, SSEP, MEP, ICP), TCD Lindegaard Vasospasm,
qEEG Spectral Dynamics, EMG/NCS Electrophysiology, Flow-Diverter WSS CFD Profiling,
NeuroBBB-GNN Molecular Permeability, and Virtual Neuro-ICU Patient Cohort Simulation.
Strictly Educational / Scientific In-Silico Simulation — SaMD Compliant.
"""

import logging
from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware

from neuro_solver import (
    NeuroHemodynamicsRequest,
    NeuroHemodynamicsResponse,
    IonmWaveformRequest,
    IonmWaveformResponse,
    TcdVasospasmRequest,
    TcdVasospasmResponse,
    QeegSpectralRequest,
    QeegSpectralResponse,
    EmgNcsRequest,
    EmgNcsResponse,
    AneurysmFlowDiverterRequest,
    AneurysmFlowDiverterResponse,
    BbbPredictRequest,
    BbbPredictResponse,
    ResearchCohortRequest,
    ResearchCohortResponse,
    DbsVtaRequest,
    DbsVtaResponse,
    DcsMappingRequest,
    DcsMappingResponse,
    WaveformInverseFitRequest,
    WaveformInverseFitResponse,
    WholeSystemLocalizeRequest,
    WholeSystemLocalizeResponse,
    SynapseAxonRequest,
    SynapseAxonResponse,
    VisualVestibularRequest,
    VisualVestibularResponse,
    AutonomicReflexRequest,
    AutonomicReflexResponse,
    NeuroComputationalSolver,
)

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("neurolab-backend")

app = FastAPI(
    title="NeuroLab Neurovascular & CSF Computational Microservice",
    description="High-fidelity Circle of Willis 1D-0D Windkessel, Monro-Kellie elastance, qEEG, EMG/NCS, and 500 Hz IONM waveform solver on Google Cloud Run",
    version="2.0.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)
app.add_middleware(GZipMiddleware, minimum_size=500)


@app.get("/")
def read_root():
    return {
        "service": "neurolab-backend",
        "description": "NeuroLab 3D: Brain, Neurovascular & Spinal Cord Computational Solver",
        "version": "2.0.0",
        "disclaimer": "Educational Simulation Only — Not for Clinical Diagnosis, Surgical Planning, or Patient Care.",
    }


@app.get("/health")
def health_check():
    return {
        "status": "healthy",
        "service": "neurolab-backend",
        "version": "2.0.0",
    }


@app.post("/api/neuro/hemodynamics", response_model=NeuroHemodynamicsResponse)
def solve_hemodynamics(request: NeuroHemodynamicsRequest):
    """
    Computes coupled Circle of Willis Windkessel hemodynamics, Monro-Kellie ICP,
    CBF autoregulation, core vs. penumbra volumes, and TICI reperfusion grade.
    """
    try:
        return NeuroComputationalSolver.solve_hemodynamics(request)
    except Exception as e:
        logger.error(f"Error solving hemodynamics: {e}")
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/api/neuro/ionm-oscilloscope", response_model=IonmWaveformResponse)
def solve_ionm_waveforms(request: IonmWaveformRequest):
    """
    Synthesizes 500 Hz intraoperative neurophysiological monitoring (IONM) waveforms:
    Bilateral Scalp EEG (Fp1-C3 vs Fp2-C4), SSEP (N20/P25), MEP (CMAP), and ICP (P1/P2/P3).
    """
    try:
        return NeuroComputationalSolver.solve_ionm_waveforms(request)
    except Exception as e:
        logger.error(f"Error solving IONM waveforms: {e}")
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/api/neuro/tcd-vasospasm", response_model=TcdVasospasmResponse)
def solve_tcd_vasospasm(request: TcdVasospasmRequest):
    """
    Transcranial Doppler & Lindegaard Vasospasm Analysis.
    Differentiates true angiographic vasospasm from cerebral hyperemia.
    """
    try:
        return NeuroComputationalSolver.solve_tcd_vasospasm(request)
    except Exception as e:
        logger.error(f"Error solving TCD vasospasm: {e}")
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/api/neuro/qeeg-spectral", response_model=QeegSpectralResponse)
def solve_qeeg_spectral(request: QeegSpectralRequest):
    """
    Quantitative EEG (qEEG) Spectral Power Distribution & ASM Titration Solver.
    Calculates Delta/Theta/Alpha/Beta bands, Alpha-Delta Ratio, and burst suppression.
    """
    try:
        return NeuroComputationalSolver.solve_qeeg_spectral(request)
    except Exception as e:
        logger.error(f"Error solving qEEG spectral: {e}")
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/api/neuro/emg-ncs", response_model=EmgNcsResponse)
def solve_emg_ncs(request: EmgNcsRequest):
    """
    Neuromuscular Electrodiagnosis & Repetitive Nerve Stimulation (RNS).
    Simulates Myasthenia Gravis, LEMS, Guillain-Barré, and ALS electrophysiology.
    """
    try:
        return NeuroComputationalSolver.solve_emg_ncs(request)
    except Exception as e:
        logger.error(f"Error solving EMG/NCS: {e}")
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/api/neuro/aneurysm-flow-diverter", response_model=AneurysmFlowDiverterResponse)
def solve_aneurysm_flow_diverter(request: AneurysmFlowDiverterRequest):
    """
    Endovascular Flow Diverter (Pipeline) vs Coiling Wall Shear Stress (WSS) & CFD solver.
    """
    try:
        return NeuroComputationalSolver.solve_aneurysm_flow_diverter(request)
    except Exception as e:
        logger.error(f"Error solving Flow Diverter WSS: {e}")
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/api/neuro/bbb-predict", response_model=BbbPredictResponse)
def solve_bbb_predict(request: BbbPredictRequest):
    """
    Blood-Brain Barrier (BBB) Permeability, logBB & CNS MPO Molecular Screener.
    """
    try:
        return NeuroComputationalSolver.solve_bbb_predict(request)
    except Exception as e:
        logger.error(f"Error predicting BBB permeability: {e}")
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/api/neuro/research-cohort", response_model=ResearchCohortResponse)
def solve_research_cohort(request: ResearchCohortRequest):
    """
    In-Silico Virtual Neuro-ICU Patient Cohort Monte Carlo Simulation.
    """
    try:
        return NeuroComputationalSolver.solve_research_cohort(request)
    except Exception as e:
        logger.error(f"Error solving research cohort: {e}")
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/api/neuro/dbs-vta", response_model=DbsVtaResponse)
def solve_dbs_vta(request: DbsVtaRequest):
    """
    Deep Brain Stimulation (DBS) VTA, Beta-Band (13-30 Hz) Suppression & Connectome Solver.
    """
    try:
        return NeuroComputationalSolver.solve_dbs_vta(request)
    except Exception as e:
        logger.error(f"Error solving DBS VTA: {e}")
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/api/neuro/dcs-mapping", response_model=DcsMappingResponse)
def solve_dcs_mapping(request: DcsMappingRequest):
    """
    Awake Craniotomy Direct Cortical Stimulation (DCS) Eloquent Mapping Solver.
    """
    try:
        return NeuroComputationalSolver.solve_dcs_mapping(request)
    except Exception as e:
        logger.error(f"Error solving DCS mapping: {e}")
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/api/neuro/waveform-inverse-fit", response_model=WaveformInverseFitResponse)
def solve_waveform_inverse_fit(request: WaveformInverseFitRequest):
    """
    Zero-PHI Waveform Inverse Digital Twin Monro-Kellie Elastance & PRx Inversion Solver.
    """
    try:
        return NeuroComputationalSolver.solve_waveform_inverse_fit(request)
    except Exception as e:
        logger.error(f"Error solving waveform inverse fit: {e}")
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/api/neuro/whole-system-localize", response_model=WholeSystemLocalizeResponse)
def solve_whole_system_localize(request: WholeSystemLocalizeRequest):
    """
    WholeNeuro-Connectome Lesion Localization Solver across 10 anatomical neuro-axes.
    """
    try:
        return NeuroComputationalSolver.solve_whole_system_localize(request)
    except Exception as e:
        logger.error(f"Error solving whole system localize: {e}")
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/api/neuro/synapse-axon", response_model=SynapseAxonResponse)
def solve_synapse_axon(request: SynapseAxonRequest):
    """
    SynapseNet-Axon Biophysical Saltatory Conduction & NMJ Kinetics Solver.
    """
    try:
        return NeuroComputationalSolver.solve_synapse_axon(request)
    except Exception as e:
        logger.error(f"Error solving synapse axon: {e}")
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/api/neuro/visual-vestibular", response_model=VisualVestibularResponse)
def solve_visual_vestibular(request: VisualVestibularRequest):
    """
    Visual Pathway Perimetry Loss & Semicircular Canal VOR Nystagmus Solver.
    """
    try:
        return NeuroComputationalSolver.solve_visual_vestibular(request)
    except Exception as e:
        logger.error(f"Error solving visual vestibular: {e}")
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/api/neuro/autonomic-reflex", response_model=AutonomicReflexResponse)
def solve_autonomic_reflex(request: AutonomicReflexRequest):
    """
    Autonomic Sympathetic vs. Parasympathetic Reflex, Horner's & T6+ Dysreflexia Solver.
    """
    try:
        return NeuroComputationalSolver.solve_autonomic_reflex(request)
    except Exception as e:
        logger.error(f"Error solving autonomic reflex: {e}")
        raise HTTPException(status_code=500, detail=str(e))


