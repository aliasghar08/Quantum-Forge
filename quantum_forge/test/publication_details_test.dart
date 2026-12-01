// ============================================================================
// Publication details regression test
// ----------------------------------------------------------------------------
// Pins the fix for "failed to load metadata": when the CrossRef fetch fails
// (or has no DOI), the page must fall back to the bundled template data with a
// warning banner — never a dead-end error screen.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:quantum_forge/core/state/quantum_provider.dart';
import 'package:quantum_forge/core/theme/theme_provider.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_templates.dart';
import 'package:quantum_forge/features/reaction_runner/presentation/widgets/dashboard_cards/reaction_animation_card.dart';
import 'package:quantum_forge/screens/publication_details_screen.dart';

void main() {
  testWidgets('falls back to bundled data when CrossRef metadata is unavailable',
      (tester) async {
    final template = kReactionTemplates.firstWhere(
      (t) => t.doi.isNotEmpty,
      orElse: () => kReactionTemplates.first,
    );

    final theme = ThemeNotifier(initialTheme: AppTheme.darkMatter);
    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeNotifier>.value(
        value: theme,
        child: MaterialApp(home: PublicationDetailsScreen(template: template)),
      ),
    );

    // On the Dart VM, `WebServices.fetchString` throws UnsupportedError, which
    // is exactly the failure mode this test exercises.
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);

    // The template's own title is still shown (fallback)…
    expect(find.text(template.name), findsOneWidget);
    // …and a warning banner explains the metadata could not be fetched.
    expect(find.textContaining('Live metadata unavailable'), findsOneWidget);
    // The abstract card still renders (with a fallback message).
    expect(find.text('Abstract'), findsOneWidget);

    final animationCard = tester.widget<ReactionAnimationCard>(
      find.byType(ReactionAnimationCard),
    );
    expect(find.text('Reaction Mechanism & MD Simulation'), findsOneWidget);
    expect(animationCard.status.trajectoryFrames, hasLength(61));
    expect(animationCard.status.energyProfile, hasLength(61));
    expect(animationCard.status.maxEnergyIndex, 30);
  });

  testWidgets('handles a template with no DOI gracefully', (tester) async {
    final template = kReactionTemplates.firstWhere(
      (t) => t.doi.isEmpty,
      orElse: () => kReactionTemplates.first,
    );

    final theme = ThemeNotifier(initialTheme: AppTheme.darkMatter);
    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeNotifier>.value(
        value: theme,
        child: MaterialApp(home: PublicationDetailsScreen(template: template)),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text(template.name), findsOneWidget);
  });
}
