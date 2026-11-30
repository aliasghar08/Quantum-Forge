// ============================================================================
// ReactionAnimationCard — glass-card wrapper around ReactionMdSimulationView
//
// Responsibility split:
//   • Preset chips (Steady MD / Scientific / Smooth 60 / Ultra HD / Rapid /
//     Custom) — pacing profiles only
//   • Custom frame-count + FPS sliders
//   • Auth gate (LockedAnimationPlaceholder when not signed in)
//
// The heavy lifting — 9 view modes, painters, physics relaxation, quantum
// overlays, playback — lives in ReactionMdSimulationView.
// ============================================================================

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:quantum_forge/core/widgets/locked_animation_placeholder.dart';
import 'package:quantum_forge/core/utils/trajectory_interpolator.dart';
import 'package:quantum_forge/features/reaction_runner/data/models/reaction_models.dart';
import 'package:quantum_forge/features/reaction_runner/presentation/widgets/reaction_md_simulation_view.dart';
import 'glass_card.dart';

enum TrajectoryPurpose {
  steadyMd(
    id: 'steadyMd', title: 'Steady MD Simulation',
    tag: 'Recommended (VMD / NGL Parity)',
    description: 'Steady trajectory playback at 1x calibrated to VMD / ChimeraX / NGL.',
    frames: 61, fps: 15, speed: 1.0,
    icon: Icons.science_rounded, color: Color(0xFF00E676),
  ),
  scientific(
    id: 'scientific', title: 'Scientific Inspection',
    tag: 'Kinetic Analysis',
    description: 'Discrete stepping mode for bond breaking / TS geometry inspection.',
    frames: 21, fps: 10, speed: 0.5,
    icon: Icons.biotech_rounded, color: Color(0xFF4FC3F7),
  ),
  smooth60(
    id: 'smooth60', title: 'Smooth 60 FPS',
    tag: 'High Refresh',
    description: 'Ultra-fluid 60 FPS continuous playback.',
    frames: 61, fps: 60, speed: 1.0,
    icon: Icons.movie_filter_rounded, color: Color(0xFF29B6F6),
  ),
  ultraHd(
    id: 'ultraHd', title: 'Ultra HD Cinema',
    tag: 'Publication Video',
    description: '121-frame spline at 24 FPS for publication-grade transitions.',
    frames: 121, fps: 24, speed: 1.0,
    icon: Icons.hd_rounded, color: Color(0xFFAB47BC),
  ),
  rapidScan(
    id: 'rapidScan', title: 'Rapid Scan',
    tag: 'Kinetic Screen',
    description: 'High-speed screening across reaction profiles.',
    frames: 31, fps: 30, speed: 1.5,
    icon: Icons.bolt_rounded, color: Color(0xFFFFB74D),
  ),
  custom(
    id: 'custom', title: 'Custom Mode',
    tag: 'User Defined',
    description: 'Fine-tune frames (10–121), FPS (5–60), speed (0.25–2.0×).',
    frames: 61, fps: 15, speed: 1.0,
    icon: Icons.tune_rounded, color: Color(0xFF26A69A),
  );

  const TrajectoryPurpose({
    required this.id, required this.title, required this.tag,
    required this.description, required this.frames, required this.fps,
    required this.speed, required this.icon, required this.color,
  });

  final String id;
  final String title;
  final String tag;
  final String description;
  final int frames;
  final int fps;
  final double speed;
  final IconData icon;
  final Color color;
}

class ReactionAnimationCard extends StatefulWidget {
  final ReactionStatusResponse status;
  final bool isUserSignedIn;
  final VoidCallback? onSignInRequested;
  final VoidCallback? onSignInSuccess;

  const ReactionAnimationCard({
    super.key,
    required this.status,
    this.isUserSignedIn = true,
    this.onSignInRequested,
    this.onSignInSuccess,
  });

  @override
  State<ReactionAnimationCard> createState() => _ReactionAnimationCardState();
}

class _ReactionAnimationCardState extends State<ReactionAnimationCard> {
  TrajectoryPurpose _selectedPurpose = TrajectoryPurpose.steadyMd;
  int _targetFrames = 61;
  int _targetFps = 15;
  double _targetSpeed = 1.0;
  bool _showCustomControls = false;

  @override
  void initState() {
    super.initState();
    _targetFrames = _selectedPurpose.frames;
    _targetFps = _selectedPurpose.fps;
    _targetSpeed = _selectedPurpose.speed;
  }

  void _selectPurpose(TrajectoryPurpose purpose) {
    setState(() {
      _selectedPurpose = purpose;
      if (purpose != TrajectoryPurpose.custom) {
        _targetFrames = purpose.frames;
        _targetFps = purpose.fps;
        _targetSpeed = purpose.speed;
      } else {
        _showCustomControls = true;
      }
    });
  }

  void _updateTargetFrames(int frames) {
    setState(() {
      _targetFrames = frames;
      _selectedPurpose = TrajectoryPurpose.custom;
    });
  }

  void _updateTargetFps(int fps) {
    setState(() {
      _targetFps = fps;
      _selectedPurpose = TrajectoryPurpose.custom;
    });
  }

  void _updateTargetSpeed(double speed) {
    setState(() => _targetSpeed = speed);
  }

  @override
  Widget build(BuildContext context) {
    final rawTrajectoryFrames = widget.status.trajectoryFrames ?? [];
    final isMobile = defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android ||
        MediaQuery.sizeOf(context).width < 768;

    // Resample to the selected preset's frame count
    final trajectoryFrames = rawTrajectoryFrames.length >= 2
        ? TrajectoryInterpolator.interpolateToCount(
            rawTrajectoryFrames, targetCount: _targetFrames,
          )
        : rawTrajectoryFrames;

    return GlassCard(
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Card Header ─────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Wrap(
                spacing: 8, runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(
                      widget.isUserSignedIn ? Icons.science_rounded
                          : Icons.lock_outline_rounded,
                      color: widget.isUserSignedIn
                          ? const Color(0xFF00E676)
                          : const Color(0xFFFFB74D),
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    const Flexible(
                      child: Text(
                        'Reaction Mechanism & MD Simulation',
                        style: TextStyle(
                          color: Colors.white, fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ]),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (widget.isUserSignedIn && rawTrajectoryFrames.length >= 2)
                        InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => setState(
                              () => _showCustomControls = !_showCustomControls),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: (_showCustomControls
                                  ? const Color(0xFF26A69A)
                                  : Colors.white24).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: (_showCustomControls
                                    ? const Color(0xFF26A69A)
                                    : Colors.white30).withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.tune_rounded, size: 12,
                                  color: _showCustomControls
                                      ? const Color(0xFF26A69A) : Colors.white70),
                              const SizedBox(width: 5),
                              Text(
                                _showCustomControls ? 'Hide Controls' : 'Tune / Sliders',
                                style: TextStyle(
                                  color: _showCustomControls
                                      ? const Color(0xFF26A69A) : Colors.white70,
                                  fontSize: 11, fontWeight: FontWeight.w600,
                                ),
                              ),
                            ]),
                          ),
                        ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: (widget.isUserSignedIn
                              ? const Color(0xFF00E676)
                              : const Color(0xFFFFB74D)).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: (widget.isUserSignedIn
                                ? const Color(0xFF00E676)
                                : const Color(0xFFFFB74D)).withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          widget.isUserSignedIn ? '3D Trajectory' : 'Sign-In Required',
                          style: TextStyle(
                            color: widget.isUserSignedIn
                                ? const Color(0xFF00E676) : const Color(0xFFFFB74D),
                            fontSize: 11, fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // ── Preset chips + custom sliders ───────────────────────────
            if (widget.isUserSignedIn && rawTrajectoryFrames.length >= 2) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: TrajectoryPurpose.values.map((purpose) {
                          final selected = _selectedPurpose == purpose;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => _selectPurpose(purpose),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? purpose.color.withValues(alpha: 0.20)
                                      : Colors.white.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: selected ? purpose.color
                                        : Colors.white.withValues(alpha: 0.12),
                                    width: selected ? 1.5 : 1.0,
                                  ),
                                ),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Icon(purpose.icon, size: 14,
                                      color: selected ? purpose.color : Colors.white70),
                                  const SizedBox(width: 6),
                                  Text(purpose.title,
                                      style: TextStyle(
                                        color: selected ? Colors.white : Colors.white70,
                                        fontSize: 12,
                                        fontWeight: selected
                                            ? FontWeight.bold : FontWeight.w500,
                                      )),
                                ]),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: _selectedPurpose.color.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: _selectedPurpose.color.withValues(alpha: 0.2)),
                      ),
                      child: Row(children: [
                        Icon(_selectedPurpose.icon, size: 16,
                            color: _selectedPurpose.color),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Text(_selectedPurpose.title,
                                    style: TextStyle(
                                      color: _selectedPurpose.color,
                                      fontSize: 11, fontWeight: FontWeight.bold,
                                    )),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    '${trajectoryFrames.length} Frames @ '
                                    '$_targetFps FPS • ${_targetSpeed.toStringAsFixed(1)}x',
                                    style: const TextStyle(
                                      color: Colors.white, fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ]),
                              const SizedBox(height: 2),
                              Text(_selectedPurpose.description,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.75),
                                    fontSize: 10,
                                  )),
                            ],
                          ),
                        ),
                      ]),
                    ),
                  ],
                ),
              ),

              if (_showCustomControls || _selectedPurpose == TrajectoryPurpose.custom)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.03),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: Colors.white.withValues(alpha: 0.08)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _sliderRow(
                          icon: Icons.layers_rounded,
                          iconColor: const Color(0xFF4FC3F7),
                          label: 'Target Frames:',
                          valueLabel: '$_targetFrames frames',
                          valueColor: const Color(0xFF4FC3F7),
                        ),
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            activeTrackColor: const Color(0xFF4FC3F7),
                            inactiveTrackColor: Colors.white12,
                            thumbColor: Colors.white, trackHeight: 2,
                            thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 5),
                            overlayShape: const RoundSliderOverlayShape(
                                overlayRadius: 10),
                          ),
                          child: Slider(
                            value: _targetFrames.toDouble().clamp(10.0, 121.0),
                            min: 10, max: 121, divisions: 111,
                            onChanged: (v) => _updateTargetFrames(v.round()),
                          ),
                        ),
                        _chipRow<int>(
                          values: const [21, 31, 61, 91, 121],
                          selected: _targetFrames,
                          color: const Color(0xFF4FC3F7),
                          label: (v) => '$v frames',
                          onTap: _updateTargetFrames,
                        ),
                        const SizedBox(height: 10),
                        _sliderRow(
                          icon: Icons.speed_rounded,
                          iconColor: const Color(0xFF00E676),
                          label: 'Playback Rate (FPS):',
                          valueLabel: '$_targetFps FPS',
                          valueColor: const Color(0xFF00E676),
                        ),
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            activeTrackColor: const Color(0xFF00E676),
                            inactiveTrackColor: Colors.white12,
                            thumbColor: Colors.white, trackHeight: 2,
                            thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 5),
                            overlayShape: const RoundSliderOverlayShape(
                                overlayRadius: 10),
                          ),
                          child: Slider(
                            value: _targetFps.toDouble().clamp(5.0, 60.0),
                            min: 5, max: 60, divisions: 55,
                            onChanged: (v) => _updateTargetFps(v.round()),
                          ),
                        ),
                        _chipRow<int>(
                          values: const [10, 15, 24, 30, 60],
                          selected: _targetFps,
                          color: const Color(0xFF00E676),
                          label: (v) => '$v FPS',
                          onTap: _updateTargetFps,
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Speed Multiplier:',
                                style: TextStyle(color: Colors.white70,
                                    fontSize: 11, fontWeight: FontWeight.w600)),
                            _chipRow<double>(
                              values: const [0.25, 0.5, 1.0, 1.5, 2.0],
                              selected: _targetSpeed,
                              color: Colors.white,
                              label: (v) => '${v}x',
                              onTap: _updateTargetSpeed,
                              wrapInRow: true,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],

            // ── Embedded simulation view (self-contained class) ─────────
            if (widget.isUserSignedIn)
              ReactionMdSimulationView(
                status: widget.status,
                trajectoryFrames: trajectoryFrames.isNotEmpty
                    ? trajectoryFrames
                    : widget.status.trajectoryFrames,
                energyProfile: widget.status.energyProfile,
                initialPlaybackSpeed: _targetSpeed,
                dwellAtEndpoints: true,
                autoRotate: true,
                autoPlay: true,
                showViewModeSelector: true,
                initialViewMode: MdScientificViewMode.vanDerWaals,
                height: 460,
                isUserSignedIn: true,
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                child: LockedAnimationPlaceholder(
                  title: '3D Trajectory Animation Locked',
                  subtitle:
                      'This reaction was opened via a shared link. Full kinetic, '
                      'thermodynamic, and vibrational metrics are accessible below.\n'
                      'Sign in to unlock interactive 3D trajectory playback, '
                      'transition-state stepping, and camera rotation.',
                  onSignInRequested: widget.onSignInRequested,
                  onSignInSuccess: widget.onSignInSuccess,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _sliderRow({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String valueLabel,
    required Color valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(children: [
          Icon(icon, size: 13, color: iconColor),
          const SizedBox(width: 5),
          Text(label,
              style: const TextStyle(color: Colors.white70, fontSize: 11,
                  fontWeight: FontWeight.w600)),
        ]),
        Text(valueLabel,
            style: TextStyle(color: valueColor, fontSize: 11,
                fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _chipRow<T>({
    required List<T> values,
    required T selected,
    required Color color,
    required String Function(T) label,
    required void Function(T) onTap,
    bool wrapInRow = false,
  }) {
    final children = values.map((v) {
      final isSel = v == selected ||
          (v is double && selected is double &&
              (v - selected).abs() < 0.05);
      return InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: () => onTap(v),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: isSel
                ? color.withValues(alpha: 0.25)
                : Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: isSel ? color : Colors.white10,
            ),
          ),
          child: Text(label(v),
              style: TextStyle(
                color: isSel ? color : Colors.white60,
                fontSize: 9,
                fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
              )),
        ),
      );
    }).toList();
    if (wrapInRow) return Row(mainAxisSize: MainAxisSize.min, children: children);
    return Wrap(spacing: 4, children: children);
  }
}