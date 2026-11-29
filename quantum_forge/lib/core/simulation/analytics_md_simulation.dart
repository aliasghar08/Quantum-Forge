// ============================================================================
// AnalyticsMdSimulation — Unified OOP Controller & View Pair
// ----------------------------------------------------------------------------
// Encapsulates 3D molecular dynamics & reaction mechanism simulation into a
// single self-contained Controller + View pair.
//
// Guarantees identical:
//   * Relaxed base pacing (2600 ms / playbackSpeed, default 0.5x)
//   * 61-frame standard / 121-frame HD Catmull-Rom spline smoothing
//   * Bounded BoxConstraints + ClipRect container framing (no 30+ atom overflow)
//   * Synchronized UI controls across Analytics, Home, and Reaction Detail.
// ============================================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:quantum_forge/core/utils/trajectory_interpolator.dart';
import 'package:quantum_forge/core/widgets/ngl/avogadro_geometry.dart';
import 'package:quantum_forge/core/widgets/reaction_animation_widget.dart';
import 'package:quantum_forge/core/widgets/locked_animation_placeholder.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_templates.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_preview_trajectory_generator.dart';
import 'package:quantum_forge/features/reaction_runner/data/models/reaction_models.dart'
    hide ReactionTemplate;

/// Encapsulated OOP Controller for 3D MD & Reaction Mechanism Simulations.
///
/// Implements ChangeNotifier to notify views of frame advancement, playback
/// toggles, speed adjustments, and representation changes.
class AnalyticsMdSimulationController extends ChangeNotifier {
  /// Analytics base step duration (relaxed pacing for scientific inspection).
  static const int baseStepDurationMs = 2600;

  // ── Private Encapsulated State ─────────────────────────────────────────────
  List<String> _rawFrames = const [];
  List<double> _rawEnergyProfile = const [];
  List<double>? _energyProfileEv;
  int? _maxEnergyIndex;
  String? _reactionTitle;
  String? _reactionSubtitle;

  int _currentIndex = 0;
  bool _isPlaying = true;
  double _playbackSpeed = 0.5; // Default 0.5x relaxed pacing
  bool _isHdSmooth = false; // 61-frame (false) vs 121-frame (true) Catmull-Rom spline
  AvogadroDisplayType _representationMode = AvogadroDisplayType.ballAndStick;
  bool _showBondNumbers = false;
  bool _autoRotate = true;

  Timer? _timer;
  int _cameraResetTrigger = 0;

  // Cached interpolated frames & energies
  List<String> _cachedEffectiveFrames = const [];
  List<double> _cachedEffectiveEnergies = const [];
  bool _cacheDirty = true;

  // ── Constructor ────────────────────────────────────────────────────────────
  AnalyticsMdSimulationController({
    List<String>? initialFrames,
    List<double>? initialEnergyProfile,
    List<double>? initialEnergyProfileEv,
    int? initialMaxEnergyIndex,
    String? title,
    String? subtitle,
    bool autoPlay = true,
    double initialPlaybackSpeed = 0.5,
    bool initialHdSmooth = false,
    AvogadroDisplayType initialDisplayType = AvogadroDisplayType.ballAndStick,
    bool initialShowBondNumbers = false,
    bool initialAutoRotate = true,
  })  : _rawFrames = initialFrames ?? const [],
        _rawEnergyProfile = initialEnergyProfile ?? const [],
        _energyProfileEv = initialEnergyProfileEv,
        _maxEnergyIndex = initialMaxEnergyIndex,
        _reactionTitle = title,
        _reactionSubtitle = subtitle,
        _isPlaying = autoPlay,
        _playbackSpeed = initialPlaybackSpeed,
        _isHdSmooth = initialHdSmooth,
        _representationMode = initialDisplayType,
        _showBondNumbers = initialShowBondNumbers,
        _autoRotate = initialAutoRotate {
    _invalidateCache();
    if (_isPlaying && effectiveFrames.isNotEmpty) {
      _rescheduleTimer();
    }
  }

  // ── Public Getters ─────────────────────────────────────────────────────────
  int get currentIndex => _currentIndex;
  int get currentFrameIndex => _currentIndex;
  bool get isPlaying => _isPlaying;
  double get playbackSpeed => _playbackSpeed;
  bool get isHdSmooth => _isHdSmooth;
  AvogadroDisplayType get representationMode => _representationMode;
  bool get showBondNumbers => _showBondNumbers;
  bool get autoRotate => _autoRotate;
  int get cameraResetTrigger => _cameraResetTrigger;
  String? get reactionTitle => _reactionTitle;
  String? get reactionSubtitle => _reactionSubtitle;
  List<double>? get energyProfileEv => _energyProfileEv;

  /// Effective trajectory frames, smoothed to 61 or 121 frames via Catmull-Rom spline.
  List<String> get effectiveFrames {
    if (_cacheDirty) {
      _rebuildCache();
    }
    return _cachedEffectiveFrames;
  }

  /// Alias for effective frames.
  List<String> get frames => effectiveFrames;
  List<String> get trajectoryFrames => effectiveFrames;

  /// Effective energy profile interpolated to match [effectiveFrames].
  List<double> get effectiveEnergyProfile {
    if (_cacheDirty) {
      _rebuildCache();
    }
    return _cachedEffectiveEnergies;
  }

  List<double> get energyProfile => effectiveEnergyProfile;

  int get totalFrames => effectiveFrames.length;

  int get effectiveMaxEnergyIndex {
    if (_maxEnergyIndex != null && _rawFrames.isNotEmpty && effectiveFrames.isNotEmpty) {
      return (_maxEnergyIndex! * effectiveFrames.length ~/ _rawFrames.length)
          .clamp(0, effectiveFrames.length - 1);
    }
    return effectiveFrames.isEmpty ? 0 : effectiveFrames.length ~/ 2;
  }

  int get effectiveFps => _isHdSmooth ? 24 : 15;

  double get progress => totalFrames > 1
      ? _currentIndex.clamp(0, totalFrames - 1) / (totalFrames - 1)
      : 0.0;

  String? get currentXyz => effectiveFrames.isNotEmpty
      ? effectiveFrames[_currentIndex.clamp(0, effectiveFrames.length - 1)]
      : null;

  /// Semantic reaction stage derived from current frame index.
  String get currentStageLabel {
    if (totalFrames <= 1) return 'Equilibrium';
    final p = progress;
    if (p < 0.35) return 'Approach / Reactants';
    if (p <= 0.65) return 'Transition State (TS‡)';
    return 'Product Formation';
  }

  int get currentStageIndex {
    final p = progress;
    if (p < 0.35) return 0;
    if (p <= 0.65) return 1;
    return 2;
  }

  // ── Public Mutator Methods ─────────────────────────────────────────────────

  /// Loads new reaction trajectory and thermodynamic energy profile.
  void loadReaction({
    required List<String> frames,
    List<double>? energies,
    List<double>? energiesEv,
    int? maxEnergyIndex,
    String? title,
    String? subtitle,
    bool autoPlay = true,
  }) {
    _rawFrames = List.unmodifiable(frames);
    _rawEnergyProfile = energies != null ? List.unmodifiable(energies) : const [];
    _energyProfileEv = energiesEv != null ? List.unmodifiable(energiesEv) : null;
    _maxEnergyIndex = maxEnergyIndex;
    if (title != null) _reactionTitle = title;
    if (subtitle != null) _reactionSubtitle = subtitle;

    _currentIndex = 0;
    _invalidateCache();
    _isPlaying = autoPlay;

    if (_isPlaying && effectiveFrames.isNotEmpty) {
      _rescheduleTimer();
    } else {
      _timer?.cancel();
    }
    notifyListeners();
  }

  /// Convenience loader from a standard [ReactionTemplate].
  void loadFromTemplate(ReactionTemplate template, {int frameCount = 61, bool autoPlay = true}) {
    final trajectory = ReactionPreviewTrajectoryGenerator.generateTrajectory(
      template,
      frameCount: frameCount,
    );
    final energies = ReactionPreviewTrajectoryGenerator.generateEnergyProfile(
      template.referenceEa,
      frameCount: frameCount,
    );
    loadReaction(
      frames: trajectory,
      energies: energies,
      maxEnergyIndex: frameCount ~/ 2,
      title: template.name,
      subtitle: template.description,
      autoPlay: autoPlay,
    );
  }

  /// Convenience loader from a [ReactionStatusResponse].
  void loadFromStatus(ReactionStatusResponse status, {bool autoPlay = true}) {
    loadReaction(
      frames: status.trajectoryFrames ?? const [],
      energies: status.energyProfile,
      energiesEv: status.energyProfileEv,
      maxEnergyIndex: status.maxEnergyIndex,
      title: status.reactionName,
      subtitle: status.message,
      autoPlay: autoPlay,
    );
  }

  /// Starts or resumes simulation playback.
  void play() {
    if (_isPlaying) return;
    _isPlaying = true;
    _rescheduleTimer();
    notifyListeners();
  }

  /// Pauses simulation playback.
  void pause() {
    if (!_isPlaying) return;
    _isPlaying = false;
    _timer?.cancel();
    notifyListeners();
  }

  /// Toggles simulation between play and pause.
  void togglePlayPause() => _isPlaying ? pause() : play();

  /// Updates playback speed multiplier (e.g. 0.25x, 0.5x, 1.0x, 2.0x).
  void setPlaybackSpeed(double speed) {
    if ((_playbackSpeed - speed).abs() < 0.001) return;
    _playbackSpeed = speed.clamp(0.1, 5.0);
    if (_isPlaying) {
      _rescheduleTimer();
    }
    notifyListeners();
  }

  /// Advances to the next trajectory frame.
  void stepNext() {
    if (effectiveFrames.isEmpty) return;
    pause();
    _currentIndex = (_currentIndex + 1) % effectiveFrames.length;
    notifyListeners();
  }

  /// Steps backwards to the previous trajectory frame.
  void stepPrevious() {
    if (effectiveFrames.isEmpty) return;
    pause();
    _currentIndex = (_currentIndex - 1 + effectiveFrames.length) % effectiveFrames.length;
    notifyListeners();
  }

  /// Seeks to a specific 0-based frame index.
  void seekToFrame(int frame) {
    if (effectiveFrames.isEmpty) return;
    _currentIndex = frame.clamp(0, effectiveFrames.length - 1);
    notifyListeners();
  }

  /// Jumps to a semantic stage: 0 = Reactants, 1 = Transition State, 2 = Products.
  void seekToStage(int stage) {
    if (effectiveFrames.isEmpty) return;
    pause();
    if (stage <= 0) {
      _currentIndex = 0;
    } else if (stage == 1) {
      _currentIndex = effectiveMaxEnergyIndex;
    } else {
      _currentIndex = effectiveFrames.length - 1;
    }
    notifyListeners();
  }

  /// Toggles between 61-frame standard and 121-frame HD Catmull-Rom spline smoothing.
  void toggleHdSmooth() {
    setHdSmooth(!_isHdSmooth);
  }

  /// Explicitly sets HD Catmull-Rom spline smoothing mode.
  void setHdSmooth(bool smooth) {
    if (_isHdSmooth == smooth) return;
    final oldTotal = effectiveFrames.length;
    _isHdSmooth = smooth;
    _invalidateCache();
    final newTotal = effectiveFrames.length;

    // Preserve proportional progress across frame count change
    if (oldTotal > 1 && newTotal > 1) {
      _currentIndex = (_currentIndex * (newTotal - 1) ~/ (oldTotal - 1)).clamp(0, newTotal - 1);
    }
    if (_isPlaying) {
      _rescheduleTimer();
    }
    notifyListeners();
  }

  /// Updates 3D representation mode (Ball & Stick, Spacefill, Licorice, etc.).
  void setRepresentationMode(AvogadroDisplayType mode) {
    if (_representationMode == mode) return;
    _representationMode = mode;
    notifyListeners();
  }

  /// Toggles bond numbering overlay in 3D canvas.
  void toggleBondNumbers() {
    setShowBondNumbers(!_showBondNumbers);
  }

  void setShowBondNumbers(bool show) {
    if (_showBondNumbers == show) return;
    _showBondNumbers = show;
    notifyListeners();
  }

  /// Toggles camera auto-rotation.
  void toggleAutoRotate() {
    setAutoRotate(!_autoRotate);
  }

  void setAutoRotate(bool rotate) {
    if (_autoRotate == rotate) return;
    _autoRotate = rotate;
    notifyListeners();
  }

  /// Resets the 3D camera to auto-view bounding sphere framing.
  void resetCamera() {
    _cameraResetTrigger++;
    notifyListeners();
  }

  // ── Private Internal Helpers ───────────────────────────────────────────────

  void _invalidateCache() {
    _cacheDirty = true;
  }

  void _rebuildCache() {
    final targetCount = _isHdSmooth ? 121 : 61;
    if (_rawFrames.length >= 2) {
      _cachedEffectiveFrames = TrajectoryInterpolator.interpolateToCount(
        _rawFrames,
        targetCount: targetCount,
      );
    } else {
      _cachedEffectiveFrames = _rawFrames;
    }

    if (_rawFrames.length >= 2 && _rawEnergyProfile.isNotEmpty) {
      _cachedEffectiveEnergies = TrajectoryInterpolator.interpolateEnergiesToCount(
            _rawEnergyProfile,
            targetCount: _cachedEffectiveFrames.length,
          ) ??
          _rawEnergyProfile;
    } else {
      _cachedEffectiveEnergies = _rawEnergyProfile;
    }

    if (_cachedEffectiveFrames.isNotEmpty && _currentIndex >= _cachedEffectiveFrames.length) {
      _currentIndex = _cachedEffectiveFrames.length - 1;
    }
    _cacheDirty = false;
  }

  void _rescheduleTimer() {
    _timer?.cancel();
    if (effectiveFrames.isEmpty) return;
    final intervalMs = (baseStepDurationMs / _playbackSpeed).round().clamp(10, 60000);
    _timer = Timer.periodic(Duration(milliseconds: intervalMs), (_) {
      if (effectiveFrames.isEmpty) return;
      _currentIndex = (_currentIndex + 1) % effectiveFrames.length;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// Unified OOP View for 3D MD & Reaction Mechanism Simulations.
///
/// Wraps [ReactionAnimationWidget] inside a bounded [BoxConstraints] + [ClipRect]
/// viewport with synchronized header controls (Play/Pause, Stage Stepper,
/// Speed chips, HD Smooth toggle, Representation Picker, Camera Reset).
class AnalyticsMdSimulationView extends StatelessWidget {
  /// The backing OOP simulation controller.
  final AnalyticsMdSimulationController controller;

  /// Viewport height (default: 460.0 px).
  final double height;

  /// Whether user has authorized access (shows [LockedAnimationPlaceholder] if false).
  final bool isUserAuthorized;

  /// Callback when an unauthorized user requests sign-in.
  final VoidCallback? onSignInRequested;

  /// Callback when user successfully signs in.
  final VoidCallback? onSignInSuccess;

  /// Whether to display the interactive simulation header toolbar.
  final bool showHeaderControls;

  const AnalyticsMdSimulationView({
    super.key,
    required this.controller,
    this.height = 460.0,
    this.isUserAuthorized = true,
    this.onSignInRequested,
    this.onSignInSuccess,
    this.showHeaderControls = true,
  });

  /// Factory constructor that loads from a [ReactionTemplate].
  static Widget fromReaction({
    Key? key,
    required ReactionTemplate template,
    double height = 460.0,
    bool isUserAuthorized = true,
    VoidCallback? onSignInRequested,
    VoidCallback? onSignInSuccess,
    bool showHeaderControls = true,
    bool autoPlay = true,
  }) {
    return _ReactionTemplateSimulationWrapper(
      key: key,
      template: template,
      height: height,
      isUserAuthorized: isUserAuthorized,
      onSignInRequested: onSignInRequested,
      onSignInSuccess: onSignInSuccess,
      showHeaderControls: showHeaderControls,
      autoPlay: autoPlay,
    );
  }

  /// Factory constructor that loads from a [ReactionStatusResponse].
  static Widget fromStatus({
    Key? key,
    required ReactionStatusResponse status,
    double height = 460.0,
    bool isUserAuthorized = true,
    VoidCallback? onSignInRequested,
    VoidCallback? onSignInSuccess,
    bool showHeaderControls = true,
    bool autoPlay = true,
  }) {
    return _ReactionStatusSimulationWrapper(
      key: key,
      status: status,
      height: height,
      isUserAuthorized: isUserAuthorized,
      onSignInRequested: onSignInRequested,
      onSignInSuccess: onSignInSuccess,
      showHeaderControls: showHeaderControls,
      autoPlay: autoPlay,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!isUserAuthorized) {
      return Container(
        height: height,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: LockedAnimationPlaceholder(
                title: '3D Reaction Simulation Locked',
                subtitle:
                    'Sign in with your researcher credentials to preview and step through full 3D reaction trajectories.',
                onSignInRequested: onSignInRequested,
                onSignInSuccess: onSignInSuccess,
              ),
            ),
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final frames = controller.effectiveFrames;
        final energies = controller.effectiveEnergyProfile;

        return SizedBox(
          height: height,
          width: double.infinity,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Unified Header Controls ──────────────────────────────────
                  if (showHeaderControls) _buildHeader(context),

                  // ── 3D Viewport Bounded Canvas ──────────────────────────────
                  Expanded(
                    child: ClipRect(
                      child: ReactionAnimationWidget(
                        key: ValueKey(
                          'qf_sim_${frames.length}_${controller.isHdSmooth}_'
                          '${controller.representationMode}_${controller.cameraResetTrigger}',
                        ),
                        trajectoryFrames: frames,
                        energyProfile: energies.isEmpty ? null : energies,
                        energyProfileEv: controller.energyProfileEv,
                        maxEnergyIndex: controller.effectiveMaxEnergyIndex,
                        frameRateOverride: controller.effectiveFps,
                        initialPlaybackSpeed: controller.playbackSpeed,
                        displayType: controller.representationMode,
                        dwellAtEndpoints: true,
                        dynamicBonding: true,
                        showBondNumbers: controller.showBondNumbers,
                        autoRotate: controller.autoRotate,
                        compactMode: false,
                        autoPlay: controller.isPlaying,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.15),
        border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.06))),
      ),
      child: Wrap(
        spacing: 8.0,
        runSpacing: 6.0,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Play / Pause + Stepper + Stage Label
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                onPressed: controller.togglePlayPause,
                icon: Icon(
                  controller.isPlaying
                      ? Icons.pause_circle_filled_rounded
                      : Icons.play_circle_fill_rounded,
                  color: const Color(0xFF00E676),
                  size: 22,
                ),
                tooltip: controller.isPlaying ? 'Pause Simulation' : 'Play Simulation',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
              const SizedBox(width: 8),

              // Stepper `< Stage >`
              IconButton(
                onPressed: controller.stepPrevious,
                icon: const Icon(Icons.skip_previous_rounded, size: 18, color: Colors.white70),
                tooltip: 'Previous Step',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
              const SizedBox(width: 4),

              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () {
                  final nextStage = (controller.currentStageIndex + 1) % 3;
                  controller.seekToStage(nextStage);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00E5FF).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    controller.currentStageLabel,
                    style: const TextStyle(
                      color: Color(0xFF00E5FF),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),

              IconButton(
                onPressed: controller.stepNext,
                icon: const Icon(Icons.skip_next_rounded, size: 18, color: Colors.white70),
                tooltip: 'Next Step',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),

          // Speed Multipliers
          Wrap(
            spacing: 4.0,
            children: [0.25, 0.5, 1.0, 2.0].map((s) {
              final isSel = (controller.playbackSpeed - s).abs() < 0.05;
              return InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: () => controller.setPlaybackSpeed(s),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: isSel
                        ? const Color(0xFF00E676).withValues(alpha: 0.25)
                        : Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: isSel ? const Color(0xFF00E676) : Colors.white12,
                    ),
                  ),
                  child: Text(
                    '${s}x',
                    style: TextStyle(
                      color: isSel ? const Color(0xFF00E676) : Colors.white60,
                      fontSize: 10,
                      fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),

          // HD Smooth (61F vs 121F Spline) Toggle
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: controller.toggleHdSmooth,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: controller.isHdSmooth
                    ? const Color(0xFFAB47BC).withValues(alpha: 0.25)
                    : Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: controller.isHdSmooth
                      ? const Color(0xFFAB47BC)
                      : Colors.white12,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 11,
                    color: controller.isHdSmooth ? const Color(0xFFAB47BC) : Colors.white54,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    controller.isHdSmooth ? 'HD 121F' : '61F Spline',
                    style: TextStyle(
                      color: controller.isHdSmooth ? const Color(0xFFAB47BC) : Colors.white70,
                      fontSize: 10.5,
                      fontWeight: controller.isHdSmooth ? FontWeight.bold : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Representation Mode Popup Menu
          PopupMenuButton<AvogadroDisplayType>(
            tooltip: '3D Representation Mode',
            initialValue: controller.representationMode,
            onSelected: controller.setRepresentationMode,
            color: const Color(0xFF161B22),
            itemBuilder: (context) {
              return AvogadroDisplayType.values.map((type) {
                return PopupMenuItem(
                  value: type,
                  child: Row(
                    children: [
                      Icon(
                        type == controller.representationMode
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 14,
                        color: type == controller.representationMode
                            ? const Color(0xFF00E5FF)
                            : Colors.white54,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        type.label,
                        style: TextStyle(
                          fontSize: 12,
                          color: type == controller.representationMode
                              ? const Color(0xFF00E5FF)
                              : Colors.white,
                          fontWeight: type == controller.representationMode
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.style_rounded, size: 12, color: Colors.white70),
                  const SizedBox(width: 4),
                  Text(
                    controller.representationMode.label,
                    style: const TextStyle(fontSize: 10.5, color: Colors.white70),
                  ),
                  const Icon(Icons.arrow_drop_down, size: 14, color: Colors.white54),
                ],
              ),
            ),
          ),

          // Reset Camera Button
          IconButton(
            onPressed: controller.resetCamera,
            icon: const Icon(Icons.center_focus_strong, size: 16, color: Colors.white70),
            tooltip: 'Reset Camera (AutoView Bounding Sphere)',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }
}

/// Internal stateful wrapper managing an [AnalyticsMdSimulationController] lifecycle
/// when initialized from a [ReactionTemplate].
class _ReactionTemplateSimulationWrapper extends StatefulWidget {
  final ReactionTemplate template;
  final double height;
  final bool isUserAuthorized;
  final VoidCallback? onSignInRequested;
  final VoidCallback? onSignInSuccess;
  final bool showHeaderControls;
  final bool autoPlay;

  const _ReactionTemplateSimulationWrapper({
    super.key,
    required this.template,
    required this.height,
    required this.isUserAuthorized,
    this.onSignInRequested,
    this.onSignInSuccess,
    this.showHeaderControls = true,
    this.autoPlay = true,
  });

  @override
  State<_ReactionTemplateSimulationWrapper> createState() =>
      _ReactionTemplateSimulationWrapperState();
}

class _ReactionTemplateSimulationWrapperState
    extends State<_ReactionTemplateSimulationWrapper> {
  late final AnalyticsMdSimulationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnalyticsMdSimulationController(autoPlay: widget.autoPlay);
    _controller.loadFromTemplate(widget.template, autoPlay: widget.autoPlay);
  }

  @override
  void didUpdateWidget(covariant _ReactionTemplateSimulationWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.template.id != widget.template.id) {
      _controller.loadFromTemplate(widget.template, autoPlay: widget.autoPlay);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnalyticsMdSimulationView(
      controller: _controller,
      height: widget.height,
      isUserAuthorized: widget.isUserAuthorized,
      onSignInRequested: widget.onSignInRequested,
      onSignInSuccess: widget.onSignInSuccess,
      showHeaderControls: widget.showHeaderControls,
    );
  }
}

/// Internal stateful wrapper managing an [AnalyticsMdSimulationController] lifecycle
/// when initialized from a [ReactionStatusResponse].
class _ReactionStatusSimulationWrapper extends StatefulWidget {
  final ReactionStatusResponse status;
  final double height;
  final bool isUserAuthorized;
  final VoidCallback? onSignInRequested;
  final VoidCallback? onSignInSuccess;
  final bool showHeaderControls;
  final bool autoPlay;

  const _ReactionStatusSimulationWrapper({
    super.key,
    required this.status,
    required this.height,
    required this.isUserAuthorized,
    this.onSignInRequested,
    this.onSignInSuccess,
    this.showHeaderControls = true,
    this.autoPlay = true,
  });

  @override
  State<_ReactionStatusSimulationWrapper> createState() =>
      _ReactionStatusSimulationWrapperState();
}

class _ReactionStatusSimulationWrapperState
    extends State<_ReactionStatusSimulationWrapper> {
  late final AnalyticsMdSimulationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnalyticsMdSimulationController(autoPlay: widget.autoPlay);
    _controller.loadFromStatus(widget.status, autoPlay: widget.autoPlay);
  }

  @override
  void didUpdateWidget(covariant _ReactionStatusSimulationWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status.reactionId != widget.status.reactionId ||
        oldWidget.status.state != widget.status.state ||
        oldWidget.status.progress != widget.status.progress) {
      _controller.loadFromStatus(widget.status, autoPlay: widget.autoPlay);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnalyticsMdSimulationView(
      controller: _controller,
      height: widget.height,
      isUserAuthorized: widget.isUserAuthorized,
      onSignInRequested: widget.onSignInRequested,
      onSignInSuccess: widget.onSignInSuccess,
      showHeaderControls: widget.showHeaderControls,
    );
  }
}
