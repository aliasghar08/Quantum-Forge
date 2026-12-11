import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:quantum_forge/core/performance/adaptive_quality_governor.dart';
import 'package:quantum_forge/core/services/firebase_storage_service.dart';
import 'package:quantum_forge/core/services/gzip_codec.dart';
import 'package:quantum_forge/core/services/local_history_service.dart';
import 'package:quantum_forge/features/reaction_runner/data/models/reaction_models.dart';
import 'reaction_repository.dart';

class FirestoreReactionRepository implements ReactionRepository {
  static const int trajectoryOffloadThresholdBytes = 250 * 1024;

  final StorageRepository _storage;

  FirestoreReactionRepository({StorageRepository? storage})
      : _storage = storage ?? FirebaseStorageService.instance;

  // Getters rather than fields: this repository is constructed in `main()` before
  // the app boots, and touching `FirebaseFirestore.instance` at construction
  // throws `[core/no-app]` whenever `Firebase.initializeApp` has not finished.
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;
  FirebaseAuth get _auth => FirebaseAuth.instance;

  String? get _uid => _auth.currentUser?.uid;

  @override
  Future<String> createReaction(Map<String, dynamic> reactionData) async {
    final userId = reactionData['user_id'] ?? _uid;
    if (userId == null || userId.toString().isEmpty) {
      throw Exception('User ID is required to create a reaction in Firestore.');
    }
    reactionData['user_id'] = userId;

    final docRef = _firestore
        .collection('users')
        .doc(userId)
        .collection('reactions')
        .doc(reactionData['reaction_id']);

    final docData = {
      ...reactionData,
      'reaction_id': docRef.id,
      'created_at': FieldValue.serverTimestamp(),
      'state': ReactionState.pending.name,
    };

    await docRef.set(docData);
    return docRef.id;
  }

  @override
  Future<ReactionStatusResponse?> getReaction(String reactionId) async {
    if (_uid == null) return null;
    final docSnap = await _firestore
        .collection('users')
        .doc(_uid)
        .collection('reactions')
        .doc(reactionId)
        .get();

    if (!docSnap.exists) return null;
    return hydrateTrajectory(_fromMap(docSnap.data()!, docSnap.id));
  }

  @override
  Future<ReactionStatusResponse?> findCachedTemplateReaction(
    String templateId,
    Map<String, dynamic> settingsMap,
  ) async {
    final uid = _uid;
    if (uid == null) return null;

    final query = await _firestore
        .collection('users')
        .doc(uid)
        .collection('reactions')
        .where('template_id', isEqualTo: templateId)
        .get();

    for (var doc in query.docs) {
      final data = doc.data();
      if (data['state'] != ReactionState.completed.name) continue;
      bool settingsMatch = true;
      for (var key in settingsMap.keys) {
        if (data[key] != settingsMap[key]) {
          settingsMatch = false;
          break;
        }
      }
      if (settingsMatch) {
        return hydrateTrajectory(_fromMap(data, doc.id));
      }
    }
    return null;
  }

  @override
  Future<void> updateReaction(String reactionId, Map<String, dynamic> fields) async {
    if (_uid == null) return;
    final docRef = _firestore
        .collection('users')
        .doc(_uid)
        .collection('reactions')
        .doc(reactionId);

    final updateData = {
      ...fields,
      'updated_at': FieldValue.serverTimestamp(),
    };
    await docRef.update(updateData);
  }

  @override
  Stream<ReactionStatusResponse> watchReaction(String reactionId) {
    if (_uid == null) return const Stream.empty();

    final docRef = _firestore
        .collection('users')
        .doc(_uid)
        .collection('reactions')
        .doc(reactionId);

    return docRef.snapshots().map((snap) {
      if (snap.exists && snap.data() != null) {
        return _fromMap(snap.data()!, snap.id);
      }
      throw Exception('Reaction not found');
    });
  }

  @override
  Future<List<ReactionStatusResponse>> listReactions(String userId) async {
    try {
      final query = await _firestore
          .collection('users')
          .doc(userId)
          .collection('reactions')
          .orderBy('created_at', descending: true)
          .get();

      return query.docs.map((doc) => _fromMap(doc.data(), doc.id)).toList();
    } catch (e) {
      try {
        final query = await _firestore
            .collection('users')
            .doc(userId)
            .collection('reactions')
            .get();

        final list = query.docs.map((doc) => _fromMap(doc.data(), doc.id)).toList();
        list.sort((a, b) {
          final aDate = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          final bDate = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          return bDate.compareTo(aDate);
        });
        return list;
      } catch (innerError) {
        return [];
      }
    }
  }

  @override
  Future<void> deleteReaction(String reactionId) async {
    if (_uid == null) return;
    final docRef = _firestore
        .collection('users')
        .doc(_uid)
        .collection('reactions')
        .doc(reactionId);
    try {
      final snap = await docRef.get();
      final storagePath = snap.data()?['trajectory_storage_path'] as String?;
      if (storagePath != null && storagePath.isNotEmpty) {
        await _storage.deleteByPath(storagePath);
      }
    } catch (e) {
      debugPrint('[FirestoreReactionRepository] Storage cleanup skipped: $e');
    }
    await docRef.delete();
  }

  @override
  Future<void> saveCompletedReaction(ReactionStatusResponse response, [String? userId]) async {
    final targetId = response.reactionId.isNotEmpty
        ? response.reactionId
        : 'rxn_${DateTime.now().millisecondsSinceEpoch}';

    final normalized = ReactionStatusResponse(
      reactionId: targetId,
      state: ReactionState.completed,
      progress: 1.0,
      message: response.message,
      error: response.error,
      energyProfile: response.energyProfile,
      energyProfileEv: response.energyProfileEv,
      trajectoryFrames: response.trajectoryFrames,
      vibrationalModes: response.vibrationalModes,
      maxEnergyIndex: response.maxEnergyIndex,
      createdAt: response.createdAt ?? DateTime.now(),
      updatedAt: response.updatedAt ?? DateTime.now(),
      dftAttachments: response.dftAttachments,
      fromBackend: response.fromBackend,
      modelUsed: response.modelUsed,
      reactionName: response.reactionName ?? response.templateId,
      templateId: response.templateId,
      activityType: response.activityType,
      category: response.category,
      slug: response.slug,
    );

    // 1. Always write-through to LocalHistoryService first (guest, offline, or auth)
    LocalHistoryService.saveReaction(normalized);

    // 2. Concurrently sync to Firestore when authenticated, guarding against 1 MiB ceiling
    String? uid = userId;
    if (uid == null || uid.isEmpty) {
      try {
        uid = _uid;
      } catch (_) {
        uid = null;
      }
    }
    if (uid == null || uid.isEmpty) return;

    try {
      final docRef = _firestore
          .collection('users')
          .doc(uid)
          .collection('reactions')
          .doc(targetId);

      final jsonMap = await prepareCloudPayload(normalized, uid);

      final data = <String, dynamic>{
        ...jsonMap,
        'reaction_id': targetId,
        'user_id': uid,
        'state': ReactionState.completed.name,
        'progress': 1.0,
        if (normalized.reactionName != null || normalized.templateId != null)
          'template_name': normalized.reactionName ?? normalized.templateId,
        if (normalized.reactionName != null) 'reaction_name': normalized.reactionName,
        if (normalized.templateId != null) 'template_id': normalized.templateId,
        'created_at': normalized.createdAt != null
            ? Timestamp.fromDate(normalized.createdAt!)
            : FieldValue.serverTimestamp(),
        'updated_at': FieldValue.serverTimestamp(),
      };

      await docRef.set(data, SetOptions(merge: true));
    } catch (e) {
      debugPrint('[FirestoreReactionRepository] Cloud sync skipped/failed (local saved): $e');
    }
  }

  @override
  Future<int> getCategoryTotalCount([String? categoryName]) async {
    try {
      Query<Map<String, dynamic>> query = _firestore.collection('library');
      if (categoryName != null && categoryName.isNotEmpty) {
        query = query.where('category', isEqualTo: categoryName);
      }
      final AggregateQuerySnapshot snapshot = await query.count().get();
      int total = snapshot.count ?? 0;

      if (categoryName == null || categoryName.isEmpty || categoryName == 'pharmaceutical') {
        try {
          Query<Map<String, dynamic>> medQ = _firestore.collection('medications');
          if (categoryName != null && categoryName.isNotEmpty) {
            medQ = medQ.where('category', isEqualTo: categoryName);
          }
          final medSnap = await medQ.count().get();
          total += (medSnap.count ?? 0);
        } catch (_) {}
      }

      return total;
    } catch (_) {
      return 0;
    }
  }

  static ReactionStatusResponse _fromMap(Map<String, dynamic> data, String docId) {
    final reactionStateStr = data['state'] as String? ?? ReactionState.pending.name;
    final stateEnum = ReactionState.values.firstWhere(
      (e) => e.name == reactionStateStr,
      orElse: () => ReactionState.error,
    );
    final energyRaw = data['energy_profile'] as List<dynamic>?;
    final energyEvRaw = data['energy_profile_ev'] as List<dynamic>?;
    final framesRaw = data['trajectory_frames'] as List<dynamic>?;
    final vibRaw = data['vibrational_modes'] as List<dynamic>?;
    final dftRaw = data['dft_attachments'] as List<dynamic>?;

    DateTime? createdAt;
    if (data['created_at'] is Timestamp) {
      createdAt = (data['created_at'] as Timestamp).toDate();
    } else if (data['created_at'] != null) {
      createdAt = DateTime.tryParse(data['created_at'].toString());
    }

    DateTime? updatedAt;
    if (data['updated_at'] is Timestamp) {
      updatedAt = (data['updated_at'] as Timestamp).toDate();
    } else if (data['updated_at'] != null) {
      updatedAt = DateTime.tryParse(data['updated_at'].toString());
    }

    return ReactionStatusResponse(
      reactionId: data['reaction_id'] as String? ?? docId,
      state: stateEnum,
      progress: (data['progress'] as num?)?.toDouble() ?? 0.0,
      message: data['message'] as String?,
      error: data['error'] as String?,
      energyProfile: energyRaw?.map((e) => (e as num).toDouble()).toList(),
      energyProfileEv: energyEvRaw?.map((e) => (e as num).toDouble()).toList(),
      maxEnergyIndex: (data['max_energy_index'] as num?)?.toInt(),
      trajectoryFrames: framesRaw?.map((e) => e.toString()).toList(),
      vibrationalModes: vibRaw
          ?.map((e) => VibrationalMode.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      dftAttachments: dftRaw != null
          ? dftRaw
              .map((e) => DftAttachment.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList()
          : const [],
      fromBackend: data['from_backend'] as bool? ?? false,
      modelUsed: data['model_used'] as String?,
      reactionName: (data['template_name'] ?? data['reaction_name'] ?? data['name'] ?? data['title']) as String?,
      templateId: (data['template_id'] ?? data['templateId']) as String?,
      activityType: data['activity_type'] as String?,
      category: data['category'] as String?,
      slug: data['slug'] as String?,
      trajectoryStoragePath: data['trajectory_storage_path'] as String?,
      trajectorySha256: data['trajectory_sha256'] as String?,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  /// Offloads full-fidelity trajectories (> 250 KB) to Cloud Storage as `.json.gz`
  /// while keeping a 3-frame `[first, TS, last]` preview inline in Firestore.
  Future<Map<String, dynamic>> prepareCloudPayload(
    ReactionStatusResponse normalized,
    String uid,
  ) async {
    final jsonMap = normalized.toJson();
    final frames = normalized.trajectoryFrames;
    if (frames == null || frames.isEmpty) return jsonMap;

    final approxBytes = frames.fold<int>(0, (acc, f) => acc + f.length);
    if (approxBytes <= trajectoryOffloadThresholdBytes) {
      return jsonMap;
    }

    final targetId = normalized.reactionId;
    final storagePath = 'users/$uid/trajectories/$targetId.json.gz';
    try {
      final rawJson = jsonEncode({
        'reaction_id': targetId,
        'trajectory_frames': frames,
        if (normalized.energyProfile != null)
          'energy_profile': normalized.energyProfile,
        if (normalized.energyProfileEv != null)
          'energy_profile_ev': normalized.energyProfileEv,
        if (normalized.maxEnergyIndex != null)
          'max_energy_index': normalized.maxEnergyIndex,
      });
      final gzipped = await GzipCodecHelper.encode(
        Uint8List.fromList(utf8.encode(rawJson)),
      );
      final uploaded = await _storage.uploadBytes(
        path: storagePath,
        bytes: gzipped,
        contentType: 'application/gzip',
        customMetadata: {
          'uid': uid,
          'reaction_id': targetId,
          'frame_count': '${frames.length}',
        },
      );
      jsonMap['trajectory_storage_path'] = uploaded.storagePath;
      if (uploaded.sha256.isNotEmpty) {
        jsonMap['trajectory_sha256'] = uploaded.sha256;
      }
    } catch (e) {
      debugPrint('[FirestoreReactionRepository] Trajectory offload fallback: $e');
    }

    // Keep [first, TS, last] inline so History preview cards stay under 1 MiB.
    final tsIdx = (normalized.maxEnergyIndex ?? (frames.length ~/ 2))
        .clamp(0, frames.length - 1);
    jsonMap['trajectory_frames'] = <String>{
      frames.first,
      frames[tsIdx],
      frames.last,
    }.toList();
    return jsonMap;
  }

  /// Downloads and decompresses offloaded full trajectories when needed.
  /// Respects [AdaptiveQualityGovernor.currentBudget.enableBackgroundPrefetch]
  /// unless [force] is true (e.g., when user taps Play/Scrub).
  Future<ReactionStatusResponse> hydrateTrajectory(
    ReactionStatusResponse response, {
    bool force = false,
  }) async {
    final path = response.trajectoryStoragePath;
    if (path == null || path.isEmpty) return response;
    if ((response.trajectoryFrames?.length ?? 0) > 3) return response;
    if (!force && !AdaptiveQualityGovernor.instance.currentBudget.enableBackgroundPrefetch) {
      return response;
    }

    try {
      final rawBytes = await _storage.downloadBytes(
        path,
        expectedSha256: response.trajectorySha256,
      );
      if (rawBytes == null || rawBytes.isEmpty) return response;
      final decodedBytes = await GzipCodecHelper.decode(rawBytes);
      final decoded = jsonDecode(utf8.decode(decodedBytes));
      if (decoded is Map<String, dynamic>) {
        final rawFrames = decoded['trajectory_frames'];
        if (rawFrames is List && rawFrames.isNotEmpty) {
          return ReactionStatusResponse(
            reactionId: response.reactionId,
            state: response.state,
            progress: response.progress,
            message: response.message,
            error: response.error,
            energyProfile: response.energyProfile,
            energyProfileEv: response.energyProfileEv,
            trajectoryFrames: rawFrames.map((e) => e.toString()).toList(),
            vibrationalModes: response.vibrationalModes,
            maxEnergyIndex: response.maxEnergyIndex,
            createdAt: response.createdAt,
            updatedAt: response.updatedAt,
            dftAttachments: response.dftAttachments,
            fromBackend: response.fromBackend,
            modelUsed: response.modelUsed,
            reactionName: response.reactionName,
            templateId: response.templateId,
            activityType: response.activityType,
            category: response.category,
            slug: response.slug,
            trajectoryStoragePath: response.trajectoryStoragePath,
            trajectorySha256: response.trajectorySha256,
          );
        }
      }
    } catch (e) {
      debugPrint('[FirestoreReactionRepository] Trajectory hydration skipped: $e');
    }
    return response;
  }
}