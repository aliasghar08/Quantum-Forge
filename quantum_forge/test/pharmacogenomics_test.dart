import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantum_forge/screens/pharmacogenomics_screen.dart';

void main() {
  testWidgets('PharmacogenomicsScreen renders SaMD banner, mutator options, and CPIC multi-omic engine',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 1024);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      const MaterialApp(
        home: PharmacogenomicsScreen(),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Verify SaMD legal banner
    expect(
      find.textContaining('Educational Simulation Only — Not for Clinical Diagnosis'),
      findsWidgets,
    );

    // 2. Verify liability lock modal appears
    expect(find.text('Pharmacogenomics Educational Liability Lock'), findsOneWidget);
    expect(find.text('I Understand & Accept (Educational Use)'), findsOneWidget);

    // Dismiss liability lock modal
    await tester.tap(find.text('I Understand & Accept (Educational Use)'));
    await tester.pumpAndSettle();

    // 3. Verify CPIC preset bar
    expect(find.text('CPIC VIRTUAL PATIENT CLINICAL BENCHMARKS:'), findsOneWidget);
    expect(find.text('Warfarin Bleeding (*2/*3)'), findsOneWidget);
    expect(find.text('Clopidogrel Failure (*2/*2)'), findsOneWidget);

    // 4. Verify Zero-PHI VCF importer
    expect(find.textContaining('Zero-PHI Synthetic VCF'), findsOneWidget);

    // 5. Verify enzyme selector chips exist
    expect(find.text('CYP2C9 (S-Warfarin)'), findsOneWidget);
    expect(find.text('CYP2D6 (Codeine)'), findsOneWidget);

    // 6. Verify phenotype selection
    expect(find.text('Poor Metabolizer'), findsOneWidget);
    expect(find.text('Extensive (Normal)'), findsOneWidget);

    // Switch to Extensive
    await tester.tap(find.text('Extensive (Normal)'));
    await tester.pumpAndSettle();

    // 7. Verify activation barrier readout exists
    expect(find.textContaining('ACTIVATION BARRIER'), findsOneWidget);

    // 8. Verify Diploid Star-Allele Matrix Hub
    expect(find.textContaining('DIPLOID STAR-ALLELE MATRIX'), findsOneWidget);
    expect(find.text('Maternal Allele:'), findsOneWidget);
    expect(find.text('Paternal Allele:'), findsOneWidget);

    // 9. Verify 3D Mutant Pocket and DoA Guardrail Badge
    expect(find.textContaining('3D MUTANT POCKET ACTIVE SITE'), findsOneWidget);
    expect(find.text('CALIBRATED DoA'), findsOneWidget);

    // 10. Tap CPIC Virtual Patient Preset (Clopidogrel)
    await tester.tap(find.text('Clopidogrel Failure (*2/*2)'));
    await tester.pumpAndSettle();

    // Verify CPIC guidance for Clopidogrel
    expect(find.textContaining('Avoid Clopidogrel (prodrug activation failure)'), findsOneWidget);
  });
}
