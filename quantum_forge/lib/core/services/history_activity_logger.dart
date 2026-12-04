import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:quantum_forge/core/services/local_history_service.dart';
import 'package:quantum_forge/core/services/reaction_repository.dart';
import 'package:quantum_forge/features/reaction_runner/data/models/reaction_models.dart';

/// Unified activity logger that persists every simulation, cached template hit,
/// Library inspection, and 3D Clinical Lab session to LocalHistoryService first
/// and concurrently syncs to Firestore when authenticated.
class HistoryActivityLogger {
  HistoryActivityLogger._();

  static final Map<String, ({String reactionId, DateTime timestamp})> _recentLibraryLogs = {};
  static final Map<String, ({String reactionId, DateTime timestamp})> _recentLabLogs = {};

  /// Records a completed simulation (backend LST, cached template hit, or local preview).
  static Future<void> logSimulationCompletion(
    ReactionStatusResponse response, {
    ReactionRepository? repo,
    String? activityType,
    String? category,
    String? userId,
  }) async {
    final now = DateTime.now();
    final enriched = ReactionStatusResponse(
      reactionId: response.reactionId.isNotEmpty
          ? response.reactionId
          : 'sim_${now.millisecondsSinceEpoch}',
      state: ReactionState.completed,
      progress: 1.0,
      message: response.message ?? 'Simulation completed',
      error: response.error,
      energyProfile: response.energyProfile,
      energyProfileEv: response.energyProfileEv,
      trajectoryFrames: response.trajectoryFrames,
      vibrationalModes: response.vibrationalModes,
      maxEnergyIndex: response.maxEnergyIndex,
      createdAt: response.createdAt ?? now,
      updatedAt: now,
      dftAttachments: response.dftAttachments,
      fromBackend: response.fromBackend,
      modelUsed: response.modelUsed,
      reactionName: response.reactionName ?? response.templateId,
      templateId: response.templateId,
      activityType: activityType ?? response.activityType ?? (response.fromBackend ? 'backend_lst' : 'local_simulation'),
      category: category ?? response.category,
      slug: response.slug,
    );

    LocalHistoryService.saveReaction(enriched);
    if (repo != null) {
      try {
        await repo.saveCompletedReaction(enriched, userId);
      } catch (e) {
        debugPrint('[HistoryActivityLogger] Cloud save skipped/failed: $e');
      }
    }
  }

  /// Logs a Library / direct URL (`/reaction/<slug>`) inspection or template run,
  /// debounced per 60s window so reopening the same card updates `updatedAt` cleanly.
  static Future<void> logLibraryInspection(
    ReactionTemplate template, {
    ReactionRepository? repo,
  }) async {
    final now = DateTime.now();
    final prev = _recentLibraryLogs[template.id];
    final reactionId = (prev != null && now.difference(prev.timestamp).inSeconds < 60)
        ? prev.reactionId
        : 'lib_${template.id}_${now.millisecondsSinceEpoch}';
    _recentLibraryLogs[template.id] = (reactionId: reactionId, timestamp: now);

    final entry = ReactionStatusResponse(
      reactionId: reactionId,
      state: ReactionState.completed,
      progress: 1.0,
      message: 'Library reaction inspected (${template.category.name})',
      reactionName: template.name,
      templateId: template.id,
      activityType: 'library_simulation',
      category: template.category.name,
      slug: template.id,
      modelUsed: 'Library-3D',
      createdAt: prev != null && now.difference(prev.timestamp).inSeconds < 60 ? prev.timestamp : now,
      updatedAt: now,
      trajectoryFrames: [
        if (template.reactantXyz.isNotEmpty) template.reactantXyz,
        if (template.productXyz.isNotEmpty) template.productXyz,
      ],
    );

    LocalHistoryService.saveReaction(entry);
    if (repo != null) {
      unawaited(
        repo.saveCompletedReaction(entry).catchError((dynamic e) {
          debugPrint('[HistoryActivityLogger] Library cloud sync skipped: $e');
        }),
      );
    }
  }

  /// Logs an interactive 3D Clinical Lab session (CardioCath, NeuroLab, NephroLab,
  /// PulmoVent, DDI, Pharmacogenomics, OSCE Sandbox), debounced within 30s per lab+action.
  static Future<void> logClinicalSession({
    required String labId,
    required String labTitle,
    required String actionSummary,
    String? drugName,
    String? category,
    ReactionRepository? repo,
  }) async {
    final now = DateTime.now();
    final dedupeKey = '$labId|${drugName ?? ''}|$actionSummary';
    final prev = _recentLabLogs[dedupeKey];
    final reactionId = (prev != null && now.difference(prev.timestamp).inSeconds < 30)
        ? prev.reactionId
        : 'lab_${labId}_${now.millisecondsSinceEpoch}';
    _recentLabLogs[dedupeKey] = (reactionId: reactionId, timestamp: now);

    final title = (drugName != null && drugName.trim().isNotEmpty)
        ? '$labTitle: $drugName'
        : labTitle;

    final entry = ReactionStatusResponse(
      reactionId: reactionId,
      state: ReactionState.completed,
      progress: 1.0,
      message: actionSummary,
      reactionName: title,
      templateId: labId,
      activityType: 'clinical_lab',
      category: category ?? 'clinical_lab',
      modelUsed: labTitle,
      createdAt: prev != null && now.difference(prev.timestamp).inSeconds < 30 ? prev.timestamp : now,
      updatedAt: now,
    );

    LocalHistoryService.saveReaction(entry);
    if (repo != null) {
      unawaited(
        repo.saveCompletedReaction(entry).catchError((dynamic e) {
          debugPrint('[HistoryActivityLogger] Lab cloud sync skipped: $e');
        }),
      );
    }
  }

  /// Auto-syncs local-only guest entries up to Firestore once the user signs in.
  static Future<void> syncLocalToCloud(
    ReactionRepository repo,
    String userId,
    List<ReactionStatusResponse> cloudReactions,
  ) async {
    if (userId.isEmpty) return;
    final cloudIds = cloudReactions.map((r) => r.reactionId).toSet();
    final local = LocalHistoryService.loadHistory();
    for (final item in local) {
      if (!cloudIds.contains(item.reactionId)) {
        try {
          await repo.saveCompletedReaction(item, userId);
        } catch (e) {
          debugPrint('[HistoryActivityLogger] Sync failed for ${item.reactionId}: $e');
        }
      }
    }
  }
}
