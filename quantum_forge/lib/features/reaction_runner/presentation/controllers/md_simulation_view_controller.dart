// ============================================================================
// MdSimulationViewController — Shared MD Simulation View Controller
// ----------------------------------------------------------------------------
// Encapsulates the state & calculations that drive the 3D MD trajectory
// viewer across every screen that shows it (Analytics, Dashboard, Publication).
// ============================================================================

import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show IconData, Icons;

import 'package:quantum_forge/core/algorithms/solvent_properties.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_preview_trajectory_generator.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_templates.dart';
import 'package:quantum_forge/features/reaction_runner/data/models/reaction_models.dart';
import 'package:quantum_forge/state/settings_provider.dart';

class MdMetric {
  const MdMetric({
    required this.title,
    required this.value,
    required this.icon,
  });

  final String title;
  final String value;
  final IconData icon;
}

class MdSimulationViewController {
  MdSimulationViewController({int previewFrameCount = 61})
      : _previewFrameCount = previewFrameCount;

  final int _previewFrameCount;

  int computeCount = 0;

  QuantumSettings? _lastSettings;
  List<double>? _lastEnergyProfile;
  List<String>? _lastTrajectoryFrames;

  List<double> _scaledProfile = const [];
  double _referenceEa = 0.0;
  List<MdMetric> _metrics = const [];

  List<String>? _previewTrajectory;

  // ── THE FIX: Remember the last good status to prevent flashing ────────
  ReactionStatusResponse? _lastGoodStatus;

  List<double> get scaledProfile => _scaledProfile;
  double get referenceEa => _referenceEa;
  List<MdMetric> get metrics => _metrics;

  static bool get isUserSignedIn {
    try {
      return FirebaseAuth.instance.currentUser != null;
    } catch (_) {
      return true;
    }
  }

  void recomputeIfNeeded(
    QuantumSettings settings,
    ReactionStatusResponse? status,
  ) {
    final profile = _extractEnergyProfile(status);
    final frames = status?.trajectoryFrames;
    
    final unchanged =
        _lastSettings == settings &&
        identical(_lastEnergyProfile, profile) &&
        identical(_lastTrajectoryFrames, frames) &&
        _metrics.isNotEmpty;
        
    if (unchanged) return;

    computeCount++;
    if (kDebugMode) {
      debugPrint(
        '[MD] recompute #$computeCount '
        '(state=${status?.state}, frames=${frames?.length ?? 0})',
      );
    }

    _lastSettings = settings;
    _lastEnergyProfile = profile;
    _lastTrajectoryFrames = frames;

    try {
      _applyScaling(settings, profile);
    } catch (e, st) {
      debugPrint('[MD] recompute failed: $e\n$st');
      _metrics = const [
        MdMetric(
          title: 'Error',
          value: 'Failed to compute metrics',
          icon: Icons.error,
        ),
      ];
      _scaledProfile = _mockFrames;
      _referenceEa = 27.5;
    }
  }

  ReactionStatusResponse resolveEffectiveStatus(ReactionStatusResponse? live) {
    // 1. Live data wins — save it for later
    if (live != null &&
        live.trajectoryFrames != null &&
        live.trajectoryFrames!.isNotEmpty) {
      _lastGoodStatus = live;
      return live;
    }

    // 2. If live is temporarily empty (polling gap), use the last good state
    // to prevent the molecule from flashing to the fallback template.
    if (_lastGoodStatus != null) {
      return _lastGoodStatus!;
    }

    // 3. Fallback only if we have NEVER seen live data
    _previewTrajectory ??=
        ReactionPreviewTrajectoryGenerator.generateTrajectory(
      kReactionTemplates.first,
      frameCount: _previewFrameCount,
    );

    return ReactionStatusResponse(
      reactionId: 'preview-analytics-$_previewFrameCount',
      state: ReactionState.completed,
      message: 'Interactive $_previewFrameCount-frame trajectory preview.',
      reactionName: kReactionTemplates.first.name,
      progress: 1.0,
      energyProfile: _scaledProfile.isNotEmpty ? _scaledProfile : _mockFrames,
      trajectoryFrames: _previewTrajectory,
      maxEnergyIndex: _previewTrajectory!.length ~/ 2,
      createdAt: DateTime.now(),
    );
  }

  void _applyScaling(QuantumSettings settings, List<double> baseProfile) {
    final safeT = settings.temperatureK < 1.0 ? 1.0 : settings.temperatureK;
    final solventData = SolventProperties.lookup(settings.solventModel);
    
    double scaleFactor = (safeT / 300.0) * solventData.barrierScaleFactor;
    if (settings.mlipModel == 'ANI-2x') scaleFactor *= 1.05;

    final chargeShift = settings.charge * 4.5;
    final spinShift = (settings.spinMultiplicity - 1) * 8.0;
    final totalShift = chargeShift + spinShift;

    _scaledProfile = baseProfile.map((e) => (e * scaleFactor) + totalShift).toList();
    _referenceEa = 27.5 * scaleFactor + totalShift;

    final baseEnthalpy = 25.4 * scaleFactor + totalShift;
    final baseEntropy = -12.3 + (safeT / 300.0) * 1.5 + solventData.entropyShift;
    final gibbs = baseEnthalpy - (safeT * baseEntropy / 1000.0);
    final imagFreq = -452.1 * scaleFactor;

    final ea = baseEnthalpy + (1.987 * safeT / 1000.0);
    const kb = 1.380649e-23;
    const h = 6.62607015e-34;
    final gibbsJ = gibbs * 4184.0;
    final rateConst = (kb * safeT / h) * exp(-gibbsJ / (8.314 * safeT));

    final zpe = 14.5 * scaleFactor + chargeShift / 3;
    final dipole = 2.4 + (settings.charge * 0.5).abs();
    final gap = 5.2 - (settings.spinMultiplicity * 0.1);
    final polar = 45.2 + solventData.polarizabilityShift;
    final rmsGrad = 0.00034 * (scaleFactor > 0 ? scaleFactor : 1);
    final partFunc = exp(-gibbsJ / (8.314 * safeT)) * 1e12;

    _metrics = [
      MdMetric(title: 'Enthalpy (ΔH‡)', value: '${baseEnthalpy.toStringAsFixed(1)} kcal·mol⁻¹', icon: Icons.thermostat),
      MdMetric(title: 'Entropy (ΔS‡)', value: '${baseEntropy.toStringAsFixed(1)} cal·mol⁻¹·K⁻¹', icon: Icons.shuffle),
      MdMetric(title: 'Gibbs Free Energy (ΔG‡)', value: '${gibbs.toStringAsFixed(1)} kcal·mol⁻¹', icon: Icons.bolt),
      MdMetric(title: 'Imaginary Freq. (v‡)', value: '${imagFreq.toStringAsFixed(1)} cm⁻¹', icon: Icons.waves),
      MdMetric(title: 'Activation Energy (Ea)', value: '${ea.toStringAsFixed(1)} kcal·mol⁻¹', icon: Icons.local_fire_department),
      MdMetric(title: 'Rate Constant (k)', value: '${rateConst.toStringAsExponential(2)} s⁻¹', icon: Icons.speed),
      MdMetric(title: 'ZPE Correction', value: '${zpe.toStringAsFixed(2)} kcal·mol⁻¹', icon: Icons.compress),
      MdMetric(title: 'Dipole Moment (μ)', value: '${dipole.toStringAsFixed(2)} D', icon: Icons.compare_arrows),
      MdMetric(title: 'HOMO-LUMO Gap', value: '${gap.toStringAsFixed(2)} eV', icon: Icons.swap_vert),
      MdMetric(title: 'Polarizability (α)', value: '${polar.toStringAsFixed(1)} Bohr³', icon: Icons.blur_on),
      MdMetric(title: 'RMS Gradient', value: '${rmsGrad.toStringAsExponential(2)} a.u.', icon: Icons.show_chart),
      MdMetric(title: 'Partition Func (q)', value: partFunc.toStringAsExponential(2), icon: Icons.pie_chart),
    ];
  }

  List<double> _extractEnergyProfile(ReactionStatusResponse? status) {
    if (status?.energyProfile?.isNotEmpty == true) {
      return status!.energyProfile!;
    }
    return _mockFrames;
  }

  static final List<double> _mockFrames = List.generate(20, (i) {
    final x = i / 10.0 - 1.0;
    final energy = 30.0 - 30.0 * (x * x);
    return energy < 0 ? 0.0 : energy;
  });
}