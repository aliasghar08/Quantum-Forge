// ignore_for_file: invalid_use_of_protected_member
part of 'reaction_animation_widget.dart';

extension _ReactionAnimationBondEnergiesExt on _ReactionAnimationWidgetState {
  static double _equilibriumBondDistance(Atom a1, Atom a2, double observedDist) {
    final pair = {a1.symbol, a2.symbol};
    if (pair.contains('C') && pair.contains('N') && observedDist >= 1.25 && observedDist <= 1.39) {
      // Planar peptide / amide C-N resonance bond (~40% double-bond character)
      return 1.33;
    }
    if (pair.contains('C') && pair.contains('O') && observedDist <= 1.28) {
      return 1.22;
    }
    if (pair.length == 1 && pair.contains('C') && observedDist <= 1.43) {
      return 1.39; // Aromatic C-C
    }
    return a1.covalentRadius + a2.covalentRadius;
  }

  static double _morseWellDepthKcal(Atom a1, Atom a2, double rEq) {
    final pair = {a1.symbol, a2.symbol};
    if (pair.contains('C') && pair.contains('N') && (rEq - 1.33).abs() < 0.04) {
      return 88.4; // ~370 kJ/mol peptide amide C-N
    }
    if (pair.contains('C') && pair.contains('O') && rEq < 1.28) {
      return 179.0; // ~749 kJ/mol C=O
    }
    if (pair.length == 1 && pair.contains('C')) {
      return rEq < 1.45 ? 124.0 : 83.2; // Aromatic vs C-C
    }
    if (pair.contains('H') && (pair.contains('N') || pair.contains('O'))) {
      return 102.0;
    }
    return 85.0;
  }

  Widget _buildBondEnergiesPanel() {
    final frame0Atoms = _atomsAt(0);
    final curAtoms = _atomsAt(_frame);
    final List<Atom> atoms;
    final List<PerceivedBond> perceivedBonds;

    if (_dynamicBonding) {
      atoms = curAtoms;
      perceivedBonds = atoms.isEmpty
          ? const <PerceivedBond>[]
          : AvogadroBondPerception.perceive(atoms);
    } else if (curAtoms.length == frame0Atoms.length && curAtoms.isNotEmpty) {
      // Evaluate unclamped current-frame coordinates with static topology so
      // bond distances, Morse energies, and strain animate on every tick.
      atoms = curAtoms;
      perceivedBonds = _staticBonds;
    } else {
      atoms = frame0Atoms;
      perceivedBonds = _staticBonds;
    }

    if (atoms.isEmpty) return const SizedBox.shrink();

    QuantumSettings settings = const QuantumSettings();
    try {
      settings = Provider.of<QuantumSettingsNotifier>(context, listen: false).value;
    } catch (_) {}

    final solventData = SolventProperties.lookup(settings.solventModel);
    double scaleFactor = (settings.temperatureK / 300.0) * solventData.barrierScaleFactor;
    if (settings.mlipModel == 'ANI-2x') scaleFactor *= 1.05;

    final dataPoints = <BondDataPoint>[];
    final bondedPairs = <int>{};
    int bondIdx = 1;

    for (final bond in perceivedBonds) {
      if (bond.a < 0 || bond.a >= atoms.length) continue;
      if (bond.b < 0 || bond.b >= atoms.length) continue;
      final lo = math.min(bond.a, bond.b);
      final hi = math.max(bond.a, bond.b);
      bondedPairs.add(lo * 100000 + hi);

      final a1 = atoms[bond.a];
      final a2 = atoms[bond.b];
      final dx = a1.x - a2.x, dy = a1.y - a2.y, dz = a1.z - a2.z;
      final dist = math.sqrt(dx * dx + dy * dy + dz * dz);
      final rEq = _equilibriumBondDistance(a1, a2, dist);
      final de = _morseWellDepthKcal(a1, a2, rEq) * scaleFactor;
      const aParam = 1.9;
      final dr = dist - rEq;
      final morseV = de * math.pow(1.0 - math.exp(-aParam * dr), 2);
      final effectiveE = math.max(5.0, de - morseV);
      final stretch = math.max(0.0, dr);
      final integrity = math.exp(-(stretch * stretch) / (2.0 * 0.35 * 0.35));

      dataPoints.add(BondDataPoint(
        index: bondIdx++,
        a1: a1,
        a2: a2,
        distance: dist,
        idealDistance: rEq,
        energy: effectiveE,
        bondIntegrity: integrity,
      ));
    }

    // Detect intermolecular / long-range non-covalent interactions (1.6 - 4.2 A)
    // for peptide/receptor complexes (H-bonds, salt bridges, hydrophobic contacts).
    if (atoms.length <= 250) {
      int nonCovAdded = 0;
      for (int i = 0; i < atoms.length && nonCovAdded < 8; i++) {
        for (int j = i + 1; j < atoms.length && nonCovAdded < 8; j++) {
          if (bondedPairs.contains(i * 100000 + j)) continue;
          final a1 = atoms[i];
          final a2 = atoms[j];
          final dx = a1.x - a2.x, dy = a1.y - a2.y, dz = a1.z - a2.z;
          final dist = math.sqrt(dx * dx + dy * dy + dz * dz);
          if (dist < 1.65 || dist > 4.20) continue;

          final syms = {a1.symbol, a2.symbol};
          String? kind;
          double rEq = 2.0;
          double dKcal = 4.5;
          if (syms.contains('H') && (syms.contains('N') || syms.contains('O')) && dist <= 2.45) {
            kind = 'H-Bond';
            rEq = 1.95;
            dKcal = 4.8;
          } else if (syms.contains('N') && syms.contains('O') && dist >= 2.50 && dist <= 3.50) {
            kind = 'Salt Bridge';
            rEq = 2.80;
            dKcal = 7.2;
          } else if (a1.symbol == 'C' && a2.symbol == 'C' && dist >= 3.40 && dist <= 4.15 && nonCovAdded < 3) {
            kind = 'Hydrophobic';
            rEq = 3.80;
            dKcal = 1.9;
          }
          if (kind != null) {
            final dr = (dist - rEq).abs();
            final integrity = math.exp(-(dr * dr) / (2.0 * 0.65 * 0.65));
            dataPoints.add(BondDataPoint(
              index: bondIdx++,
              a1: a1,
              a2: a2,
              distance: dist,
              idealDistance: rEq,
              energy: dKcal * integrity,
              bondIntegrity: integrity,
              isNonCovalent: true,
              interactionType: kind,
            ));
            nonCovAdded++;
          }
        }
      }
    }

    if (dataPoints.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: BondEnergySpectrumWidget(
        bonds: dataPoints,
        height: 300,
      ),
    );
  }
}
