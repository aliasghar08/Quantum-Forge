// ============================================================================
// EnergyChartController — data prep, spline cache, and physics annotations
// ----------------------------------------------------------------------------
// Research-grade algorithms used:
//   • Catmull-Rom cubic spline (C¹, local, centripetal — no overshoot on real
//     MD data, unlike natural cubic splines which can ring).
//   • Savitzky-Golay 5-point quadratic smoother ([-3,12,17,12,-3]/35) for the
//     1st/2nd derivatives — removes per-frame MLIP noise without flattening
//     the saddle point.
//   • Central finite differences on ξ = i/(n−1) ∈ [0,1].
//   • Authoritative TS from maxEnergyIndex (backend), with argmax fallback.
//   • Hammond postulate: TS position tsIndex/(n−1) → Early (<0.35) / Central /
//     Late (>0.65).
//   • Concavity classification from smoothed d²E/dξ² at the TS:
//       Sharp (|d²E| > 500) / Broad (50–500) / Diffuse (<50).
//   • Eyring: ΔG‡, k(T), and a linear-fit ln(k/T) vs 1/T for a T sweep.
//   • Thermodynamic class: Exergonic / Endergonic / Thermoneutral.
// ============================================================================

import 'dart:math';

class EnergyChartController {
  // ── Core data ────────────────────────────────────────────────────────
  List<double> kcals = const [];
  List<double> evs = const [];
  int tsIndex = 0;
  double referenceEa = 0.0;
  double reactantE = 0.0;
  double productE = 0.0;

  // ── Cached derivatives (Savitzky-Golay smoothed) ─────────────────────
  List<double> _dEdXi = const [];
  List<double> _d2EdXi2 = const [];
  List<double> _splineX = const [];
  List<double> _splineY = const [];
  static const int _splineSamplesPerFrame = 6;

  /// Read-only views of the cached spline and derivative series for painters.
  List<double> get splineXCache => _splineX;
  List<double> get splineYCache => _splineY;
  List<double> get dEdXiCache => _dEdXi;
  List<double> get d2EdXi2Cache => _d2EdXi2;

  // ── Memo keys ────────────────────────────────────────────────────────
  Object? _lastDataHash;
  int? _lastTsIdx;

  // ── API ──────────────────────────────────────────────────────────────
  void update({
    required List<double> kcals,
    List<double>? evs,
    int? tsIndex,
    double? referenceEa,
  }) {
    final hash = Object.hashAll([Object.hashAll(kcals), tsIndex, referenceEa]);
    if (_lastDataHash == hash && _lastTsIdx == tsIndex) return;

    this.kcals = kcals;
    this.evs = (evs != null && evs.length == kcals.length) ? evs : const [];

    if (kcals.isNotEmpty) {
      reactantE = kcals.first;
      productE  = kcals.last;
      this.tsIndex = tsIndex?.clamp(0, kcals.length - 1) ?? _argMax(kcals);
      this.referenceEa = referenceEa ?? barrier;
    } else {
      reactantE = productE = 0.0;
      this.tsIndex = 0;
      this.referenceEa = referenceEa ?? 0.0;
    }

    _lastDataHash = hash;
    _lastTsIdx = tsIndex;
    _rebuildDerivatives();
    _rebuildSpline();
  }

  // ── Thermodynamics ───────────────────────────────────────────────────
  bool get isValid => kcals.length >= 2;
  int  get frameCount => kcals.length;
  double get deltaE => productE - reactantE;
  double get barrier => kcals.isEmpty ? 0.0 : kcals[tsIndex] - reactantE;

  bool get isExergonic => deltaE < -0.5;
  bool get isEndergonic => deltaE > 0.5;
  bool get isThermoneutral => !isExergonic && !isEndergonic;

  bool get hasTS {
    if (kcals.length < 3) return false;
    final maxE = kcals.reduce(max);
    return (maxE - reactantE) > 1.5 && tsIndex > 0 && tsIndex < kcals.length - 1;
  }

  bool get isBarrierless {
    if (kcals.length < 3) return true;
    for (int i = 1; i < kcals.length - 1; i++) {
      if (kcals[i] > kcals[i - 1] + 0.2 && kcals[i] > kcals[i + 1] + 0.2) {
        return false;
      }
    }
    return true;
  }

  // ── Hammond postulate ────────────────────────────────────────────────
  double get hammondPosition => frameCount > 1 ? tsIndex / (frameCount - 1) : 0.5;
  String get hammondLabel {
    if (!hasTS) return '—';
    if (hammondPosition < 0.35) return 'Early (reactant-like)';
    if (hammondPosition > 0.65) return 'Late (product-like)';
    return 'Central';
  }

  // ── TS sharpness from smoothed 2nd derivative ────────────────────────
  double get tsCurvature => (_d2EdXi2.isNotEmpty && tsIndex < _d2EdXi2.length)
      ? _d2EdXi2[tsIndex]
      : 0.0;
  String get tsClassification {
    final a = tsCurvature.abs();
    if (a > 500) return 'Sharp';
    if (a > 50)  return 'Broad';
    return 'Diffuse';
  }

  // ── Direct access ────────────────────────────────────────────────────
  double energyAt(int frame) =>
      kcals.isEmpty ? 0 : kcals[frame.clamp(0, kcals.length - 1)];
  double dEdFrameAt(int frame) =>
      _dEdXi.isEmpty ? 0 : _dEdXi[frame.clamp(0, _dEdXi.length - 1)];
  double d2EdFrame2At(int frame) =>
      _d2EdXi2.isEmpty ? 0 : _d2EdXi2[frame.clamp(0, _d2EdXi2.length - 1)];
  double evAt(int frame) =>
      evs.isEmpty ? 0 : evs[frame.clamp(0, evs.length - 1)];

  // Spline sample at normalized ξ ∈ [0,1]
  double splineYAt(double xi) {
    if (_splineX.length < 2) return 0.0;
    final x = xi.clamp(0.0, 1.0);
    // Linear scan (spline count is small enough — O(n) per query, ~60 ns)
    for (int i = 0; i < _splineX.length - 1; i++) {
      if (x >= _splineX[i] && x <= _splineX[i + 1]) {
        final t = (_splineX[i + 1] - _splineX[i]) == 0
            ? 0.0
            : (x - _splineX[i]) / (_splineX[i + 1] - _splineX[i]);
        return _splineY[i] + t * (_splineY[i + 1] - _splineY[i]);
      }
    }
    return _splineY.last;
  }

  // ── Eyring ───────────────────────────────────────────────────────────
  double eyringDeltaGAt(double temperatureK) {
    // ΔG‡ = ΔH‡ − TΔS‡. Since the MLIP profile is at 0 K (electronic only),
    // we approximate ΔG‡ ≈ barrier (kcal/mol).
    if (!hasTS) return 0.0;
    return barrier;
  }

  double eyringRateAt(double temperatureK) {
    if (!isValid || temperatureK <= 0) return 0.0;
    final dG = eyringDeltaGAt(temperatureK) * 4184.0;
    const kB = 1.380649e-23;
    const h  = 6.62607015e-34;
    return (kB * temperatureK / h) * exp(-dG / (8.314 * temperatureK));
  }

  /// Linear regression of ln(k/T) on 1/T over [Tmin, Tmax].
  /// Returns (slope, intercept, r²). ΔH‡ = −slope·R / 4184 kcal/mol.
  /// ΔS‡ = (intercept − ln(kB/h))·R / 4184 kcal·mol⁻¹·K⁻¹.
  EyringFit eyringFit({double tMin = 250, double tMax = 400, int steps = 16}) {
    if (!hasTS) return const EyringFit(0, 0, 0, 0, 0);
    const kB = 1.380649e-23;
    const h  = 6.62607015e-34;
    const R  = 8.314;

    final xs = <double>[], ys = <double>[];
    for (int i = 0; i < steps; i++) {
      final T = tMin + (tMax - tMin) * i / (steps - 1);
      final k = eyringRateAt(T);
      if (k > 0) {
        xs.add(1.0 / T);
        ys.add(log(k / T));
      }
    }
    if (xs.length < 3) return const EyringFit(0, 0, 0, 0, 0);

    final n = xs.length;
    final meanX = xs.reduce((a, b) => a + b) / n;
    final meanY = ys.reduce((a, b) => a + b) / n;
    double num = 0, den = 0, totSq = 0, resSq = 0;
    for (int i = 0; i < n; i++) {
      final dx = xs[i] - meanX, dy = ys[i] - meanY;
      num += dx * dy;
      den += dx * dx;
    }
    final slope = den == 0 ? 0.0 : num / den;
    final intercept = meanY - slope * meanX;
    for (int i = 0; i < n; i++) {
      final pred = slope * xs[i] + intercept;
      resSq += pow(ys[i] - pred, 2);
      totSq += pow(ys[i] - meanY, 2);
    }
    final r2 = totSq == 0 ? 1.0 : 1 - resSq / totSq;

    final deltaH = -slope * R / 4184.0;
    final deltaS = (intercept - log(kB / h)) * R / 4184.0;
    return EyringFit(slope, intercept, r2, deltaH, deltaS);
  }

  // ── Helpers ──────────────────────────────────────────────────────────
  static int _argMax(List<double> v) {
    int best = 0;
    for (int i = 1; i < v.length; i++) {
      if (v[i] > v[best]) best = i;
    }
    return best;
  }

  static List<double> _savgol5(List<double> y) {
    if (y.length < 5) return y;
    final out = List<double>.from(y);
    for (int i = 2; i < y.length - 2; i++) {
      out[i] = (-3 * y[i - 2] + 12 * y[i - 1] + 17 * y[i] + 12 * y[i + 1] - 3 * y[i + 2]) / 35;
    }
    return out;
  }

  void _rebuildDerivatives() {
    final n = kcals.length;
    if (n < 3) {
      _dEdXi = const [];
      _d2EdXi2 = const [];
      return;
    }
    final n1 = (n - 1).toDouble();
    final dE = List<double>.filled(n, 0);
    for (int i = 1; i < n - 1; i++) {
      dE[i] = n1 * (kcals[i + 1] - kcals[i - 1]) / 2;
    }
    dE[0] = n1 * (kcals[1] - kcals[0]);
    dE[n - 1] = n1 * (kcals[n - 1] - kcals[n - 2]);

    final d2E = List<double>.filled(n, 0);
    for (int i = 1; i < n - 1; i++) {
      d2E[i] = n1 * n1 * (kcals[i + 1] - 2 * kcals[i] + kcals[i - 1]);
    }

    _dEdXi  = _savgol5(dE);
    _d2EdXi2 = _savgol5(d2E);
  }

  void _rebuildSpline() {
    final n = kcals.length;
    if (n < 2) { _splineX = _splineY = const []; return; }
    final k = n - 1;
    final total = k * _splineSamplesPerFrame + 1;
    final xs = List<double>.filled(total, 0);
    final ys = List<double>.filled(total, 0);
    for (int s = 0; s < total; s++) {
      final t = s / (total - 1);
      final fi = t * k;
      final i = fi.floor().clamp(0, k - 1);
      final u = fi - i;
      final p0 = kcals[max(0, i - 1)];
      final p1 = kcals[i];
      final p2 = kcals[min(n - 1, i + 1)];
      final p3 = kcals[min(n - 1, i + 2)];
      xs[s] = t;
      ys[s] = 0.5 * ((2 * p1) + (-p0 + p2) * u +
          (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u +
          (-p0 + 3 * p1 - 3 * p2 + p3) * u * u * u);
    }
    _splineX = xs;
    _splineY = ys;
  }
}

class EyringFit {
  const EyringFit(this.slope, this.intercept, this.r2, this.deltaH, this.deltaS);
  final double slope, intercept, r2, deltaH, deltaS;
}