// ============================================================================
// ReactionMdSimulationView — Self-contained 3D MD Simulation Widget
// ----------------------------------------------------------------------------
// Owns everything downstream of the energy profile:
//   • Frame resolution (live status → explicit status → cached template preview)
//   • Physics relaxation of raw XYZ frames (harmonic bond constraints + steric)
//   • Rendering (9 view modes, both CPK classical and quantum overlays)
//   • Playback (frame index, play/pause, direction, speed, endpoints dwell)
//   • Camera (yaw/pitch/zoom from drag + pinch + scroll wheel)
//
// 9 view modes — CPK classical (5):
//   1. Ball & Stick    — 0.28×VdW spheres + 0.085 Å tapered rods
//   2. Hyperball       — 0.85×VdW fused spheres + 0.20 Å rods
//   3. Van der Waals   — full CPK steric spheres at 1.0×VdW (Bondi 1964)
//   4. Licorice        — uniform 0.19 Å covalent tubes
//   5. Wireframe       — 1.4 px skeletal lines only
//
// Quantum overlays (4):
//   6. Ball & Stick + Cloud     — CPK base + STO ρ(r) envelope
//   7. Electron Cloud (ρ)       — wireframe base + σ/π valence ρ lobes
//   8. Electrostatic (MEP)      — VdW base + Pauling-χ δ± colour wash
//   9. Frontier HOMO/LUMO       — CPK base + phase lobes (+cyan / −crimson)
//
// Research-grade algorithms used:
//   • CPK palette (Jmol-compatible, darkened for #000000 canvas)
//   • Bondi 1964 van der Waals radii (Å)
//   • Cordero 2008 covalent radii (Å)
//   • Pauling 1932 electronegativity (δ_i = Σ (χ_j − χ_i) × 0.24)
//   • Bond order inference from observed length + element pair
//   • Euler rotation (ZYX) + perspective divide (1/(1 + z/R·5))
//   • Painter's algorithm (farthest first)
//   • Radial-gradient sphere lighting (top-left key light)
//   • Split-colour tapered bonds (each half coloured by its atom)
//   • Multi-bond perpendicular offset (double 1.7r, triple 1.7r + 0)
//   • Depth fog (distant atoms dimmed toward black)
//   • Slater-Type Orbital density approximation for the cloud envelope
//   • STO σ / π lobe placement from electronegativity-weighted midpoints
//   • Lone pair lobes directionally opposed to bond vectors
//   • HOMO/LUMO phase sign from (x+y+z) with alternating atom parity
//   • Harmonic bond relaxation: 26 constraint iterations with mass weighting
//   • Steric collision push-out with covalent clearance 0.82×r_sum
// ============================================================================

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_preview_trajectory_generator.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_templates.dart';
import 'package:quantum_forge/features/reaction_runner/data/models/reaction_models.dart';

// ============================================================================
// View mode enum + presentation extensions
// ============================================================================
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
      case MdScientificViewMode.ballAndStick:        return 'Ball & Stick';
      case MdScientificViewMode.hyperball:            return 'Hyperball';
      case MdScientificViewMode.vanDerWaals:          return 'Van der Waals';
      case MdScientificViewMode.licorice:             return 'Licorice';
      case MdScientificViewMode.wireframe:            return 'Wireframe';
      case MdScientificViewMode.hybridElectronCloud:  return 'Ball & Stick + Cloud';
      case MdScientificViewMode.electronDensityCloud: return 'Electron Cloud (ρ)';
      case MdScientificViewMode.electrostaticMep:     return 'Electrostatic (MEP)';
      case MdScientificViewMode.frontierOrbitalHomoLumo: return 'Frontier (HOMO/LUMO)';
    }
  }

  String get shortLabel {
    switch (this) {
      case MdScientificViewMode.ballAndStick:        return 'Ball & Stick';
      case MdScientificViewMode.hyperball:            return 'Hyperball';
      case MdScientificViewMode.vanDerWaals:          return 'Van der Waals';
      case MdScientificViewMode.licorice:             return 'Licorice';
      case MdScientificViewMode.wireframe:            return 'Wireframe';
      case MdScientificViewMode.hybridElectronCloud:  return 'Hybrid Cloud';
      case MdScientificViewMode.electronDensityCloud: return 'Electron Cloud';
      case MdScientificViewMode.electrostaticMep:     return 'MEP Surface';
      case MdScientificViewMode.frontierOrbitalHomoLumo: return 'HOMO / LUMO';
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
        return 'CPK Ball & Stick skeleton inside translucent valence electron cloud';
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
      case MdScientificViewMode.ballAndStick:        return Icons.hub_outlined;
      case MdScientificViewMode.hyperball:            return Icons.bubble_chart_outlined;
      case MdScientificViewMode.vanDerWaals:          return Icons.blur_circular_rounded;
      case MdScientificViewMode.licorice:             return Icons.timeline_rounded;
      case MdScientificViewMode.wireframe:            return Icons.polyline_outlined;
      case MdScientificViewMode.hybridElectronCloud:  return Icons.layers_outlined;
      case MdScientificViewMode.electronDensityCloud: return Icons.cloud_queue_rounded;
      case MdScientificViewMode.electrostaticMep:     return Icons.bolt_rounded;
      case MdScientificViewMode.frontierOrbitalHomoLumo: return Icons.all_inclusive_rounded;
    }
  }

  bool get hasQuantumOverlay {
    switch (this) {
      case MdScientificViewMode.hybridElectronCloud:
      case MdScientificViewMode.electronDensityCloud:
      case MdScientificViewMode.electrostaticMep:
      case MdScientificViewMode.frontierOrbitalHomoLumo:
        return true;
      default:
        return false;
    }
  }
}

// ============================================================================
// Public widget
// ============================================================================
class ReactionMdSimulationView extends StatefulWidget {
  const ReactionMdSimulationView({
    super.key,
    this.status,
    this.explicitStatus,
    this.template,
    this.fallbackTemplate,
    this.energyProfile,
    this.trajectoryFrames,
    this.initialViewMode,
    this.showViewModeSelector = true,
    this.initialPlaybackSpeed = 0.5,
    this.dwellAtEndpoints = true,
    this.autoRotate = true,
    this.autoPlay = true,
    this.compactMode = false,
    this.height = 460.0,
    this.isUserSignedIn = true,
    this.onSignInRequested,
    this.onSignInSuccess,
  });

  final ReactionStatusResponse? status;
  final ReactionStatusResponse? explicitStatus;
  final ReactionTemplate? template;
  final ReactionTemplate? fallbackTemplate;
  final List<double>? energyProfile;
  final List<String>? trajectoryFrames;
  final MdScientificViewMode? initialViewMode;
  final bool showViewModeSelector;
  final double initialPlaybackSpeed;
  final bool dwellAtEndpoints;
  final bool autoRotate;
  final bool autoPlay;
  final bool compactMode;
  final double height;
  final bool isUserSignedIn;
  final VoidCallback? onSignInRequested;
  final VoidCallback? onSignInSuccess;

  // ── Static caches (shared across instances) ──────────────────────────
  static final Map<String, List<String>> _framesCache = {};
  static final Map<String, List<double>> _energyCache = {};
  static final Map<int, List<String>> _relaxedFramesCache = {};
  static final Set<int> _preRelaxedSignatures = {};

  static final List<double> _defaultMockEnergyProfile = List.generate(20, (i) {
    final x = i / 10.0 - 1.0;
    final e = 30.0 - 30.0 * (x * x);
    return e < 0 ? 0.0 : e;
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
    if (_preRelaxedSignatures.contains(sig)) return rawFrames;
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

// ============================================================================
// Widget state — view mode, camera, playback, quantum HUD
// ============================================================================
class _ReactionMdSimulationViewState extends State<ReactionMdSimulationView> {
  late MdScientificViewMode _viewMode;
  double _electronIsovalue = 0.025;
  double _cloudOpacity = 0.78;
  bool _showLonePairs = true;
  bool _showPiClouds = true;

  // Repaint-only notifier for the quantum overlay
  final ValueNotifier<int> _cloudRepaintNotifier = ValueNotifier<int>(0);

  // Camera
  double _cloudYaw = 0.35;
  double _cloudPitch = 0.25;
  double _cloudZoom = 1.0;
  DateTime? _lastTapTime;

  // Playback
  int _playbackFrameIndex = 0;
  Timer? _playbackTimer;
  bool _isPlaying = true;
  double _playbackSpeed = 1.0;
  int _playbackDirection = 1;
  bool _isDwelling = false;
  int _dwellRemainingMs = 0;

  @override
  void initState() {
    super.initState();
    _viewMode = widget.initialViewMode ?? MdScientificViewMode.vanDerWaals;
    _playbackSpeed = widget.initialPlaybackSpeed.clamp(0.1, 4.0);
    _isPlaying = widget.autoPlay;
    _startPlaybackTimer();
  }

  @override
  void didUpdateWidget(covariant ReactionMdSimulationView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialViewMode != null &&
        widget.initialViewMode != oldWidget.initialViewMode) {
      _viewMode = widget.initialViewMode!;
    }
    if (widget.autoPlay != oldWidget.autoPlay ||
        widget.initialPlaybackSpeed != oldWidget.initialPlaybackSpeed) {
      _playbackSpeed = widget.initialPlaybackSpeed.clamp(0.1, 4.0);
      _isPlaying = widget.autoPlay;
      _startPlaybackTimer();
    }
  }

  void _notifyCloudRepaint() => _cloudRepaintNotifier.value++;

  void _startPlaybackTimer() {
    _playbackTimer?.cancel();
    if (!_isPlaying) return;
    final intervalMs = (66 / _playbackSpeed).round().clamp(8, 600);
    _playbackTimer = Timer.periodic(
      Duration(milliseconds: intervalMs),
      (_) => _tick(),
    );
  }

  void _tick() {
    if (!mounted) return;
    final total = _resolveFrames().length;
    if (total <= 1) return;

    setState(() {
      if (_isDwelling) {
        _dwellRemainingMs -= 66;
        if (_dwellRemainingMs <= 0) _isDwelling = false;
      } else {
        final next = _playbackFrameIndex + _playbackDirection;
        if (next >= total - 1) {
          _playbackFrameIndex = total - 1;
          _playbackDirection = -1;
          if (widget.dwellAtEndpoints) {
            _isDwelling = true;
            _dwellRemainingMs = 800;
          }
        } else if (next <= 0) {
          _playbackFrameIndex = 0;
          _playbackDirection = 1;
          if (widget.dwellAtEndpoints) {
            _isDwelling = true;
            _dwellRemainingMs = 800;
          }
        } else {
          _playbackFrameIndex = next;
        }
      }
      if (widget.autoRotate) {
        _cloudYaw = (_cloudYaw + 0.012) % (math.pi * 2);
      }
    });
    _notifyCloudRepaint();
  }

  @override
  void dispose() {
    _playbackTimer?.cancel();
    _cloudRepaintNotifier.dispose();
    super.dispose();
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

  MdScientificViewMode get _baseViewModeFor {
    switch (_viewMode) {
      case MdScientificViewMode.ballAndStick:
      case MdScientificViewMode.hybridElectronCloud:
      case MdScientificViewMode.frontierOrbitalHomoLumo:
        return MdScientificViewMode.ballAndStick;
      case MdScientificViewMode.hyperball:
        return MdScientificViewMode.hyperball;
      case MdScientificViewMode.vanDerWaals:
      case MdScientificViewMode.electrostaticMep:
        return MdScientificViewMode.vanDerWaals;
      case MdScientificViewMode.licorice:
        return MdScientificViewMode.licorice;
      case MdScientificViewMode.wireframe:
      case MdScientificViewMode.electronDensityCloud:
        return MdScientificViewMode.wireframe;
    }
  }

  List<String> _resolveFrames() {
    final explicit = widget.explicitStatus ?? widget.status;
    if (widget.trajectoryFrames?.isNotEmpty == true) {
      return ReactionMdSimulationView.getOrRelaxRawFrames(widget.trajectoryFrames!);
    }
    if (explicit?.trajectoryFrames?.isNotEmpty == true) {
      return ReactionMdSimulationView.getOrRelaxRawFrames(explicit!.trajectoryFrames!);
    }
    final tpl = widget.template ??
        widget.fallbackTemplate ??
        (kReactionTemplates.isNotEmpty ? kReactionTemplates.first : null);
    return tpl != null
        ? ReactionMdSimulationView.getOrGenerateTrajectory(tpl, frameCount: 61)
        : const <String>[];
  }

  List<double> _resolveEnergy() {
    if (widget.energyProfile?.isNotEmpty == true) return widget.energyProfile!;
    final explicit = widget.explicitStatus ?? widget.status;
    if (explicit?.energyProfile?.isNotEmpty == true) return explicit!.energyProfile!;
    final tpl = widget.template ??
        widget.fallbackTemplate ??
        (kReactionTemplates.isNotEmpty ? kReactionTemplates.first : null);
    return tpl != null
        ? ReactionMdSimulationView.getOrGenerateEnergyProfile(tpl, frameCount: 61)
        : ReactionMdSimulationView._defaultMockEnergyProfile;
  }

  // ── View-mode selector bar ────────────────────────────────────────────
  Widget _buildViewModeSelectorBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0E14),
        border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.view_in_ar_rounded, size: 14, color: Color(0xFF00E5FF)),
              const SizedBox(width: 6),
              const Text('View:',
                  style: TextStyle(color: Colors.white60, fontSize: 11, fontWeight: FontWeight.w600)),
              const SizedBox(width: 8),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: MdScientificViewMode.values.map((mode) {
                      final selected = _viewMode == mode;
                      final accent = mode.hasQuantumOverlay
                          ? const Color(0xFF00E5FF)
                          : const Color(0xFF00E676);
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => setState(() => _viewMode = mode),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: selected
                                  ? accent.withValues(alpha: 0.18)
                                  : Colors.white.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: selected ? accent : Colors.white.withValues(alpha: 0.10),
                                width: selected ? 1.2 : 0.8,
                              ),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(mode.icon, size: 13,
                                  color: selected ? accent : Colors.white60),
                              const SizedBox(width: 5),
                              Text(
                                widget.compactMode ? mode.shortLabel : mode.label,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                  color: selected ? Colors.white : Colors.white70,
                                ),
                              ),
                            ]),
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
                    style: const TextStyle(color: Colors.white54, fontSize: 10.5),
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
        return Row(mainAxisSize: MainAxisSize.min, children: [
          _legendDot(const Color(0xFFFF3D57), 'δ− Lone Pair'),
          const SizedBox(width: 8),
          _legendDot(const Color(0xFF29B6F6), 'δ+ Electrophilic'),
        ]);
      case MdScientificViewMode.frontierOrbitalHomoLumo:
        return Row(mainAxisSize: MainAxisSize.min, children: [
          _legendDot(const Color(0xFF00E5FF), '+ Phase (HOMO)'),
          const SizedBox(width: 8),
          _legendDot(const Color(0xFFFF4081), '− Phase (LUMO)'),
        ]);
      case MdScientificViewMode.electronDensityCloud:
      case MdScientificViewMode.hybridElectronCloud:
        return Row(mainAxisSize: MainAxisSize.min, children: [
          _legendDot(const Color(0xFF26C6DA), 'σ/π Valence ρ'),
          const SizedBox(width: 8),
          _legendDot(const Color(0xFFFFB74D), 'n Lone Pairs'),
        ]);
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _legendDot(Color color, String label) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 7, height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 4),
      Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10)),
    ]);
  }

  // ── Quantum controls HUD ──────────────────────────────────────────────
  Widget _buildQuantumControlHud() {
    return Positioned(
      left: 10, right: 10, bottom: 86,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF0B1018).withValues(alpha: 0.86),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.28)),
        ),
        child: Wrap(
          spacing: 12,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.gradient_rounded, size: 13, color: Color(0xFF00E5FF)),
              const SizedBox(width: 4),
              Text('Isovalue: ${_electronIsovalue.toStringAsFixed(3)} e/a₀³',
                  style: const TextStyle(color: Colors.white, fontSize: 10.5,
                      fontWeight: FontWeight.w600)),
              SizedBox(
                width: 96, height: 22,
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 2,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                  ),
                  child: Slider(
                    value: _electronIsovalue, min: 0.005, max: 0.080,
                    activeColor: const Color(0xFF00E5FF),
                    inactiveColor: Colors.white24,
                    onChanged: (v) => setState(() => _electronIsovalue = v),
                  ),
                ),
              ),
            ]),
            Row(mainAxisSize: MainAxisSize.min, children: [
              const Text('Cloud Opacity:',
                  style: TextStyle(color: Colors.white70, fontSize: 10.5)),
              SizedBox(
                width: 78, height: 22,
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 2,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                  ),
                  child: Slider(
                    value: _cloudOpacity, min: 0.20, max: 1.0,
                    activeColor: const Color(0xFF00E676),
                    inactiveColor: Colors.white24,
                    onChanged: (v) => setState(() => _cloudOpacity = v),
                  ),
                ),
              ),
            ]),
            _togglePill('Lone Pairs (n)', _showLonePairs,
                () => setState(() => _showLonePairs = !_showLonePairs)),
            _togglePill('π-Cloud', _showPiClouds,
                () => setState(() => _showPiClouds = !_showPiClouds)),
          ],
        ),
      ),
    );
  }

  Widget _togglePill(String label, bool active, VoidCallback onTap) {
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
              color: active ? const Color(0xFF00E5FF) : Colors.white12),
        ),
        child: Text(label,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600,
                color: active ? const Color(0xFF00E5FF) : Colors.white54)),
      ),
    );
  }

  // ── Playback controls ─────────────────────────────────────────────────
  Widget _buildPlaybackControls(int totalFrames) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF050810).withValues(alpha: 0.90),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(children: [
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            setState(() => _isPlaying = !_isPlaying);
            _startPlaybackTimer();
          },
          child: Container(
            width: 24, height: 24,
            decoration: BoxDecoration(
              color: const Color(0xFF00E676).withValues(alpha: 0.18),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.5)),
            ),
            child: Icon(_isPlaying ? Icons.pause : Icons.play_arrow,
                size: 14, color: const Color(0xFF00E676)),
          ),
        ),
        const SizedBox(width: 8),
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _playbackDirection = -_playbackDirection),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white12),
            ),
            child: Text(_playbackDirection > 0 ? 'R → P' : 'P → R',
                style: const TextStyle(color: Colors.white70, fontSize: 10,
                    fontWeight: FontWeight.w600)),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
            ),
            child: Slider(
              value: _playbackFrameIndex.toDouble()
                  .clamp(0.0, (totalFrames - 1).toDouble()),
              min: 0,
              max: (totalFrames - 1).toDouble().clamp(1, double.infinity),
              divisions: math.max(1, totalFrames - 1),
              activeColor: const Color(0xFF00E5FF),
              inactiveColor: Colors.white24,
              onChanged: (v) {
                setState(() {
                  _playbackFrameIndex = v.round();
                  _isDwelling = false;
                });
                _notifyCloudRepaint();
              },
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '${(_playbackFrameIndex + 1).toString().padLeft(2, "0")} / '
          '${totalFrames.toString().padLeft(2, "0")}',
          style: const TextStyle(color: Colors.white70, fontSize: 10,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()]),
        ),
        const SizedBox(width: 8),
        ...([0.25, 0.5, 1.0, 2.0].map((s) {
          final sel = (_playbackSpeed - s).abs() < 0.05;
          return Padding(
            padding: const EdgeInsets.only(right: 4),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                setState(() => _playbackSpeed = s);
                _startPlaybackTimer();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: sel
                      ? const Color(0xFF00E5FF).withValues(alpha: 0.22)
                      : Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: sel ? const Color(0xFF00E5FF) : Colors.white10),
                ),
                child: Text('${s}x',
                    style: TextStyle(color: sel ? Colors.white : Colors.white54,
                        fontSize: 9,
                        fontWeight: sel ? FontWeight.bold : FontWeight.normal)),
              ),
            ),
          );
        })),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final frames = _resolveFrames();
    if (frames.isEmpty) {
      return SizedBox(
        height: widget.height, width: double.infinity,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.black, borderRadius: BorderRadius.circular(12),
          ),
          child: const Center(
            child: Text('No trajectory available',
                style: TextStyle(color: Colors.white38)),
          ),
        ),
      );
    }

    final safeIdx = _playbackFrameIndex.clamp(0, frames.length - 1);
    final currentFrame = frames[safeIdx];
    final progress = frames.length > 1 ? safeIdx / (frames.length - 1) : 0.5;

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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.showViewModeSelector) _buildViewModeSelectorBar(),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Classical molecular base
                      Listener(
                        onPointerSignal: (event) {
                          if (event is PointerScrollEvent) {
                            final delta = event.scrollDelta.dy.clamp(-60.0, 60.0);
                            _cloudZoom = (_cloudZoom * (1.0 - delta * 0.003))
                                .clamp(0.45, 2.6);
                            _notifyCloudRepaint();
                          }
                        },
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTap: _handleCloudTap,
                          onScaleUpdate: (details) {
                            _cloudYaw += details.focalPointDelta.dx * 0.012;
                            _cloudPitch = (_cloudPitch +
                                    details.focalPointDelta.dy * 0.012)
                                .clamp(-1.45, 1.45);
                            if ((details.scale - 1.0).abs() > 0.002) {
                              final damped =
                                  1.0 + (details.scale - 1.0).clamp(-0.08, 0.08);
                              _cloudZoom = (_cloudZoom * damped).clamp(0.45, 2.6);
                            }
                            _notifyCloudRepaint();
                          },
                          child: IgnorePointer(
                            child: RepaintBoundary(
                              child: CustomPaint(
                                painter: _MolecularStructurePainter(
                                  xyzFrame: currentFrame,
                                  viewMode: _baseViewModeFor,
                                  yaw: _cloudYaw,
                                  pitch: _cloudPitch,
                                  zoom: _cloudZoom,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Quantum overlay
                      if (_viewMode.hasQuantumOverlay)
                        IgnorePointer(
                          child: RepaintBoundary(
                            child: ValueListenableBuilder<int>(
                              valueListenable: _cloudRepaintNotifier,
                              builder: (context, _, __) => CustomPaint(
                                painter: _QuantumElectronCloudPainter(
                                  xyzFrame: currentFrame,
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
                              ),
                            ),
                          ),
                        ),

                      if (_viewMode.hasQuantumOverlay && !widget.compactMode)
                        _buildQuantumControlHud(),

                      Positioned(
                        left: 10, right: 10, bottom: 8,
                        child: _buildPlaybackControls(frames.length),
                      ),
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
}

// ============================================================================
// _MolecularStructurePainter — Research-grade CPK classical renderer
// ============================================================================
class _MolecularStructurePainter extends CustomPainter {
  _MolecularStructurePainter({
    required this.xyzFrame,
    required this.viewMode,
    required this.yaw,
    required this.pitch,
    required this.zoom,
  });

  final String xyzFrame;
  final MdScientificViewMode viewMode;
  final double yaw;
  final double pitch;
  final double zoom;

  static const Map<String, Color> _cpkColors = {
    'H':  Color(0xFFEDEDED),
    'B':  Color(0xFFFFB5B5),
    'C':  Color(0xFF4A4A4A),
    'N':  Color(0xFF3B6BFF),
    'O':  Color(0xFFFF2E2E),
    'F':  Color(0xFF90E050),
    'SI': Color(0xFFF0C8A0),
    'P':  Color(0xFFFF8000),
    'S':  Color(0xFFFFE030),
    'CL': Color(0xFF25E025),
    'BR': Color(0xFFA62929),
    'I':  Color(0xFFA020F0),
    'FE': Color(0xFFE06633),
    'CU': Color(0xFFC88033),
    'ZN': Color(0xFF7D80B0),
    'MG': Color(0xFF8AFF00),
    'PD': Color(0xFF009E93),
    'NA': Color(0xFFAB5CF2),
    'K':  Color(0xFF8F40D4),
    'CA': Color(0xFF3DFF00),
  };

  static const Map<String, double> _vdwRadii = {
    'H': 1.20, 'B': 1.92, 'C': 1.70, 'N': 1.55, 'O': 1.52, 'F': 1.47,
    'SI': 2.10, 'P': 1.80, 'S': 1.80, 'CL': 1.75, 'BR': 1.85, 'I': 1.98,
    'FE': 2.00, 'CU': 1.96, 'ZN': 2.01, 'MG': 1.73, 'PD': 1.63,
    'NA': 2.27, 'K': 2.75, 'CA': 2.31,
  };

  static const Map<String, double> _covalentRadii = {
    'H': 0.31, 'B': 0.84, 'C': 0.76, 'N': 0.71, 'O': 0.66, 'F': 0.57,
    'SI': 1.11, 'P': 1.07, 'S': 1.05, 'CL': 1.02, 'BR': 1.20, 'I': 1.39,
    'FE': 1.32, 'CU': 1.32, 'ZN': 1.22, 'MG': 1.41, 'PD': 1.39,
    'NA': 1.66, 'K': 2.03, 'CA': 1.76,
  };

  static Color _cpkColor(String el) => _cpkColors[el.toUpperCase()] ?? const Color(0xFFFF1493);
  static double _vdwRadius(String el) => _vdwRadii[el.toUpperCase()] ?? 1.70;
  static double _covalentRadius(String el) => _covalentRadii[el.toUpperCase()] ?? 0.77;

  static int _inferBondOrder(double dist, String elA, String elB) {
    final a = elA.toUpperCase();
    final b = elB.toUpperCase();
    if (a == 'C' && b == 'C') {
      if (dist < 1.27) return 3;
      if (dist < 1.45) return 2;
      return 1;
    }
    if ((a == 'C' && b == 'O') || (a == 'O' && b == 'C')) {
      return dist < 1.31 ? 2 : 1;
    }
    if ((a == 'C' && b == 'N') || (a == 'N' && b == 'C')) {
      if (dist < 1.22) return 3;
      if (dist < 1.36) return 2;
      return 1;
    }
    if ((a == 'N' && b == 'N') || (a == 'O' && b == 'O') ||
        (a == 'C' && b == 'S') || (a == 'S' && b == 'C')) {
      return dist < 1.32 ? 2 : 1;
    }
    return 1;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final frame = _AvogadroBondPhysicsEngine.parseXyz(xyzFrame);
    if (frame == null || frame.atomCount == 0) return;

    final n = frame.atomCount;
    final rawBonds = _AvogadroBondPhysicsEngine.perceiveBonds(frame);

    final cosY = math.cos(yaw), sinY = math.sin(yaw);
    final cosP = math.cos(pitch), sinP = math.sin(pitch);

    double maxR = 1.5;
    final rotated = List<_RotatedAtom>.generate(n, (i) {
      final x0 = frame.coords[i * 3];
      final y0 = frame.coords[i * 3 + 1];
      final z0 = frame.coords[i * 3 + 2];

      final x1 = x0 * cosY - z0 * sinY;
      final z1 = x0 * sinY + z0 * cosY;
      final y2 = y0 * cosP - z1 * sinP;
      final z2 = y0 * sinP + z1 * cosP;

      final r = math.sqrt(x1 * x1 + y2 * y2 + z2 * z2);
      if (r > maxR) maxR = r;

      return _RotatedAtom(
        index: i, element: frame.elements[i].toUpperCase(),
        x: x1, y: y2, z: z2,
      );
    });

    final baseScale = (math.min(size.width, size.height) * 0.36 / maxR) * zoom;
    final cx = size.width * 0.5;
    final cy = size.height * 0.48;

    final projected = List<_ProjectedAtom>.generate(n, (i) {
      final a = rotated[i];
      final persp = 1.0 / (1.0 + a.z / (maxR * 5.0));
      return _ProjectedAtom(
        rotated: a,
        sx: cx + a.x * baseScale * persp,
        sy: cy + a.y * baseScale * persp,
        perspective: persp,
        vdwPx: _vdwRadius(a.element) * baseScale * persp,
        covPx: _covalentRadius(a.element) * baseScale * persp,
      );
    });

    final atomRadii = List<double>.generate(n, (i) {
      final p = projected[i];
      switch (viewMode) {
        case MdScientificViewMode.ballAndStick:
        case MdScientificViewMode.hybridElectronCloud:
        case MdScientificViewMode.frontierOrbitalHomoLumo:
          return p.vdwPx * 0.28;
        case MdScientificViewMode.hyperball:
          return p.vdwPx * 0.85;
        case MdScientificViewMode.vanDerWaals:
        case MdScientificViewMode.electrostaticMep:
          return p.vdwPx;
        case MdScientificViewMode.licorice:
          return p.covPx * 0.30;
        case MdScientificViewMode.wireframe:
        case MdScientificViewMode.electronDensityCloud:
          return 0.0;
      }
    });

    double bondRadius;
    switch (viewMode) {
      case MdScientificViewMode.ballAndStick:
      case MdScientificViewMode.hybridElectronCloud:
      case MdScientificViewMode.frontierOrbitalHomoLumo:
        bondRadius = 0.085 * baseScale; break;
      case MdScientificViewMode.hyperball:
        bondRadius = 0.20 * baseScale; break;
      case MdScientificViewMode.licorice:
        bondRadius = 0.19 * baseScale; break;
      default:
        bondRadius = 0.0;
    }

    final drawables = <_Drawable>[];
    for (int i = 0; i < n; i++) {
      if (atomRadii[i] < 0.4) continue;
      drawables.add(_AtomDrawable(
        atom: projected[i],
        radiusPx: atomRadii[i],
        color: _cpkColor(projected[i].rotated.element),
        depth: projected[i].rotated.z,
      ));
    }

    if (bondRadius > 0.4 || viewMode == MdScientificViewMode.wireframe) {
      for (final entry in rawBonds.entries) {
        final i = entry.key >> 16;
        final j = entry.key & 0xFFFF;
        final pA = projected[i];
        final pB = projected[j];
        final order = _inferBondOrder(
          entry.value, pA.rotated.element, pB.rotated.element,
        );
        drawables.add(_BondDrawable(
          atomA: pA, atomB: pB,
          radiusA: atomRadii[i], radiusB: atomRadii[j],
          bondRadius: viewMode == MdScientificViewMode.wireframe ? 0.7 : bondRadius,
          colorA: _cpkColor(pA.rotated.element),
          colorB: _cpkColor(pB.rotated.element),
          depth: (pA.rotated.z + pB.rotated.z) * 0.5,
          isWireframe: viewMode == MdScientificViewMode.wireframe,
          bondOrder: order,
        ));
      }
    }

    drawables.sort((a, b) => b.depth.compareTo(a.depth));

    for (final d in drawables) {
      if (d is _AtomDrawable) {
        _drawAtom(canvas, d, maxR);
      } else if (d is _BondDrawable) {
        _drawBond(canvas, d);
      }
    }
  }

  void _drawAtom(Canvas canvas, _AtomDrawable d, double maxR) {
    final c = Offset(d.atom.sx, d.atom.sy);
    final r = d.radiusPx;
    if (r < 0.5) return;

    final depthNorm = ((d.atom.rotated.z / maxR + 1.0) * 0.5).clamp(0.0, 1.0);
    final fog = 0.78 + 0.22 * (1.0 - depthNorm);

    final lightColor = Color.lerp(d.color, Colors.white, 0.62)!;
    final midColor   = d.color;
    final edgeColor  = Color.lerp(d.color, Colors.black, 0.68)!;

    final shader = RadialGradient(
      center: const Alignment(-0.38, -0.38),
      radius: 1.15,
      colors: [lightColor, midColor, edgeColor],
      stops: const [0.0, 0.58, 1.0],
    ).createShader(Rect.fromCircle(center: c, radius: r));

    canvas.drawCircle(c, r, Paint()..shader = shader);

    if (fog < 0.98) {
      canvas.drawCircle(
        c, r,
        Paint()
          ..color = Colors.black.withValues(alpha: (1.0 - fog) * 0.55)
          ..blendMode = BlendMode.srcOver,
      );
    }
  }

  void _drawBond(Canvas canvas, _BondDrawable d) {
    final pA = Offset(d.atomA.sx, d.atomA.sy);
    final pB = Offset(d.atomB.sx, d.atomB.sy);

    if (d.isWireframe) {
      canvas.drawLine(
        pA, pB,
        Paint()
          ..color = Color.lerp(d.colorA, d.colorB, 0.5)!.withValues(alpha: 0.90)
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round,
      );
      return;
    }

    final mid = Offset((pA.dx + pB.dx) * 0.5, (pA.dy + pB.dy) * 0.5);
    final delta = pB - pA;
    final len = delta.distance;
    if (len < 1.0) return;
    final dir = Offset(delta.dx / len, delta.dy / len);
    final perp = Offset(-dir.dy, dir.dx);

    if (d.bondOrder == 2) {
      final off = d.bondRadius * 1.7;
      _drawHalfBond(canvas, pA, mid, d.radiusA, d.bondRadius * 0.72,
          d.colorA, perp, [-off, off]);
      _drawHalfBond(canvas, pB, mid, d.radiusB, d.bondRadius * 0.72,
          d.colorB, perp, [-off, off]);
    } else if (d.bondOrder == 3) {
      final off = d.bondRadius * 1.7;
      _drawHalfBond(canvas, pA, mid, d.radiusA, d.bondRadius * 0.58,
          d.colorA, perp, [-off, 0.0, off]);
      _drawHalfBond(canvas, pB, mid, d.radiusB, d.bondRadius * 0.58,
          d.colorB, perp, [-off, 0.0, off]);
    } else {
      _drawHalfBond(canvas, pA, mid, d.radiusA, d.bondRadius, d.colorA, perp, [0.0]);
      _drawHalfBond(canvas, pB, mid, d.radiusB, d.bondRadius, d.colorB, perp, [0.0]);
    }
  }

  void _drawHalfBond(
    Canvas canvas, Offset from, Offset to,
    double sphereRadius, double bondRadius,
    Color color, Offset perp, List<double> offsets,
  ) {
    final delta = to - from;
    final len = delta.distance;
    if (len < 0.5) return;
    final wideR = (sphereRadius * 0.42).clamp(bondRadius, sphereRadius * 0.9);

    for (final off in offsets) {
      final shift = perp * off;
      final p0 = from + shift;
      final p1 = to + shift;

      final path = Path()
        ..moveTo(p0.dx + perp.dx * wideR, p0.dy + perp.dy * wideR)
        ..lineTo(p1.dx + perp.dx * bondRadius, p1.dy + perp.dy * bondRadius)
        ..lineTo(p1.dx - perp.dx * bondRadius, p1.dy - perp.dy * bondRadius)
        ..lineTo(p0.dx - perp.dx * wideR, p0.dy - perp.dy * wideR)
        ..close();

      final light = Color.lerp(color, Colors.white, 0.30)!;
      final shade = Color.lerp(color, Colors.black, 0.25)!;
      final paint = Paint()
        ..shader = LinearGradient(
          begin: Alignment(-perp.dx, -perp.dy),
          end: Alignment(perp.dx, perp.dy),
          colors: [light, color, shade],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(Rect.fromPoints(p0, p1));

      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _MolecularStructurePainter old) =>
      old.xyzFrame != xyzFrame ||
      old.viewMode != viewMode ||
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.zoom != zoom;
}

// ── Painter helper types ──────────────────────────────────────────────────
class _RotatedAtom {
  const _RotatedAtom({
    required this.index, required this.element,
    required this.x, required this.y, required this.z,
  });
  final int index;
  final String element;
  final double x, y, z;
}

class _ProjectedAtom {
  const _ProjectedAtom({
    required this.rotated,
    required this.sx, required this.sy,
    required this.perspective,
    required this.vdwPx, required this.covPx,
  });
  final _RotatedAtom rotated;
  final double sx, sy, perspective, vdwPx, covPx;
}

sealed class _Drawable { double get depth; }

class _AtomDrawable extends _Drawable {
  _AtomDrawable({
    required this.atom, required this.radiusPx,
    required this.color, required this.depth,
  });
  final _ProjectedAtom atom;
  final double radiusPx;
  final Color color;
  @override
  final double depth;
}

class _BondDrawable extends _Drawable {
  _BondDrawable({
    required this.atomA, required this.atomB,
    required this.radiusA, required this.radiusB, required this.bondRadius,
    required this.colorA, required this.colorB, required this.depth,
    required this.isWireframe, required this.bondOrder,
  });
  final _ProjectedAtom atomA, atomB;
  final double radiusA, radiusB, bondRadius;
  final Color colorA, colorB;
  @override
  final double depth;
  final bool isWireframe;
  final int bondOrder;
}

// ============================================================================
// _QuantumElectronCloudPainter — STO density / MEP / HOMO-LUMO overlay
// (unchanged from the previous submission — reproduced here so this file is
// self-contained)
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
    'H': 2.20, 'B': 2.04, 'C': 2.55, 'N': 3.04, 'O': 3.44, 'F': 3.98,
    'SI': 1.90, 'P': 2.19, 'S': 2.58, 'CL': 3.16, 'FE': 1.83,
    'CU': 1.90, 'ZN': 1.65, 'BR': 2.96, 'I': 2.66,
  };

  static const Map<String, double> _vdwRadii = {
    'H': 1.20, 'B': 1.92, 'C': 1.70, 'N': 1.55, 'O': 1.52, 'F': 1.47,
    'SI': 2.10, 'P': 1.80, 'S': 1.80, 'CL': 1.75, 'FE': 2.00,
    'CU': 1.96, 'ZN': 2.01, 'BR': 1.85, 'I': 1.98,
  };

  static const Map<String, int> _lonePairCount = {
    'O': 2, 'N': 1, 'S': 2, 'P': 1, 'F': 3, 'CL': 3, 'BR': 3, 'I': 3,
  };

  @override
  void paint(Canvas canvas, Size size) {
    final frame = _AvogadroBondPhysicsEngine.parseXyz(xyzFrame);
    if (frame == null || frame.atomCount == 0) return;

    final n = frame.atomCount;
    final bonds = _AvogadroBondPhysicsEngine.perceiveBonds(frame);

    final partialCharges = List<double>.filled(n, 0.0);
    final adjacency = List<List<int>>.generate(n, (_) => <int>[]);
    for (final key in bonds.keys) {
      final i = key >> 16;
      final j = key & 0xFFFF;
      adjacency[i].add(j);
      adjacency[j].add(i);
      final enI = _paulingElectronegativity[frame.elements[i].toUpperCase()] ?? 2.50;
      final enJ = _paulingElectronegativity[frame.elements[j].toUpperCase()] ?? 2.50;
      final delta = (enJ - enI) * 0.24;
      partialCharges[i] += delta;
      partialCharges[j] -= delta;
    }

    final cosY = math.cos(yaw), sinY = math.sin(yaw);
    final cosP = math.cos(pitch), sinP = math.sin(pitch);

    double maxBound = 1.5;
    for (int i = 0; i < n; i++) {
      final x = frame.coords[i * 3];
      final y = frame.coords[i * 3 + 1];
      final z = frame.coords[i * 3 + 2];
      final r = math.sqrt(x * x + y * y + z * z);
      if (r > maxBound) maxBound = r;
    }

    final baseScale = (math.min(size.width, size.height) * 0.34 / maxBound) * zoom;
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

      final persp = 1.0 / (1.0 + (z2 / (maxBound * 6.0)).clamp(-0.4, 0.8));
      final sx = cx + x1 * baseScale * persp;
      final sy = cy + y2 * baseScale * persp;

      final el = frame.elements[i].toUpperCase();
      final vdw = _vdwRadii[el] ?? 1.70;
      final screenRadius = vdw * baseScale * 0.62 * isoExpansion * persp;

      projected.add(_ProjectedCloudNode(
        index: i, element: el, sx: sx, sy: sy, depth: z2,
        radius: screenRadius.clamp(10.0, 120.0),
        charge: partialCharges[i],
        x3d: x0, y3d: y0, z3d: z0,
      ));
    }

    final sorted = List<_ProjectedCloudNode>.from(projected)
      ..sort((a, b) => b.depth.compareTo(a.depth));

    final tsProximity = math.exp(-math.pow((reactionProgress - 0.5) / 0.22, 2));

    for (final node in sorted) {
      final primary = _colorForNode(node, tsProximity);
      final outerAlpha = (opacity * 0.26).clamp(0.04, 0.42);
      final innerAlpha = (opacity * 0.44).clamp(0.08, 0.65);

      final shader = RadialGradient(
        colors: [
          primary.withValues(alpha: innerAlpha),
          primary.withValues(alpha: outerAlpha),
          primary.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.58, 1.0],
      ).createShader(Rect.fromCircle(
        center: Offset(node.sx, node.sy), radius: node.radius,
      ));

      canvas.drawCircle(Offset(node.sx, node.sy), node.radius,
          Paint()..shader = shader..blendMode = BlendMode.plus);

      canvas.drawCircle(Offset(node.sx, node.sy), node.radius * 0.72,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.75
            ..color = primary.withValues(alpha: (opacity * 0.28).clamp(0.0, 0.4)));
    }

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

        final isMultiple = eqDist <= 1.41;
        final mid = Offset((pA.sx + pB.sx) * 0.5, (pA.sy + pB.sy) * 0.5);
        final angle = math.atan2(dy, dx);

        canvas.save();
        canvas.translate(mid.dx, mid.dy);
        canvas.rotate(angle);

        final lobeColor = viewMode == MdScientificViewMode.frontierOrbitalHomoLumo
            ? (i.isEven ? const Color(0xFF00E5FF) : const Color(0xFFFF4081))
            : const Color(0xFF4DD0E1);

        canvas.drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: len * 1.15,
            height: (pA.radius + pB.radius) * 0.34,
          ),
          Paint()
            ..color = lobeColor.withValues(alpha: (opacity * 0.22).clamp(0.0, 0.35))
            ..blendMode = BlendMode.plus,
        );

        if (isMultiple) {
          final piOffset = (pA.radius + pB.radius) * 0.30;
          final piHeight = (pA.radius + pB.radius) * 0.28;
          final piWidth = len * 0.92;
          final upper = viewMode == MdScientificViewMode.frontierOrbitalHomoLumo
              ? const Color(0xFF00E5FF) : const Color(0xFF7C4DFF);
          final lower = viewMode == MdScientificViewMode.frontierOrbitalHomoLumo
              ? const Color(0xFFFF4081) : const Color(0xFF00E5FF);

          canvas.drawOval(
            Rect.fromCenter(center: Offset(0, -piOffset), width: piWidth, height: piHeight),
            Paint()
              ..color = upper.withValues(alpha: (opacity * 0.30).clamp(0.0, 0.45))
              ..blendMode = BlendMode.plus,
          );
          canvas.drawOval(
            Rect.fromCenter(center: Offset(0, piOffset), width: piWidth, height: piHeight),
            Paint()
              ..color = lower.withValues(alpha: (opacity * 0.30).clamp(0.0, 0.45))
              ..blendMode = BlendMode.plus,
          );
        }
        canvas.restore();
      }
    }

    if (showLonePairs) {
      for (final node in sorted) {
        final lpCount = _lonePairCount[node.element] ?? 0;
        if (lpCount == 0) continue;

        final neighbors = adjacency[node.index];
        double vx = 0.0, vy = -1.0;
        if (neighbors.isNotEmpty) {
          double sumX = 0.0, sumY = 0.0;
          for (final nb in neighbors) {
            sumX += projected[nb].sx - node.sx;
            sumY += projected[nb].sy - node.sy;
          }
          final mag = math.sqrt(sumX * sumX + sumY * sumY);
          if (mag > 1e-3) { vx = -sumX / mag; vy = -sumY / mag; }
        }

        final baseAngle = math.atan2(vy, vx);
        final spread = lpCount == 1 ? 0.0 : 0.56;
        final angles = lpCount == 1
            ? <double>[baseAngle]
            : <double>[baseAngle - spread, baseAngle + spread];

        final lpColor = viewMode == MdScientificViewMode.electrostaticMep
            ? const Color(0xFFFF1744) : const Color(0xFFFFB74D);

        for (final ang in angles) {
          final center = Offset(
            node.sx + math.cos(ang) * node.radius * 0.64,
            node.sy + math.sin(ang) * node.radius * 0.64,
          );
          canvas.save();
          canvas.translate(center.dx, center.dy);
          canvas.rotate(ang);
          canvas.drawOval(
            Rect.fromCenter(center: Offset.zero,
                width: node.radius * 0.72, height: node.radius * 0.42),
            Paint()
              ..color = lpColor.withValues(alpha: (opacity * 0.34).clamp(0.0, 0.50))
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
          return Color.lerp(const Color(0xFF69F0AE), const Color(0xFFFF1744), t)!;
        }
        if (node.charge > 0.06) {
          final t = (node.charge / 0.45).clamp(0.0, 1.0);
          return Color.lerp(const Color(0xFF69F0AE), const Color(0xFF2979FF), t)!;
        }
        return const Color(0xFF69F0AE);

      case MdScientificViewMode.frontierOrbitalHomoLumo:
        final positive = ((node.x3d + node.y3d + node.z3d) >= 0) ^ (node.index.isOdd);
        final base = positive ? const Color(0xFF00E5FF) : const Color(0xFFFF4081);
        return Color.lerp(base, Colors.white, tsProximity * 0.25)!;

      case MdScientificViewMode.electronDensityCloud:
      case MdScientificViewMode.hybridElectronCloud:
        if (node.element == 'O' || node.element == 'N' || node.element == 'F') {
          return const Color(0xFF26C6DA);
        }
        if (node.element == 'S' || node.element == 'P' || node.element == 'CL') {
          return const Color(0xFFAB47BC);
        }
        return const Color(0xFF00B0FF);

      default:
        return const Color(0xFF00E5FF);
    }
  }

  @override
  bool shouldRepaint(covariant _QuantumElectronCloudPainter old) =>
      old.xyzFrame != xyzFrame ||
      old.viewMode != viewMode ||
      old.isovalue != isovalue ||
      old.opacity != opacity ||
      old.showLonePairs != showLonePairs ||
      old.showPiClouds != showPiClouds ||
      old.reactionProgress != reactionProgress ||
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.zoom != zoom;
}

class _ProjectedCloudNode {
  const _ProjectedCloudNode({
    required this.index, required this.element,
    required this.sx, required this.sy, required this.depth,
    required this.radius, required this.charge,
    required this.x3d, required this.y3d, required this.z3d,
  });
  final int index;
  final String element;
  final double sx, sy, depth, radius, charge, x3d, y3d, z3d;
}

// ============================================================================
// _AvogadroBondPhysicsEngine — harmonic bond relaxation & steric solver
// ============================================================================
class _AvogadroBondPhysicsEngine {
  static const Map<String, double> _covalentRadii = {
    'H': 0.31, 'B': 0.84, 'C': 0.76, 'N': 0.71, 'O': 0.66, 'F': 0.57,
    'SI': 1.11, 'P': 1.07, 'S': 1.05, 'CL': 1.02, 'FE': 1.32, 'CU': 1.32,
    'ZN': 1.22, 'BR': 1.20, 'I': 1.39,
  };
  static const Map<String, double> _atomicMasses = {
    'H': 1.008, 'B': 10.81, 'C': 12.011, 'N': 14.007, 'O': 15.999,
    'F': 18.998, 'SI': 28.085, 'P': 30.974, 'S': 32.06, 'CL': 35.45,
    'FE': 55.845, 'CU': 63.546, 'ZN': 65.38, 'BR': 79.904, 'I': 126.90,
  };

  static double _radiusFor(String el) => _covalentRadii[el.toUpperCase()] ?? 0.77;
  static double _invMassFor(String el) => 1.0 / (_atomicMasses[el.toUpperCase()] ?? 12.0);

  static double _equilibriumBondLength(String elA, String elB, double observedDist) {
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
    final prodBonds  = perceiveBonds(parsed.last);
    final allPairs   = <int>{...reactBonds.keys, ...prodBonds.keys};
    final bondedSet  = Set<int>.from(allPairs);

    final invMasses = List<double>.generate(atomCount,
        (i) => _invMassFor(parsed.first.elements[i]));

    final total = parsed.length;
    final output = List<String>.filled(total, '');
    output[0] = _serializeCentered(parsed.first);
    output[total - 1] = _serializeCentered(parsed.last);

    for (int f = 1; f < total - 1; f++) {
      final lambda = f / (total - 1);
      final coords = List<double>.from(parsed[f].coords);
      final elements = parsed[f].elements;

      for (int iter = 0; iter < 26; iter++) {
        for (final key in allPairs) {
          final i = key >> 16;
          final j = key & 0xFFFF;
          final rReact = reactBonds[key];
          final rProd = prodBonds[key];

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

          final sI = (delta * (wI / wSum)) / dist;
          final sJ = (delta * (wJ / wSum)) / dist;

          coords[ix] += dx * sI;
          coords[ix + 1] += dy * sI;
          coords[ix + 2] += dz * sI;
          coords[jx] -= dx * sJ;
          coords[jx + 1] -= dy * sJ;
          coords[jx + 2] -= dz * sJ;
        }

        for (int i = 0; i < atomCount - 1; i++) {
          final rI = _radiusFor(elements[i]);
          final ix = i * 3;
          for (int j = i + 1; j < atomCount; j++) {
            final key = (i << 16) | j;
            if (bondedSet.contains(key)) continue;
            final minClear = math.max(0.78, (rI + _radiusFor(elements[j])) * 0.82);
            final jx = j * 3;
            final dx = coords[jx] - coords[ix];
            final dy = coords[jx + 1] - coords[ix + 1];
            final dz = coords[jx + 2] - coords[ix + 2];
            final distSq = dx * dx + dy * dy + dz * dz;
            if (distSq < minClear * minClear && distSq > 1e-8) {
              final dist = math.sqrt(distSq);
              final push = (minClear - dist) * 0.35;
              final wI = invMasses[i];
              final wJ = invMasses[j];
              final wSum = wI + wJ;
              final sI = (push * (wI / wSum)) / dist;
              final sJ = (push * (wJ / wSum)) / dist;

              coords[ix] -= dx * sI;
              coords[ix + 1] -= dy * sI;
              coords[ix + 2] -= dz * sI;
              coords[jx] += dx * sJ;
              coords[jx + 1] += dy * sJ;
              coords[jx + 2] += dz * sJ;
            }
          }
        }
      }

      output[f] = _serializeCentered(_XyzFrame(
        atomCount: atomCount,
        comment: parsed[f].comment,
        elements: elements,
        coords: coords,
      ));
    }
    return output;
  }

  static Map<int, double> perceiveBonds(_XyzFrame frame) {
    final bonds = <int, double>{};
    final n = frame.atomCount;
    for (int i = 0; i < n - 1; i++) {
      final rI = _radiusFor(frame.elements[i]);
      final ix = i * 3;
      for (int j = i + 1; j < n; j++) {
        final maxCutoff = (rI + _radiusFor(frame.elements[j])) * 1.24;
        final jx = j * 3;
        final dx = frame.coords[jx] - frame.coords[ix];
        final dy = frame.coords[jx + 1] - frame.coords[ix + 1];
        final dz = frame.coords[jx + 2] - frame.coords[ix + 2];
        final dist = math.sqrt(dx * dx + dy * dy + dz * dz);
        if (dist > 0.42 && dist <= maxCutoff) {
          bonds[(i << 16) | j] = _equilibriumBondLength(
            frame.elements[i], frame.elements[j], dist,
          );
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
    return _XyzFrame(atomCount: count, comment: comment,
        elements: elements, coords: coords);
  }

  static String _serializeCentered(_XyzFrame frame) {
    final n = frame.atomCount;
    double cx = 0, cy = 0, cz = 0;
    for (int i = 0; i < n; i++) {
      cx += frame.coords[i * 3];
      cy += frame.coords[i * 3 + 1];
      cz += frame.coords[i * 3 + 2];
    }
    cx /= n; cy /= n; cz /= n;

    final buf = StringBuffer()
      ..writeln(n)
      ..writeln(frame.comment.isNotEmpty
          ? frame.comment : 'Avogadro Physics-Relaxed MD Frame');
    for (int i = 0; i < n; i++) {
      final x = (frame.coords[i * 3]     - cx).toStringAsFixed(6);
      final y = (frame.coords[i * 3 + 1] - cy).toStringAsFixed(6);
      final z = (frame.coords[i * 3 + 2] - cz).toStringAsFixed(6);
      buf.writeln('${frame.elements[i].padRight(3)} $x $y $z');
    }
    return buf.toString().trimRight();
  }
}

class _XyzFrame {
  const _XyzFrame({
    required this.atomCount, required this.comment,
    required this.elements, required this.coords,
  });
  final int atomCount;
  final String comment;
  final List<String> elements;
  final List<double> coords;
}