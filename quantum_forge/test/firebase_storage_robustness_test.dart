import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:quantum_forge/core/performance/adaptive_quality_governor.dart';
import 'package:quantum_forge/core/services/app_storage.dart';
import 'package:quantum_forge/core/services/firebase_storage_service.dart';
import 'package:quantum_forge/core/services/firestore_reaction_repository.dart';
import 'package:quantum_forge/features/profile/data/user_profile_repository.dart';
import 'package:quantum_forge/features/reaction_runner/data/models/reaction_models.dart';

class _RobustFakeStorage implements StorageRepository {
  final Map<String, Uint8List> files = {};
  final List<String> deletedPaths = [];
  bool corruptDownloads = false;

  @override
  Future<StorageUploadResult> uploadBytes({
    required String path,
    required Uint8List bytes,
    required String contentType,
    Map<String, String>? customMetadata,
    String? cacheControl,
    void Function(double progress)? onProgress,
  }) async {
    final digest = FirebaseStorageService.sha256Hex(bytes);
    files[path] = bytes;
    return StorageUploadResult(
      storagePath: path,
      downloadUrl: 'https://storage.example.com/$path',
      byteCount: bytes.length,
      contentType: contentType,
      sha256: digest,
    );
  }

  @override
  Future<Uint8List?> downloadBytes(
    String storagePath, {
    int maxSizeBytes = 15 * 1024 * 1024,
    String? expectedSha256,
  }) async {
    final raw = files[storagePath];
    if (raw == null) return null;
    final payload = corruptDownloads
        ? Uint8List.fromList([...raw.take(raw.length - 1), (raw.last ^ 0xFF)])
        : raw;
    if (expectedSha256 != null &&
        expectedSha256.isNotEmpty &&
        FirebaseStorageService.sha256Hex(payload) != expectedSha256) {
      return null;
    }
    return payload;
  }

  @override
  Future<void> deleteByPath(String? storagePath) async {
    if (storagePath == null || storagePath.isEmpty) return;
    deletedPaths.add(storagePath);
    files.remove(storagePath);
  }
}

void main() {
  setUp(() {
    AppStorage.clear();
    FirebaseStorageService.instance.clearCache();
    FirebaseStorageService.instance.resetCircuitBreaker();
    AdaptiveQualityGovernor.instance.setMode(AdaptiveQualityMode.auto);
  });

  group('Two-phase atomic avatar commit & rollback', () {
    test('deletes old avatar only after DB commit succeeds; rolls back new blob on DB failure', () async {
      final storage = _RobustFakeStorage();
      var failDb = false;

      final repo = UserProfileRepository(
        storage: storage,
        uidOverride: () => 'uid_atomic',
        useFirebase: false,
        dbCommitOverride: (uid, fields) async {
          if (failDb) {
            throw StateError('Simulated Firestore write failure');
          }
        },
      );

      var profile = await repo.loadProfile();
      profile = await repo.uploadAvatar(
        profile,
        Uint8List.fromList([10, 20, 30, 40]),
      );
      final firstPath = profile.avatarStoragePath!;
      expect(storage.files.containsKey(firstPath), isTrue);

      // Simulate Firestore commit failure on second avatar upload -> rolls back new blob, preserves old!
      failDb = true;
      await expectLater(
        () => repo.uploadAvatar(profile, Uint8List.fromList([50, 60, 70, 80])),
        throwsStateError,
      );
      expect(storage.files.containsKey(firstPath), isTrue);
      expect(storage.files.length, 1);
      expect(storage.deletedPaths.length, 1);

      // Re-enable DB commit -> succeeds and deletes firstPath
      failDb = false;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      profile = await repo.uploadAvatar(
        profile,
        Uint8List.fromList([50, 60, 70, 80]),
      );
      expect(storage.deletedPaths, contains(firstPath));
      expect(storage.files.containsKey(profile.avatarStoragePath), isTrue);
    });

    test('SHA-256 deduplication skips redundant avatar upload', () async {
      final storage = _RobustFakeStorage();
      final repo = UserProfileRepository(
        storage: storage,
        uidOverride: () => 'uid_dedup',
        useFirebase: false,
      );

      final bytes = Uint8List.fromList([1, 2, 3, 4, 5, 6]);
      var profile = await repo.loadProfile();
      profile = await repo.uploadAvatar(profile, bytes);
      final firstPath = profile.avatarStoragePath;

      final second = await repo.uploadAvatar(profile, bytes);
      expect(second.avatarStoragePath, firstPath);
      expect(storage.files.length, 1);
    });
  });

  group('StorageOutboxQueue offline persistence & flush', () {
    test('queues guest/offline items idempotently and flushes on sign-in', () async {
      final outbox = StorageOutboxQueue.instance;
      outbox.clear();

      final payload = Uint8List.fromList(utf8.encode('{"export":"ok"}'));
      outbox.enqueue(
        path: 'users/${StorageOutboxQueue.guestUidPlaceholder}/exports/test.json',
        bytes: payload,
        contentType: 'application/json',
        purpose: 'export',
        customMetadata: {'export_name': 'test.json', 'source': 'CardioCath 3D'},
      );
      // Duplicate enqueue with same path + sha256 should deduplicate
      outbox.enqueue(
        path: 'users/${StorageOutboxQueue.guestUidPlaceholder}/exports/test.json',
        bytes: payload,
        contentType: 'application/json',
        purpose: 'export',
        customMetadata: {'export_name': 'test.json', 'source': 'CardioCath 3D'},
      );
      expect(outbox.entries.length, 1);

      final storage = _RobustFakeStorage();
      final flushed = await outbox.flush(storage: storage, uid: 'uid_signed_in');
      expect(flushed, 1);
      expect(outbox.entries, isEmpty);
      expect(
        storage.files.containsKey('users/uid_signed_in/exports/test.json'),
        isTrue,
      );
    });
  });

  group('AdaptiveQualityGovernor cache trimming & deferred hydration', () {
    test('step-down to Lite trims Storage LRU cache to <= 8 MB', () {
      final svc = FirebaseStorageService.instance;
      AdaptiveQualityGovernor.instance.setMode(AdaptiveQualityMode.maxQuality);
      expect(svc.maxCacheBytes, 32 * 1024 * 1024);

      // Insert 12 MB across three 4 MB chunks
      final chunk = Uint8List(4 * 1024 * 1024);
      svc.putInCache('k1', chunk);
      svc.putInCache('k2', chunk);
      svc.putInCache('k3', chunk);
      expect(svc.currentCacheBytes, 12 * 1024 * 1024);

      // Step down to Battery Saver (Lite) -> maxCacheBytes drops to 8 MB and auto-trims
      AdaptiveQualityGovernor.instance.setMode(AdaptiveQualityMode.batterySaver);
      expect(svc.maxCacheBytes, 8 * 1024 * 1024);
      expect(svc.currentCacheBytes, lessThanOrEqualTo(8 * 1024 * 1024));
    });

    test('defers trajectory hydration on Lite tier unless force=true, and rejects corrupt SHA-256', () async {
      final storage = _RobustFakeStorage();
      final repo = FirestoreReactionRepository(storage: storage);

      final bigFrame = '1\nframe\n${'C 0.0 0.0 0.0\n' * 200}';
      final frames = List<String>.generate(100, (i) => '$i:$bigFrame');
      final reaction = ReactionStatusResponse(
        reactionId: 'rxn_gov_1',
        state: ReactionState.completed,
        progress: 1.0,
        trajectoryFrames: frames,
        maxEnergyIndex: 50,
      );

      final payload = await repo.prepareCloudPayload(reaction, 'uid_gov');
      final summary = ReactionStatusResponse(
        reactionId: 'rxn_gov_1',
        state: ReactionState.completed,
        progress: 1.0,
        trajectoryFrames: (payload['trajectory_frames'] as List).cast<String>(),
        trajectoryStoragePath: payload['trajectory_storage_path'] as String?,
        trajectorySha256: payload['trajectory_sha256'] as String?,
      );

      // Simulated 2g/3g/saveData budget disables enableBackgroundPrefetch -> background hydration stays 3 frames
      AdaptiveQualityGovernor.instance.budgetNotifier.value =
          QualityBudget.forTier(QualityTier.lite, enableBackgroundPrefetch: false);
      expect(
        AdaptiveQualityGovernor.instance.currentBudget.enableBackgroundPrefetch,
        isFalse,
      );
      final deferred = await repo.hydrateTrajectory(summary);
      expect(deferred.trajectoryFrames?.length, 3);

      // Corrupted download is rejected by SHA-256 check even with force=true
      storage.corruptDownloads = true;
      final rejected = await repo.hydrateTrajectory(summary, force: true);
      expect(rejected.trajectoryFrames?.length, 3);

      // Clean download with force=true hydrates all 100 frames
      storage.corruptDownloads = false;
      final hydrated = await repo.hydrateTrajectory(summary, force: true);
      expect(hydrated.trajectoryFrames?.length, 100);
    });
  });
}
