import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantum_forge/core/services/app_storage.dart';
import 'package:quantum_forge/core/services/file_picker_service.dart';
import 'package:quantum_forge/core/services/firebase_storage_service.dart';
import 'package:quantum_forge/core/services/firestore_reaction_repository.dart';
import 'package:quantum_forge/core/state/quantum_provider.dart';
import 'package:quantum_forge/core/theme/theme_provider.dart';
import 'package:quantum_forge/features/profile/data/user_profile_repository.dart';
import 'package:quantum_forge/features/profile/state/user_profile_provider.dart';
import 'package:quantum_forge/features/reaction_library/data/firestore_library_repository.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_templates.dart';
import 'package:quantum_forge/features/reaction_runner/data/models/reaction_models.dart';
import 'package:quantum_forge/screens/profile_screen.dart';

class _InMemoryStorageRepository implements StorageRepository {
  final Map<String, Uint8List> files = {};
  final List<String> deletedPaths = [];

  @override
  Future<StorageUploadResult> uploadBytes({
    required String path,
    required Uint8List bytes,
    required String contentType,
    Map<String, String>? customMetadata,
    String? cacheControl,
    void Function(double progress)? onProgress,
  }) async {
    onProgress?.call(0.5);
    files[path] = bytes;
    onProgress?.call(1.0);
    return StorageUploadResult(
      storagePath: path,
      downloadUrl: 'https://storage.example.com/$path',
      byteCount: bytes.length,
      contentType: contentType,
    );
  }

  @override
  Future<Uint8List?> downloadBytes(
    String storagePath, {
    int maxSizeBytes = 15 * 1024 * 1024,
    String? expectedSha256,
  }) async {
    return files[storagePath];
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
  });

  group('UserProfileRepository & Firebase Storage', () {
    test('guest mode persists profile fields locally via AppStorage', () async {
      final storage = _InMemoryStorageRepository();
      final repo = UserProfileRepository(
        storage: storage,
        uidOverride: () => null,
        useFirebase: false,
      );

      final initial = await repo.loadProfile();
      expect(initial.isGuest, isTrue);

      final updated = await repo.updateProfileFields(
        initial,
        displayName: 'Dr. Ali',
        institution: 'Dart Nexus Lab',
        curriculumTrack: 'MBBS',
        specialty: 'Cardiology',
        bio: 'Coronary hemodynamics researcher',
      );
      expect(updated.displayName, 'Dr. Ali');

      final reloaded = await repo.loadProfile();
      expect(reloaded.displayName, 'Dr. Ali');
      expect(reloaded.institution, 'Dart Nexus Lab');
      expect(reloaded.curriculumTrack, 'MBBS');
    });

    test('authenticated avatar upload replaces and cleans up previous avatar', () async {
      final storage = _InMemoryStorageRepository();
      final repo = UserProfileRepository(
        storage: storage,
        uidOverride: () => 'uid_test_1',
        useFirebase: false,
      );

      var profile = await repo.loadProfile();
      expect(profile.isGuest, isFalse);

      profile = await repo.uploadAvatar(
        profile,
        Uint8List.fromList([1, 2, 3, 4]),
      );
      final firstPath = profile.avatarStoragePath!;
      expect(firstPath, startsWith('users/uid_test_1/profile/avatar_'));
      expect(storage.files.containsKey(firstPath), isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 5));
      profile = await repo.uploadAvatar(
        profile,
        Uint8List.fromList([5, 6, 7, 8]),
      );
      final secondPath = profile.avatarStoragePath!;
      expect(secondPath, isNot(equals(firstPath)));
      expect(storage.deletedPaths, contains(firstPath));
      expect(storage.files.containsKey(secondPath), isTrue);

      profile = await repo.removeAvatar(profile);
      expect(profile.photoUrl, isNull);
      expect(storage.deletedPaths, contains(secondPath));
    });

    test('credential and cloud export upload & delete manage storage paths', () async {
      final storage = _InMemoryStorageRepository();
      final repo = UserProfileRepository(
        storage: storage,
        uidOverride: () => 'uid_test_2',
        useFirebase: false,
      );

      var profile = await repo.loadProfile();
      profile = await repo.uploadCredential(
        profile,
        Uint8List.fromList(utf8.encode('%PDF-1.4 test')),
        fileName: 'mbbs_degree.pdf',
        contentType: 'application/pdf',
      );
      expect(profile.credentials.length, 1);
      final credPath = profile.credentials.first.storagePath;
      expect(credPath, startsWith('users/uid_test_2/profile/credentials/'));
      expect(storage.files.containsKey(credPath), isTrue);

      profile = await repo.deleteCredential(profile, profile.credentials.first);
      expect(profile.credentials, isEmpty);
      expect(storage.deletedPaths, contains(credPath));

      final exportRec = await repo.saveCloudExport(
        name: 'cardiocath_stemi.json',
        source: 'CardioCath 3D',
        bytes: Uint8List.fromList(utf8.encode('{"ffr":0.71}')),
        contentType: 'application/json',
      );
      expect(exportRec.storagePath, startsWith('users/uid_test_2/exports/'));
      expect(storage.files.containsKey(exportRec.storagePath), isTrue);

      profile = profile.copyWith(exports: [exportRec]);
      profile = await repo.deleteCloudExport(profile, exportRec);
      expect(profile.exports, isEmpty);
      expect(storage.deletedPaths, contains(exportRec.storagePath));
    });
  });

  group('Trajectory & Library Artifact Offload', () {
    test('FirestoreReactionRepository offloads >250KB trajectories and hydrates full frames', () async {
      final storage = _InMemoryStorageRepository();
      final repo = FirestoreReactionRepository(storage: storage);

      final bigFrame = '1\nframe\n${'C 0.0 0.0 0.0\n' * 200}';
      final frames = List<String>.generate(100, (i) => '$i:$bigFrame');

      final reaction = ReactionStatusResponse(
        reactionId: 'rxn_big_1',
        state: ReactionState.completed,
        progress: 1.0,
        trajectoryFrames: frames,
        maxEnergyIndex: 50,
      );

      final payload = await repo.prepareCloudPayload(reaction, 'uid_traj');
      final storagePath = payload['trajectory_storage_path'] as String?;
      expect(storagePath, 'users/uid_traj/trajectories/rxn_big_1.json.gz');
      expect(storage.files.containsKey(storagePath), isTrue);
      expect((payload['trajectory_frames'] as List).length, 3);

      final summaryResponse = ReactionStatusResponse(
        reactionId: 'rxn_big_1',
        state: ReactionState.completed,
        progress: 1.0,
        trajectoryFrames: (payload['trajectory_frames'] as List).cast<String>(),
        trajectoryStoragePath: storagePath,
      );

      final hydrated = await repo.hydrateTrajectory(summaryResponse);
      expect(hydrated.trajectoryFrames?.length, 100);
      expect(hydrated.trajectoryFrames?.first, frames.first);
    });

    test('FirestoreLibraryRepository offloads >100KB 3D structures to artifacts bucket', () async {
      final storage = _InMemoryStorageRepository();
      final repo = FirestoreLibraryRepository(storage: storage);

      final largeXyz = '1000\nlarge\n${'C 0.0 0.0 0.0\n' * 4000}';
      final tpl = ReactionTemplate(
        id: 'rx_med_large_peptide',
        name: 'Large Peptide',
        iupacName: 'Peptide',
        description: 'Large macromolecule',
        category: ReactionCategory.pharmaceutical,
        reactantXyz: largeXyz,
        productXyz: largeXyz,
        referenceEa: 14.0,
        doi: '10.1000/test',
        journalRef: 'Test Journal',
      );

      final payload = await repo.prepareArtifactPayload(
        {'id': tpl.id},
        tpl,
        isMedication: true,
      );
      expect(
        payload['artifact_storage_path'],
        'medications_artifacts/rx_med_large_peptide/structure.json',
      );
      expect(
        storage.files.containsKey(
          'medications_artifacts/rx_med_large_peptide/structure.json',
        ),
        isTrue,
      );
      expect((payload['reactant_xyz'] as String).startsWith('[offloaded]'), isTrue);
    });
  });

  group('ProfileScreen widget', () {
    testWidgets('renders guest banner and profile tabs', (tester) async {
      final storage = _InMemoryStorageRepository();
      final repo = UserProfileRepository(
        storage: storage,
        uidOverride: () => null,
        useFirebase: false,
      );
      final notifier = UserProfileNotifier(
        repository: repo,
        listenToAuth: false,
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ThemeNotifier>(create: (_) => ThemeNotifier()),
            ChangeNotifierProvider<UserProfileNotifier>.value(value: notifier),
            Provider<FilePickerService>(create: (_) => FilePickerService()),
          ],
          child: const MaterialApp(home: ProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Researcher Profile & Cloud Storage'), findsOneWidget);
      expect(find.textContaining('Guest Mode'), findsOneWidget);
      expect(find.text('Upload Avatar'), findsOneWidget);
    });
  });
}
