import 'package:flutter_test/flutter_test.dart';
import 'package:quantum_forge/core/chemistry/chemical_nomenclature_resolver.dart';

void main() {
  test('ChemicalNomenclatureResolver computes exact stoichiometric molar mass for Tirzepatide and fragments', () {
    expect(
      ChemicalNomenclatureResolver.molarMassFromFormula('C225H348N48O68'),
      closeTo(4813.45, 0.5),
    );
    expect(
      ChemicalNomenclatureResolver.molarMassFromFormula('C25H40N6O8'),
      closeTo(552.62, 0.5),
    );
    expect(
      ChemicalNomenclatureResolver.molarMassFromFormula('C250H388N54O76'),
      closeTo(5366.07, 0.5),
    );
  });

  test('ChemicalNomenclatureResolver resolves raw Hill formulas and equations into INN/IUPAC names', () {
    final tirz = ChemicalNomenclatureResolver.resolveSync('C225H348N48O68');
    expect(tirz.innName, 'Tirzepatide');
    expect(tirz.molarMass, closeTo(4813.45, 0.5));

    final eq = ChemicalNomenclatureResolver.resolveEquation('C225H348N48O68 + C25H40N6O8 → C250H388N54O76');
    expect(eq, contains('Tirzepatide'));
    expect(eq, contains('GIPR/GLP-1R Binding Motif'));
    expect(eq, contains('Tirzepatide·GIPR/GLP-1R Complex'));
  });
}
