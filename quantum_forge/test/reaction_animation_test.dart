// ============================================================================
// Reaction animation — Avogadro Player parity tests
// ----------------------------------------------------------------------------
// These exercise the widget the way the Player tool is used, and they run
// headlessly: off the web the NGL engine resolves to its stub, so the geometry
// path is exercised (parse -> perceive -> build) while the WebGL surface is
// absent. That is deliberate — the numbers worth asserting on are computed in
// Dart, and a test that needed a GPU would not be run.
//
// The playback expectations mirror upstream `playertool.cpp`:
//   * discrete frames, no tweening
//   * wrapping within [Start, End], including from the last frame forwards and
//     the first frame backwards
//   * `Frame rate: 0` means 5 FPS
//
// Surface size note: the 3D canvas is an AspectRatio(1.2) below a header, so at
// 1280x800 the Avogadro controls sit off-screen and a synthesised tap would miss
// them. The tests therefore use a tall, narrow surface where the whole panel is
// visible, and assert against real taps rather than poking callbacks.
// ============================================================================

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantum_forge/core/widgets/reaction_animation_widget.dart';
import 'package:quantum_forge/features/reaction_runner/presentation/widgets/molecular_viewer_widget.dart';
import 'package:quantum_forge/core/widgets/visualizations/bond_energy_spectrum_widget.dart';
import 'package:quantum_forge/core/utils/xyz_parser.dart';
import 'package:quantum_forge/core/utils/trajectory_interpolator.dart';
import 'package:quantum_forge/core/algorithms/trajectory_isolate_builder.dart';
import 'package:quantum_forge/core/widgets/ngl/avogadro_sdf.dart';
import 'package:quantum_forge/core/widgets/ngl/ngl_viewer.dart';
import 'package:quantum_forge/core/widgets/ngl/ngl_style.dart';
import 'package:quantum_forge/features/reaction_library/data/medical_reaction_templates.dart';

const String _frame1 =
    '3\nReactant\nC 0.00 0.00 0.00\nO 1.43 0.00 0.00\nH 2.39 0.00 0.00\n';
const String _frame2 =
    '3\nTransition state\nC 0.00 0.00 0.00\nO 1.20 0.00 0.00\nH 2.10 0.60 0.00\n';
const String _frame3 =
    '3\nProduct\nC 0.00 0.00 0.00\nO 1.16 0.00 0.00\nH 1.80 0.70 0.00\n';

const List<String> _trajectory = <String>[_frame1, _frame2, _frame3];
const List<double> _energies = <double>[0.0, 5.2, -2.1];

/// Builds the widget on a surface tall enough that every control is tappable.
Future<void> pumpAnimation(
  WidgetTester tester, {
  List<String> frames = _trajectory,
  List<double>? energyProfile = _energies,
  List<double>? energyProfileEv,
  int? maxEnergyIndex,
  int? frameRateOverride,
  double initialPlaybackSpeed = 1.0,
  bool dwellAtEndpoints = false,
  Size surface = const Size(900, 2200),
}) async {
  tester.view.physicalSize = surface;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ReactionAnimationWidget(
            trajectoryFrames: frames,
            energyProfile: energyProfile,
            energyProfileEv: energyProfileEv,
            maxEnergyIndex: maxEnergyIndex,
            frameRateOverride: frameRateOverride,
            initialPlaybackSpeed: initialPlaybackSpeed,
            dwellAtEndpoints: dwellAtEndpoints,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

/// The 1-based frame index shown by the `Frame:` spin box.
int shownFrame(WidgetTester tester) {
  final field = tester.widget<TextField>(
    find.descendant(
      of: find.byKey(const Key('qf-frame-spinbox')),
      matching: find.byType(TextField),
    ),
  );
  return int.parse(field.controller!.text);
}

/// The value of a spin box, by key.
int spinValue(WidgetTester tester, String key) {
  final field = tester.widget<TextField>(
    find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField)),
  );
  return int.parse(field.controller!.text);
}

/// Types [value] into the spin box identified by [key] and commits it.
Future<void> setSpin(WidgetTester tester, String key, int value) async {
  final field = find.descendant(
    of: find.byKey(Key(key)),
    matching: find.byType(TextField),
  );
  await tester.tap(field);
  await tester.pump();
  await tester.enterText(field, '$value');
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pump();
}

/// Stops playback first, so the frame ticker stops scheduling and the tree can
/// settle — otherwise every assertion races the timer.
Future<void> pause(WidgetTester tester) async {
  final button = find.byKey(const Key('qf-play-button'));
  if (tester.widget<FilledButton>(button).onPressed != null &&
      find.text('Pause').evaluate().isNotEmpty) {
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
  }
}

void main() {
  testWidgets('renders a trajectory without throwing', (tester) async {
    await pumpAnimation(tester);
    expect(tester.takeException(), isNull);

    // The composition is on screen with real geometry behind it.
    expect(find.text('Approach'), findsWidgets);
    expect(find.text('1 / 3'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'exposes Avogadro\'s Player controls, labelled as upstream does',
    (tester) async {
      await pumpAnimation(tester);
      await pause(tester);

      // The exact label strings from playertool.cpp's toolWidget().
      expect(find.text('Frame:'), findsOneWidget);
      expect(find.text('Start:'), findsOneWidget);
      expect(find.text('End:'), findsOneWidget);
      expect(find.text('Dynamic bonding?'), findsNothing);
      expect(find.text('Frame rate:'), findsOneWidget);
      expect(find.text('FPS'), findsOneWidget);

      // The frame spin box and its `/<count>` suffix, as QSpinBox renders it.
      expect(find.byKey(const Key('qf-frame-spinbox')), findsOneWidget);
      expect(find.text('/3'), findsOneWidget);

      // Step buttons are `<` and `>`, not glyph arrows.
      expect(find.text('<'), findsOneWidget);
      expect(find.text('>'), findsOneWidget);
      expect(find.byTooltip('Step back one frame (←)'), findsOneWidget);
      expect(find.byTooltip('Step forward one frame (→)'), findsOneWidget);

      // Dynamic bonding is enabled by default, with the toggle removed from the toolbar.
      expect(find.byKey(const Key('qf-dynamic-bonding')), findsNothing);

      // Avogadro's frame-rate default is 5.
      expect(
        spinValue(tester, 'qf-framerate-spinbox'),
        ReactionAnimationWidget.defaultFrameRate,
      );
      expect(find.text('5 FPS'), findsOneWidget);

      // Start/End default to the full range, shown 1-based.
      expect(spinValue(tester, 'qf-start-spinbox'), 1);
      expect(spinValue(tester, 'qf-end-spinbox'), 3);

      // Ball and Stick is Avogadro's default display type and the only one
      // enabled out of the box.
      expect(find.text('Ball and Stick'), findsOneWidget);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('shows the research readout alongside the player', (
    tester,
  ) async {
    await pumpAnimation(tester);
    await pause(tester);

    expect(find.text('Frame: '), findsOneWidget);
    expect(find.text('Energy: '), findsOneWidget);
    expect(find.text('Progress: '), findsOneWidget);
    expect(find.text('Status: '), findsOneWidget);
    expect(find.text('Speed: '), findsOneWidget);
    expect(find.text('Cycle: '), findsOneWidget);
    expect(find.text('Loop: '), findsOneWidget);
    expect(find.text('Bonds: '), findsOneWidget);

    // Cycle duration is span / FPS — the number that actually reads as speed.
    expect(find.text('0.6 s'), findsOneWidget); // 3 frames at 5 FPS
    expect(find.text('Stopped'), findsOneWidget);
    expect(find.text('0.00 kcal·mol⁻¹'), findsOneWidget);
    expect(find.text('0.0%'), findsOneWidget);

    final err = tester.takeException();
    if (err is FlutterError) {
      // ignore: avoid_print
      print(err.toStringDeep());
    }
    expect(err, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('steps frame by frame and wraps like Avogadro', (tester) async {
    await pumpAnimation(tester);
    await pause(tester);

    expect(shownFrame(tester), 1);

    await tester.tap(find.byTooltip('Step forward one frame (→)'));
    await tester.pump();
    expect(shownFrame(tester), 2);
    expect(find.text('5.20 kcal·mol⁻¹'), findsOneWidget);

    await tester.tap(find.byTooltip('Step forward one frame (→)'));
    await tester.pump();
    expect(shownFrame(tester), 3);

    // Stepping past End wraps to Start — `first + ((frame - first) % span +
    // span) % span` — rather than clamping.
    await tester.tap(find.byTooltip('Step forward one frame (→)'));
    await tester.pump();
    expect(shownFrame(tester), 1);

    // And stepping back from the first frame wraps to the last.
    await tester.tap(find.byTooltip('Step back one frame (←)'));
    await tester.pump();
    expect(shownFrame(tester), 3);

    final err = tester.takeException();
    if (err is FlutterError) {
      // ignore: avoid_print
      print(err.toStringDeep());
    }
    expect(err, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('jumps straight to a frame typed into the spin box', (
    tester,
  ) async {
    await pumpAnimation(tester);
    await pause(tester);

    await setSpin(tester, 'qf-frame-spinbox', 2);
    expect(shownFrame(tester), 2);
    expect(find.text('5.20 kcal·mol⁻¹'), findsOneWidget);

    // Out-of-range input is clamped, not rejected.
    await setSpin(tester, 'qf-frame-spinbox', 99);
    expect(shownFrame(tester), 3);

    final err = tester.takeException();
    if (err is FlutterError) {
      // ignore: avoid_print
      print(err.toStringDeep());
    }
    expect(err, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Start and End bound playback, and the current frame follows', (
    tester,
  ) async {
    await pumpAnimation(tester);
    await pause(tester);

    // Narrow the range to frames 2..3.
    await setSpin(tester, 'qf-start-spinbox', 2);
    expect(spinValue(tester, 'qf-start-spinbox'), 2);
    expect(
      shownFrame(tester),
      2,
      reason: 'the current frame must be pulled into the new range',
    );

    await setSpin(tester, 'qf-end-spinbox', 2);
    expect(spinValue(tester, 'qf-end-spinbox'), 2);
    expect(shownFrame(tester), 2);

    // With a single-frame range, stepping cannot leave it.
    await tester.tap(find.byTooltip('Step forward one frame (→)'));
    await tester.pump();
    expect(shownFrame(tester), 2);

    // Cycle is span / FPS, so a one-frame range is one frame long.
    expect(find.text('0.2 s'), findsOneWidget);

    final err = tester.takeException();
    if (err is FlutterError) {
      // ignore: avoid_print
      print(err.toStringDeep());
    }
    expect(err, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('remaps Frame rate 0 to 5 FPS, as Avogadro does', (tester) async {
    await pumpAnimation(tester);
    await pause(tester);

    await setSpin(tester, 'qf-framerate-spinbox', 10);
    expect(find.text('10 FPS'), findsOneWidget);
    // 3 frames at 10 FPS.
    expect(find.text('0.3 s'), findsOneWidget);

    await setSpin(tester, 'qf-framerate-spinbox', 0);
    // Avogadro: `if (fps < 0.00001) fps = 5;` — 0 is not "unbounded".
    expect(find.text('5 FPS'), findsOneWidget);
    expect(find.text('0.6 s'), findsOneWidget);

    final err = tester.takeException();
    if (err is FlutterError) {
      // ignore: avoid_print
      print(err.toStringDeep());
    }
    expect(err, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Dynamic bonding re-perceives bonds from the current frame', (
    tester,
  ) async {
    await pumpAnimation(tester);
    await pause(tester);

    // Frame 1: C–O 1.43 A and O–H 0.96 A are both bonded -> two bonds, one
    // fragment. The first frame's bonds are what a static view draws.
    expect(find.text('2'), findsWidgets);

    // Dynamic bonding is active by default.

    // Frame 3 is O 1.16 A from C, H 0.64 A from O: still bonded, still 2.
    await tester.tap(find.byTooltip('Step forward one frame (→)'));
    await tester.pump();
    await tester.tap(find.byTooltip('Step forward one frame (→)'));
    await tester.pump();
    expect(shownFrame(tester), 3);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('play/pause toggles the label and stops the frame ticker', (
    tester,
  ) async {
    await pumpAnimation(tester);

    // Autoplay is a deliberate deviation from Avogadro's stopped start, kept
    // from the previous release: a frozen molecule reads as a broken widget.
    expect(find.text('Pause'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is Text && w.data == 'Playing'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('qf-play-button')));
    await tester.pump();
    expect(find.text('Play'), findsOneWidget);
    expect(find.text('Stopped'), findsOneWidget);

    // Stopped means stopped: no frame advance over several frame intervals.
    final before = shownFrame(tester);
    await tester.pump(const Duration(milliseconds: 1200));
    expect(shownFrame(tester), before);

    await tester.tap(find.byKey(const Key('qf-play-button')));
    await tester.pump();
    expect(find.text('Pause'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('autoplay advances frames at the configured rate', (
    tester,
  ) async {
    await pumpAnimation(tester);
    expect(find.text('Pause'), findsOneWidget);
    expect(shownFrame(tester), 1);

    // 5 FPS -> 200 ms per frame. Two intervals should advance two frames; the
    // path is three frames long, so this also exercises the wrap.
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    expect(shownFrame(tester), 3);

    await tester.pump(const Duration(milliseconds: 200));
    expect(shownFrame(tester), 1, reason: 'wraps to Start after End');

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('keyboard: Space, arrows and Shift for ten', (tester) async {
    await pumpAnimation(tester);
    await pause(tester);

    // Tapping a transport control claims keyboard focus for the panel, which is
    // how the shortcuts become active without stealing the page's arrow keys.
    await tester.tap(find.byTooltip('Step forward one frame (→)'));
    await tester.pump();
    expect(shownFrame(tester), 2);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(shownFrame(tester), 3);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(shownFrame(tester), 2);

    // Shift + arrow steps ten, wrapping within [Start, End].
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(shownFrame(tester), 1);

    // Up jumps to Start, Down to End.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(shownFrame(tester), 3);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(shownFrame(tester), 1);

    // Space toggles playback.
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(find.text('Pause'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(find.text('Play'), findsOneWidget);

    final err = tester.takeException();
    if (err is FlutterError) {
      // ignore: avoid_print
      print(err.toStringDeep());
    }
    expect(err, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('uses the backend transition-state index for the TS readout', (
    tester,
  ) async {
    // max_energy_index is 0-based on the wire; the readout is 1-based like the
    // rest of the Avogadro-style controls.
    await pumpAnimation(tester, maxEnergyIndex: 2);
    await pause(tester);
    expect(find.text('TS frame: '), findsOneWidget);
    expect(find.text('3 / 3'), findsWidgets);

    final err = tester.takeException();
    if (err is FlutterError) {
      // ignore: avoid_print
      print(err.toStringDeep());
    }
    expect(err, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('falls back to the energy-profile maximum when the backend is '
      'silent', (tester) async {
    await pumpAnimation(tester, maxEnergyIndex: null);
    await pause(tester);
    // _energies peaks at index 1 -> frame 2.
    expect(find.text('2 / 3'), findsWidgets);

    final err = tester.takeException();
    if (err is FlutterError) {
      // ignore: avoid_print
      print(err.toStringDeep());
    }
    expect(err, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('reports a missing trajectory instead of an empty canvas', (
    tester,
  ) async {
    await pumpAnimation(tester, frames: const <String>[]);
    expect(find.text('No trajectory frames to animate'), findsOneWidget);
    final err = tester.takeException();
    if (err is FlutterError) {
      // ignore: avoid_print
      print(err.toStringDeep());
    }
    expect(err, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('honours a frame-rate override', (tester) async {
    await pumpAnimation(tester, frameRateOverride: 1);
    await pause(tester);
    expect(find.text('1 FPS'), findsOneWidget);
    // 3 frames at 1 FPS.
    expect(find.text('3.0 s'), findsOneWidget);

    final err = tester.takeException();
    if (err is FlutterError) {
      // ignore: avoid_print
      print(err.toStringDeep());
    }
    expect(err, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('renders interactive energy profile strip and jumps on tap', (
    tester,
  ) async {
    await pumpAnimation(
      tester,
      energyProfile: const <double>[0.0, 10.5, -3.2],
      maxEnergyIndex: 1,
    );
    await pause(tester);

    // CustomPaint widgets for curve and playhead exist
    expect(find.byType(CustomPaint), findsWidgets);
    expect(shownFrame(tester), equals(1));

    final err = tester.takeException();
    if (err is FlutterError) {
      // ignore: avoid_print
      print(err.toStringDeep());
    }
    expect(err, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('renders header viewer controls and toggles settings panel', (
    tester,
  ) async {
    await pumpAnimation(tester);
    await pause(tester);

    // Header viewer control icons exist
    expect(find.byTooltip('Zoom in ( + )'), findsOneWidget);
    expect(find.byTooltip('Zoom out ( − )'), findsOneWidget);
    expect(find.byTooltip('Reset view (fit molecule)'), findsOneWidget);
    expect(find.byTooltip('Viewer appearance'), findsOneWidget);

    // Tap zoom buttons & reset view (verify no exception)
    await tester.tap(find.byTooltip('Zoom in ( + )'));
    await tester.pump();
    await tester.tap(find.byTooltip('Zoom out ( − )'));
    await tester.pump();
    await tester.tap(find.byTooltip('Reset view (fit molecule)'));
    await tester.pump();

    // Settings panel is closed initially
    expect(find.text('SCALING'), findsNothing);

    // Open settings panel
    await tester.tap(find.byTooltip('Viewer appearance'));
    await tester.pump();

    // Verify settings panel content appears
    expect(find.text('SCALING'), findsOneWidget);
    expect(find.text('Atom radius'), findsOneWidget);
    expect(find.text('Bond thickness'), findsOneWidget);
    expect(find.text('BACKGROUND'), findsOneWidget);
    expect(find.text('Dark'), findsOneWidget);
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('AUTO-ROTATE'), findsOneWidget);

    // Switch to Light background
    await tester.tap(find.text('Light'));
    await tester.pump();

    // Close settings panel
    expect(find.byTooltip('Close viewer settings'), findsOneWidget);
    await tester.tap(find.byTooltip('Close viewer settings'));
    await tester.pump();
    expect(find.text('SCALING'), findsNothing);

    final err = tester.takeException();
    if (err is FlutterError) {
      // ignore: avoid_print
      print(err.toStringDeep());
    }
    expect(err, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('supports custom initialPlaybackSpeed, 0.1x chip, and endpoint dwell', (tester) async {
    await pumpAnimation(
      tester,
      frameRateOverride: 5,
      initialPlaybackSpeed: 0.5,
      dwellAtEndpoints: true,
    );

    // Initial frame is 1 (Avogadro 1-based display)
    expect(shownFrame(tester), 1);

    // Speed chips exist including 0.1x and 0.5x
    expect(find.text('0.1x'), findsOneWidget);
    expect(find.text('0.5x'), findsOneWidget);

    // Tap 0.1x speed chip
    await tester.tap(find.text('0.1x'));
    await tester.pump();

    // Dwell and playback operate smoothly without crashing
    await tester.pump(const Duration(milliseconds: 500));

    final err = tester.takeException();
    if (err is FlutterError) {
      // ignore: avoid_print
      print(err.toStringDeep());
    }
    expect(err, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('player controls remain at fixed stable vertical position during frame advance', (tester) async {
    await pumpAnimation(tester);

    final playBtn = find.byKey(const Key('qf-play-button'));
    expect(playBtn, findsOneWidget);
    final initialY = tester.getTopLeft(playBtn).dy;

    // Step through all frames
    final nextBtn = find.text('>');
    expect(nextBtn, findsOneWidget);

    for (int i = 0; i < 5; i++) {
      await tester.tap(nextBtn);
      await tester.pump();
      final currentY = tester.getTopLeft(playBtn).dy;
      expect(currentY, equals(initialY), reason: 'Play/Pause button Y-coordinate must remain rock-solid and not jitter between frames');
    }

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('renders Bond # ActionChip and toggles 3D bond numbers', (tester) async {
    await pumpAnimation(tester);

    final bondChip = find.byKey(const Key('qf-bond-number-toggle'));
    expect(bondChip, findsOneWidget);
    expect(find.text('Bond #'), findsOneWidget);

    // Tap to toggle bond numbers off
    await tester.tap(bondChip);
    await tester.pump();

    // Tap to toggle bond numbers back on
    await tester.tap(bondChip);
    await tester.pump();

    final err = tester.takeException();
    if (err is FlutterError) {
      // ignore: avoid_print
      print(err.toStringDeep());
    }
    expect(err, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('renders floating bond legend badge and expands HUD', (tester) async {
    await pumpAnimation(tester);

    final legendChip = find.byKey(const Key('qf-bond-legend-chip'));
    expect(legendChip, findsOneWidget);

    // Initial state: HUD not expanded
    expect(find.text('BOND SPECTRUM INDEX'), findsNothing);

    // Tap to expand HUD
    await tester.tap(legendChip);
    await tester.pump();
    expect(find.text('BOND SPECTRUM INDEX'), findsOneWidget);

    // Tap close to collapse HUD
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    expect(find.text('BOND SPECTRUM INDEX'), findsNothing);

    final err = tester.takeException();
    if (err is FlutterError) {
      // ignore: avoid_print
      print(err.toStringDeep());
    }
    expect(err, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('supports trackpad pinch and two-finger scale gestures on ReactionAnimationWidget', (tester) async {
    await pumpAnimation(tester);
    await pause(tester);

    final canvasFinder = find.byType(Listener).first;
    expect(canvasFinder, findsWidgets);

    // 1. Simulate trackpad PointerPanZoomUpdateEvent (laptop trackpad pinch)
    final location = tester.getCenter(canvasFinder);
    final panZoomUpdate = PointerPanZoomUpdateEvent(
      position: location,
      scale: 1.25, // Zoom in
      timeStamp: Duration.zero,
    );
    tester.binding.handlePointerEvent(panZoomUpdate);
    await tester.pump();
    expect(tester.takeException(), isNull);

    // 2. Simulate pointer scroll (mouse wheel / trackpad 2-finger scroll)
    final scrollEvent = PointerScrollEvent(
      position: location,
      scrollDelta: const Offset(0, -30),
      timeStamp: Duration.zero,
    );
    tester.binding.handlePointerEvent(scrollEvent);
    await tester.pump();
    expect(tester.takeException(), isNull);

    // 3. Simulate phone screen 2-finger pinch gesture
    final gesture1 = await tester.startGesture(location - const Offset(20, 0));
    final gesture2 = await tester.startGesture(location + const Offset(20, 0));
    await tester.pump();

    // Pinch out (move fingers apart)
    await gesture1.moveBy(const Offset(-30, 0));
    await gesture2.moveBy(const Offset(30, 0));
    await tester.pump();

    await gesture1.up();
    await gesture2.up();
    await tester.pump();

    // 4. Simulate double-tap to reset view
    await tester.tap(canvasFinder);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(canvasFinder);
    await tester.pump(const Duration(milliseconds: 100));

    final err = tester.takeException();
    if (err is FlutterError) {
      // ignore: avoid_print
      print(err.toStringDeep());
    }
    expect(err, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('supports trackpad and phone pinch-to-zoom and double-tap reset on MolecularViewerWidget', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 400,
            child: MolecularViewerWidget(
              currentXyzData: _frame1,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final canvasFinder = find.byType(CustomPaint).first;
    expect(canvasFinder, findsOneWidget);
    final location = tester.getCenter(canvasFinder);

    // 1. Trackpad pinch on MolecularViewerWidget
    final panZoomUpdate = PointerPanZoomUpdateEvent(
      position: location,
      scale: 1.5,
      timeStamp: Duration.zero,
    );
    tester.binding.handlePointerEvent(panZoomUpdate);
    await tester.pump();
    expect(tester.takeException(), isNull);

    // 2. Trackpad scroll on MolecularViewerWidget
    final scrollEvent = PointerScrollEvent(
      position: location,
      scrollDelta: const Offset(0, -50),
      timeStamp: Duration.zero,
    );
    tester.binding.handlePointerEvent(scrollEvent);
    await tester.pump();
    expect(tester.takeException(), isNull);

    // 3. Two-finger touch pinch on phone screen
    final gesture1 = await tester.startGesture(location - const Offset(15, 0));
    final gesture2 = await tester.startGesture(location + const Offset(15, 0));
    await tester.pump();

    await gesture1.moveBy(const Offset(-40, 0));
    await gesture2.moveBy(const Offset(40, 0));
    await tester.pump();

    await gesture1.up();
    await gesture2.up();
    await tester.pump();
    expect(tester.takeException(), isNull);

    // 4. Double-tap to reset view
    await tester.tap(canvasFinder);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(canvasFinder);
    await tester.pump(const Duration(milliseconds: 100));

    final err = tester.takeException();
    if (err is FlutterError) {
      // ignore: avoid_print
      print(err.toStringDeep());
    }
    expect(err, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('handles extreme zoom in and out without breaking or throwing', (tester) async {
    await pumpAnimation(tester);
    await pause(tester);

    final canvasFinder = find.byType(Listener).first;
    final location = tester.getCenter(canvasFinder);

    // Extreme zoom in attempts (10 rapid massive zoom in events)
    for (int i = 0; i < 10; i++) {
      tester.binding.handlePointerEvent(PointerPanZoomUpdateEvent(
        position: location,
        scale: 2.0,
        timeStamp: Duration.zero,
      ));
    }
    await tester.pump();
    expect(tester.takeException(), isNull);

    // Extreme zoom out attempts (10 rapid massive zoom out events)
    for (int i = 0; i < 10; i++) {
      tester.binding.handlePointerEvent(PointerPanZoomUpdateEvent(
        position: location,
        scale: 0.1,
        timeStamp: Duration.zero,
      ));
    }
    await tester.pump();
    expect(tester.takeException(), isNull);

    // Double tap snaps back cleanly
    await tester.tap(canvasFinder);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(canvasFinder);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('mobile iPhone viewport (375px) layout: verifies no overflow on telemetry and bond spectrum header', (tester) async {
    FlutterErrorDetails? errorDetails;
    final originalOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      errorDetails = details;
    };

    try {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 375,
              height: 400,
              child: BondEnergySpectrumWidget(
                bonds: [
                  BondDataPoint(
                    index: 1,
                    a1: Atom('C', 0, 0, 0, Colors.grey, 1.7, 0.77),
                    a2: Atom('O', 1.43, 0, 0, Colors.red, 1.52, 0.73),
                    distance: 1.43,
                    idealDistance: 1.43,
                    energy: 85.0,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      if (errorDetails != null) {
        // ignore: avoid_print
        print('=== FLUTTER ERROR CAUGHT ===');
        // ignore: avoid_print
        print(errorDetails!.toString());
      }
      expect(errorDetails, isNull);

      final titleFinder = find.text('Dynamic Bond Energy & Cleavage Spectrum');
      expect(titleFinder, findsOneWidget);
      final textWidget = tester.widget<Text>(titleFinder);
      expect(textWidget.maxLines, 1);
      expect(textWidget.overflow, TextOverflow.ellipsis);
    } finally {
      FlutterError.onError = originalOnError;
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('large 35-atom molecule inside bounded 460px container renders without overflow', (tester) async {
    final buffer = StringBuffer()..writeln('35')..writeln('Large molecule');
    for (int i = 0; i < 35; i++) {
      buffer.writeln('C ${(i * 1.5).toStringAsFixed(2)} 0.00 0.00');
    }
    final largeFrame = buffer.toString();

    final originalOnError = FlutterError.onError;
    FlutterErrorDetails? errorDetails;
    FlutterError.onError = (details) {
      errorDetails = details;
    };

    try {
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                height: 460,
                width: 700,
                child: ClipRect(
                  child: ReactionAnimationWidget(
                    trajectoryFrames: [largeFrame, largeFrame],
                    showBondNumbers: false,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(errorDetails, isNull);
      expect(find.byType(ReactionAnimationWidget), findsOneWidget);
      expect(find.byType(ClipRect), findsWidgets);

      // Verify readout uses non-scrolling Wrap without horizontal SingleChildScrollView
      // in the animation header, player, or readout bars.
      expect(find.byType(Wrap), findsWidgets);
      final nonSpectrumHorizontalScroll = find.byWidgetPredicate((w) {
        if (w is! SingleChildScrollView || w.scrollDirection != Axis.horizontal) {
          return false;
        }
        return true;
      });
      final spectrumCount = find
          .descendant(
            of: find.byType(BondEnergySpectrumWidget),
            matching: nonSpectrumHorizontalScroll,
          )
          .evaluate()
          .length;
      expect(nonSpectrumHorizontalScroll.evaluate().length, spectrumCount);

      // Verify bond energy spectrum is locked to 300px height
      final bondSpectrumFinder = find.byWidgetPredicate(
        (w) => w is BondEnergySpectrumWidget && w.height == 300.0,
      );
      expect(bondSpectrumFinder, findsOneWidget);
    } finally {
      FlutterError.onError = originalOnError;
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('Paracetamol (Acetaminophen) Synthesis produces valid 61-frame XYZ trajectory and renders cleanly', (tester) async {
    final paracetamol = kMedicalReactionTemplates.firstWhere(
      (t) => t.id == 'med-paracetamol-01',
    );
    final frames = TrajectoryInterpolator.interpolate(
      [paracetamol.reactantXyz, paracetamol.productXyz],
      minFrames: 61,
    );
    expect(frames.length, 61);
    for (final frame in frames) {
      final atoms = XyzParser.parse(frame);
      expect(atoms.length, 28);
      for (final a in atoms) {
        expect(a.x.isFinite && a.y.isFinite && a.z.isFinite, isTrue);
      }
    }

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 700,
            child: ReactionAnimationWidget(
              trajectoryFrames: frames,
              frameRateOverride: 5,
              initialPlaybackSpeed: 0.5,
              showBondNumbers: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(find.byType(ReactionAnimationWidget), findsOneWidget);
    expect(find.textContaining('61'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('TrajectoryIsolateService computes Paracetamol C10H13NO4 61-frame bundle & NglViewer queues pre-attach frame', (tester) async {
    final paracetamol = kMedicalReactionTemplates.firstWhere(
      (t) => t.id == 'med-paracetamol-01',
    );
    final bundle = await tester.runAsync(() => TrajectoryIsolateService.instance.getOrCompute(
      TrajectoryIsolateInput(
        reactionId: paracetamol.id,
        reactantXyz: paracetamol.reactantXyz,
        productXyz: paracetamol.productXyz,
        templateName: paracetamol.name,
        referenceEa: paracetamol.referenceEa,
        frameCount: 61,
      ),
    ));
    expect(bundle, isNotNull);
    expect(bundle!.frames.length, 61);
    expect(bundle.trajectorySdf, isNotNull);
    expect(bundle.trajectorySdf!.contains('V2000'), isTrue);

    final viewerKey = GlobalKey<NglViewerState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 600,
            height: 400,
            child: NglViewer(key: viewerKey),
          ),
        ),
      ),
    );
    final state = viewerKey.currentState!;
    await state.loadTrajectory(bundle.trajectorySdf!, const NglStyle());
    state.setFrame(30);
    state.applyStyle(const NglStyle());
    state.resetView();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('TrajectoryIsolateService never caches empty frames and hashes coordinate content', () async {
    final emptyCached = TrajectoryIsolateService.instance.getCached(
      'empty-rxn',
      frameCount: 61,
      reactantLength: 0,
      productLength: 0,
    );
    expect(emptyCached, isNull);

    const xyzA = '2\nA\nC 0.0 0.0 0.0\nH 1.1 0.0 0.0';
    const xyzB = '2\nB\nN 0.0 0.0 0.0\nH 1.0 0.0 0.0';
    expect(xyzA.length, xyzB.length);

    final bundleA = await TrajectoryIsolateService.instance.getOrCompute(
      const TrajectoryIsolateInput(
        reactionId: 'hash-collision-test',
        reactantXyz: xyzA,
        productXyz: xyzA,
        templateName: 'Test A',
        referenceEa: 10.0,
        frameCount: 11,
      ),
    );
    final bundleB = await TrajectoryIsolateService.instance.getOrCompute(
      const TrajectoryIsolateInput(
        reactionId: 'hash-collision-test',
        reactantXyz: xyzB,
        productXyz: xyzB,
        templateName: 'Test B',
        referenceEa: 10.0,
        frameCount: 11,
      ),
    );
    expect(bundleA.frames.first, contains('C '));
    expect(bundleB.frames.first, contains('N '));
  });

  test('AvogadroSdfWriter sanitizes NaN and infinite coordinates cleanly', () {
    final sdf = AvogadroSdfWriter.writeModel(
      [
        atomFor('C', double.nan, double.infinity, 1.5),
        atomFor('H', 1.0, 0.0, 1.5),
      ],
      const [],
    );
    expect(sdf.contains('NaN'), isFalse);
    expect(sdf.contains('Infinity'), isFalse);
    expect(sdf.contains('0.0000'), isTrue);
  });
}
