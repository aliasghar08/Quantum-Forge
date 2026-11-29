// ============================================================================
// ReactionMdSimulationView — Standardized Single Entry Point for MD Trajectory
// ----------------------------------------------------------------------------
// Enforces 100% parity across Analytics, Home (New Reaction), and Publication /
// Reaction Detail screens:
//   * Bounded 460 px viewport with ClipRect framing
//   * CPK Atomic Reaction Viewer mode (spacefill / vanDerWaals)
//   * Calibrated 0.5x default playback speed (2600 ms relaxed stepping)
//   * 61-frame research-grade schematic trajectory with in-memory caching
//   * Seamless integration with live ReactionNotifier or explicit template/status
// ============================================================================

import 'package:flutter/material.dart';
import 'package:quantum_forge/core/state/quantum_provider.dart';
import 'package:quantum_forge/core/widgets/locked_animation_placeholder.dart';
import 'package:quantum_forge/core/widgets/ngl/avogadro_geometry.dart';
import 'package:quantum_forge/core/widgets/reaction_animation_widget.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_preview_trajectory_generator.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_templates.dart';
import 'package:quantum_forge/features/reaction_runner/data/models/reaction_models.dart';
import 'package:quantum_forge/state/reaction_provider.dart';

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

  /// Factory constructor for generating a standardized 61-frame MD trajectory
  /// from a given reaction template.
  factory ReactionMdSimulationView.fromTemplate({
    Key? key,
    required ReactionTemplate template,
    int frameCount = 61,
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
    final energy = getOrGenerateEnergyProfile(template, frameCount: frameCount);
    final status = ReactionStatusResponse(
      reactionId: template.id,
      state: ReactionState.completed,
      message: 'Atomic MD Trajectory: ${template.name}',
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

  // ── High-Performance In-Memory Trajectory Caches ──────────────────────────
  static final Map<String, List<String>> _framesCache = {};
  static final Map<String, List<double>> _energyCache = {};

  static List<String> getOrGenerateTrajectory(
    ReactionTemplate template, {
    int frameCount = 61,
  }) {
    final key = '${template.id}_$frameCount';
    return _framesCache.putIfAbsent(
      key,
      () => ReactionPreviewTrajectoryGenerator.generateTrajectory(
        template,
        frameCount: frameCount,
      ),
    );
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
  State<ReactionMdSimulationView> createState() => _ReactionMdSimulationViewState();
}

class _ReactionMdSimulationViewState extends State<ReactionMdSimulationView> {
  static ReactionNotifier? _tryGetNotifier(BuildContext context) {
    try {
      return context.read<ReactionNotifier>();
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    // If an explicit status is supplied, render it directly without binding to live notifier
    final explicit = widget.explicitStatus ?? widget.status;
    if (explicit != null) {
      return _buildFramedViewport(context, explicit);
    }

    // Otherwise, listen to live ReactionNotifier if present in the tree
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

  Widget _buildFramedViewport(
    BuildContext context,
    ReactionStatusResponse? resolvedStatus,
  ) {
    // 1. Resolve Trajectory Frames
    List<String> frames;
    if (widget.trajectoryFrames != null && widget.trajectoryFrames!.isNotEmpty) {
      frames = widget.trajectoryFrames!;
    } else if (resolvedStatus != null &&
        resolvedStatus.trajectoryFrames != null &&
        resolvedStatus.trajectoryFrames!.isNotEmpty) {
      frames = resolvedStatus.trajectoryFrames!;
    } else {
      final effectiveTemplate = widget.template ??
          widget.fallbackTemplate ??
          (kReactionTemplates.isNotEmpty ? kReactionTemplates.first : null);
      if (effectiveTemplate != null) {
        frames = ReactionMdSimulationView.getOrGenerateTrajectory(
          effectiveTemplate,
          frameCount: 61,
        );
      } else {
        frames = const <String>[];
      }
    }

    // 2. Resolve Energy Profile
    List<double>? effectiveEnergy = widget.energyProfile;
    if (effectiveEnergy == null || effectiveEnergy.isEmpty) {
      if (resolvedStatus?.energyProfile != null &&
          resolvedStatus!.energyProfile!.isNotEmpty) {
        effectiveEnergy = resolvedStatus.energyProfile;
      } else {
        final effectiveTemplate = widget.template ??
            widget.fallbackTemplate ??
            (kReactionTemplates.isNotEmpty ? kReactionTemplates.first : null);
        if (effectiveTemplate != null) {
          effectiveEnergy = ReactionMdSimulationView.getOrGenerateEnergyProfile(
            effectiveTemplate,
            frameCount: 61,
          );
        }
      }
    }

    // 3. Resolve Max Energy Index
    final int effectiveMaxIndex = resolvedStatus?.maxEnergyIndex ??
        (frames.isNotEmpty ? frames.length ~/ 2 : 0);

    // 4. Render within strictly bounded 460 px ClipRect
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: ClipRect(
        child: widget.isUserSignedIn
            ? ReactionAnimationWidget(
                trajectoryFrames: frames,
                energyProfile: (effectiveEnergy != null && effectiveEnergy.isNotEmpty)
                    ? effectiveEnergy
                    : null,
                energyProfileEv: widget.energyProfileEv ?? resolvedStatus?.energyProfileEv,
                maxEnergyIndex: effectiveMaxIndex,
                initialPlaybackSpeed: widget.initialPlaybackSpeed,
                dwellAtEndpoints: widget.dwellAtEndpoints,
                dynamicBonding: true,
                showBondNumbers: widget.showBondNumbers,
                autoRotate: widget.autoRotate,
                autoPlay: widget.autoPlay,
                compactMode: widget.compactMode,
                displayType: AvogadroDisplayType.vanDerWaals,
                pdbUrl: widget.pdbUrl,
                dcdUrl: widget.dcdUrl,
                mdFrameCount: widget.mdFrameCount,
              )
            : LockedAnimationPlaceholder(
                height: widget.height,
                compact: widget.compactMode,
                title: '3D MD Trajectory Locked',
                subtitle:
                    'Sign in with your researcher credentials to unlock interactive atomic 3D trajectory simulation and transition-state stepping.',
                onSignInRequested: widget.onSignInRequested,
                onSignInSuccess: widget.onSignInSuccess,
              ),
      ),
    );
  }
}
