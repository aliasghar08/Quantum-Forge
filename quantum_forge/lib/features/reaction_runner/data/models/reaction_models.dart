import 'package:flutter/foundation.dart';
export 'package:quantum_forge/features/reaction_library/data/reaction_templates.dart'
    show ReactionTemplate;
enum ReactionState { idle, pending, optimizing, completed, error }

class VibrationalMode {
  final double frequency;
  final List<List<double>> vectors;

  VibrationalMode({required this.frequency, required this.vectors});

  factory VibrationalMode.fromJson(Map<String, dynamic> json) {
    return VibrationalMode(
      frequency: (json['frequency'] as num).toDouble(),
      vectors: (json['vectors'] as List<dynamic>)
          .map((row) => (row as List<dynamic>)
              .map((val) => (val as num).toDouble())
              .toList())
          .toList(),
    );
  }
}

/// One DFT refinement attached to a reaction, as returned by the backend.
///
/// The barrier is derived server-side from the two absolute energies, so the app
/// never repeats the Hartree conversion and cannot disagree with the API about it.
class DftAttachment {
  final String attachmentId;
  final String levelOfTheory;
  final double? tsEnergyHartree;
  final double? reactantEnergyHartree;
  final double? imaginaryFrequencyCm1;
  final String notes;
  final String? logFileName;

  /// Level used for single-point energies when it differs from the geometry level
  /// — the usual hybrid case. Null means no separate single-point run was done.
  final String? singlePointMethod;
  final String attachedAt;

  /// (E_TS − E_reactant) in kcal/mol, computed by the backend from the Hartrees.
  final double? barrierKcalMol;

  const DftAttachment({
    required this.attachmentId,
    this.levelOfTheory = '',
    this.tsEnergyHartree,
    this.reactantEnergyHartree,
    this.imaginaryFrequencyCm1,
    this.notes = '',
    this.logFileName,
    this.singlePointMethod,
    this.attachedAt = '',
    this.barrierKcalMol,
  });

  factory DftAttachment.fromJson(Map<String, dynamic> j) => DftAttachment(
        attachmentId: j['attachment_id'] as String? ?? '',
        levelOfTheory: j['level_of_theory'] as String? ?? '',
        tsEnergyHartree: (j['ts_energy_hartree'] as num?)?.toDouble(),
        reactantEnergyHartree: (j['reactant_energy_hartree'] as num?)?.toDouble(),
        imaginaryFrequencyCm1: (j['imaginary_frequency_cm1'] as num?)?.toDouble(),
        notes: j['notes'] as String? ?? '',
        logFileName: j['log_file_name'] as String?,
        singlePointMethod: j['single_point_method'] as String?,
        attachedAt: j['attached_at'] as String? ?? '',
        barrierKcalMol: (j['barrier_kcal_mol'] as num?)?.toDouble(),
      );

  /// A DFT barrier only means something when the backend could derive it, which
  /// needs BOTH absolute energies.
  bool get hasBarrier => barrierKcalMol != null;

  /// Label to show when the user left the level of theory blank.
  String get displayLevel =>
      levelOfTheory.trim().isEmpty ? 'DFT (level not stated)' : levelOfTheory.trim();
}

class ReactionStatusResponse {
  final String reactionId;
  final ReactionState state;
  final double progress;
  final String? message;

  /// The backend's own failure reason, kept separate from [message].
  ///
  /// The API returns both: `message` is the generic "DMF/MLIP optimisation failed."
  /// and `error` carries the real cause ("ase.io.extxyz: Frame has 1 atoms…").
  /// Merging them — as this did — made the generic string win and discarded the
  /// only useful line.
  final String? error;

  final List<double>? energyProfile;

  /// Absolute potential energies from the MLIP model, in eV.
  ///
  /// The backend has always returned these; the app discarded them. They are the
  /// model's own numbers (relative profile is derived from them), so they are kept
  /// and shown rather than recomputed.
  final List<double>? energyProfileEv;

  final List<String>? trajectoryFrames;
  final List<VibrationalMode>? vibrationalModes;

  /// Index of the highest-energy image, computed by DMF on the optimised path.
  ///
  /// Authoritative: the app previously re-derived the transition state by scanning
  /// the profile for its maximum, which can disagree with the solver.
  final int? maxEnergyIndex;

  final DateTime? createdAt;

  /// DFT refinements attached to this reaction, oldest first. Empty until the user
  /// pastes cluster output into the "Attach DFT result" panel.
  final List<DftAttachment> dftAttachments;

  /// True when this result came from the ColabReaction (DMF/MLIP) compute
  /// backend rather than the local illustrative simulation.
  ///
  /// Real results must never be pushed through the surrogate response model in
  /// `computeResultsSummary`, which multiplies energies by T/300 and shifts them
  /// by charge/spin — that would silently distort genuine MLIP output.
  final bool fromBackend;

  /// The model that was actually evaluated by the compute service (e.g. MACE-MP-0-small,
  /// tx1-fastapi). Useful when the backend falls back to another model.
  final String? modelUsed;

  /// Custom or template-assigned reaction name (e.g. 'Aspirin Synthesis & COX Acetylation').
  final String? reactionName;

  /// ID of the template from which this reaction originated, if applicable.
  final String? templateId;

  /// Activity source: 'backend_lst', 'cached_template', 'local_simulation', 'library_simulation', 'clinical_lab'.
  final String? activityType;

  /// Reaction / clinical category (e.g. 'cardiology', 'organic_synthesis', 'clinical_lab').
  final String? category;

  /// Canonical URL slug if applicable.
  final String? slug;

  /// Last updated timestamp (used for sorting and debounced library/lab updates).
  final DateTime? updatedAt;

  /// Cloud Storage path (`users/{uid}/trajectories/{id}.json.gz`) when full frames were offloaded.
  final String? trajectoryStoragePath;

  /// SHA-256 digest of the offloaded `.json.gz` trajectory payload for integrity verification.
  final String? trajectorySha256;

  ReactionStatusResponse({
    required this.reactionId,
    required this.state,
    required this.progress,
    this.message,
    this.error,
    this.energyProfile,
    this.energyProfileEv,
    this.trajectoryFrames,
    this.vibrationalModes,
    this.maxEnergyIndex,
    this.createdAt,
    this.dftAttachments = const [],
    this.fromBackend = false,
    this.modelUsed,
    this.reactionName,
    this.templateId,
    this.activityType,
    this.category,
    this.slug,
    this.updatedAt,
    this.trajectoryStoragePath,
    this.trajectorySha256,
  });

  factory ReactionStatusResponse.empty() {
    return ReactionStatusResponse(
      reactionId: '',
      state: ReactionState.idle,
      progress: 0.0,
      message: 'Ready to begin optimization.',
    );
  }

  factory ReactionStatusResponse.fromJson(Map<String, dynamic> json) {
    ReactionState parseState(String? stateStr) {
      switch (stateStr) {
        case 'pending': return ReactionState.pending;
        case 'optimizing': return ReactionState.optimizing;
        case 'completed': return ReactionState.completed;
        case 'error': return ReactionState.error;
        default: return ReactionState.idle;
      }
    }

    return ReactionStatusResponse(
      reactionId: json['reaction_id'] as String? ?? '',
      state: parseState(json['state'] as String?),
      progress: (json['progress'] as num?)?.toDouble() ?? 0.0,
      message: json['message'] as String?,
      error: json['error'] as String?,
      energyProfile: (json['energy_profile'] as List<dynamic>?)
          ?.map((e) => (e as num).toDouble())
          .toList(),
      energyProfileEv: (json['energy_profile_ev'] as List<dynamic>?)
          ?.map((e) => (e as num).toDouble())
          .toList(),
      maxEnergyIndex: (json['max_energy_index'] as num?)?.toInt(),
      trajectoryFrames: (json['trajectory_frames'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList(),
      vibrationalModes: (json['vibrational_modes'] as List<dynamic>?)
          ?.map((e) => VibrationalMode.fromJson(e as Map<String, dynamic>))
          .toList(),
      dftAttachments: (json['dft_attachments'] as List<dynamic>?)
              ?.map((e) => DftAttachment.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      fromBackend: json['from_backend'] as bool? ?? false,
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'] as String) : null,
      updatedAt: json['updated_at'] != null ? DateTime.tryParse(json['updated_at'] as String) : null,
      modelUsed: json['model_used'] as String?,
      reactionName: (json['template_name'] ?? json['reaction_name'] ?? json['name'] ?? json['title']) as String?,
      templateId: (json['template_id'] ?? json['templateId']) as String?,
      activityType: json['activity_type'] as String?,
      category: json['category'] as String?,
      slug: json['slug'] as String?,
      trajectoryStoragePath: json['trajectory_storage_path'] as String?,
      trajectorySha256: json['trajectory_sha256'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'reaction_id': reactionId,
      'state': state.name,
      'progress': progress,
      if (message != null) 'message': message,
      if (error != null) 'error': error,
      if (energyProfile != null) 'energy_profile': energyProfile,
      if (energyProfileEv != null) 'energy_profile_ev': energyProfileEv,
      if (maxEnergyIndex != null) 'max_energy_index': maxEnergyIndex,
      if (trajectoryFrames != null) 'trajectory_frames': trajectoryFrames,
      if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
      if (updatedAt != null) 'updated_at': updatedAt!.toIso8601String(),
      if (modelUsed != null) 'model_used': modelUsed,
      if (reactionName != null) 'template_name': reactionName,
      if (reactionName != null) 'reaction_name': reactionName,
      if (templateId != null) 'template_id': templateId,
      if (activityType != null) 'activity_type': activityType,
      if (category != null) 'category': category,
      if (slug != null) 'slug': slug,
      if (trajectoryStoragePath != null) 'trajectory_storage_path': trajectoryStoragePath,
      if (trajectorySha256 != null) 'trajectory_sha256': trajectorySha256,
      if (fromBackend) 'from_backend': true,
      if (dftAttachments.isNotEmpty)
        'dft_attachments': dftAttachments
            .map((a) => {
                  'attachment_id': a.attachmentId,
                  'level_of_theory': a.levelOfTheory,
                  'ts_energy_hartree': a.tsEnergyHartree,
                  'reactant_energy_hartree': a.reactantEnergyHartree,
                  'imaginary_frequency_cm1': a.imaginaryFrequencyCm1,
                  'notes': a.notes,
                  'log_file_name': a.logFileName,
                  'single_point_method': a.singlePointMethod,
                  'attached_at': a.attachedAt,
                  'barrier_kcal_mol': a.barrierKcalMol,
                })
            .toList(),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
  
    return other is ReactionStatusResponse &&
      other.reactionId == reactionId &&
      other.state == state &&
      other.progress == progress &&
      other.message == message &&
      other.error == error &&
      listEquals(other.energyProfile, energyProfile) &&
      listEquals(other.energyProfileEv, energyProfileEv) &&
      listEquals(other.trajectoryFrames, trajectoryFrames) &&
      listEquals(other.vibrationalModes, vibrationalModes) &&
      other.maxEnergyIndex == maxEnergyIndex &&
      other.createdAt == createdAt &&
      listEquals(other.dftAttachments, dftAttachments) &&
      other.fromBackend == fromBackend &&
      other.modelUsed == modelUsed;
  }

  @override
  int get hashCode {
    return reactionId.hashCode ^
      state.hashCode ^
      progress.hashCode ^
      message.hashCode ^
      error.hashCode ^
      energyProfile.hashCode ^
      energyProfileEv.hashCode ^
      trajectoryFrames.hashCode ^
      vibrationalModes.hashCode ^
      maxEnergyIndex.hashCode ^
      createdAt.hashCode ^
      dftAttachments.hashCode ^
      fromBackend.hashCode ^
      modelUsed.hashCode;
  }
}
