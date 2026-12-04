// ignore_for_file: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
part of 'reaction_provider.dart';

extension ReactionProviderBackendExt on ReactionNotifier {
  // --- ColabReaction (DMF) backend -------------------------------------
  /// Runs the reaction on the configured compute backend (the Direct MaxFlux +
  /// MLIP pipeline ported from ColabReaction v1.0.3).
  ///
  /// Returns `true` when a backend is configured and handled the request, and
  /// `false` when none is set so the caller can fall back to local execution.
  Future<bool> _dispatchToBackend(
    String reactantXyz,
    String productXyz,
    QuantumSettings settings, [
    String? reactionName,
    String? templateId,
  ]) async {
    final explicitOverride = (backendUrlProvider?.call() ?? '').trim();
    var url = explicitOverride.isNotEmpty
        ? explicitOverride
        : settings.effectiveBackendUrl;
    if (url.isEmpty) return false;
    if (reactantXyz.isEmpty || productXyz.isEmpty) {
      _setError('The backend needs both a reactant and a product structure.');
      return true;
    }

    _setLoading(true);
    bool isSubmitting = true;
    try {
      value = ReactionStatusResponse(
        reactionId: '',
        state: ReactionState.pending,
        progress: 0.0,
        message: 'Submitting to ${(settings.mlipModel == 'quantumforge-reaction-gnn' || settings.mlipModel == 'tx1-fastapi') ? 'QuantumForge Rxn-GNN' : 'DMF'} compute node…',
        reactionName: reactionName,
        templateId: templateId,
      );

      // Fake progress during potentially long cold-start submit request
      double simulatedProgress = 0.0;
      int elapsedSeconds = 0;
      
      void simulateProgress() async {
        while (isSubmitting && simulatedProgress < 0.04) {
          await Future.delayed(const Duration(seconds: 1));
          if (!isSubmitting) break;
          elapsedSeconds++;
          simulatedProgress += 0.005;
          if (simulatedProgress > 0.04) simulatedProgress = 0.04;
          
          String message = value?.message ?? 'Submitting...';
          if (elapsedSeconds > 10) {
            message = 'Waking up compute node (this may take up to 2 minutes)…';
          }
          
          playbackProgressNotifier.value = simulatedProgress;
          if (value == null || value!.message != message) {
            value = ReactionStatusResponse(
              reactionId: '',
              state: ReactionState.pending,
              progress: simulatedProgress,
              message: message,
              reactionName: reactionName,
              templateId: templateId,
            );
          }
        }
      }
      simulateProgress();

      final reactionId =
          await _backend.submit(url, reactantXyz, productXyz, settings);
      
      isSubmitting = false;

      value = ReactionStatusResponse(
        reactionId: reactionId,
        state: ReactionState.optimizing,
        progress: 0.05,
        message: '${(settings.mlipModel == 'quantumforge-reaction-gnn' || settings.mlipModel == 'tx1-fastapi') ? 'QuantumForge Rxn-GNN' : 'Direct MaxFlux'} running (${settings.mlipModel})…',
        reactionName: reactionName,
        templateId: templateId,
      );

      await for (final result in _backend.poll(url, reactionId)) {
        if (result.state == ReactionState.error) {
          // The backend's own reason is the useful one; `message` is the generic
          // "DMF optimisation failed." line.
          errorNotifier.value = result.error ?? result.message ?? 'Backend optimisation failed.';
        } else if (result.state == ReactionState.completed) {
          final completed = ReactionStatusResponse(
            reactionId: result.reactionId,
            state: result.state,
            progress: result.progress,
            message: result.message,
            error: result.error,
            reactionName: reactionName ?? result.reactionName,
            templateId: templateId ?? result.templateId,
            energyProfile: result.energyProfile,
            energyProfileEv: result.energyProfileEv,
            trajectoryFrames: result.trajectoryFrames,
            vibrationalModes: result.vibrationalModes,
            maxEnergyIndex: result.maxEnergyIndex,
            createdAt: result.createdAt ?? DateTime.now(),
            dftAttachments: result.dftAttachments,
            fromBackend: result.fromBackend,
            modelUsed: result.modelUsed,
          );
          value = completed;
          isLoadingNotifier.value = false;
          playbackProgressNotifier.value = 1.0;
          unawaited(() async {
            String? uid;
            if (await _auth.isAuthenticated()) {
              uid = await _auth.getUserId();
            }
            await HistoryActivityLogger.logSimulationCompletion(
              completed,
              repo: _repo,
              activityType: 'backend_lst',
              userId: (uid != null && uid.isNotEmpty) ? uid : null,
            );
          }());
        } else {
          playbackProgressNotifier.value = result.progress;
          // Only update value if message or state changes
          if (value == null || value!.state != result.state || value!.message != result.message) {
            value = result;
          }
        }
      }
      isLoadingNotifier.value = false;
      backendDiagnosticNotifier.value = null;
      return true;
    } catch (e) {
      isSubmitting = false;
      errorNotifier.value = null;
      // BackendException already names the URL and HTTP status (if any).
      backendDiagnosticNotifier.value = e.toString();
      debugPrint('[Backend] $e — falling back to on-device Transformer engine.');
      // Return false so caller seamlessly runs the local high-performance simulation!
      return false;
    }
  }

}
