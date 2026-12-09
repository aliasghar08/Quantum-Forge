"""
Export & Dynamically Quantize All 5 NeuroLab 3D Neural Models to ONNX Runtime
=============================================================================
Models:
  1. NeuroFNO-Perfusion       (in_features=12)
  2. NeuroSpike-Net           (in_features=10)
  3. NeuroBBB-GNN             (in_features=12)
  4. WholeNeuro-Connectome    (in_features=16)
  5. SynapseNet-Axon          (in_features=8)

Saves verified ONNX graphs to:
  - ml_models/neurology_ai/<model_dir>/checkpoints/<model_name>.onnx
  - neurolab-backend/checkpoints/<model_name>.onnx
"""

from __future__ import annotations

import math
import shutil
import sys
from pathlib import Path
from typing import Dict, Tuple

import numpy as np
import onnx
import onnxruntime as ort
import torch
import torch.nn as nn
import torch.nn.functional as F
from onnxruntime.quantization import QuantType, quantize_dynamic

ROOT = Path(__file__).resolve().parents[2]
BACKEND_DIR = ROOT / "neurolab-backend"
sys.path.insert(0, str(BACKEND_DIR))

from models_neuro.bbb_gnn import NeuroBBBGNN
from models_neuro.connectome_network import WholeNeuroConnectome
from models_neuro.fno_perfusion import NeuroFNOPerfusion, SpectralConv1d
from models_neuro.spike_net import NeuroSpikeNet
from models_neuro.synapse_network import SynapseNetAxon


class _OnnxFriendlySpectralConv1d(nn.Module):
    """Exact real-arithmetic DFT/IDFT equivalent of SpectralConv1d for ONNX opset 17+."""

    def __init__(self, orig: SpectralConv1d, length: int = 8):
        super().__init__()
        self.in_channels = orig.in_channels
        self.out_channels = orig.out_channels
        self.modes = min(orig.modes, length // 2 + 1)
        self.length = length

        # Real & imag weights: (in_c, out_c, modes)
        w = orig.weights.detach().cpu()
        self.register_buffer("w_real", w.real[:, :, : self.modes].contiguous())
        self.register_buffer("w_imag", w.imag[:, :, : self.modes].contiguous())

        # Build rfft basis: cos_mat, sin_mat of shape (length, modes)
        n = torch.arange(length, dtype=torch.float32).unsqueeze(1)
        k = torch.arange(self.modes, dtype=torch.float32).unsqueeze(0)
        angles = 2.0 * math.pi * n * k / float(length)
        self.register_buffer("cos_basis", torch.cos(angles))
        self.register_buffer("sin_basis", torch.sin(angles))

        # Scale factors for irfft (k=0 and k=N/2 counted once, interior modes counted twice)
        scale = torch.full((self.modes,), 2.0 / float(length), dtype=torch.float32)
        scale[0] = 1.0 / float(length)
        if length % 2 == 0 and self.modes == length // 2 + 1:
            scale[-1] = 1.0 / float(length)
        self.register_buffer("inv_scale", scale)

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        # x: (B, in_c, L)
        x_re = torch.matmul(x, self.cos_basis)  # (B, in_c, modes)
        x_im = -torch.matmul(x, self.sin_basis)  # (B, in_c, modes)

        out_re = torch.einsum("bik,iok->bok", x_re, self.w_real) - torch.einsum(
            "bik,iok->bok", x_im, self.w_imag
        )
        out_im = torch.einsum("bik,iok->bok", x_re, self.w_imag) + torch.einsum(
            "bik,iok->bok", x_im, self.w_real
        )

        out_re = out_re * self.inv_scale
        out_im = out_im * self.inv_scale
        return torch.matmul(out_re, self.cos_basis.t()) - torch.matmul(
            out_im, self.sin_basis.t()
        )


class _DictTupleWrapper(nn.Module):
    def __init__(self, model: nn.Module, keys: Tuple[str, ...]):
        super().__init__()
        self.model = model
        self.keys = keys

    def forward(self, x: torch.Tensor):
        out = self.model(x)
        return tuple(out[k] for k in self.keys)


def _load_ckpt_into(model: nn.Module, ckpt_path: Path) -> None:
    if not ckpt_path.exists():
        return
    ckpt = torch.load(ckpt_path, map_location="cpu", weights_only=False)
    sd = ckpt.get("model_state_dict", ckpt) if isinstance(ckpt, dict) else ckpt
    model.load_state_dict(sd, strict=False)


def export_all() -> Dict[str, Path]:
    specs = [
        (
            "neuro_fno_perfusion",
            "neuro_fno_perfusion",
            NeuroFNOPerfusion(),
            12,
            ("collateral_flow_index", "core_volume_ml", "core_rate_ml_hr", "penumbra_volume_ml", "tici_benefit_score", "regional_perfusion"),
        ),
        (
            "neuro_spike_net",
            "neuro_spike_net",
            NeuroSpikeNet(),
            10,
            ("spectral_powers", "alpha_delta_ratio", "burst_suppression_ratio", "spike_wave_index", "seizure_termination_prob"),
        ),
        (
            "neuro_bbb_gnn",
            "neuro_bbb_gnn",
            NeuroBBBGNN(),
            12,
            ("logbb", "cns_mpo", "pgp_efflux_prob", "neurotoxicity_liability", "cns_penetrant_prob"),
        ),
        (
            "whole_neuro_connectome",
            "whole_neuro_connectome",
            WholeNeuroConnectome(),
            16,
            ("logits", "probabilities", "severity_score", "diagnostic_probs"),
        ),
        (
            "synapse_net_axon",
            "synapse_net_axon",
            SynapseNetAxon(),
            8,
            None,
        ),
    ]

    exported: Dict[str, Path] = {}
    for model_name, model_dir, net, in_dim, out_keys in specs:
        ckpt_backend = BACKEND_DIR / "checkpoints" / f"{model_name}.pt"
        ckpt_ml = Path(__file__).parent / model_dir / "checkpoints" / f"{model_name}.pt"
        _load_ckpt_into(net, ckpt_backend if ckpt_backend.exists() else ckpt_ml)
        net.eval()

        if isinstance(net, NeuroFNOPerfusion):
            net.conv0 = _OnnxFriendlySpectralConv1d(net.conv0, length=8)
            net.conv1 = _OnnxFriendlySpectralConv1d(net.conv1, length=8)

        wrapper: nn.Module = _DictTupleWrapper(net, out_keys) if out_keys else net
        wrapper.eval()

        dummy = torch.randn(1, in_dim, dtype=torch.float32)
        fp32_path = Path(__file__).parent / model_dir / "checkpoints" / f"{model_name}_fp32.onnx"
        quant_path = Path(__file__).parent / model_dir / "checkpoints" / f"{model_name}.onnx"
        fp32_path.parent.mkdir(parents=True, exist_ok=True)

        out_names = list(out_keys) if out_keys else ["output"]
        torch.onnx.export(
            wrapper,
            dummy,
            str(fp32_path),
            input_names=["input"],
            output_names=out_names,
            dynamic_axes={"input": {0: "batch_size"}},
            opset_version=17,
            dynamo=False,
        )

        try:
            quantize_dynamic(
                model_input=str(fp32_path),
                model_output=str(quant_path),
                weight_type=QuantType.QUInt8,
            )
            fp32_path.unlink(missing_ok=True)
        except Exception as exc:
            print(f"[WARN] Dynamic quantization skipped for {model_name}: {exc}")
            fp32_path.replace(quant_path)

        onnx_model = onnx.load(str(quant_path))
        onnx.checker.check_model(onnx_model)

        sess = ort.InferenceSession(str(quant_path), providers=["CPUExecutionProvider"])
        ort_out = sess.run(None, {"input": dummy.numpy()})
        assert len(ort_out) == len(out_names)

        dest_backend = BACKEND_DIR / "checkpoints" / f"{model_name}.onnx"
        dest_backend.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(quant_path, dest_backend)
        exported[model_name] = dest_backend
        print(f"[OK] {model_name}.onnx verified ({dest_backend.stat().st_size} bytes)")

    return exported


if __name__ == "__main__":
    export_all()
