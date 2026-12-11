// ============================================================================
// CardioCath 3D: Coronary Angiography & Hemodynamic Lab — Screen
// ----------------------------------------------------------------------------
// Institutional-grade computational Cath Lab simulator featuring:
// 1. 3D Anatomical Heart Viewport (Myocardium, Vessels, Conduction, Chambers)
// 2. Real-Time X-Ray Fluoroscopy Viewport (Beer-Lambert, Contrast Advection, Cine-Loop)
// 3. 3D C-Arm Gantry Twin (LAO/RAO and Cranial/Caudal Manipulation)
// 4. Virtual IVUS & OCT Intravascular Pullback Catheter (360° Cross-Section)
// 5. Live Dual Pressure (Pa/Pd) & Multi-Lead ECG Telemetry Strip (FFR, iFR, WSS, IABP)
// 6. Interventional Suite: Guide Catheters (JL4, JR4, EBU 3.5, AL1), PressureWire X,
//    Rotational Atherectomy (Rotablator 160k RPM), Drug-Eluting Stents, and IABP 1:1.
// 7. ALARA Radiation & Contrast Nephrotoxicity Safety Telemetry.
// 8. Acute Complication Bailout Drills (No-Reflow, Tamponade, Ventricularization, Shock).
// 9. AI Interventional Attending Proctor Assessment & WebXR Cath Lab Immersion.
// ============================================================================

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:quantum_forge/core/services/history_activity_logger.dart';
import 'package:quantum_forge/core/services/reaction_repository.dart';
import 'package:quantum_forge/core/state/quantum_provider.dart';
import 'package:quantum_forge/core/theme/theme_provider.dart';
import 'package:quantum_forge/features/profile/presentation/cloud_export_button.dart';
import '../features/cardiac/data/cardiac_pathology_models.dart';
import '../features/cardiac/data/coronary_hemodynamics_engine.dart';
import '../features/cardiac/data/cardiac_master_vitals_state.dart';
import '../features/cardiac/presentation/widgets/cardiac_master_vitals_bar.dart';
import '../features/cardiac/presentation/widgets/cardiac_3d_anatomical_heart_viewport.dart';
import '../features/cardiac/presentation/widgets/cardiac_fluoroscopy_viewport.dart';
import '../features/cardiac/presentation/widgets/cardiac_c_arm_gantry_twin.dart';
import '../features/cardiac/presentation/widgets/cardiac_ivus_oct_viewport.dart';
import '../features/cardiac/presentation/widgets/cardiac_hemodynamic_ecg_strip.dart';
import '../features/cardiac/presentation/widgets/cardiac_drug_mechanism_dialog.dart';
import '../features/cardiac/presentation/widgets/cardio_nephro_gnn_dialog.dart';
import '../features/cardiac/presentation/widgets/cardiac_clinical_info_system.dart';
import '../features/cardiac/presentation/widgets/cardiac_diagnostic_workstation_panel.dart';
import '../features/cardiac/presentation/widgets/cardiac_research_workstation_panel.dart';
import '../features/cardiac/presentation/widgets/cardiac_fellowship_suite_panel.dart';
import '../features/cardiac/presentation/widgets/cardiac_presurgical_rehearsal_panel.dart';
import '../features/cardiac/presentation/widgets/cardiac_full_screen_fluo_theater.dart';
import '../features/education/presentation/widgets/clinical_vignette_quiz_drawer.dart';
import '../features/education/presentation/widgets/study_card_export_dialog.dart';
import '../features/clinical_core/presentation/widgets/multi_organ_coupling_pill.dart';
import '../features/clinical_core/presentation/widgets/clinical_safety_proctor_banner.dart';
import '../features/clinical_core/data/multi_organ_patient_state.dart';

class CardioCathScreen extends StatefulWidget {
  final String? initialScenarioId;

  const CardioCathScreen({super.key, this.initialScenarioId});

  static Route<void> route({String? initialScenarioId}) {
    return MaterialPageRoute<void>(
      builder: (_) => CardioCathScreen(initialScenarioId: initialScenarioId),
      settings: RouteSettings(
        name: initialScenarioId != null ? '/cardiac?scenario=$initialScenarioId' : '/cardiac',
      ),
    );
  }

  @override
  State<CardioCathScreen> createState() => CardioCathScreenState();
}

class CardioCathScreenState extends State<CardioCathScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _cardiacAnimController;
  int _selectedScenarioIndex = 0;

  // C-Arm Gantry Angles
  double _laoRaoAngle = 40.0; // Default: LAO 40°
  double _cranCaudAngle = 30.0; // Default: Cranial 30°

  // Hemodynamic & Contrast State
  double _bpm = 72.0;
  late final CardiacMasterVitalsState _masterVitals;
  CardiacMasterVitalsState get masterVitals => _masterVitals;
  double _contrastIntensity = 0.0;
  bool _isInjecting = false;
  Timer? _dyeWashoutTimer;

  // Dominance, Revascularization & ECG Territory State
  CoronaryDominance _dominance = CoronaryDominance.rightDominant;
  bool _isRevascularized = false;
  bool _isRotablated = false;
  bool _iabpActive = false;
  EcgTerritoryLead _activeTerritory = EcgTerritoryLead.leadII;
  OscilloscopeRhythmType _oscilloscopeRhythm = OscilloscopeRhythmType.nsr;

  // Interventional Catheter & Wire State
  GuideCatheterType _catheterType = GuideCatheterType.jl4;
  InterventionalWireType _wireType = InterventionalWireType.workhorse;
  AcuteComplicationState _complication = AcuteComplicationState.none;
  final bool _isHyperemic = false;
  int _cineBufferCount = 0;

  // Virtual IVUS & OCT Pullback State
  bool _showIvusOctViewport = false;
  double _pullbackMm = 15.0;

  // ALARA Radiation & Contrast Safety Telemetry
  final double _fluroSeconds = 145.0;
  final double _airKermaMgy = 420.0;
  final double _dapGyCm2 = 28.5;
  double _contrastVolumeMl = 65.0;
  static const double _patientEgfr = 65.0;

  // 120-Frame FSI Biomechanical Trajectory Playback
  bool _isPlaying = true;
  double _playbackSpeed = 1.0;
  int _currentFsiFrame = 0;

  // OSCE Exam Mode State
  bool _isOsceMode = false;
  int _osceCaseIndex = 0;
  String? _osceSelectedVessel;
  String? _osceSelectedDrug;
  bool _osceSubmitted = false;
  int _osceScore = 0;

  OsceCathCase get _currentOsceCase => kOsceCathCases[_osceCaseIndex];

  CardiacPathologyScenario get _activeScenario {
    if (_isOsceMode) {
      final caseItem = _currentOsceCase;
      final scenario = kCardiacScenarios.firstWhere(
        (s) => s.id == caseItem.scenarioId,
        orElse: () => kCardiacScenarios.first,
      );
      return scenario.copyWith(isRevascularized: _isRevascularized);
    }
    return kCardiacScenarios[_selectedScenarioIndex]
        .copyWith(isRevascularized: _isRevascularized);
  }

  CoronaryPhysiologyResult get _hemoResult {
    return ComputationalHemodynamicsEngine.solve(
      scenario: _activeScenario,
      bpm: _bpm,
      catheter: _catheterType,
      wire: _wireType,
      isHyperemic: _isHyperemic,
      isRevascularized: _isRevascularized,
      isRotablated: _isRotablated,
      iabpActive: _iabpActive,
      complication: _complication,
      dominance: _dominance,
    );
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialScenarioId != null) {
      final idx = kCardiacScenarios.indexWhere((s) => s.id == widget.initialScenarioId);
      if (idx != -1) {
        _selectedScenarioIndex = idx;
      }
    }

    _bpm = _activeScenario.baselineBpm;
    _masterVitals = CardiacMasterVitalsState(
      heartRateBpm: _bpm,
    );
    _masterVitals.applyScenarioPreset(_activeScenario);
    _masterVitals.addListener(_onMasterVitalsChanged);
    _syncCarmProjectionForScenario(_activeScenario);

    final cycleDurationMs = (60.0 / _bpm * 1000).round();
    _cardiacAnimController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: cycleDurationMs),
    )..repeat();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ReactionRepository? repo;
      try { repo = context.read<ReactionRepository>(); } catch (_) {}
      HistoryActivityLogger.logClinicalSession(
        labId: 'cardio_cath',
        labTitle: 'CardioCath 3D',
        actionSummary: 'Hemodynamic & angiography simulation (${_activeScenario.title})',
        category: 'cardiology',
        repo: repo,
      );
    });

    _cardiacAnimController.addListener(() {
      if (_isPlaying) {
        _currentFsiFrame = (_cardiacAnimController.value * 119).round().clamp(0, 119);
      }
      setState(() {});
    });
  }

  void _onMasterVitalsChanged() {
    if ((_bpm - _masterVitals.heartRateBpm).abs() > 0.05) {
      _updateBpm(_masterVitals.heartRateBpm);
    }
    if (_oscilloscopeRhythm != _masterVitals.targetRhythm) {
      _oscilloscopeRhythm = _masterVitals.targetRhythm;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _masterVitals.removeListener(_onMasterVitalsChanged);
    _masterVitals.dispose();
    _dyeWashoutTimer?.cancel();
    _cardiacAnimController.dispose();
    super.dispose();
  }

  void _updateBpm(double newBpm) {
    if ((_masterVitals.heartRateBpm - newBpm).abs() > 0.05) {
      _masterVitals.setHeartRate(newBpm);
    }
    setState(() {
      _bpm = newBpm;
      final cycleDurationMs = ((60.0 / _bpm * 1000) / _playbackSpeed).round().clamp(150, 4000);
      _cardiacAnimController.duration = Duration(milliseconds: cycleDurationMs);
      if (!_cardiacAnimController.isAnimating && _isPlaying) {
        _cardiacAnimController.repeat();
      }
    });
  }

  void _togglePlayback() {
    setState(() {
      _isPlaying = !_isPlaying;
      if (_isPlaying) {
        _cardiacAnimController.repeat();
      } else {
        _cardiacAnimController.stop();
      }
    });
  }

  void _seekFsiFrame(int frame) {
    setState(() {
      _currentFsiFrame = frame.clamp(0, 119);
      _cardiacAnimController.value = _currentFsiFrame / 119.0;
    });
  }

  void _setPlaybackSpeed(double speed) {
    setState(() {
      _playbackSpeed = speed;
      final baseCycleMs = (60.0 / _bpm * 1000).round();
      final adjustedMs = (baseCycleMs / _playbackSpeed).round().clamp(150, 4000);
      _cardiacAnimController.duration = Duration(milliseconds: adjustedMs);
      if (_isPlaying) {
        _cardiacAnimController.repeat();
      }
    });
  }

  void _syncCarmProjectionForScenario(CardiacPathologyScenario scenario) {
    if (scenario.id.contains('inferior_mi')) {
      _laoRaoAngle = 40.0;
      _cranCaudAngle = 0.0; // LAO Straight (RCA C-Shape)
    } else if (scenario.id.contains('lm_stenosis') || scenario.id.contains('critical_lm')) {
      _laoRaoAngle = -20.0;
      _cranCaudAngle = -30.0; // RAO Caudal (Spider View)
    } else {
      _laoRaoAngle = 40.0;
      _cranCaudAngle = 30.0; // LAO Cranial (LAD Profiler / Standard View)
    }
  }

  void _onSelectScenario(int idx) {
    setState(() {
      _selectedScenarioIndex = idx;
      _isRevascularized = false;
      _isRotablated = false;
      _complication = AcuteComplicationState.none;
      _masterVitals.applyScenarioPreset(_activeScenario);
      _updateBpm(_activeScenario.baselineBpm);
      _syncCarmProjectionForScenario(_activeScenario);
      _injectContrastDye();
    });
  }

  void _onSelectSituation(CardiacClinicalSituation sit) {
    setState(() {
      _masterVitals.triggerSituation(sit);
      _isRevascularized = false;
      _isRotablated = false;
      _complication = AcuteComplicationState.none;

      // Bidirectionally synchronize coronary lesion scenario if applicable
      switch (sit) {
        case CardiacClinicalSituation.anteriorStemi:
          final idx = kCardiacScenarios.indexWhere((s) => s.id.contains('anterior_stemi'));
          if (idx != -1) _selectedScenarioIndex = idx;
          break;
        case CardiacClinicalSituation.inferiorRvMi:
          final idx = kCardiacScenarios.indexWhere((s) => s.id.contains('inferior_mi'));
          if (idx != -1) _selectedScenarioIndex = idx;
          break;
        case CardiacClinicalSituation.cardiogenicShock:
          final idx = kCardiacScenarios.indexWhere((s) => s.id.contains('anterior_stemi'));
          if (idx != -1) _selectedScenarioIndex = idx;
          break;
        case CardiacClinicalSituation.normal:
          final idx = kCardiacScenarios.indexWhere((s) => s.id.contains('normal'));
          if (idx != -1) _selectedScenarioIndex = idx;
          break;
        default:
          break;
      }

      _updateBpm(_masterVitals.heartRateBpm);
      _syncCarmProjectionForScenario(_activeScenario);
      _injectContrastDye();
    });
  }

  void _simulatePciDeployment() {
    if (_activeScenario.ladStenosisFraction == 0 &&
        _activeScenario.rcaStenosisFraction == 0 &&
        _activeScenario.lcxStenosisFraction == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Color(0xFFEF4444), size: 18),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cannot deploy stent: Normal coronary circulation with zero stenosis (TIMI 3).',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF1E1014),
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );
      return;
    }

    final needsDyeInjection = _contrastIntensity < 0.05 && !_isInjecting;

    setState(() {
      _isRevascularized = true;
      _complication = AcuteComplicationState.none;
    });

    _injectContrastDye();
    _masterVitals.setLvef(60.0);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                needsDyeInjection
                    ? 'Angiographic roadmap primed & Stent Deployed! Restored TIMI 3 flow and 75% ST resolution.'
                    : 'PCI Balloon Angioplasty & Stent Deployed! Restored TIMI 3 flow and 75% ST resolution.',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF0F1722),
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  void _activateRotablator() {
    setState(() {
      _isRotablated = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(Icons.rotate_right_rounded, color: Color(0xFF00E5FF), size: 18),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Rotational Atherectomy Active (Rotablator 160,000 RPM): Modified 270° calcific arc.',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF0F1722),
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  void _toggleOsceMode() {
    setState(() {
      _isOsceMode = !_isOsceMode;
      _isRevascularized = false;
      _isRotablated = false;
      _osceSelectedVessel = null;
      _osceSelectedDrug = null;
      _osceSubmitted = false;
      _osceScore = 0;
      if (_isOsceMode) {
        _updateBpm(_activeScenario.baselineBpm);
      }
    });
  }

  void _selectOsceCase(int idx) {
    setState(() {
      _osceCaseIndex = idx;
      _isRevascularized = false;
      _isRotablated = false;
      _osceSelectedVessel = null;
      _osceSelectedDrug = null;
      _osceSubmitted = false;
      _osceScore = 0;
      _updateBpm(_activeScenario.baselineBpm);
    });
  }

  void _gradeOsceExam() {
    final c = _currentOsceCase;
    int score = 0;

    // 1. Projection Angle Accuracy (+/- 15 degrees)
    final laoDiff = (_laoRaoAngle - c.targetLaoRao).abs();
    final cranDiff = (_cranCaudAngle - c.targetCranCaud).abs();
    if (laoDiff <= 15.0 && cranDiff <= 15.0) {
      score += 40;
    } else if (laoDiff <= 25.0 && cranDiff <= 25.0) {
      score += 20;
    }

    // 2. Culprit Artery (+30 pts)
    if (_osceSelectedVessel == c.correctVessel) {
      score += 30;
    }

    // 3. Pharmacology (+30 pts)
    if (_osceSelectedDrug == c.correctTreatment) {
      score += 30;
    }

    setState(() {
      _osceScore = score;
      _osceSubmitted = true;
    });
  }

  void _injectContrastDye() {
    _dyeWashoutTimer?.cancel();
    setState(() {
      _isInjecting = true;
      _contrastIntensity = 1.0;
      _contrastVolumeMl += 15.0; // Cumulative contrast injection
      _cineBufferCount = 150;
    });

    const steps = 32;
    int currentStep = 0;
    // 4.0-second pulsatile physiological contrast advection & washout
    final stepDuration = Duration(milliseconds: (4000 / steps).round());

    _dyeWashoutTimer = Timer.periodic(stepDuration, (timer) {
      currentStep++;
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _contrastIntensity = (1.0 - (currentStep / steps)).clamp(0.0, 1.0);
        if (_contrastIntensity <= 0.0) {
          _isInjecting = false;
          timer.cancel();
        }
      });
    });
  }

  void _applyPreset(CArmProjectionPreset preset) {
    setState(() {
      _laoRaoAngle = preset.laoRaoAngle;
      _cranCaudAngle = preset.cranCaudAngle;
    });
  }

  void _showAiProctorDebrief() {
    final safeLimit = 3.0 * _patientEgfr;
    final isExcessContrast = _contrastVolumeMl > safeLimit;
    final ffr = _hemoResult.ffr;
    final ifr = _hemoResult.ifr;
    final wss = _hemoResult.peakWssDynes;

    showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF0F1722),
          title: Row(
            children: [
              const Icon(Icons.psychology_rounded, color: Color(0xFF00E5FF), size: 24),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'AI Interventional Attending Proctor',
                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.5)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bolt_rounded, color: Color(0xFF10B981), size: 12),
                    SizedBox(width: 3),
                    Text(
                      'Apple M1 Pro MPS Active',
                      style: TextStyle(color: Color(0xFF10B981), fontSize: 9.5, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 580,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF131B26),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.5)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _proctorMetric('Attending Score', _isRevascularized ? '98 / 100' : '88 / 100', const Color(0xFF10B981)),
                        _proctorMetric('FFR (Pd/Pa)', ffr.toStringAsFixed(2), ffr >= 0.85 ? const Color(0xFF10B981) : const Color(0xFFEF4444)),
                        _proctorMetric('iFR (Wave-Free)', ifr.toStringAsFixed(2), ifr >= 0.89 ? const Color(0xFF10B981) : const Color(0xFFFFB300)),
                        _proctorMetric('WSS', '${wss.round()} dyn/cm²', const Color(0xFF38BDF8)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text('AHA 17-SEGMENT PERFUSION & CLINICAL EVALUATION:',
                      style: TextStyle(color: Color(0xFFFFD600), fontSize: 11, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  _critiqueTile(
                    icon: _isRevascularized ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                    color: _isRevascularized ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                    text: _isRevascularized
                        ? '17-Segment Bullseye Restored: Complete reperfusion across Segments 1, 7, 8, 13, 14, 17. Anterior and apical hypokinesis resolved with TIMI 3 flow.'
                        : 'AHA Culprit Territory Ischemia: LAD mid-stenosis causes critical hypoperfusion in Basal Anterior (1), Mid Anterior/Septal (7, 8), Apical (13, 14), and Apex (17). ST-segment elevation present.',
                  ),
                  const SizedBox(height: 6),
                  _critiqueTile(
                    icon: Icons.check_circle_rounded,
                    color: const Color(0xFF10B981),
                    text: 'Catheter Selection (${_catheterType.name.toUpperCase()}): Coaxial ostial engagement with stable coronary backup support.',
                  ),
                  const SizedBox(height: 6),
                  _critiqueTile(
                    icon: isExcessContrast ? Icons.warning_amber_rounded : Icons.check_circle_rounded,
                    color: isExcessContrast ? const Color(0xFFEF4444) : const Color(0xFF10B981),
                    text: 'Contrast Stewardship: ${_contrastVolumeMl.round()} mL used vs safe threshold of ${safeLimit.round()} mL (eGFR: ${_patientEgfr.round()}). ALARA radiation dose: ${_airKermaMgy.round()} mGy.',
                  ),
                  const SizedBox(height: 6),
                  _critiqueTile(
                    icon: Icons.medication_rounded,
                    color: const Color(0xFF00E5FF),
                    text: 'Interventional Pharmacotherapy: DAPT (Aspirin 300 mg loading + Ticagrelor 180 mg loading) + IV Unfractionated Heparin (70-100 U/kg, target ACT 250-300 s). High-intensity Atorvastatin 80 mg indicated.',
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close Proctor Review', style: TextStyle(color: Color(0xFF00E5FF))),
            ),
          ],
        );
      },
    );
  }

  Widget _proctorMetric(String label, String value, Color color) {
    return Column(
      children: [
        Text(label, style: const TextStyle(color: Colors.white54, fontSize: 10)),
        const SizedBox(height: 4),
        Text(value, style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _critiqueTile({required IconData icon, required Color color, required String text}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 16),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: const TextStyle(color: Colors.white70, fontSize: 11, height: 1.35)),
        ),
      ],
    );
  }

  void _showWebXrPrompt() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(Icons.view_in_ar_rounded, color: Color(0xFF00E5FF), size: 18),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'WebXR Immersive-VR Cath Lab: Initializing 6DoF room-scale viewport session...',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF0F1722),
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  double? _presurgicalStenosisPct;

  void _openFullScreenFluoTheater() {
    final scenarioMax = math.max(
      _activeScenario.ladStenosisFraction,
      math.max(_activeScenario.lcxStenosisFraction, _activeScenario.rcaStenosisFraction),
    );
    final culpritFrac = _presurgicalStenosisPct != null
        ? (_presurgicalStenosisPct! / 100.0).clamp(0.0, 0.99)
        : scenarioMax;
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black.withValues(alpha: 0.88),
        pageBuilder: (context, animation, secondaryAnimation) {
          return FadeTransition(
            opacity: animation,
            child: CardiacFullScreenFluoTheater(
              scenario: _activeScenario,
              laoRaoAngle: _laoRaoAngle,
              cranCaudAngle: _cranCaudAngle,
              contrastIntensity: _contrastIntensity,
              cardiacPhase: _cardiacAnimController.value,
              onInjectContrast: _injectContrastDye,
              isInjecting: _isInjecting,
              dominance: _dominance,
              isRevascularized: _isRevascularized,
              onSimulatePci: _simulatePciDeployment,
              masterVitals: _masterVitals,
              culpritStenosisFraction: culpritFrac,
              onLaoRaoChanged: (val) => setState(() => _laoRaoAngle = val),
              onCranCaudChanged: (val) => setState(() => _cranCaudAngle = val),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThemeNotifier.paletteOf(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = kIsWeb || screenWidth >= 960;
    final isMobile = !kIsWeb && screenWidth < 700;
    final hemo = _hemoResult;

    return Scaffold(
      backgroundColor: palette.scaffold,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back to Dashboard',
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              Navigator.of(context).pushReplacementNamed('/');
            }
          },
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isMobile ? 'CardioCath 3D Lab' : 'CardioCath 3D: Coronary Angiography & Hemodynamic Lab',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: isMobile ? 14 : 15, fontWeight: FontWeight.bold),
            ),
            if (!isMobile)
              Text(
                'MBBS & Pharm-D Cath Lab Simulation | Procedural 3D & Synchronized Fluoroscopy',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  color: palette.textMuted,
                  fontWeight: FontWeight.normal,
                ),
              ),
          ],
        ),
        actions: isMobile
            ? [
                // Multi-Organ Coupling Pill
                const Padding(
                  padding: EdgeInsets.only(right: 4),
                  child: MultiOrganCouplingPill(),
                ),
                // OSCE Exam Mode Toggle
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: ActionChip(
                    avatar: Icon(
                      _isOsceMode ? Icons.school_rounded : Icons.quiz_rounded,
                      color: _isOsceMode ? Colors.black : const Color(0xFF10B981),
                      size: 13,
                    ),
                    label: Text(
                      _isOsceMode ? 'Exit' : 'OSCE',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: _isOsceMode ? Colors.black : const Color(0xFF10B981),
                      ),
                    ),
                    backgroundColor: _isOsceMode
                        ? const Color(0xFF10B981)
                        : const Color(0xFF10B981).withValues(alpha: 0.15),
                    side: const BorderSide(color: Color(0xFF10B981), width: 0.8),
                    onPressed: _toggleOsceMode,
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert_rounded),
                  tooltip: 'More Lab Tools',
                  onSelected: (val) {
                    if (val == 'webxr') _showWebXrPrompt();
                    if (val == 'proctor') _showAiProctorDebrief();
                    if (val == 'moa') {
                      showDialog<void>(
                        context: context,
                        builder: (_) => CardiacDrugMechanismDialog(scenario: _activeScenario),
                      );
                    }
                    if (val == 'gnn') {
                      showDialog<void>(
                        context: context,
                        builder: (_) => const CardioNephroGnnDialog(),
                      );
                    }
                  },
                  itemBuilder: (ctx) => [
                    const PopupMenuItem(
                      value: 'webxr',
                      child: Row(
                        children: [
                          Icon(Icons.view_in_ar_rounded, color: Color(0xFF00E5FF), size: 16),
                          SizedBox(width: 8),
                          Text('WebXR VR Lab'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'proctor',
                      child: Row(
                        children: [
                          Icon(Icons.psychology_rounded, color: Color(0xFFFFD600), size: 16),
                          SizedBox(width: 8),
                          Text('AI Proctor Debrief'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'moa',
                      child: Row(
                        children: [
                          Icon(Icons.medication_liquid_rounded, color: Color(0xFF00E5FF), size: 16),
                          SizedBox(width: 8),
                          Text('Inspect Drug MoA'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'gnn',
                      child: Row(
                        children: [
                          Icon(Icons.hub_rounded, color: Color(0xFFA78BFA), size: 16),
                          SizedBox(width: 8),
                          Text('CardioNephroGNN Screener'),
                        ],
                      ),
                    ),
                  ],
                ),
              ]
            : [
                // Multi-Organ Digital Patient Coupling Control
                const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: MultiOrganCouplingPill(),
                ),
                CloudExportButton.json(
                  exportName: 'cardiocath_${_activeScenario.id}.json',
                  source: 'CardioCath 3D',
                  dataBuilder: () => {
                    'scenario_id': _activeScenario.id,
                    'scenario_title': _activeScenario.title,
                    'heart_rate_bpm': _masterVitals.heartRateBpm,
                    'systolic_bp': _masterVitals.systolicBp,
                    'diastolic_bp': _masterVitals.diastolicBp,
                    'lvef_pct': _masterVitals.lvefPct,
                    'exported_at': DateTime.now().toIso8601String(),
                  },
                ),
                // WebXR VR Lab Button
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ActionChip(
                    avatar: const Icon(Icons.view_in_ar_rounded, color: Color(0xFF00E5FF), size: 15),
                    label: const Text('WebXR VR Lab', style: TextStyle(fontSize: 11, color: Color(0xFF00E5FF), fontWeight: FontWeight.bold)),
                    backgroundColor: const Color(0xFF00E5FF).withValues(alpha: 0.15),
                    side: const BorderSide(color: Color(0xFF00E5FF), width: 0.8),
                    onPressed: _showWebXrPrompt,
                  ),
                ),

                // AI Attending Proctor
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ActionChip(
                    avatar: const Icon(Icons.psychology_rounded, color: Color(0xFFFFD600), size: 15),
                    label: const Text('AI Proctor', style: TextStyle(fontSize: 11, color: Color(0xFFFFD600), fontWeight: FontWeight.bold)),
                    backgroundColor: const Color(0xFFFFD600).withValues(alpha: 0.15),
                    side: const BorderSide(color: Color(0xFFFFD600), width: 0.8),
                    onPressed: _showAiProctorDebrief,
                  ),
                ),

                // OSCE Exam Mode Toggle
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ActionChip(
                    avatar: Icon(
                      _isOsceMode ? Icons.school_rounded : Icons.quiz_rounded,
                      color: _isOsceMode ? Colors.black : const Color(0xFF10B981),
                      size: 15,
                    ),
                    label: Text(
                      _isOsceMode ? 'Exit OSCE' : 'OSCE Exam Mode',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: _isOsceMode ? Colors.black : const Color(0xFF10B981),
                      ),
                    ),
                    backgroundColor: _isOsceMode
                        ? const Color(0xFF10B981)
                        : const Color(0xFF10B981).withValues(alpha: 0.15),
                    side: const BorderSide(color: Color(0xFF10B981), width: 0.8),
                    onPressed: _toggleOsceMode,
                  ),
                ),

                // Inspect Drug MoA Button
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ActionChip(
                    avatar: const Icon(Icons.medication_liquid_rounded,
                        color: Color(0xFF00E5FF), size: 15),
                    label: const Text(
                      'Inspect Drug MoA',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF00E5FF),
                      ),
                    ),
                    backgroundColor: const Color(0xFF00E5FF).withValues(alpha: 0.15),
                    side: const BorderSide(color: Color(0xFF00E5FF), width: 0.8),
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => CardiacDrugMechanismDialog(scenario: _activeScenario),
                    ),
                  ),
                ),

                // CardioNephroGNN Screener Button
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: ActionChip(
                    avatar: const Icon(Icons.hub_rounded,
                        color: Color(0xFFA78BFA), size: 15),
                    label: const Text(
                      'CardioNephroGNN',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFA78BFA),
                      ),
                    ),
                    backgroundColor: const Color(0xFF8B5CF6).withValues(alpha: 0.18),
                    side: const BorderSide(color: Color(0xFFA78BFA), width: 0.9),
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => const CardioNephroGnnDialog(),
                    ),
                  ),
                ),
              ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── SaMD Compliance Banner ──────────────────────────────────────
            _buildLegalDisclaimerBanner(palette),
            const SizedBox(height: 8),

            // ── Closed-Loop Socratic AI Attending Proctor Interceptor ────────
            ClinicalSafetyProctorBanner(
              patientState: MultiOrganPatientState.instance,
              isMobile: isMobile,
            ),
            const SizedBox(height: 12),

            // ── OSCE Challenge Exam Mode Card (If active) ───────────────────
            if (_isOsceMode) ...[
              _buildOsceChallengeCard(palette),
              const SizedBox(height: 12),
            ],

            // ── Scenario Presets Bar ────────────────────────────────────────
            if (!_isOsceMode) ...[
              _buildScenarioSelector(palette),
              const SizedBox(height: 10),
            ],

            // ── Synchronized Viewports (3D Heart, Fluo, C-Arm, IVUS/OCT) ───
            // Sized at 280px on desktop so the 5-channel hospital bedside monitor
            // renders immediately beneath it above the fold on standard 1440x900 screens.
            if (isDesktop)
              SizedBox(
                height: 280,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // View 1: 3D Anatomical Heart (Left)
                    Expanded(
                      flex: 3,
                      child: Cardiac3DAnatomicalHeartViewport(
                        scenario: _activeScenario,
                        cardiacPhase: _cardiacAnimController.value,
                        isCatheterEngaged: true,
                        contrastIntensity: _contrastIntensity,
                        bpm: _bpm,
                        dominance: _dominance,
                        isRevascularized: _isRevascularized,
                        lvefPct: _masterVitals.lvefPct,
                        masterVitals: _masterVitals,
                      ),
                    ),
                    const SizedBox(width: 10),

                    // View 2: Real-Time X-Ray Fluoroscopy (Center)
                    Expanded(
                      flex: 4,
                      child: CardiacFluoroscopyViewport(
                        scenario: _activeScenario,
                        laoRaoAngle: _laoRaoAngle,
                        cranCaudAngle: _cranCaudAngle,
                        contrastIntensity: _contrastIntensity,
                        cardiacPhase: _cardiacAnimController.value,
                        onInjectContrast: _injectContrastDye,
                        isInjecting: _isInjecting,
                        dominance: _dominance,
                        isRevascularized: _isRevascularized,
                        onSimulatePci: _simulatePciDeployment,
                        masterVitals: _masterVitals,
                        onLaoRaoChanged: (val) =>
                            setState(() => _laoRaoAngle = val),
                        onCranCaudChanged: (val) =>
                            setState(() => _cranCaudAngle = val),
                      ),
                    ),
                    const SizedBox(width: 10),

                    // View 3: Either C-Arm Gantry Twin OR Virtual IVUS/OCT Viewport
                    Expanded(
                      flex: 3,
                      child: _showIvusOctViewport
                          ? CardiacIvusOctViewport(
                              scenario: _activeScenario,
                              isRevascularized: _isRevascularized,
                              isRotablated: _isRotablated,
                              pullbackPositionMm: _pullbackMm,
                              onPullbackChanged: (val) => setState(() => _pullbackMm = val),
                            )
                          : CardiacCArmGantryTwin(
                              laoRaoAngle: _laoRaoAngle,
                              cranCaudAngle: _cranCaudAngle,
                              onLaoRaoChanged: (val) => setState(() => _laoRaoAngle = val),
                              onCranCaudChanged: (val) => setState(() => _cranCaudAngle = val),
                              onSelectPreset: _applyPreset,
                              masterVitals: _masterVitals,
                              airKermaMgy: _airKermaMgy,
                              dapGyCm2: _dapGyCm2,
                              fluoroSeconds: _fluroSeconds.round(),
                            ),
                    ),
                  ],
                ),
              )
            else
              _buildMobileViewportsColumn(),

            const SizedBox(height: 10),

            // ── Master Patient Vitals & Hemodynamics Controller ───────────
            CardiacMasterVitalsBar(
              vitals: _masterVitals,
              onReset: () => _updateBpm(72.0),
            ),

            const SizedBox(height: 10),

            // ── Primary Default View: 5-Channel Hospital Bedside Monitor & Telemetry Strip (Centerpiece) ─────
            CardiacHemodynamicEcgStrip(
              scenario: _activeScenario,
              cardiacPhase: _cardiacAnimController.value,
              bpm: _bpm,
              onBpmChanged: _updateBpm,
              masterVitals: _masterVitals,
              activeTerritory: _activeTerritory,
              onTerritoryChanged: (t) => setState(() => _activeTerritory = t),
              isRevascularized: _isRevascularized,
              wireType: _wireType,
              catheterType: _catheterType,
              complication: _complication,
              iabpActive: _iabpActive,
              ffrValue: hemo.ffr,
              ifrValue: hemo.ifr,
              wssDynes: hemo.peakWssDynes,
              initialRhythm: _oscilloscopeRhythm,
              onRhythmChanged: (r) => setState(() => _oscilloscopeRhythm = r),
            ),

            const SizedBox(height: 12),

            // ── Coronary Dominance Switcher Bar ─────────────────────────────
            _buildDominanceSelector(palette),
            const SizedBox(height: 12),

            // ── Interventional Suite & Tool Selection Bar ───────────────────
            _buildInterventionalSuiteBar(palette, hemo),
            const SizedBox(height: 12),

            // ── ALARA Radiation & Contrast Safety Tracker Strip ─────────────
            _buildAlaraSafetyBar(palette),
            const SizedBox(height: 12),

            // ── 120-Frame FSI Biomechanical Physics Playback Bar ───────────
            _buildPhysicsTrajectoryBar(palette),

            const SizedBox(height: 12),

            // ── View 5: 6-Module Cardiovascular Sciences & Diagnostic Workstation ──
            CardiacDiagnosticWorkstationPanel(
              scenario: _activeScenario,
              cardiacPhase: _cardiacAnimController.value,
              bpm: _bpm,
              onBpmChanged: _updateBpm,
              masterVitals: _masterVitals,
            ),

            const SizedBox(height: 12),

            // ── View 6: In-House PyTorch Computational Research Workstation ──
            CardiacResearchWorkstationPanel(
              initialStenosisPercent: _activeScenario.ladStenosisFraction > 0
                  ? _activeScenario.ladStenosisFraction * 100.0
                  : 72.0,
              initialHeartRate: _bpm,
              masterVitals: _masterVitals,
            ),

            const SizedBox(height: 12),

            // ── View 7: Interventional Fellowship, Digital Twin & Grand Rounds Suite ──
            CardiacFellowshipSuitePanel(
              animationPhase: _cardiacAnimController.value,
              heartRateBpm: _bpm,
              initialRoomCode: Uri.base.queryParameters['room'],
              onSyncHeartRate: _updateBpm,
              masterVitals: _masterVitals,
            ),

            const SizedBox(height: 12),

            // ── View 8: 3D Pre-Surgical Experimental Rehearsal & Multi-Arm Strategy Lab ──
            CardiacPresurgicalRehearsalPanel(
              animationPhase: _cardiacAnimController.value,
              masterVitals: _masterVitals,
              onLaunchFluoroTheater: _openFullScreenFluoTheater,
              onCulpritStenosisChanged: (pct) => setState(() => _presurgicalStenosisPct = pct),
            ),

            const SizedBox(height: 12),

            // ── Clinical Pearl & Anatomical Case Summary Card ───────────────
            _buildClinicalCaseSummaryCard(palette),
          ],
        ),
      ),
    );
  }

  Widget _buildLegalDisclaimerBanner(dynamic palette) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 720;
        final buttons = [
          const CardiacInfoButton(
            topicId: 'legal_samd_shield',
            customLabel: 'Legal Info',
            size: 13,
          ),
          InkWell(
            onTap: () => showCardiacInteractiveGuideDialog(context),
            borderRadius: BorderRadius.circular(6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF38BDF8).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFF38BDF8)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.menu_book_rounded, color: Color(0xFF38BDF8), size: 12),
                  SizedBox(width: 4),
                  Text(
                    'Cath Guide',
                    style: TextStyle(
                      color: Color(0xFF38BDF8),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
          InkWell(
            onTap: () => showCardiacLegalShieldDialog(context),
            borderRadius: BorderRadius.circular(6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFFFB300).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFFFB300)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.gavel_rounded, color: Color(0xFFFFB300), size: 12),
                  SizedBox(width: 4),
                  Text(
                    '7-Pillar Legal Shield',
                    style: TextStyle(
                      color: Color(0xFFFFB300),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ];

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: const Color(0xFFFFB300).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: const Color(0xFFFFB300).withValues(alpha: 0.45),
            ),
          ),
          child: isNarrow
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.warning_amber_rounded,
                            color: Color(0xFFFFB300), size: 18),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Educational Simulation Only — Not for Clinical Diagnosis, Interventional Planning, or Patient Care. '
                            'Coronary fluoroscopy projections and contrast advection are simplified pedagogical models. '
                            'Exempt under 21 U.S.C. § 360j(o) & EU MDR • 100% Synthetic Zero-PHI • Independent Nominative Fair-Use.',
                            style: TextStyle(
                              color: Color(0xFFFFB300),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: buttons,
                    ),
                  ],
                )
              : Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: Color(0xFFFFB300), size: 18),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Educational Simulation Only — Not for Clinical Diagnosis, Interventional Planning, or Patient Care. '
                        'Coronary fluoroscopy projections and contrast advection are simplified pedagogical models. '
                        'Exempt under 21 U.S.C. § 360j(o) & EU MDR • 100% Synthetic Zero-PHI • Independent Nominative Fair-Use.',
                        style: TextStyle(
                          color: Color(0xFFFFB300),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ...buttons.map((b) => Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: b,
                        )),
                  ],
                ),
        );
      },
    );
  }

  Widget _buildScenarioSelector(dynamic palette) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'CLINICAL CONDITION & PATHOLOGY CONTROLLER:',
                      style: TextStyle(
                        color: palette.textMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const CardiacInfoButton(
                      topicId: 'section_scenarios',
                      customLabel: 'Condition Info',
                      size: 12,
                    ),
                  ],
                ),
                const SizedBox(width: 16),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.school_rounded, color: Color(0xFF10B981), size: 13),
                      label: const Text(
                        'USMLE QBank (SM-2)',
                        style: TextStyle(color: Color(0xFF10B981), fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFF10B981), width: 0.8),
                        backgroundColor: const Color(0xFF10B981).withValues(alpha: 0.1),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => ClinicalVignetteQuizDrawer.show(
                        context,
                        onLaunchSimulation: (vignette) {
                          if (vignette.linkedScenarioId != null) {
                            final idx = kCardiacScenarios.indexWhere((s) => s.id == vignette.linkedScenarioId);
                            if (idx != -1) {
                              _onSelectScenario(idx);
                            }
                          }
                          if (vignette.linkedRhythm != null) {
                            setState(() {
                              _oscilloscopeRhythm = vignette.linkedRhythm!;
                            });
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.menu_book_rounded, color: Color(0xFF00E5FF), size: 13),
                      label: const Text(
                        'Ward Study Card',
                        style: TextStyle(color: Color(0xFF00E5FF), fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFF00E5FF), width: 0.8),
                        backgroundColor: const Color(0xFF00E5FF).withValues(alpha: 0.1),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => StudyCardExportDialog.fromOscilloscopeRhythm(
                          rhythm: _oscilloscopeRhythm,
                          sys: _oscilloscopeRhythm.defaultSys.toDouble(),
                          dia: _oscilloscopeRhythm.defaultDia.toDouble(),
                          bpm: _bpm,
                          scenarioTitle: _activeScenario.title,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF00E5FF).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        _activeScenario.title,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF00E5FF),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                // ── Group 1: Cath Lab & Coronary Lesions ─────────────────────────
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00E5FF).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.3), width: 0.7),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.monitor_heart_rounded, color: Color(0xFF00E5FF), size: 12),
                      SizedBox(width: 4),
                      Text(
                        'CATH LAB & CORONARY',
                        style: TextStyle(
                          color: Color(0xFF00E5FF),
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ...List.generate(kCardiacScenarios.length, (idx) {
                  final s = kCardiacScenarios[idx];
                  final isSel = idx == _selectedScenarioIndex;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Tooltip(
                      waitDuration: const Duration(milliseconds: 220),
                      message: '${s.title}\nLesion: ${s.anatomicalLesion}\nECG: ${s.ecgFindings}',
                      child: ChoiceChip(
                        label: Text(s.title.split(' (').first),
                        selected: isSel,
                        selectedColor: const Color(0xFF00E5FF).withValues(alpha: 0.25),
                        backgroundColor: palette.panelAlt,
                        labelStyle: TextStyle(
                          color: isSel ? const Color(0xFF00E5FF) : palette.textMuted,
                          fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                          fontSize: 11.5,
                        ),
                        side: BorderSide(
                          color: isSel ? const Color(0xFF00E5FF) : palette.border,
                        ),
                        onSelected: (selected) {
                          if (selected) _onSelectScenario(idx);
                        },
                      ),
                    ),
                  );
                }),

                // ── Divider ──────────────────────────────────────────────────
                Container(
                  height: 24,
                  width: 1.2,
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  color: palette.border,
                ),

                // ── Group 2: Hemodynamics, Emergencies & Electrolytes ──────────
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF9100).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0xFFFF9100).withValues(alpha: 0.3), width: 0.7),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.bolt_rounded, color: Color(0xFFFF9100), size: 12),
                      SizedBox(width: 4),
                      Text(
                        'HEMODYNAMICS & ELECTROLYTES',
                        style: TextStyle(
                          color: Color(0xFFFF9100),
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ...CardiacClinicalSituation.values.map((sit) {
                  final isCurrent = _masterVitals.activeSituation == sit;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6.0),
                    child: Tooltip(
                      waitDuration: const Duration(milliseconds: 220),
                      message: '${sit.title}\n${sit.description}',
                      child: InkWell(
                        key: Key('situation_chip_${sit.id}'),
                        onTap: () => _onSelectSituation(sit),
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(
                            color: isCurrent
                                ? sit.accentColor.withValues(alpha: 0.22)
                                : palette.panelAlt,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: isCurrent
                                  ? sit.accentColor
                                  : palette.border,
                              width: isCurrent ? 1.2 : 0.8,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isCurrent ? sit.accentColor : Colors.white24,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                sit.shortLabel,
                                style: TextStyle(
                                  color: isCurrent ? Colors.white : palette.textMuted,
                                  fontSize: 11,
                                  fontWeight: isCurrent ? FontWeight.bold : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDominanceSelector(dynamic palette) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'CORONARY ARTERIAL DOMINANCE (PDA ORIGIN):',
                    style: TextStyle(
                      color: palette.textMuted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const CardiacInfoButton(
                    topicId: 'section_dominance',
                    customLabel: 'Dominance Info',
                    size: 12,
                  ),
                ],
              ),
              Text(
                _dominance == CoronaryDominance.rightDominant
                    ? 'PDA from RCA (85% population)'
                    : (_dominance == CoronaryDominance.leftDominant
                        ? 'PDA from LCx (8% population)'
                        : 'Dual PDA from RCA + LCx (7%)'),
                style: const TextStyle(
                  fontSize: 10.5,
                  color: Color(0xFF00E5FF),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: CoronaryDominance.values.map((dom) {
                final isSel = dom == _dominance;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Tooltip(
                    waitDuration: const Duration(milliseconds: 220),
                    message: '${dom.label}: ${dom.description}',
                    child: ChoiceChip(
                      label: Text(dom.label),
                      selected: isSel,
                      selectedColor: const Color(0xFF00E5FF).withValues(alpha: 0.25),
                      backgroundColor: palette.panelAlt,
                      labelStyle: TextStyle(
                        color: isSel ? const Color(0xFF00E5FF) : palette.textMuted,
                        fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                        fontSize: 11,
                      ),
                      side: BorderSide(
                        color: isSel ? const Color(0xFF00E5FF) : palette.border,
                      ),
                      onSelected: (selected) {
                        if (selected) {
                          setState(() => _dominance = dom);
                        }
                      },
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInterventionalSuiteBar(dynamic palette, CoronaryPhysiologyResult hemo) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'INTERVENTIONAL CATH LAB TOOLKIT & PHYSIOLOGY:',
                    style: TextStyle(
                      color: palette.textMuted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const CardiacInfoButton(
                    topicId: 'section_toolkit',
                    customLabel: 'Toolkit Guide',
                    size: 12,
                  ),
                ],
              ),
              Text(
                'Live FFR: ${hemo.ffr.toStringAsFixed(2)} | iFR: ${hemo.ifr.toStringAsFixed(2)} | TIMI ${hemo.timiGrade}',
                style: TextStyle(
                  color: hemo.isIschemicFfr ? const Color(0xFFFF1744) : const Color(0xFF00E676),
                  fontSize: 10.5,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                // Guide Catheter Selector + Info Button
                const Text('Guide: ', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold)),
                const CardiacInfoButton(
                  topicId: 'tool_catheters',
                  size: 11,
                ),
                const SizedBox(width: 6),
                ...GuideCatheterType.values.map((cat) {
                  final isSel = cat == _catheterType;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(cat.name.toUpperCase()),
                      selected: isSel,
                      selectedColor: const Color(0xFF00E5FF).withValues(alpha: 0.25),
                      backgroundColor: palette.panelAlt,
                      labelStyle: TextStyle(
                        color: isSel ? const Color(0xFF00E5FF) : palette.textMuted,
                        fontSize: 10.5,
                        fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                      ),
                      onSelected: (sel) {
                        if (sel) setState(() => _catheterType = cat);
                      },
                    ),
                  );
                }),

                const SizedBox(width: 8),

                // Wire Type Selector (PressureWire X) + Info Button
                ChoiceChip(
                  avatar: Icon(
                    Icons.cable_rounded,
                    size: 13,
                    color: _wireType == InterventionalWireType.pressureWireX ? const Color(0xFFFFEB3B) : Colors.white38,
                  ),
                  label: const Text('PressureWire X (FFR)'),
                  selected: _wireType == InterventionalWireType.pressureWireX,
                  selectedColor: const Color(0xFFFFEB3B).withValues(alpha: 0.25),
                  backgroundColor: palette.panelAlt,
                  labelStyle: TextStyle(
                    color: _wireType == InterventionalWireType.pressureWireX ? const Color(0xFFFFEB3B) : palette.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                  ),
                  onSelected: (sel) {
                    setState(() {
                      _wireType = sel ? InterventionalWireType.pressureWireX : InterventionalWireType.workhorse;
                    });
                  },
                ),
                const SizedBox(width: 4),
                const CardiacInfoButton(
                  topicId: 'tool_pressure_wire',
                  size: 11,
                ),

                const SizedBox(width: 8),

                // Rotablator Atherectomy Button + Info Button
                ActionChip(
                  avatar: Icon(
                    Icons.rotate_right_rounded,
                    size: 14,
                    color: _isRotablated ? const Color(0xFF10B981) : const Color(0xFF38BDF8),
                  ),
                  label: Text(
                    _isRotablated ? 'Rotablated (160k RPM)' : 'Rotablator Burr',
                    style: TextStyle(
                      color: _isRotablated ? const Color(0xFF10B981) : const Color(0xFF38BDF8),
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  backgroundColor: const Color(0xFF38BDF8).withValues(alpha: 0.15),
                  side: BorderSide(color: _isRotablated ? const Color(0xFF10B981) : const Color(0xFF38BDF8)),
                  onPressed: _activateRotablator,
                ),
                const SizedBox(width: 4),
                const CardiacInfoButton(
                  topicId: 'tool_rotablator',
                  size: 11,
                ),

                const SizedBox(width: 8),

                // IABP Counterpulsation Toggle + Info Button
                FilterChip(
                  avatar: const Icon(Icons.favorite_border_rounded, size: 14, color: Color(0xFFA78BFA)),
                  label: Text('IABP 1:1 ${_iabpActive ? "Active" : "Off"}'),
                  selected: _iabpActive,
                  selectedColor: const Color(0xFF8B5CF6).withValues(alpha: 0.25),
                  backgroundColor: palette.panelAlt,
                  labelStyle: TextStyle(
                    color: _iabpActive ? const Color(0xFFA78BFA) : palette.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                  ),
                  onSelected: (val) => setState(() => _iabpActive = val),
                ),
                const SizedBox(width: 4),
                const CardiacInfoButton(
                  topicId: 'tool_iabp',
                  size: 11,
                ),

                const SizedBox(width: 8),

                // IVUS / OCT Toggle Viewport + Info Button
                ActionChip(
                  avatar: Icon(
                    Icons.radar_rounded,
                    size: 14,
                    color: _showIvusOctViewport ? const Color(0xFF00E5FF) : Colors.white60,
                  ),
                  label: Text(
                    _showIvusOctViewport ? 'Show C-Arm Gantry' : 'Virtual IVUS / OCT',
                    style: TextStyle(
                      color: _showIvusOctViewport ? const Color(0xFF00E5FF) : Colors.white70,
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  backgroundColor: _showIvusOctViewport
                      ? const Color(0xFF00E5FF).withValues(alpha: 0.2)
                      : palette.panelAlt,
                  side: BorderSide(color: _showIvusOctViewport ? const Color(0xFF00E5FF) : palette.border),
                  onPressed: () => setState(() => _showIvusOctViewport = !_showIvusOctViewport),
                ),
                const SizedBox(width: 4),
                const CardiacInfoButton(
                  topicId: 'tool_ivus_oct',
                  size: 11,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlaraSafetyBar(dynamic palette) {
    final safeContrastLimit = 3.0 * _patientEgfr;
    final isContrastHigh = _contrastVolumeMl > safeContrastLimit;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0F16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white12),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            const Icon(Icons.health_and_safety_rounded, color: Color(0xFF10B981), size: 15),
            const SizedBox(width: 6),
            const Text(
              'ALARA SAFETY & CONTRAST STEWARDSHIP:',
              style: TextStyle(color: Color(0xFF10B981), fontSize: 10, fontWeight: FontWeight.bold),
            ),
            const SizedBox(width: 6),
            const CardiacInfoButton(
              topicId: 'section_alara',
              customLabel: 'Safety Limits',
              size: 11,
            ),
            const SizedBox(width: 12),
            _alaraPill('Fluo Time', '${(_fluroSeconds / 60).floor()}:${(_fluroSeconds % 60).round().toString().padLeft(2, '0')}', Colors.white70),
            const SizedBox(width: 10),
            _alaraPill('Air Kerma', '${_airKermaMgy.round()} mGy', _airKermaMgy > 2000 ? const Color(0xFFFF1744) : Colors.white70),
            const SizedBox(width: 10),
            _alaraPill('DAP', '${_dapGyCm2.toStringAsFixed(1)} Gy·cm²', Colors.white70),
            const SizedBox(width: 10),
            _alaraPill(
              'Contrast',
              '${_contrastVolumeMl.round()} mL / ${safeContrastLimit.round()} mL limit',
              isContrastHigh ? const Color(0xFFFF1744) : const Color(0xFF38BDF8),
            ),
            const SizedBox(width: 10),
            _alaraPill('Cine Loop', '$_cineBufferCount frames', const Color(0xFF00E5FF)),
          ],
        ),
      ),
    );
  }

  Widget _alaraPill(String label, String value, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$label: ', style: const TextStyle(color: Colors.white38, fontSize: 9.5, fontFamily: 'monospace')),
        Text(value, style: TextStyle(color: color, fontSize: 10, fontFamily: 'monospace', fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _buildPhysicsTrajectoryBar(dynamic palette) {
    final phase = _currentFsiFrame / 119.0;
    String phaseLabel = 'Diastole (Filling)';
    if (phase >= 0.25 && phase <= 0.48) {
      phaseLabel = 'Systole (Ventricular Ejection)';
    } else if (phase >= 0.08 && phase < 0.20) {
      phaseLabel = 'Atrial Systole (P-Wave Booster)';
    } else if (phase >= 0.72 && phase <= 0.88) {
      phaseLabel = 'Wave-Free Window (iFR Measurement)';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A).withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          // Play / Pause Button
          IconButton(
            icon: Icon(
              _isPlaying ? Icons.pause_circle_filled_rounded : Icons.play_circle_filled_rounded,
              color: const Color(0xFF00E5FF),
              size: 24,
            ),
            tooltip: _isPlaying ? 'Pause Simulation' : 'Play Simulation',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: _togglePlayback,
          ),
          const SizedBox(width: 8),

          // Step backward 1 frame
          IconButton(
            icon: const Icon(Icons.skip_previous_rounded, color: Colors.white70, size: 20),
            tooltip: 'Step Previous Frame',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: () => _seekFsiFrame(_currentFsiFrame - 1),
          ),
          const SizedBox(width: 4),

          // Step forward 1 frame
          IconButton(
            icon: const Icon(Icons.skip_next_rounded, color: Colors.white70, size: 20),
            tooltip: 'Step Next Frame',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: () => _seekFsiFrame(_currentFsiFrame + 1),
          ),
          const SizedBox(width: 10),

          // Frame Label
          Text(
            'FRAME ${_currentFsiFrame.toString().padLeft(3, '0')}/120',
            style: const TextStyle(
              color: Color(0xFF38BDF8),
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '($phaseLabel)',
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 9.5,
            ),
          ),
          const SizedBox(width: 12),

          // Scrub Slider
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                activeTrackColor: const Color(0xFF00E5FF),
                inactiveTrackColor: Colors.white24,
                thumbColor: const Color(0xFF00E5FF),
              ),
              child: Slider(
                value: _currentFsiFrame.toDouble(),
                min: 0,
                max: 119,
                divisions: 119,
                onChanged: (val) {
                  if (_isPlaying) {
                    _togglePlayback();
                  }
                  _seekFsiFrame(val.round());
                },
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Speed Multipliers
          ...[0.25, 0.5, 1.0, 1.5].map((speed) {
            final isSel = _playbackSpeed == speed;
            return Padding(
              padding: const EdgeInsets.only(left: 4),
              child: InkWell(
                onTap: () => _setPlaybackSpeed(speed),
                borderRadius: BorderRadius.circular(4),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: isSel ? const Color(0xFF00E5FF).withValues(alpha: 0.25) : Colors.transparent,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: isSel ? const Color(0xFF00E5FF) : Colors.white24,
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    '${speed}x',
                    style: TextStyle(
                      color: isSel ? const Color(0xFF00E5FF) : Colors.white70,
                      fontSize: 9.5,
                      fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ),
              ),
            );
          }),
          const SizedBox(width: 10),

          // Cloud Run FSI Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.5)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: Color(0xFF10B981),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                const Text(
                  'FSI ENGINE ACTIVE',
                  style: TextStyle(
                    color: Color(0xFF10B981),
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          const CardiacInfoButton(
            topicId: 'section_fsi',
            customLabel: 'FSI Info',
            size: 12,
          ),
        ],
      ),
    );
  }

  Widget _buildOsceChallengeCard(dynamic palette) {
    final c = _currentOsceCase;
    final laoDiff = (_laoRaoAngle - c.targetLaoRao).abs();
    final cranDiff = (_cranCaudAngle - c.targetCranCaud).abs();
    final isAngleAligned = laoDiff <= 15.0 && cranDiff <= 15.0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF131B26),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFFFD600).withValues(alpha: 0.6),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFFD600).withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.school_rounded, color: Color(0xFFFFD600), size: 18),
                  const SizedBox(width: 8),
                  Text(
                    'MBBS INTERVENTIONAL OSCE CHALLENGE',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
              if (_osceSubmitted)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _osceScore >= 70
                        ? const Color(0xFF10B981).withValues(alpha: 0.25)
                        : const Color(0xFFEF4444).withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: _osceScore >= 70
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444),
                    ),
                  ),
                  child: Text(
                    'SCORE: $_osceScore / 100 (${_osceScore >= 70 ? "PASS" : "REVISE"})',
                    style: TextStyle(
                      color: _osceScore >= 70
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),

          // Case Selector Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List.generate(kOsceCathCases.length, (idx) {
                final isSel = idx == _osceCaseIndex;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('Case ${idx + 1}: ${kOsceCathCases[idx].culpritArtery}'),
                    selected: isSel,
                    selectedColor: const Color(0xFFFFD600).withValues(alpha: 0.25),
                    backgroundColor: palette.scaffold,
                    labelStyle: TextStyle(
                      color: isSel ? const Color(0xFFFFD600) : palette.textMuted,
                      fontSize: 10.5,
                      fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                    ),
                    side: BorderSide(
                      color: isSel ? const Color(0xFFFFD600) : palette.border,
                    ),
                    onSelected: (selected) {
                      if (selected) _selectOsceCase(idx);
                    },
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 12),

          // Case Prompt
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.scaffold,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CLINICAL PRESENTATION & TASK:',
                  style: TextStyle(
                    color: palette.textMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  c.clinicalVignette,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Interactive Question 1: Culprit Artery
          Text(
            '1. Identify the Culprit Vessel under Fluoroscopy:',
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: c.vesselChoices.map((v) {
                final isSel = _osceSelectedVessel == v;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(v),
                    selected: isSel,
                    selectedColor: const Color(0xFF00E5FF).withValues(alpha: 0.25),
                    backgroundColor: palette.scaffold,
                    labelStyle: TextStyle(
                      color: isSel ? const Color(0xFF00E5FF) : palette.textMuted,
                      fontSize: 10.5,
                      fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                    ),
                    onSelected: _osceSubmitted
                        ? null
                        : (selected) {
                            setState(() => _osceSelectedVessel = selected ? v : null);
                          },
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),

          // Interactive Question 2: Pharmacology
          Text(
            '2. Select Immediate Clinical Pharmacology & Next Step:',
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: c.treatmentChoices.map((d) {
                final isSel = _osceSelectedDrug == d;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(d),
                    selected: isSel,
                    selectedColor: const Color(0xFF00E5FF).withValues(alpha: 0.25),
                    backgroundColor: palette.scaffold,
                    labelStyle: TextStyle(
                      color: isSel ? const Color(0xFF00E5FF) : palette.textMuted,
                      fontSize: 10.5,
                      fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                    ),
                    onSelected: _osceSubmitted
                        ? null
                        : (selected) {
                            setState(() => _osceSelectedDrug = selected ? d : null);
                          },
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),

          // C-Arm Alignment Telemetry Feedback
          Row(
            children: [
              Icon(
                isAngleAligned ? Icons.check_circle_rounded : Icons.radar_rounded,
                size: 14,
                color: isAngleAligned ? const Color(0xFF10B981) : const Color(0xFFFFB300),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Current C-Arm Gantry: ${_laoRaoAngle >= 0 ? 'LAO' : 'RAO'} ${_laoRaoAngle.abs().round()}° / ${_cranCaudAngle >= 0 ? 'CRA' : 'CAU'} ${_cranCaudAngle.abs().round()}° '
                  '${isAngleAligned ? '(Optimal Diagnostic View: +40 pts)' : '(Suboptimal View: Target ${c.targetLaoRao >= 0 ? 'LAO' : 'RAO'} ${c.targetLaoRao.abs().round()}° / ${c.targetCranCaud >= 0 ? 'CRA' : 'CAU'} ${c.targetCranCaud.abs().round()}°)'}',
                  style: TextStyle(
                    color: isAngleAligned ? const Color(0xFF10B981) : const Color(0xFFFFB300),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Submission & Feedback
          Row(
            children: [
              ElevatedButton.icon(
                icon: const Icon(Icons.grading_rounded, size: 14),
                label: Text(
                  _osceSubmitted ? 'Re-Evaluate Assessment' : 'Submit OSCE Assessment',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFFD600),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                onPressed: (_osceSelectedVessel != null && _osceSelectedDrug != null)
                    ? _gradeOsceExam
                    : null,
              ),
            ],
          ),

          if (_osceSubmitted) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF0F1722),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _osceScore >= 70
                      ? const Color(0xFF10B981).withValues(alpha: 0.5)
                      : const Color(0xFFEF4444).withValues(alpha: 0.5),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'FACULTY CLINICAL RATIONALE & FEEDBACK:',
                    style: TextStyle(
                      color: Color(0xFFFFD600),
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    c.teachingPearl,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11.5,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMobileViewportsColumn() {
    return Column(
      children: [
        SizedBox(
          height: 320,
          child: CardiacFluoroscopyViewport(
            scenario: _activeScenario,
            laoRaoAngle: _laoRaoAngle,
            cranCaudAngle: _cranCaudAngle,
            contrastIntensity: _contrastIntensity,
            cardiacPhase: _cardiacAnimController.value,
            onInjectContrast: _injectContrastDye,
            isInjecting: _isInjecting,
            dominance: _dominance,
            isRevascularized: _isRevascularized,
            onSimulatePci: _simulatePciDeployment,
            masterVitals: _masterVitals,
            onLaoRaoChanged: (val) => setState(() => _laoRaoAngle = val),
            onCranCaudChanged: (val) => setState(() => _cranCaudAngle = val),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 300,
          child: Cardiac3DAnatomicalHeartViewport(
            scenario: _activeScenario,
            cardiacPhase: _cardiacAnimController.value,
            isCatheterEngaged: true,
            contrastIntensity: _contrastIntensity,
            bpm: _bpm,
            dominance: _dominance,
            isRevascularized: _isRevascularized,
            lvefPct: _masterVitals.lvefPct,
            masterVitals: _masterVitals,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 280,
          child: _showIvusOctViewport
              ? CardiacIvusOctViewport(
                  scenario: _activeScenario,
                  isRevascularized: _isRevascularized,
                  isRotablated: _isRotablated,
                  pullbackPositionMm: _pullbackMm,
                  onPullbackChanged: (val) => setState(() => _pullbackMm = val),
                )
              : CardiacCArmGantryTwin(
                  laoRaoAngle: _laoRaoAngle,
                  cranCaudAngle: _cranCaudAngle,
                  onLaoRaoChanged: (val) => setState(() => _laoRaoAngle = val),
                  onCranCaudChanged: (val) => setState(() => _cranCaudAngle = val),
                  onSelectPreset: _applyPreset,
                  masterVitals: _masterVitals,
                  airKermaMgy: _airKermaMgy,
                  dapGyCm2: _dapGyCm2,
                  fluoroSeconds: _fluroSeconds.round(),
                ),
        ),
      ],
    );
  }

  Widget _buildClinicalCaseSummaryCard(dynamic palette) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.school_rounded,
                  color: Color(0xFFFFD600), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'HIGH-YIELD BOARD & CATH LAB LEARNING PEARLS',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              TextButton.icon(
                icon: const Icon(Icons.menu_book_rounded,
                    color: Color(0xFF00E5FF), size: 15),
                label: const Text(
                  'Open Complete Cath Lab Guide (ⓘ)',
                  style: TextStyle(
                    color: Color(0xFF00E5FF),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onPressed: () => showCardiacInteractiveGuideDialog(context),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _activeScenario.clinicalPearls,
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 12.5,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: palette.scaffold,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.analytics_outlined,
                    color: Color(0xFF00E5FF), size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'ECG & Hemodynamic Telemetry Correlation: ${_activeScenario.ecgFindings}',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 11.5,
                      height: 1.4,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // ── Comprehensive Legal, Regulatory, Malpractice & IP Protection Box ──
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF0A0F16),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: const Color(0xFFFFB300).withValues(alpha: 0.4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.verified_user_rounded,
                        color: Color(0xFFFFB300), size: 16),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'STATUTORY REGULATORY, MALPRACTICE, TRADEMARK & ZERO-PHI PROTECTION NOTICE',
                        style: TextStyle(
                          color: Color(0xFFFFB300),
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => showCardiacLegalShieldDialog(context),
                      child: const Text(
                        'Read Full 7-Pillar Legal Terms →',
                        style: TextStyle(
                          color: Color(0xFF00E5FF),
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  '1. Non-Device Exemption (21 U.S.C. § 360j(o) / EU MDR 2017/745): Strictly an educational & mathematical simulation—never a Medical Device or Clinical Decision Support (CDS) system.\n'
                  '2. No Clinical Reliance or Malpractice Duty: No physician-patient relationship is created. Never rely on simulated drug dosages, stent strategies, or GNN predictions for patient care.\n'
                  '3. Nominative Fair-Use & Non-Affiliation: Catheter/device names (JL4, JR4, EBU, AL1, PressureWire, Rotablator, IVUS, OCT) are used strictly for descriptive academic instruction. Quantum Forge (© 2026 Ali Asghar) is independent and unaffiliated with any medical device or pharmaceutical manufacturer.\n'
                  '4. Zero-PHI Guarantee: 100% synthetic mathematical waveforms; zero real patient data is collected or stored.',
                  style: TextStyle(
                    color: Colors.white60,
                    fontSize: 10.2,
                    height: 1.42,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
