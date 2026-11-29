// ============================================================================
// Analytics MD Simulation OOP Architecture Test Suite
// ----------------------------------------------------------------------------
// Verifies encapsulation, invariant physics & pacing, 61/121-frame Catmull-Rom
// spline smoothing, and cross-screen reusability of AnalyticsMdSimulationController
// and AnalyticsMdSimulationView across Analytics, Home, and Reaction Detail.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantum_forge/core/simulation/analytics_md_simulation.dart';
import 'package:quantum_forge/core/widgets/ngl/avogadro_geometry.dart';
import 'package:quantum_forge/core/widgets/locked_animation_placeholder.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_templates.dart';
import 'package:quantum_forge/features/reaction_runner/data/models/reaction_models.dart';

void main() {
  group('AnalyticsMdSimulationController OOP Encapsulation Tests', () {
    const sampleFrame1 = '3\nWater reactant\nO 0.0 0.0 0.0\nH 0.0 0.7 0.6\nH 0.0 -0.7 0.6';
    const sampleFrame2 = '3\nWater TS\nO 0.0 0.0 0.2\nH 0.0 0.8 0.7\nH 0.0 -0.8 0.7';
    const sampleFrame3 = '3\nWater product\nO 0.0 0.0 0.5\nH 0.0 0.9 0.8\nH 0.0 -0.9 0.8';

    test('Initializes with Analytics relaxed pacing and standard defaults', () {
      final controller = AnalyticsMdSimulationController(
        initialFrames: [sampleFrame1, sampleFrame2, sampleFrame3],
        initialEnergyProfile: [0.0, 15.4, -5.2],
        autoPlay: false,
      );

      expect(AnalyticsMdSimulationController.baseStepDurationMs, equals(2600));
      expect(controller.playbackSpeed, equals(0.5)); // 0.5x relaxed pacing
      expect(controller.isPlaying, isFalse);
      expect(controller.isHdSmooth, isFalse);
      expect(controller.representationMode, equals(AvogadroDisplayType.ballAndStick));
      expect(controller.showBondNumbers, isFalse);
      expect(controller.autoRotate, isTrue);
      expect(controller.currentIndex, equals(0));
      expect(controller.effectiveFrames.length, equals(61)); // Smoothed to 61 frames
      expect(controller.effectiveEnergyProfile.length, equals(61));

      controller.dispose();
    });

    test('Play, pause, and togglePlayPause mutate state and notify listeners', () {
      final controller = AnalyticsMdSimulationController(
        initialFrames: [sampleFrame1, sampleFrame2],
        autoPlay: false,
      );

      int notifyCount = 0;
      controller.addListener(() => notifyCount++);

      controller.play();
      expect(controller.isPlaying, isTrue);
      expect(notifyCount, equals(1));

      controller.pause();
      expect(controller.isPlaying, isFalse);
      expect(notifyCount, equals(2));

      controller.togglePlayPause();
      expect(controller.isPlaying, isTrue);
      expect(notifyCount, equals(3));

      controller.dispose();
    });

    test('Playback speed mutation enforces valid range and reschedules pacing', () {
      final controller = AnalyticsMdSimulationController(
        initialFrames: [sampleFrame1, sampleFrame2],
        autoPlay: true,
      );

      controller.setPlaybackSpeed(1.0);
      expect(controller.playbackSpeed, equals(1.0));

      controller.setPlaybackSpeed(2.0);
      expect(controller.playbackSpeed, equals(2.0));

      controller.setPlaybackSpeed(0.25);
      expect(controller.playbackSpeed, equals(0.25));

      controller.dispose();
    });

    test('Frame stepping and semantic stage seeking wrap correctly', () {
      final controller = AnalyticsMdSimulationController(
        initialFrames: [sampleFrame1, sampleFrame2, sampleFrame3],
        autoPlay: false,
      );

      final total = controller.effectiveFrames.length;
      expect(controller.currentIndex, equals(0));
      expect(controller.currentStageLabel, contains('Reactant'));

      // Step backwards wraps to end
      controller.stepPrevious();
      expect(controller.currentIndex, equals(total - 1));
      expect(controller.currentStageLabel, contains('Product'));

      // Step forward wraps back to start
      controller.stepNext();
      expect(controller.currentIndex, equals(0));

      // Seek to transition state
      controller.seekToStage(1);
      expect(controller.currentIndex, equals(controller.effectiveMaxEnergyIndex));
      expect(controller.currentStageLabel, contains('Transition State'));

      controller.dispose();
    });

    test('HD smooth toggles between 61-frame standard and 121-frame spline', () {
      final controller = AnalyticsMdSimulationController(
        initialFrames: [sampleFrame1, sampleFrame2, sampleFrame3],
        autoPlay: false,
      );

      expect(controller.effectiveFrames.length, equals(61));
      expect(controller.effectiveFps, equals(15));

      controller.setHdSmooth(true);
      expect(controller.isHdSmooth, isTrue);
      expect(controller.effectiveFrames.length, equals(121));
      expect(controller.effectiveFps, equals(24));

      controller.toggleHdSmooth();
      expect(controller.isHdSmooth, isFalse);
      expect(controller.effectiveFrames.length, equals(61));

      controller.dispose();
    });

    test('Camera reset triggers increment and listener notification', () {
      final controller = AnalyticsMdSimulationController(
        initialFrames: [sampleFrame1, sampleFrame2],
        autoPlay: false,
      );

      int notifyCount = 0;
      controller.addListener(() => notifyCount++);

      expect(controller.cameraResetTrigger, equals(0));
      controller.resetCamera();
      expect(controller.cameraResetTrigger, equals(1));
      expect(notifyCount, equals(1));

      controller.dispose();
    });

    test('loadFromTemplate loads curated reaction into controller', () {
      final controller = AnalyticsMdSimulationController(autoPlay: false);
      final template = kReactionTemplates.first;

      controller.loadFromTemplate(template, frameCount: 61, autoPlay: false);

      expect(controller.reactionTitle, equals(template.name));
      expect(controller.effectiveFrames.length, equals(61));
      expect(controller.effectiveEnergyProfile.length, equals(61));
      expect(controller.currentIndex, equals(0));

      controller.dispose();
    });

    test('loadFromStatus loads backend execution response into controller', () {
      final controller = AnalyticsMdSimulationController(autoPlay: false);
      final status = ReactionStatusResponse(
        reactionId: 'test-rx-101',
        state: ReactionState.completed,
        message: 'Completed with 121 frames',
        reactionName: 'Diels-Alder Cycloaddition',
        progress: 1.0,
        trajectoryFrames: [sampleFrame1, sampleFrame2, sampleFrame3],
        energyProfile: [0.0, 22.4, -18.2],
        maxEnergyIndex: 1,
        createdAt: DateTime.now(),
      );

      controller.loadFromStatus(status, autoPlay: false);

      expect(controller.reactionTitle, equals('Diels-Alder Cycloaddition'));
      expect(controller.effectiveFrames.length, equals(61));
      expect(controller.effectiveEnergyProfile.length, equals(61));

      controller.dispose();
    });
  });

  group('AnalyticsMdSimulationView Polymorphic UI Tests', () {
    const sampleFrame1 = '3\nWater\nO 0.0 0.0 0.0\nH 0.0 0.7 0.6\nH 0.0 -0.7 0.6';
    const sampleFrame2 = '3\nWater\nO 0.0 0.0 0.3\nH 0.0 0.8 0.7\nH 0.0 -0.8 0.7';

    testWidgets('Renders bounded container and header controls', (tester) async {
      final controller = AnalyticsMdSimulationController(
        initialFrames: [sampleFrame1, sampleFrame2],
        autoPlay: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 800,
                height: 500,
                child: AnalyticsMdSimulationView(
                  controller: controller,
                  height: 460,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify speed chips
      expect(find.text('0.5x'), findsWidgets);
      expect(find.text('1.0x'), findsWidgets);
      expect(find.text('2.0x'), findsWidgets);

      // Verify spline chip
      expect(find.text('61F Spline'), findsOneWidget);

      // Verify Stage stepper
      expect(find.byIcon(Icons.skip_previous_rounded), findsOneWidget);
      expect(find.byIcon(Icons.skip_next_rounded), findsOneWidget);

      // Verify Camera reset icon
      expect(find.byIcon(Icons.center_focus_strong), findsWidgets);

      controller.dispose();
    });

    testWidgets('Renders LockedAnimationPlaceholder when unauthorized', (tester) async {
      final controller = AnalyticsMdSimulationController(
        initialFrames: [sampleFrame1, sampleFrame2],
        autoPlay: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnalyticsMdSimulationView(
              controller: controller,
              height: 460,
              isUserAuthorized: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LockedAnimationPlaceholder), findsOneWidget);
      expect(find.text('3D Reaction Simulation Locked'), findsOneWidget);

      controller.dispose();
    });

    testWidgets('AnalyticsMdSimulationView.fromReaction factory instantiates cleanly', (tester) async {
      final template = kReactionTemplates.first;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnalyticsMdSimulationView.fromReaction(
              template: template,
              height: 460,
              autoPlay: false,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(AnalyticsMdSimulationView), findsOneWidget);
    });
  });
}
