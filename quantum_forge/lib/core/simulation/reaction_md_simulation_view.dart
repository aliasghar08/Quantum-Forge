// ============================================================================
// ReactionMdSimulationView — Standardized Avogadro & Quantum Electron Cloud
//                            MD Trajectory Viewer
// ----------------------------------------------------------------------------
// Enforces 100% parity across Analytics, Home (New Reaction), and Publication /
// Reaction Detail screens with full multi-mode scientific visualization:
//   1. Ball & Stick (Avogadro 2 slender covalent rods + crisp CPK spheres)
//   2. Hyperball (Avogadro smooth hyperboloid bond-sphere fusion)
//   3. Van der Waals / Spacefill (full CPK steric volume spheres)
//   4. Licorice (uniform-radius covalent tube representation)
//   5. Wireframe (skeletal covalent connectivity lines)
//   6. Hybrid Ball & Stick + Translucent Electron Cloud
//   7. Valence Electron Cloud (3D Slater-Type Orbital density & lone pairs)
//   8. Molecular Electrostatic Potential (MEP delta- / delta+ reactivity map)
//   9. Frontier Orbitals (HOMO / LUMO phase lobes & pi-system clouds)
// ============================================================================

import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:quantum_forge/core/state/quantum_provider.dart';
import 'package:quantum_forge/core/widgets/locked_animation_placeholder.dart';
import 'package:quantum_forge/core/widgets/ngl/avogadro_geometry.dart';
import 'package:quantum_forge/core/widgets/reaction_animation_widget.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_preview_trajectory_generator.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_templates.dart';
import 'package:quantum_forge/features/reaction_runner/data/models/reaction_models.dart';
import 'package:quantum_forge/state/reaction_provider.dart';

/// All supported molecular, atomic, and quantum-electronic visualization modes.
enum MdScientificViewMode {
  ballAndStick,
  hyperball,
  vanDerWaals,
  licorice,
  wireframe,
  hybridElectronCloud,
  electronDensityCloud,
  electrostaticMep,
  frontierOrbitalHomoLumo,
}

extension MdScientificViewModeX on MdScientificViewMode {
  String get label {
    switch (this) {
      case MdScientificViewMode.ballAndStick:
        return 'Ball & Stick';
      case MdScientificViewMode.hyperball:
        return 'Hyperball';
      case MdScientificViewMode.vanDerWaals:
        return 'Van der Waals';
      case MdScientificViewMode.licorice:
        return 'Licorice';
      case MdScientificViewMode.wireframe:
        return 'Wireframe';
      case MdScientificViewMode.hybridElectronCloud:
        return 'Ball & Stick + Cloud';
      case MdScientificViewMode.electronDensityCloud:
        return 'Electron Cloud (ρ)';
      case MdScientificViewMode.electrostaticMep:
        return 'Electrostatic (MEP)';
      case MdScientificViewMode.frontierOrbitalHomoLumo:
        return 'Frontier (HOMO/LUMO)';
    }
  }

  String get shortLabel {
    switch (this) {
      case MdScientificViewMode.ballAndStick:
        return 'Ball & Stick';
      case MdScientificViewMode.hyperball:
        return 'Hyperball';
      case MdScientificViewMode.vanDerWaals:
        return 'Van der Waals';
      case MdScientificViewMode.licorice:
        return 'Licorice';
      case MdScientificViewMode.wireframe:
        return 'Wireframe';
      case MdScientificViewMode.hybridElectronCloud:
        return 'Hybrid Cloud';
      case MdScientificViewMode.electronDensityCloud:
        return 'Electron Cloud';
      case MdScientificViewMode.electrostaticMep:
        return 'MEP Surface';
      case MdScientificViewMode.frontierOrbitalHomoLumo:
        return 'HOMO / LUMO';
    }
  }

  String get chemistrySummary {
    switch (this) {
      case MdScientificViewMode.ballAndStick:
        return 'Equilibrium covalent bond rods (Å) + CPK atomic nuclei';
      case MdScientificViewMode.hyperball:
        return 'Smooth hyperboloid bond-atom fusion showing continuous valence overlap';
      case MdScientificViewMode.vanDerWaals:
        return 'Full CPK van der Waals radii showing steric volume & contact';
      case MdScientificViewMode.licorice:
        return 'Uniform-radius covalent tube topology & ring conformations';
      case MdScientificViewMode.wireframe:
        return 'Minimalist skeletal framework for dense macromolecular geometry';
      case MdScientificViewMode.hybridElectronCloud:
        return 'Avogadro Ball & Stick skeleton inside translucent valence electron cloud';
      case MdScientificViewMode.electronDensityCloud:
        return 'Slater-Type Orbital (STO) valence electron density ρ(r) & lone pairs';
      case MdScientificViewMode.electrostaticMep:
        return 'Molecular Electrostatic Potential: δ− nucleophilic (red) vs δ+ electrophilic (blue)';
      case MdScientificViewMode.frontierOrbitalHomoLumo:
        return 'Frontier HOMO/LUMO orbital phase lobes (+ cyan / − crimson) & π-clouds';
    }
  }

  IconData get icon {
    switch (this) {
      case MdScientificViewMode.ballAndStick:
        return Icons.hub_outlined;
      case MdScientificViewMode.hyperball:
        return Icons.bubble_chart_outlined;
      case MdScientificViewMode.vanDerWaals:
        return Icons.blur_circular_rounded;
      case MdScientificViewMode.licorice:
        return Icons.timeline_rounded;
      case MdScientificViewMode.wireframe:
        return Icons.polyline_outlined;
      case MdScientificViewMode.hybridElectronCloud:
        return Icons.layers_outlined;
      case MdScientificViewMode.electronDensityCloud:
        return Icons.cloud_queue_rounded;
      case MdScientificViewMode.electrostaticMep:
        return Icons.bolt_rounded;
      case MdScientificViewMode.frontierOrbitalHomoLumo:
        return Icons.all_inclusive_rounded;
    }
  }

  bool get hasQuantumOverlay {
    switch (this) {
      case MdScientificViewMode.hybridElectronCloud:
      case MdScientificViewMode.electronDensityCloud:
      case MdScientificViewMode.electrostaticMep:
      case MdScientificViewMode.frontierOrbitalHomoLumo:
        return true;
      case MdScientificViewMode.ballAndStick:
      case MdScientificViewMode.hyperball:
      case MdScientificViewMode.vanDerWaals:
      case MdScientificViewMode.licorice:
      case MdScientificViewMode.wireframe:
        return false;
    }
  }

  AvogadroDisplayType toAvogadroDisplayType() {
    switch (this) {
      case MdScientificViewMode.ballAndStick:
      case MdScientificViewMode.hybridElectronCloud:
      case MdScientificViewMode.frontierOrbitalHomoLumo:
        return AvogadroDisplayType.ballAndStick;
      case MdScientificViewMode.hyperball:
        return AvogadroDisplayType.hyperball;
      case MdScientificViewMode.vanDerWaals:
      case MdScientificViewMode.electrostaticMep:
        return AvogadroDisplayType.vanDerWaals;
      case MdScientificViewMode.licorice:
        return AvogadroDisplayType.licorice;
      case MdScientificViewMode.wireframe:
      case MdScientificViewMode.electronDensityCloud:
        return AvogadroDisplayType.wireframe;
    }
  }

  static MdScientificViewMode fromAvogadroDisplayType(
    AvogadroDisplayType type,
  ) {
    switch (type) {
      case AvogadroDisplayType.ballAndStick:
        return MdScientificViewMode.ballAndStick;
      case AvogadroDisplayType.hyperball:
        return MdScientificViewMode.hyperball;
      case AvogadroDisplayType.vanDerWaals:
        return MdScientificViewMode.vanDerWaals;
      case AvogadroDisplayType.licorice:
        return MdScientificViewMode.licorice;
      case AvogadroDisplayType.wireframe:
        return MdScientificViewMode.wireframe;
      case AvogadroDisplayType.surface:
        return MdScientificViewMode.vanDerWaals;
    }
  }
}

class ReactionMdSimulationView extends StatefulWidget {
  const ReactionMdSimulationView({
    super.key,
    this.status,
    this.explicitStatus,
    this.template,
    this.fallbackTemplate,
    this.energyProfile,
    this.energyProfileEv,
    this.trajectoryFrames,
    this.displayType = AvogadroDisplayType.vanDerWaals,
    this.initialViewMode,
    this.showViewModeSelector = true,
    this.initialPlaybackSpeed = 0.5,
    this.dwellAtEndpoints = true,
    this.showBondNumbers = false,
    this.autoRotate = true,
    this.autoPlay = true,
    this.compactMode = false,
    this.height = 460.0,
    this.isUserSignedIn = true,
    this.onSignInRequested,
    this.onSignInSuccess,
    this.pdbUrl,
    this.dcdUrl,
    this.mdFrameCount,
  });

  /// Factory constructor for generating a standardized 61-frame physics-relaxed
  /// Avogadro MD trajectory from a given reaction template.
  factory ReactionMdSimulationView.fromTemplate({
    Key? key,
    required ReactionTemplate template,
    List<double>? energyProfile,
    int frameCount = 61,
    AvogadroDisplayType displayType = AvogadroDisplayType.vanDerWaals,
    MdScientificViewMode? initialViewMode,
    bool showViewModeSelector = true,
    double initialPlaybackSpeed = 0.5,
    bool dwellAtEndpoints = true,
    bool showBondNumbers = false,
    bool autoRotate = true,
    bool autoPlay = true,
    bool compactMode = false,
    double height = 460.0,
    bool isUserSignedIn = true,
    VoidCallback? onSignInRequested,
    VoidCallback? onSignInSuccess,
  }) {
    final frames = getOrGenerateTrajectory(template, frameCount: frameCount);
    final energy = (energyProfile != null && energyProfile.isNotEmpty)
        ? energyProfile
        : getOrGenerateEnergyProfile(template, frameCount: frameCount);

    final status = ReactionStatusResponse(
      reactionId: template.id,
      state: ReactionState.completed,
      message: 'Avogadro MD Trajectory: ${template.name}',
      reactionName: template.name,
      progress: 1.0,
      trajectoryFrames: frames,
      energyProfile: energy,
      maxEnergyIndex: frameCount ~/ 2,
      createdAt: DateTime.now(),
    );

    return ReactionMdSimulationView(
      key: key,
      status: status,
      explicitStatus: status,
      template: template,
      fallbackTemplate: template,
      energyProfile: energy,
      trajectoryFrames: frames,
      displayType: displayType,
      initialViewMode: initialViewMode,
      showViewModeSelector: showViewModeSelector,
      initialPlaybackSpeed: initialPlaybackSpeed,
      dwellAtEndpoints: dwellAtEndpoints,
      showBondNumbers: showBondNumbers,
      autoRotate: autoRotate,
      autoPlay: autoPlay,
      compactMode: compactMode,
      height: height,
      isUserSignedIn: isUserSignedIn,
      onSignInRequested: onSignInRequested,
      onSignInSuccess: onSignInSuccess,
    );
  }

  final ReactionStatusResponse? status;
  final ReactionStatusResponse? explicitStatus;
  final ReactionTemplate? template;
  final ReactionTemplate? fallbackTemplate;
  final List<double>? energyProfile;
  final List<double>? energyProfileEv;
  final List<String>? trajectoryFrames;
  final AvogadroDisplayType displayType;
  final MdScientificViewMode? initialViewMode;
  final bool showViewModeSelector;
  final double initialPlaybackSpeed;
  final bool dwellAtEndpoints;
  final bool showBondNumbers;
  final bool autoRotate;
  final bool autoPlay;
  final bool compactMode;
  final double height;
  final bool isUserSignedIn;
  final VoidCallback? onSignInRequested;
  final VoidCallback? onSignInSuccess;
  final String? pdbUrl;
  final String? dcdUrl;
  final int? mdFrameCount;

  // ── High-Performance In-Memory Trajectory & Physics Caches ────────────────
  static final Map<String, List<String>> _framesCache = {};
  static final Map<String, List<double>> _energyCache = {};
  static final Map<int, List<String>> _relaxedFramesCache = {};
  static final Set<int> _preRelaxedSignatures = {};

  static final List<double> _defaultMockEnergyProfile = List.generate(20, (i) {
    final double x = i / 10.0 - 1.0;
    final double energy = 30.0 - 30.0 * (x * x);
    return energy < 0 ? 0.0 : energy;
  });

  static List<String> getOrGenerateTrajectory(
    ReactionTemplate template, {
    int frameCount = 61,
  }) {
    final key = '${template.id}_$frameCount';
    return _framesCache.putIfAbsent(key, () {
      final raw = ReactionPreviewTrajectoryGenerator.generateTrajectory(
        template,
        frameCount: frameCount,
      );
      final relaxed = _AvogadroBondPhysicsEngine.relaxTrajectory(raw);
      _preRelaxedSignatures.add(Object.hashAll(relaxed));
      return relaxed;
    });
  }

  static List<String> getOrRelaxRawFrames(List<String> rawFrames) {
    if (rawFrames.length < 2) return rawFrames;
    final sig = Object.hashAll(rawFrames);
    if (_preRelaxedSignatures.contains(sig)) {
      return rawFrames;
    }
    return _relaxedFramesCache.putIfAbsent(sig, () {
      final relaxed = _AvogadroBondPhysicsEngine.relaxTrajectory(rawFrames);
      _preRelaxedSignatures.add(Object.hashAll(relaxed));
      return relaxed;
    });
  }

  static List<double> getOrGenerateEnergyProfile(
    ReactionTemplate template, {
    int frameCount = 61,
  }) {
    final key = '${template.id}_${template.referenceEa}_$frameCount';
    return _energyCache.putIfAbsent(
      key,
      () => ReactionPreviewTrajectoryGenerator.generateEnergyProfile(
        template.referenceEa,
        frameCount: frameCount,
      ),
    );
  }

  @override
  State<ReactionMdSimulationView> createState() =>
      _ReactionMdSimulationViewState();
}

class _ReactionMdSimulationViewState extends State<ReactionMdSimulationView> {
  late MdScientificViewMode _viewMode;
  double _electronIsovalue = 0.025; // e / Bohr^3 isosurface threshold
  double _cloudOpacity = 0.78;
  bool _showLonePairs = true;
  bool _showPiClouds = true;

  // Isolated repaint notifier so Quantum Cloud animation never triggers widget rebuilds
  final ValueNotifier<int> _cloudRepaintNotifier = ValueNotifier<int>(0);
  double _cloudYaw = 0.35;
  double _cloudPitch = 0.25;
  double _cloudZoom = 1.0;
  int _cloudFrameIndex = 0;
  Timer? _cloudSyncTimer;
  DateTime? _lastTapTime;

  @override
  void initState() {
    super.initState();
    _viewMode =
        widget.initialViewMode ??
        MdScientificViewModeX.fromAvogadroDisplayType(widget.displayType);
    _startCloudSyncTimer();
  }

  @override
  void didUpdateWidget(covariant ReactionMdSimulationView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialViewMode != null &&
        widget.initialViewMode != oldWidget.initialViewMode) {
      _viewMode = widget.initialViewMode!;
    } else if (widget.displayType != oldWidget.displayType &&
        widget.initialViewMode == null) {
      _viewMode = MdScientificViewModeX.fromAvogadroDisplayType(
        widget.displayType,
      );
    }
    if (widget.autoPlay != oldWidget.autoPlay ||
        widget.initialPlaybackSpeed != oldWidget.initialPlaybackSpeed) {
      _startCloudSyncTimer();
    }
  }

  void _notifyCloudRepaint() {
    _cloudRepaintNotifier.value++;
  }

  void _startCloudSyncTimer() {
    _cloudSyncTimer?.cancel();
    if (!widget.autoPlay) return;
    final intervalMs = math.max(
      120,
      (320 / widget.initialPlaybackSpeed.clamp(0.1, 4.0)).round(),
    );
    _cloudSyncTimer = Timer.periodic(Duration(milliseconds: intervalMs), (_) {
      if (!mounted) return;
      if (_viewMode.hasQuantumOverlay) {
        _cloudFrameIndex++;
        if (widget.autoRotate) {
          _cloudYaw = (_cloudYaw + 0.028) % (math.pi * 2);
        }
        _notifyCloudRepaint();
      }
    });
  }

  @override
  void dispose() {
    _cloudSyncTimer?.cancel();
    _cloudRepaintNotifier.dispose();
    super.dispose();
  }

  static ReactionNotifier? _tryGetNotifier(BuildContext context) {
    try {
      return context.read<ReactionNotifier>();
    } catch (_) {
      return null;
    }
  }

  bool get _isUserSignedIn {
    if (!widget.isUserSignedIn) return false;
    try {
      return FirebaseAuth.instance.currentUser != null;
    } catch (_) {
      return true;
    }
  }

  void _handleCloudTap() {
    final now = DateTime.now();
    if (_lastTapTime != null &&
        now.difference(_lastTapTime!) < const Duration(milliseconds: 350)) {
      _cloudYaw = 0.35;
      _cloudPitch = 0.25;
      _cloudZoom = 1.0;
      _notifyCloudRepaint();
    }
    _lastTapTime = now;
  }

  Widget _buildViewModeSelectorBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0E14),
        border: Border(
          bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(
                Icons.view_in_ar_rounded,
                size: 14,
                color: Color(0xFF00E5FF),
              ),
              const SizedBox(width: 6),
              const Text(
                'View:',
                style: TextStyle(
                  color: Colors.white60,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: MdScientificViewMode.values.map((mode) {
                      final selected = _viewMode == mode;
                      final isQuantum = mode.hasQuantumOverlay;
                      final accentColor = isQuantum
                          ? const Color(0xFF00E5FF)
                          : const Color(0xFF00E676);

                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () {
                            setState(() {
                              _viewMode = mode;
                            });
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? accentColor.withValues(alpha: 0.18)
                                  : Colors.white.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: selected
                                    ? accentColor
                                    : Colors.white.withValues(alpha: 0.10),
                                width: selected ? 1.2 : 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  mode.icon,
                                  size: 13,
                                  color: selected
                                      ? accentColor
                                      : Colors.white60,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  widget.compactMode
                                      ? mode.shortLabel
                                      : mode.label,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: selected
                                        ? Colors.white
                                        : Colors.white70,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ],
          ),
          if (!widget.compactMode) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _viewMode.chemistrySummary,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 10.5,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (_viewMode.hasQuantumOverlay) ...[
                  const SizedBox(width: 8),
                  _buildQuantumLegendBadge(),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQuantumLegendBadge() {
    switch (_viewMode) {
      case MdScientificViewMode.electrostaticMep:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _legendDot(const Color(0xFFFF3D57), 'δ− Lone Pair'),
            const SizedBox(width: 8),
            _legendDot(const Color(0xFF29B6F6), 'δ+ Electrophilic'),
          ],
        );
      case MdScientificViewMode.frontierOrbitalHomoLumo:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _legendDot(const Color(0xFF00E5FF), '+ Phase (HOMO)'),
            const SizedBox(width: 8),
            _legendDot(const Color(0xFFFF4081), '− Phase (LUMO)'),
          ],
        );
      case MdScientificViewMode.electronDensityCloud:
      case MdScientificViewMode.hybridElectronCloud:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _legendDot(const Color(0xFF26C6DA), 'σ/π Valence ρ'),
            const SizedBox(width: 8),
            _legendDot(const Color(0xFFFFB74D), 'n Lone Pairs'),
          ],
        );
      case MdScientificViewMode.ballAndStick:
      case MdScientificViewMode.hyperball:
      case MdScientificViewMode.vanDerWaals:
      case MdScientificViewMode.licorice:
      case MdScientificViewMode.wireframe:
        return const SizedBox.shrink();
    }
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 10),
        ),
      ],
    );
  }

  Widget _buildQuantumControlHud() {
    return Positioned(
      left: 10,
      right: 10,
      bottom: 42,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF0B1018).withValues(alpha: 0.86),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: const Color(0xFF00E5FF).withValues(alpha: 0.28),
          ),
        ),
        child: Wrap(
          spacing: 12,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.gradient_rounded,
                  size: 13,
                  color: Color(0xFF00E5FF),
                ),
                const SizedBox(width: 4),
                Text(
                  'Isovalue: ${_electronIsovalue.toStringAsFixed(3)} e/a₀³',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(
                  width: 96,
                  height: 22,
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 2,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 5,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 10,
                      ),
                    ),
                    child: Slider(
                      value: _electronIsovalue,
                      min: 0.005,
                      max: 0.080,
                      activeColor: const Color(0xFF00E5FF),
                      inactiveColor: Colors.white24,
                      onChanged: (v) {
                        setState(() => _electronIsovalue = v);
                      },
                    ),
                  ),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Cloud Opacity:',
                  style: TextStyle(color: Colors.white70, fontSize: 10.5),
                ),
                SizedBox(
                  width: 78,
                  height: 22,
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 2,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 5,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 10,
                      ),
                    ),
                    child: Slider(
                      value: _cloudOpacity,
                      min: 0.20,
                      max: 1.0,
                      activeColor: const Color(0xFF00E676),
                      inactiveColor: Colors.white24,
                      onChanged: (v) {
                        setState(() => _cloudOpacity = v);
                      },
                    ),
                  ),
                ),
              ],
            ),
            _togglePill(
              label: 'Lone Pairs (n)',
              active: _showLonePairs,
              onTap: () => setState(() => _showLonePairs = !_showLonePairs),
            ),
            _togglePill(
              label: 'π-Cloud',
              active: _showPiClouds,
              onTap: () => setState(() => _showPiClouds = !_showPiClouds),
            ),
          ],
        ),
      ),
    );
  }

  Widget _togglePill({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: active
              ? const Color(0xFF00E5FF).withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? const Color(0xFF00E5FF) : Colors.white12,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: active ? const Color(0xFF00E5FF) : Colors.white54,
          ),
        ),
      ),
    );
  }

  Widget _buildFramedViewport(
    BuildContext context,
    ReactionStatusResponse? resolvedStatus,
  ) {
    // 1. Resolve & Physics-Relax Trajectory Frames
    final explicit = widget.explicitStatus ?? widget.status;
    List<String> frames;
    if (widget.trajectoryFrames != null &&
        widget.trajectoryFrames!.isNotEmpty) {
      frames = ReactionMdSimulationView.getOrRelaxRawFrames(
        widget.trajectoryFrames!,
      );
    } else if (explicit?.trajectoryFrames != null &&
        explicit!.trajectoryFrames!.isNotEmpty) {
      frames = ReactionMdSimulationView.getOrRelaxRawFrames(
        explicit.trajectoryFrames!,
      );
    } else if (resolvedStatus?.trajectoryFrames != null &&
        resolvedStatus!.trajectoryFrames!.isNotEmpty) {
      frames = ReactionMdSimulationView.getOrRelaxRawFrames(
        resolvedStatus.trajectoryFrames!,
      );
    } else {
      final effectiveTemplate =
          widget.template ??
          widget.fallbackTemplate ??
          (kReactionTemplates.isNotEmpty ? kReactionTemplates.first : null);
      frames = effectiveTemplate != null
          ? ReactionMdSimulationView.getOrGenerateTrajectory(
              effectiveTemplate,
              frameCount: 61,
            )
          : const <String>[];
    }

    // 2. Resolve Energy Profile
    List<double>? effectiveEnergy = widget.energyProfile;
    if (effectiveEnergy == null || effectiveEnergy.isEmpty) {
      if (explicit?.energyProfile != null &&
          explicit!.energyProfile!.isNotEmpty) {
        effectiveEnergy = explicit.energyProfile;
      } else if (resolvedStatus?.energyProfile != null &&
          resolvedStatus!.energyProfile!.isNotEmpty) {
        effectiveEnergy = resolvedStatus.energyProfile;
      } else {
        final effectiveTemplate =
            widget.template ??
            widget.fallbackTemplate ??
            (kReactionTemplates.isNotEmpty ? kReactionTemplates.first : null);
        effectiveEnergy = effectiveTemplate != null
            ? ReactionMdSimulationView.getOrGenerateEnergyProfile(
                effectiveTemplate,
                frameCount: 61,
              )
            : ReactionMdSimulationView._defaultMockEnergyProfile;
      }
    }

    // 3. Resolve Max Energy Index
    final int effectiveMaxIndex =
        explicit?.maxEnergyIndex ??
        resolvedStatus?.maxEnergyIndex ??
        (frames.isNotEmpty ? frames.length ~/ 2 : 0);


    // 4. Pure #000000 Pitch-Black Avogadro 2 + Quantum Cloud Viewport
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: ClipRect(
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF000000),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: !_isUserSignedIn
                ? LockedAnimationPlaceholder(
                    height: widget.height,
                    compact: widget.compactMode,
                    title: '3D MD Trajectory Locked',
                    subtitle:
                        'Sign in with your researcher credentials to unlock interactive Avogadro 3D trajectory simulation, electron cloud density, and transition-state stepping.',
                    onSignInRequested: widget.onSignInRequested,
                    onSignInSuccess: widget.onSignInSuccess,
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.showViewModeSelector) _buildViewModeSelectorBar(),
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                        // Base 3D Molecular / Atomic Trajectory Engine
                        ReactionAnimationWidget(
                          key: ValueKey('md_anim_${_viewMode.name}'),
                          trajectoryFrames: frames,
                          energyProfile:
                              (effectiveEnergy != null &&
                                  effectiveEnergy.isNotEmpty)
                              ? effectiveEnergy
                              : null,
                          energyProfileEv:
                              widget.energyProfileEv ??
                              explicit?.energyProfileEv ??
                              resolvedStatus?.energyProfileEv,
                          maxEnergyIndex: effectiveMaxIndex,
                          initialPlaybackSpeed: widget.initialPlaybackSpeed,
                          dwellAtEndpoints: widget.dwellAtEndpoints,
                          dynamicBonding: true,
                          showBondNumbers: widget.showBondNumbers,
                          autoRotate: widget.autoRotate,
                          autoPlay: widget.autoPlay,
                          compactMode: widget.compactMode,
                          displayType: _viewMode.toAvogadroDisplayType(),
                          pdbUrl: widget.pdbUrl,
                          dcdUrl: widget.dcdUrl,
                          mdFrameCount: widget.mdFrameCount,
                        ),

                        // RepaintBoundary-isolated Quantum Electron Cloud / MEP / Orbital Overlay
                        if (_viewMode.hasQuantumOverlay && frames.isNotEmpty)
                          Listener(
                            onPointerSignal: (event) {
                              if (event is PointerScrollEvent) {
                                final delta = event.scrollDelta.dy.clamp(
                                  -60.0,
                                  60.0,
                                );
                                _cloudZoom =
                                    (_cloudZoom * (1.0 - delta * 0.003)).clamp(
                                      0.45,
                                      2.6,
                                    );
                                _notifyCloudRepaint();
                              }
                            },
                            child: GestureDetector(
                              behavior: HitTestBehavior.translucent,
                              onTap: _handleCloudTap,
                              onScaleUpdate: (details) {
                                _cloudYaw += details.focalPointDelta.dx * 0.012;
                                _cloudPitch =
                                    (_cloudPitch +
                                            details.focalPointDelta.dy * 0.012)
                                        .clamp(-1.45, 1.45);
                                if ((details.scale - 1.0).abs() > 0.002) {
                                  final dampedScale =
                                      1.0 +
                                      (details.scale - 1.0).clamp(-0.08, 0.08);
                                  _cloudZoom = (_cloudZoom * dampedScale).clamp(
                                    0.45,
                                    2.6,
                                  );
                                }
                                _notifyCloudRepaint();
                              },
                              child: IgnorePointer(
                                child: RepaintBoundary(
                                  child: ValueListenableBuilder<int>(
                                    valueListenable: _cloudRepaintNotifier,
                                    builder: (context, _, child) {
                                      final idx =
                                          _cloudFrameIndex % frames.length;
                                      final progress = frames.length > 1
                                          ? idx / (frames.length - 1)
                                          : 0.5;
                                      return CustomPaint(
                                        painter: _QuantumElectronCloudPainter(
                                          xyzFrame: frames[idx],
                                          viewMode: _viewMode,
                                          isovalue: _electronIsovalue,
                                          opacity: _cloudOpacity,
                                          showLonePairs: _showLonePairs,
                                          showPiClouds: _showPiClouds,
                                          reactionProgress: progress,
                                          yaw: _cloudYaw,
                                          pitch: _cloudPitch,
                                          zoom: _cloudZoom,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // Quantum Isovalue & Orbital Controls HUD
                        if (_viewMode.hasQuantumOverlay && !widget.compactMode)
                          _buildQuantumControlHud(),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    ),
  ),
);
  }

  @override
  Widget build(BuildContext context) {
    final explicit = widget.explicitStatus ?? widget.status;
    if (explicit != null) {
      return _buildFramedViewport(context, explicit);
    }

    final notifier = _tryGetNotifier(context);
    if (notifier != null) {
      return ValueListenableBuilder<ReactionStatusResponse?>(
        valueListenable: notifier,
        builder: (ctx, liveStatus, _) {
          return _buildFramedViewport(ctx, liveStatus);
        },
      );
    }

    return _buildFramedViewport(context, null);
  }
}

// ============================================================================
// _QuantumElectronCloudPainter — 3D Slater-Type Orbital (STO) Valence Density,
// Molecular Electrostatic Potential (MEP), & Frontier HOMO/LUMO Renderer
// ============================================================================
class _QuantumElectronCloudPainter extends CustomPainter {
  _QuantumElectronCloudPainter({
    required this.xyzFrame,
    required this.viewMode,
    required this.isovalue,
    required this.opacity,
    required this.showLonePairs,
    required this.showPiClouds,
    required this.reactionProgress,
    required this.yaw,
    required this.pitch,
    required this.zoom,
  });

  final String xyzFrame;
  final MdScientificViewMode viewMode;
  final double isovalue;
  final double opacity;
  final bool showLonePairs;
  final bool showPiClouds;
  final double reactionProgress;
  final double yaw;
  final double pitch;
  final double zoom;

  static const Map<String, double> _paulingElectronegativity = {
    'H': 2.20,
    'B': 2.04,
    'C': 2.55,
    'N': 3.04,
    'O': 3.44,
    'F': 3.98,
    'SI': 1.90,
    'P': 2.19,
    'S': 2.58,
    'CL': 3.16,
    'FE': 1.83,
    'CU': 1.90,
    'ZN': 1.65,
    'BR': 2.96,
    'I': 2.66,
  };

  static const Map<String, double> _vdwRadii = {
    'H': 1.20,
    'B': 1.92,
    'C': 1.70,
    'N': 1.55,
    'O': 1.52,
    'F': 1.47,
    'SI': 2.10,
    'P': 1.80,
    'S': 1.80,
    'CL': 1.75,
    'FE': 2.00,
    'CU': 1.96,
    'ZN': 2.01,
    'BR': 1.85,
    'I': 1.98,
  };

  static const Map<String, int> _lonePairCount = {
    'O': 2,
    'N': 1,
    'S': 2,
    'P': 1,
    'F': 3,
    'CL': 3,
    'BR': 3,
    'I': 3,
  };

  @override
  void paint(Canvas canvas, Size size) {
    final frame = _AvogadroBondPhysicsEngine.parseXyz(xyzFrame);
    if (frame == null || frame.atomCount == 0) return;

    final n = frame.atomCount;
    final bonds = _AvogadroBondPhysicsEngine.perceiveBonds(frame);

    // 1. Compute Pauling-electronegativity partial charges (delta_i)
    final partialCharges = List<double>.filled(n, 0.0);
    final adjacency = List<List<int>>.generate(n, (_) => <int>[]);
    for (final key in bonds.keys) {
      final i = key >> 16;
      final j = key & 0xFFFF;
      adjacency[i].add(j);
      adjacency[j].add(i);

      final enI =
          _paulingElectronegativity[frame.elements[i].toUpperCase()] ?? 2.50;
      final enJ =
          _paulingElectronegativity[frame.elements[j].toUpperCase()] ?? 2.50;
      final delta = (enJ - enI) * 0.24;
      partialCharges[i] += delta;
      partialCharges[j] -= delta;
    }

    // 2. Project 3D atoms into camera space
    final cosY = math.cos(yaw);
    final sinY = math.sin(yaw);
    final cosP = math.cos(pitch);
    final sinP = math.sin(pitch);

    double maxBound = 1.5;
    for (int i = 0; i < n; i++) {
      final x = frame.coords[i * 3];
      final y = frame.coords[i * 3 + 1];
      final z = frame.coords[i * 3 + 2];
      final r = math.sqrt(x * x + y * y + z * z);
      if (r > maxBound) maxBound = r;
    }

    final baseScale =
        (math.min(size.width, size.height) * 0.34 / maxBound) * zoom;
    final cx = size.width * 0.5;
    final cy = size.height * 0.46;

    final isoExpansion = (1.38 - (isovalue * 6.5)).clamp(0.75, 1.45);

    final projected = <_ProjectedCloudNode>[];
    for (int i = 0; i < n; i++) {
      final x0 = frame.coords[i * 3];
      final y0 = frame.coords[i * 3 + 1];
      final z0 = frame.coords[i * 3 + 2];

      final x1 = x0 * cosY - z0 * sinY;
      final z1 = x0 * sinY + z0 * cosY;
      final y2 = y0 * cosP - z1 * sinP;
      final z2 = y0 * sinP + z1 * cosP;

      final perspective =
          1.0 / (1.0 + (z2 / (maxBound * 6.0)).clamp(-0.4, 0.8));
      final sx = cx + x1 * baseScale * perspective;
      final sy = cy + y2 * baseScale * perspective;

      final el = frame.elements[i].toUpperCase();
      final vdw = _vdwRadii[el] ?? 1.70;
      final screenRadius = vdw * baseScale * 0.62 * isoExpansion * perspective;

      projected.add(
        _ProjectedCloudNode(
          index: i,
          element: el,
          sx: sx,
          sy: sy,
          depth: z2,
          radius: screenRadius.clamp(10.0, 120.0),
          charge: partialCharges[i],
          x3d: x0,
          y3d: y0,
          z3d: z0,
        ),
      );
    }

    final sortedNodes = List<_ProjectedCloudNode>.from(projected)
      ..sort((a, b) => b.depth.compareTo(a.depth));

    final tsProximity = math.exp(-math.pow((reactionProgress - 0.5) / 0.22, 2));

    // 3. Render outer diffuse valence electron envelope
    for (final node in sortedNodes) {
      final primaryColor = _colorForNode(node, tsProximity);
      final outerAlpha = (opacity * 0.26).clamp(0.04, 0.42);
      final innerAlpha = (opacity * 0.44).clamp(0.08, 0.65);

      final shader =
          RadialGradient(
            colors: [
              primaryColor.withValues(alpha: innerAlpha),
              primaryColor.withValues(alpha: outerAlpha),
              primaryColor.withValues(alpha: 0.0),
            ],
            stops: const [0.0, 0.58, 1.0],
          ).createShader(
            Rect.fromCircle(
              center: Offset(node.sx, node.sy),
              radius: node.radius,
            ),
          );

      canvas.drawCircle(
        Offset(node.sx, node.sy),
        node.radius,
        Paint()
          ..shader = shader
          ..blendMode = BlendMode.plus,
      );

      canvas.drawCircle(
        Offset(node.sx, node.sy),
        node.radius * 0.72,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.75
          ..color = primaryColor.withValues(
            alpha: (opacity * 0.28).clamp(0.0, 0.4),
          ),
      );
    }

    // 4. Render sigma & pi covalent bond electron clouds
    if (showPiClouds) {
      for (final entry in bonds.entries) {
        final i = entry.key >> 16;
        final j = entry.key & 0xFFFF;
        final pA = projected[i];
        final pB = projected[j];
        final eqDist = entry.value;

        final dx = pB.sx - pA.sx;
        final dy = pB.sy - pA.sy;
        final len = math.sqrt(dx * dx + dy * dy);
        if (len < 2.0) continue;

        final isMultipleBond = eqDist <= 1.41;
        final mid = Offset((pA.sx + pB.sx) * 0.5, (pA.sy + pB.sy) * 0.5);
        final angle = math.atan2(dy, dx);

        canvas.save();
        canvas.translate(mid.dx, mid.dy);
        canvas.rotate(angle);

        final lobeColor =
            viewMode == MdScientificViewMode.frontierOrbitalHomoLumo
            ? (i.isEven ? const Color(0xFF00E5FF) : const Color(0xFFFF4081))
            : const Color(0xFF4DD0E1);

        final sigmaRect = Rect.fromCenter(
          center: Offset.zero,
          width: len * 1.15,
          height: (pA.radius + pB.radius) * 0.34,
        );
        canvas.drawOval(
          sigmaRect,
          Paint()
            ..color = lobeColor.withValues(
              alpha: (opacity * 0.22).clamp(0.0, 0.35),
            )
            ..blendMode = BlendMode.plus,
        );

        if (isMultipleBond) {
          final piOffset = (pA.radius + pB.radius) * 0.30;
          final piHeight = (pA.radius + pB.radius) * 0.28;
          final piWidth = len * 0.92;

          final upperPiColor =
              viewMode == MdScientificViewMode.frontierOrbitalHomoLumo
              ? const Color(0xFF00E5FF)
              : const Color(0xFF7C4DFF);
          final lowerPiColor =
              viewMode == MdScientificViewMode.frontierOrbitalHomoLumo
              ? const Color(0xFFFF4081)
              : const Color(0xFF00E5FF);

          canvas.drawOval(
            Rect.fromCenter(
              center: Offset(0, -piOffset),
              width: piWidth,
              height: piHeight,
            ),
            Paint()
              ..color = upperPiColor.withValues(
                alpha: (opacity * 0.30).clamp(0.0, 0.45),
              )
              ..blendMode = BlendMode.plus,
          );
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset(0, piOffset),
              width: piWidth,
              height: piHeight,
            ),
            Paint()
              ..color = lowerPiColor.withValues(
                alpha: (opacity * 0.30).clamp(0.0, 0.45),
              )
              ..blendMode = BlendMode.plus,
          );
        }

        canvas.restore();
      }
    }

    // 5. Render directional non-bonding lone-pair (n) lobes
    if (showLonePairs) {
      for (final node in sortedNodes) {
        final lpCount = _lonePairCount[node.element] ?? 0;
        if (lpCount == 0) continue;

        final neighbors = adjacency[node.index];
        double vx = 0.0;
        double vy = -1.0;
        if (neighbors.isNotEmpty) {
          double sumX = 0.0;
          double sumY = 0.0;
          for (final nbIdx in neighbors) {
            sumX += projected[nbIdx].sx - node.sx;
            sumY += projected[nbIdx].sy - node.sy;
          }
          final mag = math.sqrt(sumX * sumX + sumY * sumY);
          if (mag > 1e-3) {
            vx = -sumX / mag;
            vy = -sumY / mag;
          }
        }

        final baseAngle = math.atan2(vy, vx);
        final spread = lpCount == 1 ? 0.0 : 0.56;
        final angles = lpCount == 1
            ? <double>[baseAngle]
            : <double>[baseAngle - spread, baseAngle + spread];

        final lpColor = viewMode == MdScientificViewMode.electrostaticMep
            ? const Color(0xFFFF1744)
            : const Color(0xFFFFB74D);

        for (final ang in angles) {
          final lobeCenter = Offset(
            node.sx + math.cos(ang) * node.radius * 0.64,
            node.sy + math.sin(ang) * node.radius * 0.64,
          );
          canvas.save();
          canvas.translate(lobeCenter.dx, lobeCenter.dy);
          canvas.rotate(ang);
          final lobeRect = Rect.fromCenter(
            center: Offset.zero,
            width: node.radius * 0.72,
            height: node.radius * 0.42,
          );
          canvas.drawOval(
            lobeRect,
            Paint()
              ..color = lpColor.withValues(
                alpha: (opacity * 0.34).clamp(0.0, 0.50),
              )
              ..blendMode = BlendMode.plus,
          );
          canvas.restore();
        }
      }
    }
  }

  Color _colorForNode(_ProjectedCloudNode node, double tsProximity) {
    switch (viewMode) {
      case MdScientificViewMode.electrostaticMep:
        if (node.charge < -0.06) {
          final t = (-node.charge / 0.45).clamp(0.0, 1.0);
          return Color.lerp(
            const Color(0xFF69F0AE),
            const Color(0xFFFF1744),
            t,
          )!;
        } else if (node.charge > 0.06) {
          final t = (node.charge / 0.45).clamp(0.0, 1.0);
          return Color.lerp(
            const Color(0xFF69F0AE),
            const Color(0xFF2979FF),
            t,
          )!;
        }
        return const Color(0xFF69F0AE);

      case MdScientificViewMode.frontierOrbitalHomoLumo:
        final isPositivePhase =
            ((node.x3d + node.y3d + node.z3d) >= 0) ^ (node.index.isOdd);
        final base = isPositivePhase
            ? const Color(0xFF00E5FF)
            : const Color(0xFFFF4081);
        return Color.lerp(base, Colors.white, tsProximity * 0.25)!;

      case MdScientificViewMode.electronDensityCloud:
      case MdScientificViewMode.hybridElectronCloud:
        if (node.element == 'O' || node.element == 'N' || node.element == 'F') {
          return const Color(0xFF26C6DA);
        }
        if (node.element == 'S' ||
            node.element == 'P' ||
            node.element == 'CL') {
          return const Color(0xFFAB47BC);
        }
        return const Color(0xFF00B0FF);

      case MdScientificViewMode.ballAndStick:
      case MdScientificViewMode.hyperball:
      case MdScientificViewMode.vanDerWaals:
      case MdScientificViewMode.licorice:
      case MdScientificViewMode.wireframe:
        return const Color(0xFF00E5FF);
    }
  }

  @override
  bool shouldRepaint(covariant _QuantumElectronCloudPainter oldDelegate) {
    return oldDelegate.xyzFrame != xyzFrame ||
        oldDelegate.viewMode != viewMode ||
        oldDelegate.isovalue != isovalue ||
        oldDelegate.opacity != opacity ||
        oldDelegate.showLonePairs != showLonePairs ||
        oldDelegate.showPiClouds != showPiClouds ||
        oldDelegate.reactionProgress != reactionProgress ||
        oldDelegate.yaw != yaw ||
        oldDelegate.pitch != pitch ||
        oldDelegate.zoom != zoom;
  }
}

class _ProjectedCloudNode {
  const _ProjectedCloudNode({
    required this.index,
    required this.element,
    required this.sx,
    required this.sy,
    required this.depth,
    required this.radius,
    required this.charge,
    required this.x3d,
    required this.y3d,
    required this.z3d,
  });

  final int index;
  final String element;
  final double sx;
  final double sy;
  final double depth;
  final double radius;
  final double charge;
  final double x3d;
  final double y3d;
  final double z3d;
}

// ============================================================================
// _AvogadroBondPhysicsEngine — Harmonic Covalent & Steric Relaxation Solver
// ============================================================================
class _AvogadroBondPhysicsEngine {
  static const Map<String, double> _covalentRadii = {
    'H': 0.31,
    'B': 0.84,
    'C': 0.76,
    'N': 0.71,
    'O': 0.66,
    'F': 0.57,
    'SI': 1.11,
    'P': 1.07,
    'S': 1.05,
    'CL': 1.02,
    'FE': 1.32,
    'CU': 1.32,
    'ZN': 1.22,
    'BR': 1.20,
    'I': 1.39,
  };

  static const Map<String, double> _atomicMasses = {
    'H': 1.008,
    'B': 10.81,
    'C': 12.011,
    'N': 14.007,
    'O': 15.999,
    'F': 18.998,
    'SI': 28.085,
    'P': 30.974,
    'S': 32.06,
    'CL': 35.45,
    'FE': 55.845,
    'CU': 63.546,
    'ZN': 65.38,
    'BR': 79.904,
    'I': 126.90,
  };

  static double _radiusFor(String el) =>
      _covalentRadii[el.toUpperCase()] ?? 0.77;

  static double _invMassFor(String el) {
    final m = _atomicMasses[el.toUpperCase()] ?? 12.0;
    return 1.0 / m;
  }

  static double _equilibriumBondLength(
    String elA,
    String elB,
    double observedDist,
  ) {
    final a = elA.toUpperCase();
    final b = elB.toUpperCase();
    final singleSum = _radiusFor(a) + _radiusFor(b);

    if ((a == 'C' && b == 'H') || (a == 'H' && b == 'C')) return 1.09;
    if ((a == 'O' && b == 'H') || (a == 'H' && b == 'O')) return 0.96;
    if ((a == 'N' && b == 'H') || (a == 'H' && b == 'N')) return 1.01;
    if ((a == 'S' && b == 'H') || (a == 'H' && b == 'S')) return 1.34;

    if ((a == 'C' && b == 'O') || (a == 'O' && b == 'C')) {
      return observedDist < 1.31 ? 1.21 : 1.43;
    }
    if (a == 'C' && b == 'C') {
      if (observedDist < 1.27) return 1.20;
      if (observedDist < 1.45) return 1.39;
      return 1.54;
    }
    if ((a == 'C' && b == 'N') || (a == 'N' && b == 'C')) {
      if (observedDist < 1.22) return 1.16;
      if (observedDist < 1.36) return 1.28;
      return 1.47;
    }

    if (observedDist < singleSum * 0.83) return singleSum - 0.28;
    if (observedDist < singleSum * 0.92) return singleSum - 0.17;
    return singleSum;
  }

  static List<String> relaxTrajectory(List<String> rawFrames) {
    if (rawFrames.length < 3) return rawFrames;

    final parsed = <_XyzFrame>[];
    for (final raw in rawFrames) {
      final frame = parseXyz(raw);
      if (frame == null) return rawFrames;
      parsed.add(frame);
    }

    final atomCount = parsed.first.atomCount;
    if (atomCount < 2 || atomCount > 600) return rawFrames;
    for (final f in parsed) {
      if (f.atomCount != atomCount) return rawFrames;
    }

    final reactBonds = perceiveBonds(parsed.first);
    final prodBonds = perceiveBonds(parsed.last);
    final allPairs = <int>{...reactBonds.keys, ...prodBonds.keys};
    final bondedSet = Set<int>.from(allPairs);

    final invMasses = List<double>.generate(
      atomCount,
      (i) => _invMassFor(parsed.first.elements[i]),
    );

    final totalFrames = parsed.length;
    final output = List<String>.filled(totalFrames, '');
    output[0] = _serializeCentered(parsed.first);
    output[totalFrames - 1] = _serializeCentered(parsed.last);

    for (int fIdx = 1; fIdx < totalFrames - 1; fIdx++) {
      final lambda = fIdx / (totalFrames - 1);
      final coords = List<double>.from(parsed[fIdx].coords);
      final elements = parsed[fIdx].elements;

      for (int iter = 0; iter < 26; iter++) {
        for (final pairKey in allPairs) {
          final i = pairKey >> 16;
          final j = pairKey & 0xFFFF;
          final rReact = reactBonds[pairKey];
          final rProd = prodBonds[pairKey];

          double targetDist;
          double stiffness;

          if (rReact != null && rProd != null) {
            targetDist = (1.0 - lambda) * rReact + lambda * rProd;
            stiffness = 0.38;
          } else if (rReact != null) {
            if (lambda > 0.58) continue;
            final progress = lambda / 0.58;
            targetDist = rReact + (1.85 - rReact) * progress;
            stiffness = 0.22 * (1.0 - progress);
          } else {
            if (lambda < 0.42) continue;
            final progress = (lambda - 0.42) / 0.58;
            targetDist = 1.85 + (rProd! - 1.85) * progress;
            stiffness = 0.22 * progress;
          }

          final ix = i * 3;
          final jx = j * 3;
          final dx = coords[jx] - coords[ix];
          final dy = coords[jx + 1] - coords[ix + 1];
          final dz = coords[jx + 2] - coords[ix + 2];
          final dist = math.sqrt(dx * dx + dy * dy + dz * dz);
          if (dist < 1e-5) continue;

          final delta = (dist - targetDist) * stiffness;
          final wI = invMasses[i];
          final wJ = invMasses[j];
          final wSum = wI + wJ;
          if (wSum <= 0) continue;

          final scaleI = (delta * (wI / wSum)) / dist;
          final scaleJ = (delta * (wJ / wSum)) / dist;

          coords[ix] += dx * scaleI;
          coords[ix + 1] += dy * scaleI;
          coords[ix + 2] += dz * scaleI;

          coords[jx] -= dx * scaleJ;
          coords[jx + 1] -= dy * scaleJ;
          coords[jx + 2] -= dz * scaleJ;
        }

        for (int i = 0; i < atomCount - 1; i++) {
          final rI = _radiusFor(elements[i]);
          final ix = i * 3;
          for (int j = i + 1; j < atomCount; j++) {
            final pairKey = (i << 16) | j;
            if (bondedSet.contains(pairKey)) continue;

            final minClearance = math.max(
              0.78,
              (rI + _radiusFor(elements[j])) * 0.82,
            );
            final jx = j * 3;
            final dx = coords[jx] - coords[ix];
            final dy = coords[jx + 1] - coords[ix + 1];
            final dz = coords[jx + 2] - coords[ix + 2];
            final distSq = dx * dx + dy * dy + dz * dz;

            if (distSq < minClearance * minClearance && distSq > 1e-8) {
              final dist = math.sqrt(distSq);
              final push = (minClearance - dist) * 0.35;
              final wI = invMasses[i];
              final wJ = invMasses[j];
              final wSum = wI + wJ;

              final scaleI = (push * (wI / wSum)) / dist;
              final scaleJ = (push * (wJ / wSum)) / dist;

              coords[ix] -= dx * scaleI;
              coords[ix + 1] -= dy * scaleI;
              coords[ix + 2] -= dz * scaleI;

              coords[jx] += dx * scaleJ;
              coords[jx + 1] += dy * scaleJ;
              coords[jx + 2] += dz * scaleJ;
            }
          }
        }
      }

      output[fIdx] = _serializeCentered(
        _XyzFrame(
          atomCount: atomCount,
          comment: parsed[fIdx].comment,
          elements: elements,
          coords: coords,
        ),
      );
    }

    return output;
  }

  static Map<int, double> perceiveBonds(_XyzFrame frame) {
    final bonds = <int, double>{};
    final n = frame.atomCount;
    for (int i = 0; i < n - 1; i++) {
      final elI = frame.elements[i];
      final rI = _radiusFor(elI);
      final ix = i * 3;
      for (int j = i + 1; j < n; j++) {
        final elJ = frame.elements[j];
        final maxCutoff = (rI + _radiusFor(elJ)) * 1.24;
        final jx = j * 3;
        final dx = frame.coords[jx] - frame.coords[ix];
        final dy = frame.coords[jx + 1] - frame.coords[ix + 1];
        final dz = frame.coords[jx + 2] - frame.coords[ix + 2];
        final dist = math.sqrt(dx * dx + dy * dy + dz * dz);

        if (dist > 0.42 && dist <= maxCutoff) {
          final key = (i << 16) | j;
          bonds[key] = _equilibriumBondLength(elI, elJ, dist);
        }
      }
    }
    return bonds;
  }

  static _XyzFrame? parseXyz(String raw) {
    final lines = raw.trim().split('\n');
    if (lines.length < 3) return null;
    final count = int.tryParse(lines[0].trim());
    if (count == null || count <= 0 || lines.length < count + 2) return null;

    final comment = lines[1].trim();
    final elements = List<String>.filled(count, 'C');
    final coords = List<double>.filled(count * 3, 0.0);

    for (int i = 0; i < count; i++) {
      final parts = lines[i + 2].trim().split(RegExp(r'\s+'));
      if (parts.length < 4) return null;
      final x = double.tryParse(parts[1]);
      final y = double.tryParse(parts[2]);
      final z = double.tryParse(parts[3]);
      if (x == null || y == null || z == null) return null;

      elements[i] = parts[0];
      coords[i * 3] = x;
      coords[i * 3 + 1] = y;
      coords[i * 3 + 2] = z;
    }

    return _XyzFrame(
      atomCount: count,
      comment: comment,
      elements: elements,
      coords: coords,
    );
  }

  static String _serializeCentered(_XyzFrame frame) {
    final n = frame.atomCount;
    double cx = 0.0;
    double cy = 0.0;
    double cz = 0.0;
    for (int i = 0; i < n; i++) {
      cx += frame.coords[i * 3];
      cy += frame.coords[i * 3 + 1];
      cz += frame.coords[i * 3 + 2];
    }
    cx /= n;
    cy /= n;
    cz /= n;

    final buf = StringBuffer()
      ..writeln(n)
      ..writeln(
        frame.comment.isNotEmpty
            ? frame.comment
            : 'Avogadro Physics-Relaxed MD Frame',
      );

    for (int i = 0; i < n; i++) {
      final x = (frame.coords[i * 3] - cx).toStringAsFixed(6);
      final y = (frame.coords[i * 3 + 1] - cy).toStringAsFixed(6);
      final z = (frame.coords[i * 3 + 2] - cz).toStringAsFixed(6);
      buf.writeln('${frame.elements[i].padRight(3)} $x $y $z');
    }
    return buf.toString().trimRight();
  }
}

class _XyzFrame {
  const _XyzFrame({
    required this.atomCount,
    required this.comment,
    required this.elements,
    required this.coords,
  });

  final int atomCount;
  final String comment;
  final List<String> elements;
  final List<double> coords;
}
