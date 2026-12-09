// ============================================================================
// NeuroLab 3D: Brain, Neurovascular & Spinal Cord Workstation
// ----------------------------------------------------------------------------
// Procedural Three.js WebGL & Multi-Channel Neuro-Electrophysiology Workstation.
// Features:
// 1. Permanent SaMD 7-Pillar Amber Legal Shield Banner
// 2. Neuro-Critical Care Master Vitals & Situation Controller Bar
// 3. 3D Glassmorphic Brain, Ventricles, Circle of Willis & Full Spinal Cord
// 4. Biplane DSA Neuro-Angiography Viewport (AP Frontal vs Straight Lateral)
// 5. 5-Channel Neuro-ICU & IONM Phosphor Oscilloscope (EEG L/R, SSEP, MEP, ICP/CPP)
// 6. 6-Module Bedside Clinical Diagnostic Suite (Cranial Nerves, TCD, qEEG, EMG/NCS, CSF, Plexus)
// 7. 4-Module Neurosurgical & Computational Research Suite (NeuroFNO, Flow Diverter, Virtual Cohort, GNN)
// 8. Timed Neurology & Neurosurgery OSCE Exam Board Mode
// Strictly follows the SaMD 7-Pillar Educational Simulation Legal Shield.
// ============================================================================

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quantum_forge/core/services/history_activity_logger.dart';
import 'package:quantum_forge/core/services/reaction_repository.dart';
import 'package:quantum_forge/core/state/quantum_provider.dart';
import '../features/neuro/data/neuro_pathology_models.dart';
import '../features/neuro/presentation/widgets/neuro_3d_brain_viewport.dart';
import '../features/neuro/presentation/widgets/neuro_dsa_viewport.dart';
import '../features/neuro/presentation/widgets/neuro_icu_oscilloscope_strip.dart';
import '../features/neuro/presentation/widgets/spinal_cord_localizer_panel.dart';
import '../features/neuro/presentation/widgets/neuro_clinical_info_system.dart';
import '../features/neuro/presentation/widgets/neuro_drug_mechanism_dialog.dart';
import '../features/neuro/presentation/widgets/neuro_osce_exam_panel.dart';
import '../features/neuro/presentation/widgets/neuro_master_vitals_state.dart';
import '../features/neuro/presentation/widgets/neuro_master_vitals_bar.dart';
import '../features/neuro/presentation/widgets/neuro_diagnostic_workstation_panel.dart';
import '../features/neuro/presentation/widgets/neuro_research_workstation_panel.dart';
import '../features/neuro/presentation/widgets/neuro_frontier_neurosurgery_panel.dart';
import '../features/neuro/presentation/widgets/neuro_whole_system_panel.dart';
import '../features/neuro/presentation/widgets/neuro_quick_jump_palette.dart';
import '../features/neuro/presentation/widgets/neuro_imaging_correlator_panel.dart';
import '../features/neuro/data/neuro_faculty_case_codec.dart';
import '../features/clinical_core/presentation/widgets/multi_organ_coupling_pill.dart';
import '../features/clinical_core/presentation/widgets/clinical_safety_proctor_banner.dart';
import '../features/clinical_core/data/multi_organ_patient_state.dart';

enum NeuroWorkstationView {
  viewports,
  wholeSystem,
  diagnostics,
  research,
  frontier,
  osce,
}

class NeuroLabScreen extends StatefulWidget {
  final String? initialScenarioId;
  final String? initialCaseParam;

  const NeuroLabScreen({super.key, this.initialScenarioId, this.initialCaseParam});

  static Route<void> route({String? initialScenarioId, String? initialCaseParam}) {
    return MaterialPageRoute<void>(
      builder: (_) => NeuroLabScreen(
        initialScenarioId: initialScenarioId,
        initialCaseParam: initialCaseParam,
      ),
      settings: RouteSettings(
        name: initialScenarioId != null ? '/neuro?scenario=$initialScenarioId' : '/neuro',
      ),
    );
  }

  @override
  State<NeuroLabScreen> createState() => _NeuroLabScreenState();
}

class _NeuroLabScreenState extends State<NeuroLabScreen> {
  late NeuroClinicalScenario _activeScenario;
  late final NeuroMasterVitalsState _vitals;
  NeuroWorkstationView _activeView = NeuroWorkstationView.viewports;

  NeuroAnatomicalLayer _selectedLayer = NeuroAnatomicalLayer.all;
  DsaProjection _dsaProjection = DsaProjection.ap;
  late SpinalSyndrome _selectedSyndrome;
  late EegPattern _activeEegPattern;
  String _selectedSpineLevel = 'C5';

  bool _isThrombectomized = false;
  bool _isCoiled = false;
  int _activeViewportTab = 0; // 0 = 3D Brain/Spine, 1 = Biplane DSA, 2 = CT/MRI/Spine Correlator
  bool _isOscilloscopeCollapsed = false;
  String? _imagingPresetId;
  NeuroFacultyCaseSpec? _loadedFacultyCase;

  @override
  void initState() {
    super.initState();
    _vitals = NeuroMasterVitalsState();

    if (widget.initialScenarioId != null) {
      if (widget.initialScenarioId == 'frontier' ||
          widget.initialScenarioId!.startsWith('room')) {
        _activeView = NeuroWorkstationView.frontier;
      }
      _activeScenario = kNeuroScenarios.firstWhere(
        (s) => s.id == widget.initialScenarioId,
        orElse: () => kNeuroScenarios[0],
      );
    } else {
      _activeScenario = kNeuroScenarios[0]; // Default to Left M1 Stroke
    }

    _selectedSyndrome = _activeScenario.defaultSpineSyndrome;
    _activeEegPattern = _activeScenario.eegPattern;
    _syncVitalsWithScenario(_activeScenario);

    // Zero-PHI ?case=<base64url_json> Faculty Case Deep-Link Hydration
    final decodedCase = NeuroFacultyCaseSpec.tryDecode(widget.initialCaseParam);
    if (decodedCase != null) {
      _loadedFacultyCase = decodedCase;
      _activeScenario = kNeuroScenarios.firstWhere(
        (s) => s.id == decodedCase.scenarioId,
        orElse: () => _activeScenario,
      );
      _selectedSyndrome = _activeScenario.defaultSpineSyndrome;
      _activeEegPattern = _activeScenario.eegPattern;
      _imagingPresetId = decodedCase.imagingPresetId;
      _vitals.setManualMap(decodedCase.mapMmHg);
      _vitals.setManualIcp(decodedCase.icpMmHg);
      _vitals.setManualPaCO2(decodedCase.paco2MmHg);
    }

    _vitals.addListener(_onVitalsChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ReactionRepository? repo;
      try { repo = context.read<ReactionRepository>(); } catch (_) {}
      HistoryActivityLogger.logClinicalSession(
        labId: 'neuro_lab',
        labTitle: 'NeuroLab 3D',
        actionSummary: 'Neurovascular & EEG simulation (${_activeScenario.title})',
        category: 'neurology',
        repo: repo,
      );
    });
  }

  @override
  void dispose() {
    _vitals.removeListener(_onVitalsChanged);
    _vitals.dispose();
    super.dispose();
  }

  void _onVitalsChanged() {
    if (mounted) setState(() {});
  }

  void _switchScenario(NeuroClinicalScenario scenario) {
    setState(() {
      _activeScenario = scenario;
      _selectedSyndrome = scenario.defaultSpineSyndrome;
      _activeEegPattern = scenario.eegPattern;
      _isThrombectomized = false;
      _isCoiled = false;
    });
    _syncVitalsWithScenario(scenario);
  }

  void _syncVitalsWithScenario(NeuroClinicalScenario scenario) {
    switch (scenario.id) {
      case 'left_m1_stroke':
        _vitals.applySituation(NeuroClinicalSituation.acuteM1Stroke);
        break;
      case 'ruptured_acom_sah':
      case 'acom_aneurysm':
        _vitals.applySituation(NeuroClinicalSituation.sahDay7Vasospasm);
        break;
      case 'status_epilepticus':
        _vitals.applySituation(NeuroClinicalSituation.statusEpilepticus);
        break;
      case 'brown_sequard':
        _vitals.applySituation(NeuroClinicalSituation.neurogenicShock);
        break;
      case 'uncal_herniation':
        _vitals.applySituation(NeuroClinicalSituation.malignantMcaEdema);
        break;
      default:
        _vitals.applySituation(NeuroClinicalSituation.normalBaseline);
    }
  }

  void _deployThrombectomy() {
    setState(() {
      _isThrombectomized = true;
      _activeEegPattern = EegPattern.normalAlpha;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            Icon(Icons.check_circle_rounded, color: Color(0xFF00E676)),
            SizedBox(width: 8),
            Text('Solitaire™ Stent-Retriever Deployed: TICI 3 Recanalization Achieved!'),
          ],
        ),
        backgroundColor: Color(0xFF065F46),
        duration: Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _deployCoils() {
    setState(() {
      _isCoiled = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            Icon(Icons.check_circle_rounded, color: Color(0xFFFFD740)),
            SizedBox(width: 8),
            Text('Axium™ Platinum Coils Packed: Complete Raymond-Roy I Aneurysm Occlusion!'),
          ],
        ),
        backgroundColor: Color(0xFF78350F),
        duration: Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _openQuickJumpPalette() {
    NeuroQuickJumpPalette.show(context, onSelect: _handleQuickJump);
  }

  void _handleQuickJump(NeuroJumpCommand cmd) {
    final id = cmd.id;
    if (id.startsWith('layer:')) {
      final layerId = id.substring(6);
      final match = NeuroAnatomicalLayer.values.firstWhere(
        (l) => l.id == layerId,
        orElse: () => NeuroAnatomicalLayer.all,
      );
      setState(() {
        _selectedLayer = match;
        _activeViewportTab = 0;
      });
      return;
    }
    if (id.startsWith('img:')) {
      final preset = switch (id) {
        'img:ncct' => 'ncct_hyperdense_m1',
        'img:mri' => 'mri_dwi_mismatch',
        'img:spine_mri' => 'spine_c5_myelomalacia',
        _ => 'ncct_hyperdense_m1',
      };
      setState(() {
        _imagingPresetId = preset;
        _activeViewportTab = 2;
      });
      return;
    }
    if (id == 'drug:pharmacology') {
      showDialog<void>(context: context, builder: (_) => const NeuroDrugMechanismDialog());
      return;
    }
    if (id.startsWith('crisis:')) {
      final key = id.substring(7);
      if (key == 'autonomic_dysreflexia') {
        MultiOrganPatientState.instance.triggerAutonomicDysreflexia(true);
        setState(() => _activeView = NeuroWorkstationView.wholeSystem);
        return;
      }
      if (key == 'phrenic_sci') {
        MultiOrganPatientState.instance.triggerPhrenicHypoventilation(true);
        setState(() => _activeView = NeuroWorkstationView.wholeSystem);
        return;
      }
      final scen = kNeuroScenarios.firstWhere((s) => s.id == key, orElse: () => _activeScenario);
      _switchScenario(scen);
      return;
    }
    switch (id) {
      case 'lab:dbs':
        setState(() => _activeView = NeuroWorkstationView.frontier);
        break;
      case 'lab:fno':
        setState(() => _activeView = NeuroWorkstationView.research);
        break;
      case 'lab:spine':
        setState(() => _activeView = NeuroWorkstationView.viewports);
        break;
      case 'lab:osce':
        setState(() => _activeView = NeuroWorkstationView.osce);
        break;
      default:
        setState(() => _activeView = NeuroWorkstationView.diagnostics);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = !kIsWeb && MediaQuery.of(context).size.width < 960;
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): _openQuickJumpPalette,
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): _openQuickJumpPalette,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: const Color(0xFF030508),
          body: SafeArea(
            child: Column(
              children: [
                // 1. SaMD 7-Pillar Legal Banner
                const NeuroBannerBar(),
                if (_loadedFacultyCase != null)
                  Container(
                    width: double.infinity,
                    color: const Color(0xFF0E7490).withValues(alpha: 0.3),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    child: Text(
                      'FACULTY CASE (?case=): ${_loadedFacultyCase!.title} — Rubric: ${_loadedFacultyCase!.osceRubricTarget}',
                      style: const TextStyle(color: Color(0xFF67E8F9), fontSize: 10.5, fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),

            // 2. Workstation App Bar & Navigation
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: const BoxDecoration(
                color: Color(0xFF0A0F1D),
                border: Border(bottom: BorderSide(color: Color(0xFF1E293B))),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_rounded, color: Colors.white70),
                      tooltip: 'Back to Dashboard',
                      onPressed: () {
                        if (Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        } else {
                          Navigator.of(context).pushReplacementNamed('/');
                        }
                      },
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF38BDF8), Color(0xFFA78BFA)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.psychology_rounded, color: Colors.white, size: 18),
                    ),
                    const SizedBox(width: 8),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'NEUROLAB 3D WORKSTATION',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            letterSpacing: 0.8,
                          ),
                        ),
                        Text(
                          'Hospital & Computational Neuroscience Research Station',
                          style: TextStyle(fontSize: 9.5, color: Colors.white54),
                        ),
                      ],
                    ),
                    const SizedBox(width: 6),
                    const NeuroInfoButton(topicId: 'circle_of_willis', size: 15),
                    const SizedBox(width: 16),

                    // Workstation View Segment Controls
                    _buildViewSelectorButton(
                      title: 'Viewports & IONM',
                      icon: Icons.view_in_ar_rounded,
                      view: NeuroWorkstationView.viewports,
                    ),
                    const SizedBox(width: 6),
                    _buildViewSelectorButton(
                      title: 'Whole Nervous System',
                      icon: Icons.hub_outlined,
                      view: NeuroWorkstationView.wholeSystem,
                    ),
                    const SizedBox(width: 6),
                    _buildViewSelectorButton(
                      title: 'Clinical Diagnostics',
                      icon: Icons.health_and_safety_outlined,
                      view: NeuroWorkstationView.diagnostics,
                    ),
                    const SizedBox(width: 6),
                    _buildViewSelectorButton(
                      title: 'Research & FNO',
                      icon: Icons.biotech_outlined,
                      view: NeuroWorkstationView.research,
                    ),
                    const SizedBox(width: 6),
                    _buildViewSelectorButton(
                      title: 'Frontier & DBS',
                      icon: Icons.psychology_outlined,
                      view: NeuroWorkstationView.frontier,
                    ),
                    const SizedBox(width: 6),
                    _buildViewSelectorButton(
                      title: 'OSCE Exam Mode',
                      icon: Icons.timer_outlined,
                      view: NeuroWorkstationView.osce,
                    ),
                    const SizedBox(width: 10),

                    // Quick-Jump Palette Launcher (Cmd+K / Ctrl+K)
                    ElevatedButton.icon(
                      key: const Key('neuro_quick_jump_btn'),
                      icon: const Icon(Icons.search_rounded, size: 13, color: Color(0xFF00E5FF)),
                      label: const Text('Quick Jump (⌘K)', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0F172A),
                        foregroundColor: const Color(0xFF00E5FF),
                        side: const BorderSide(color: Color(0xFF00E5FF), width: 1.0),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      ),
                      onPressed: _openQuickJumpPalette,
                    ),
                    const SizedBox(width: 8),

                    // Molecular Neuropharmacology Dialog Trigger
                    ElevatedButton.icon(
                      icon: const Icon(Icons.medication_rounded, size: 13, color: Color(0xFF38BDF8)),
                      label: const Text('Neuropharmacology', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1E293B),
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFF38BDF8), width: 1.0),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      ),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => const NeuroDrugMechanismDialog(),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Multi-Organ Digital Patient Coupling Control
                    const MultiOrganCouplingPill(),
                    const SizedBox(width: 8),

                    // 7-Pillar Shield Trigger
                    IconButton(
                      tooltip: 'SaMD 7-Pillar Regulatory Shield',
                      icon: const Icon(Icons.shield_rounded, color: Color(0xFFFFB74D), size: 18),
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFF1E293B),
                        padding: const EdgeInsets.all(6),
                      ),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => const NeuroLegalShieldDialog(),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 3. Master Patient Vitals & Hemodynamics Controller Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: NeuroMasterVitalsBar(
                vitals: _vitals,
                onReset: () => _syncVitalsWithScenario(_activeScenario),
              ),
            ),

            // 3b. Closed-Loop Socratic AI Attending Proctor Interceptor
            ClinicalSafetyProctorBanner(
              patientState: MultiOrganPatientState.instance,
              isMobile: isMobile,
            ),

            // 4. Dynamic Workstation Content Body
            Expanded(
              child: _buildActiveWorkstationBody(),
            ),
          ],
        ),
      ),
    ),
    ),
    );
  }

  Widget _buildViewSelectorButton({
    required String title,
    required IconData icon,
    required NeuroWorkstationView view,
  }) {
    final isSelected = _activeView == view;
    return InkWell(
      onTap: () => setState(() => _activeView = view),
      borderRadius: BorderRadius.circular(6),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF00E5FF).withValues(alpha: 0.18) : const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected ? const Color(0xFF00E5FF) : const Color(0xFF1E293B),
            width: isSelected ? 1.4 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: isSelected ? const Color(0xFF00E5FF) : const Color(0xFF94A3B8),
            ),
            const SizedBox(width: 5),
            Text(
              title,
              style: TextStyle(
                color: isSelected ? const Color(0xFFF1F5F9) : const Color(0xFF94A3B8),
                fontSize: 10.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveWorkstationBody() {
    if (_activeView == NeuroWorkstationView.osce) {
      return Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFB45309).withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFFFB74D), width: 1.0),
              ),
              child: Row(
                children: [
                  const Icon(Icons.lock_clock_rounded, color: Color(0xFFFFB74D), size: 14),
                  const SizedBox(width: 6),
                  const Flexible(
                    child: Text(
                      'OSCE BOARD EXAM ACTIVE — CLINICAL PATHOLOGY LABELS MASKED',
                      style: TextStyle(
                        color: Color(0xFFFFB74D),
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    icon: const Icon(Icons.exit_to_app_rounded, size: 13, color: Colors.white70),
                    label: const Text('Exit Exam Mode', style: TextStyle(color: Colors.white70, fontSize: 10)),
                    onPressed: () => setState(() => _activeView = NeuroWorkstationView.viewports),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 7,
              child: NeuroOsceExamPanel(
                onExitExamMode: () => setState(() => _activeView = NeuroWorkstationView.viewports),
                onSyncScenario: _switchScenario,
                onDeployThrombectomy: _deployThrombectomy,
                onDeployCoil: _deployCoils,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              flex: 5,
              child: NeuroIcuOscilloscopeStrip(
                scenario: _activeScenario,
                spinalSyndrome: _selectedSyndrome,
                eegPattern: _activeEegPattern,
                onEegPatternChanged: (p) => setState(() => _activeEegPattern = p),
                isThrombectomized: _isThrombectomized,
                mapMmHg: _vitals.mapMmHg,
                icpMmHg: _vitals.icpMmHg,
              ),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktopSplit = constraints.maxWidth >= 900;
        if (!isDesktopSplit) {
          return _buildNarrowBody();
        }
        return Padding(
          padding: const EdgeInsets.all(8.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 42,
                child: _buildPinnedTelemetryDock(),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 58,
                child: _buildSpecialtyWorkspacePane(),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPinnedTelemetryDock() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: const BoxDecoration(
            color: Color(0xFF0F172A),
            borderRadius: BorderRadius.vertical(top: Radius.circular(10)),
          ),
          child: Row(
            children: [
              Expanded(
                child: _buildTabButton(
                  title: '3D Brain & Spine Viewport',
                  icon: Icons.view_in_ar_rounded,
                  index: 0,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _buildTabButton(
                  title: 'Biplane DSA Angiography',
                  icon: Icons.lens_blur_rounded,
                  index: 1,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _buildTabButton(
                  title: 'CT / MRI / Spine',
                  icon: Icons.medical_information_rounded,
                  index: 2,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          flex: _isOscilloscopeCollapsed ? 9 : 5,
          child: _activeViewportTab == 0
              ? Neuro3DBrainViewport(
                  scenario: _activeScenario,
                  selectedLayer: _selectedLayer,
                  onLayerChanged: (l) => setState(() => _selectedLayer = l),
                  isThrombectomized: _isThrombectomized,
                  isCoiled: _isCoiled,
                  onDeployThrombectomy: _deployThrombectomy,
                  onDeployCoils: _deployCoils,
                  vitals: _vitals,
                )
              : (_activeViewportTab == 1
                  ? NeuroDsaViewport(
                      scenario: _activeScenario,
                      projection: _dsaProjection,
                      onProjectionChanged: (p) => setState(() => _dsaProjection = p),
                      isThrombectomized: _isThrombectomized,
                      isCoiled: _isCoiled,
                      onDeployThrombectomy: _deployThrombectomy,
                      onDeployCoils: _deployCoils,
                      vitals: _vitals,
                    )
                  : NeuroImagingCorrelatorPanel(
                      key: ValueKey('img_${_imagingPresetId ?? "default"}'),
                      initialPresetId: _imagingPresetId,
                    )),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFF1E293B)),
          ),
          child: Row(
            children: [
              const Icon(Icons.monitor_heart_rounded, color: Color(0xFF00E676), size: 13),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'PINNED 500 HZ NEURO-ICU TELEMETRY',
                  style: TextStyle(color: Colors.white70, fontSize: 9.5, fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              InkWell(
                onTap: () => setState(() => _isOscilloscopeCollapsed = !_isOscilloscopeCollapsed),
                child: Text(
                  _isOscilloscopeCollapsed ? 'Expand' : 'Collapse',
                  style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 9.5, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
        if (!_isOscilloscopeCollapsed) ...[
          const SizedBox(height: 4),
          Expanded(
            flex: 4,
            child: NeuroIcuOscilloscopeStrip(
              scenario: _activeScenario,
              spinalSyndrome: _selectedSyndrome,
              eegPattern: _activeEegPattern,
              onEegPatternChanged: (p) => setState(() => _activeEegPattern = p),
              isThrombectomized: _isThrombectomized,
              mapMmHg: _vitals.mapMmHg,
              icpMmHg: _vitals.icpMmHg,
              isPaused: _isOscilloscopeCollapsed,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSpecialtyWorkspacePane() {
    switch (_activeView) {
      case NeuroWorkstationView.wholeSystem:
        return NeuroWholeSystemPanel(vitals: _vitals);
      case NeuroWorkstationView.diagnostics:
        return NeuroDiagnosticWorkstationPanel(vitals: _vitals);
      case NeuroWorkstationView.research:
        return NeuroResearchWorkstationPanel(vitals: _vitals);
      case NeuroWorkstationView.frontier:
        return NeuroFrontierNeurosurgeryPanel(vitals: _vitals);
      case NeuroWorkstationView.viewports:
      case NeuroWorkstationView.osce:
        return Column(
          children: [
            _buildScenarioBar(),
            _buildCrossOrganCouplingBar(),
            Expanded(
              child: SpinalCordLocalizerPanel(
                selectedSyndrome: _selectedSyndrome,
                onSyndromeChanged: (s) => setState(() => _selectedSyndrome = s),
                selectedLevel: _selectedSpineLevel,
                onLevelChanged: (lvl) => setState(() => _selectedSpineLevel = lvl),
              ),
            ),
          ],
        );
    }
  }

  Widget _buildNarrowBody() {
    if (_activeView != NeuroWorkstationView.viewports) {
      return Padding(
        padding: const EdgeInsets.all(8.0),
        child: _buildSpecialtyWorkspacePane(),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: Column(
        children: [
          _buildScenarioBar(),
          Expanded(child: _buildPinnedTelemetryDock()),
        ],
      ),
    );
  }

  Widget _buildScenarioBar() {
    return Container(
      color: const Color(0xFF070B13),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: kNeuroScenarios.map((scenario) {
            final isSel = scenario.id == _activeScenario.id;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                avatar: Icon(
                  isSel ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  size: 13,
                  color: isSel ? Colors.black : Colors.white60,
                ),
                label: Text(scenario.badge, style: const TextStyle(fontSize: 10.5)),
                selected: isSel,
                selectedColor: scenario.badgeColor.withValues(alpha: 0.9),
                backgroundColor: const Color(0xFF1E293B),
                labelStyle: TextStyle(
                  color: isSel ? Colors.black : Colors.white70,
                  fontWeight: FontWeight.bold,
                ),
                onSelected: (val) {
                  if (val) _switchScenario(scenario);
                },
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildCrossOrganCouplingBar() {
    final bus = MultiOrganPatientState.instance;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1120),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            const Text('CROSS-ORGAN BUS:', style: TextStyle(color: Color(0xFF38BDF8), fontSize: 9.5, fontWeight: FontWeight.bold)),
            const SizedBox(width: 8),
            ActionChip(
              label: Text(
                bus.isAutonomicDysreflexiaActive ? 'T6+ AD: ACTIVE (SBP>200)' : 'T6+ Autonomic Dysreflexia',
                style: const TextStyle(fontSize: 9.5),
              ),
              backgroundColor: bus.isAutonomicDysreflexiaActive ? const Color(0xFF7F1D1D) : const Color(0xFF1E293B),
              labelStyle: const TextStyle(color: Colors.white),
              onPressed: () => setState(() => bus.triggerAutonomicDysreflexia(!bus.isAutonomicDysreflexiaActive)),
            ),
            const SizedBox(width: 6),
            ActionChip(
              label: Text(
                bus.isPhrenicHypoventilationActive ? 'C3–C5 Phrenic: PaCO2 ${bus.pulmoVitals.paco2MmHg.round()}' : 'C3–C5 Phrenic SCI',
                style: const TextStyle(fontSize: 9.5),
              ),
              backgroundColor: bus.isPhrenicHypoventilationActive ? const Color(0xFF1E3A8A) : const Color(0xFF1E293B),
              labelStyle: const TextStyle(color: Colors.white),
              onPressed: () => setState(() => bus.triggerPhrenicHypoventilation(!bus.isPhrenicHypoventilationActive)),
            ),
            const SizedBox(width: 6),
            ActionChip(
              label: Text(
                'Na+ ${bus.serumSodiumMeqL.round()} (${bus.neuroSodiumSyndrome.name.toUpperCase()})',
                style: const TextStyle(fontSize: 9.5),
              ),
              backgroundColor: const Color(0xFF1E293B),
              labelStyle: const TextStyle(color: Colors.white),
              onPressed: () => setState(() {
                final next = bus.neuroSodiumSyndrome == NeuroSodiumSyndrome.none
                    ? NeuroSodiumSyndrome.siadh
                    : (bus.neuroSodiumSyndrome == NeuroSodiumSyndrome.siadh
                        ? NeuroSodiumSyndrome.csw
                        : NeuroSodiumSyndrome.none);
                bus.applySodiumSyndrome(next);
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabButton({
    required String title,
    required IconData icon,
    required int index,
  }) {
    final isSel = _activeViewportTab == index;
    return InkWell(
      onTap: () => setState(() => _activeViewportTab = index),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSel ? const Color(0xFF1E293B) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 13, color: isSel ? const Color(0xFF38BDF8) : Colors.white60),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                  color: isSel ? Colors.white : Colors.white60,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
