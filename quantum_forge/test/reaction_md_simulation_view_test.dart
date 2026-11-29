import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantum_forge/core/services/auth_service.dart';
import 'package:quantum_forge/core/services/reaction_repository.dart';
import 'package:quantum_forge/core/services/storage_service.dart';
import 'package:quantum_forge/core/simulations/reaction_md_simulation_view.dart';
import 'package:quantum_forge/core/state/quantum_provider.dart';
import 'package:quantum_forge/core/widgets/locked_animation_placeholder.dart';
import 'package:quantum_forge/core/widgets/ngl/avogadro_geometry.dart';
import 'package:quantum_forge/core/widgets/reaction_animation_widget.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_templates.dart';
import 'package:quantum_forge/features/reaction_runner/data/models/reaction_models.dart';
import 'package:quantum_forge/state/reaction_provider.dart';

class _FakeAuthService implements AuthService {
  @override
  Future<String> getUserId() async => 'test-user';
  @override
  Future<bool> isAuthenticated() async => true;
  @override
  Future<void> signOut() async {}
  @override
  Future<void> signIn(String email, String password) async {}
  @override
  Future<void> signUp(String email, String password) async {}
  @override
  Future<void> signInWithGoogle() async {}
  @override
  Future<void> sendPasswordResetEmail(String email) async {}
  @override
  Future<void> signInWithGhostAccount() async {}
  @override
  Future<void> signInWithPasskey(String email) async {}
}

class _FakeStorageService implements StorageService {
  @override
  Future<StoredFile> uploadBytes({
    required String userId,
    required String reactionId,
    required String fileName,
    required Uint8List bytes,
  }) async =>
      const StoredFile(locator: 'test');

  @override
  Future<StoredFile> uploadFile({
    required String userId,
    required String reactionId,
    required String fileName,
    required String filePath,
  }) async =>
      const StoredFile(locator: 'test');

  @override
  Future<String> readAsString(StoredFile file) async => '';

  @override
  Future<void> deleteReactionFiles(String userId, String reactionId) async {}
}

class _FakeReactionRepo implements ReactionRepository {
  @override
  Future<String> createReaction(Map<String, dynamic> reactionData) async => 'r-1';
  @override
  Stream<ReactionStatusResponse> watchReaction(String reactionId) => const Stream.empty();
  @override
  Future<ReactionStatusResponse?> getReaction(String reactionId) async => null;
  @override
  Future<ReactionStatusResponse?> findCachedTemplateReaction(String templateId, Map<String, dynamic> settingsMap) async => null;
  @override
  Future<void> updateReaction(String reactionId, Map<String, dynamic> fields) async {}
  @override
  Future<List<ReactionStatusResponse>> listReactions(String userId) async => [];
  @override
  Future<void> deleteReaction(String reactionId) async {}
  @override
  Future<void> saveCompletedReaction(ReactionStatusResponse response, [String? userId]) async {}
  @override
  Future<int> getCategoryTotalCount([String? categoryName]) async => 0;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ReactionMdSimulationView Parity & Architecture Tests', () {
    testWidgets('renders ReactionAnimationWidget with 0.5x speed, CPK spacefill and 460px ClipRect bounds', (tester) async {
      final template = kReactionTemplates.first;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReactionMdSimulationView.fromTemplate(
              template: template,
              isUserSignedIn: true,
            ),
          ),
        ),
      );
      await tester.pump();

      // Bounded viewport: SizedBox(height: 460) + ClipRect
      final sizedBoxFinder = find.byWidgetPredicate(
        (w) => w is SizedBox && w.height == 460.0,
      );
      expect(sizedBoxFinder, findsOneWidget);
      expect(find.byType(ClipRect), findsWidgets);

      // Trajectory and widget instantiation
      final animFinder = find.byType(ReactionAnimationWidget);
      expect(animFinder, findsOneWidget);

      final animWidget = tester.widget<ReactionAnimationWidget>(animFinder);
      expect(animWidget.trajectoryFrames.length, equals(61));
      expect(animWidget.initialPlaybackSpeed, equals(0.5));
      expect(animWidget.displayType, equals(AvogadroDisplayType.vanDerWaals));

      // Indicator badge: Atomic Viewer (not Ball and Stick)
      expect(find.text('Atomic Viewer'), findsOneWidget);
      expect(find.text('Ball and Stick'), findsNothing);
    });

    testWidgets('caches 61 frames in memory so subsequent template calls re-use identical frames', (tester) async {
      final template = kReactionTemplates.first;

      final frames1 = ReactionMdSimulationView.getOrGenerateTrajectory(template, frameCount: 61);
      final frames2 = ReactionMdSimulationView.getOrGenerateTrajectory(template, frameCount: 61);

      expect(frames1.length, equals(61));
      expect(identical(frames1, frames2), isTrue);

      final energy1 = ReactionMdSimulationView.getOrGenerateEnergyProfile(template, frameCount: 61);
      final energy2 = ReactionMdSimulationView.getOrGenerateEnergyProfile(template, frameCount: 61);

      expect(energy1.length, equals(61));
      expect(identical(energy1, energy2), isTrue);
    });

    testWidgets('renders LockedAnimationPlaceholder when user is not signed in', (tester) async {
      final template = kReactionTemplates.first;
      bool signInTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReactionMdSimulationView.fromTemplate(
              template: template,
              isUserSignedIn: false,
              onSignInRequested: () {
                signInTapped = true;
              },
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(LockedAnimationPlaceholder), findsOneWidget);
      expect(find.byType(ReactionAnimationWidget), findsNothing);

      await tester.tap(find.text('Sign In / Register'));
      await tester.pump();
      expect(signInTapped, isTrue);
    });

    testWidgets('listens to live ReactionNotifier and updates trajectory automatically', (tester) async {
      final notifier = ReactionNotifier(
        _FakeAuthService(),
        _FakeStorageService(),
        _FakeReactionRepo(),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChangeNotifierProvider<ReactionNotifier>.value(
              value: notifier,
              child: const ReactionMdSimulationView(),
            ),
          ),
        ),
      );
      await tester.pump();

      // Initially renders default template fallback frames
      var anim = tester.widget<ReactionAnimationWidget>(find.byType(ReactionAnimationWidget));
      expect(anim.trajectoryFrames.length, equals(61));

      // Push custom live reaction status into notifier
      final customFrames = ['1\n\nC 0.0 0.0 0.0', '1\n\nC 1.0 1.0 1.0'];
      notifier.value = ReactionStatusResponse(
        reactionId: 'test-rx-001',
        state: ReactionState.completed,
        message: 'Completed test run',
        reactionName: 'Test Live Simulation',
        progress: 1.0,
        trajectoryFrames: customFrames,
        energyProfile: [0.0, 15.0],
        maxEnergyIndex: 1,
      );

      await tester.pump();

      anim = tester.widget<ReactionAnimationWidget>(find.byType(ReactionAnimationWidget));
      expect(anim.trajectoryFrames, equals(customFrames));
      expect(anim.energyProfile, equals([0.0, 15.0]));
    });
  });
}
