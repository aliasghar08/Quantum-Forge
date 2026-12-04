// ignore_for_file: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
part of 'reaction_provider.dart';

extension ReactionProviderSimulationExt on ReactionNotifier {
  // --- Simulation logic for testing UI without backend ---
  Future<void> _simulateReactionProcessing(
    String reactionId,
    String reactantXyz,
    String productXyz, [
    double? referenceEa,
    QuantumSettings? settings,
    String? reactionName,
    String? templateId,
  ]) async {
    // 1. Pending -> Optimizing (Snappy multi-step quantum pipeline)
    await Future.delayed(const Duration(milliseconds: 40));
    await _repo.updateReaction(reactionId, {
      'state': ReactionState.optimizing.name,
      'message': 'Transformer Attention: Encoding 3D point cloud & covalent topology…',
      'progress': 0.20,
    });

    await Future.delayed(const Duration(milliseconds: 50));
    await _repo.updateReaction(reactionId, {
      'message': 'Max-Pooling: Compressing invariant latent bottleneck features…',
      'progress': 0.55,
    });

    await Future.delayed(const Duration(milliseconds: 50));
    await _repo.updateReaction(reactionId, {
      'message': 'Rebuilding collision-free TS trajectory & vibrational modes…',
      'progress': 0.85,
    });

    final result = TransformerReactionCompressor.process(
      reactantXyz: reactantXyz,
      productXyz: productXyz,
      referenceEa: referenceEa ?? 21.5,
      settings: settings,
    );

    await Future.delayed(const Duration(milliseconds: 40));
    await _repo.updateReaction(reactionId, {
      'state': ReactionState.completed.name,
      'message': 'TS Search Converged Successfully (Transformer-MP Engine).',
      'template_name': ?reactionName,
      'template_id': ?templateId,
      'progress': 1.0,
      'energy_profile': result.energyProfile,
      'energy_profile_ev': result.energyProfileEv,
      'trajectory_frames': result.trajectoryFrames,
      'max_energy_index': result.maxEnergyIndex,
      'model_used': 'Transformer-MP-TS',
    });

    final completed = ReactionStatusResponse(
      reactionId: reactionId,
      state: ReactionState.completed,
      message: 'TS Search Converged Successfully (Transformer-MP Engine).',
      reactionName: reactionName,
      templateId: templateId,
      progress: 1.0,
      energyProfile: result.energyProfile,
      energyProfileEv: result.energyProfileEv,
      trajectoryFrames: result.trajectoryFrames,
      maxEnergyIndex: result.maxEnergyIndex,
      modelUsed: 'Transformer-MP-TS',
      createdAt: DateTime.now(),
    );

    String? uid;
    if (await _auth.isAuthenticated()) {
      uid = await _auth.getUserId();
    }
    await HistoryActivityLogger.logSimulationCompletion(
      completed,
      repo: _repo,
      activityType: 'local_simulation',
      userId: (uid != null && uid.isNotEmpty) ? uid : null,
    );
  }
}
