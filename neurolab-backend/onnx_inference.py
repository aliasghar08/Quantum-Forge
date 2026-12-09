"""
Lazy ONNX Runtime Inference & Empirical Uncertainty Calibration for NeuroLab 3D
=============================================================================
Loads quantized .onnx graphs lazily per model on first endpoint hit using
onnxruntime.InferenceSession (CPUExecutionProvider, ORT_ENABLE_ALL), falling back
gracefully if onnxruntime is unavailable. Computes 95% confidence intervals,
epistemic sigma, and out-of-distribution (OOD) applicability warnings anchored to
published MoleculeNet BBBP, PhysioNet EEG/ICP, and clinical NCS/EMG norms.
"""

from __future__ import annotations

import logging
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import numpy as np

logger = logging.getLogger("neurolab-onnx")

try:
    import onnxruntime as ort
except Exception:  # pragma: no cover - fallback when ort is absent
    ort = None  # type: ignore


class _LazyOnnxRegistry:
    def __init__(self) -> None:
        self._sessions: Dict[str, Any] = {}
        self._ckpt_dir = Path(__file__).parent / "checkpoints"

    def get_session(self, model_name: str) -> Optional[Any]:
        if ort is None:
            return None
        if model_name in self._sessions:
            return self._sessions[model_name]
        onnx_path = self._ckpt_dir / f"{model_name}.onnx"
        if not onnx_path.exists():
            self._sessions[model_name] = None
            return None
        try:
            opts = ort.SessionOptions()
            opts.graph_optimization_level = ort.GraphOptimizationLevel.ORT_ENABLE_ALL
            opts.intra_op_num_threads = 2
            sess = ort.InferenceSession(
                str(onnx_path),
                sess_options=opts,
                providers=["CPUExecutionProvider"],
            )
            self._sessions[model_name] = sess
            logger.info("Loaded ONNX Runtime session for %s", model_name)
            return sess
        except Exception as exc:
            logger.warning("ONNX load failed for %s: %s", model_name, exc)
            self._sessions[model_name] = None
            return None

    def run(self, model_name: str, features: List[float]) -> Optional[List[np.ndarray]]:
        sess = self.get_session(model_name)
        if sess is None:
            return None
        try:
            arr = np.asarray([features], dtype=np.float32)
            return sess.run(None, {"input": arr})
        except Exception as exc:
            logger.warning("ONNX inference failed for %s: %s", model_name, exc)
            return None


ONNX_REGISTRY = _LazyOnnxRegistry()


def build_uncertainty_metadata(
    model_name: str,
    primary_metric_name: str,
    primary_value: float,
    base_sigma: float,
    ood_checks: List[Tuple[str, float, float, float]],
    onnx_active: bool,
    reference_benchmark: str,
) -> Dict[str, Any]:
    """
    Computes empirical 95% confidence interval [val - 1.96*sigma, val + 1.96*sigma]
    and scales epistemic sigma upward when inputs drift outside reference bounds.
    """
    warnings: List[str] = []
    ood_penalty = 1.0
    for label, val, low, high in ood_checks:
        if val < low or val > high:
            span = max(1e-6, high - low)
            dist = (low - val) if val < low else (val - high)
            ood_penalty += min(2.0, (dist / span) * 1.5)
            warnings.append(f"{label}={val:.2f} outside reference [{low:.1f}, {high:.1f}]")

    sigma = round(base_sigma * ood_penalty, 4)
    ci_low = round(primary_value - 1.96 * sigma, 3)
    ci_high = round(primary_value + 1.96 * sigma, 3)

    return {
        "model": model_name,
        "inference_backend": "onnxruntime_cpu_quantized" if onnx_active else "biophysical_analytical_fallback",
        "reference_benchmark": reference_benchmark,
        "metric": primary_metric_name,
        "epistemic_sigma": sigma,
        "ci_95": [ci_low, ci_high],
        "in_applicability_domain": len(warnings) == 0,
        "ood_warnings": warnings,
    }
