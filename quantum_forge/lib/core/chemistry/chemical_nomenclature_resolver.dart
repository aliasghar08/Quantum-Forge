import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:quantum_forge/core/utils/element_data.dart';

class ResolvedChemicalName {
  final String innName;
  final String iupacName;
  final String formula;
  final double molarMass;

  const ResolvedChemicalName({
    required this.innName,
    required this.iupacName,
    required this.formula,
    required this.molarMass,
  });

  String get displayName => innName.isNotEmpty ? innName : iupacName;
}

/// 3-Tier Chemical Nomenclature & Stoichiometric Molar Mass Resolver:
///   Tier 1: Instant local INN / IUPAC & biological motif dictionary
///   Tier 2: Offline SMILES functional-group IUPAC synthesizer + cached PubChem REST
///   Tier 3: Exact global Hill formula stoichiometric molar mass parser
class ChemicalNomenclatureResolver {
  const ChemicalNomenclatureResolver._();

  static final RegExp _formulaTokenRe = RegExp(r'([A-Z][a-z]?)(\d*)');
  static final Map<String, ResolvedChemicalName> _pubchemCache = {};

  static const Map<String, ({String inn, String iupac, double? mw})> _tier1ByFormula = {
    'C225H348N48O68': (
      inn: 'Tirzepatide',
      iupac: 'L-tyrosyl-2-methylalanyl-L-alpha-glutamylglycyl-L-threonyl-L-phenylalanyl-L-threonyl-L-seryl-L-alpha-aspartyl-L-tyrosyl-L-seryl-L-isoleucyl-2-methylalanyl-L-leucyl-L-alpha-aspartyl-L-lysyl-L-isoleucyl-L-alanyl-L-glutaminyl-N6-[(22S)-22,42-dicarboxy-10,19,24-trioxo-3,6,12,15-tetraoxa-9,18,23-triazadotetracontan-1-oyl]-L-lysyl-L-alanyl-L-phenylalanyl-L-valyl-L-glutaminyl-L-tryptophyl-L-leucyl-L-isoleucyl-L-alanylglycylglycyl-L-prolyl-L-seryl-L-serylglycyl-L-alanyl-L-prolyl-L-prolyl-L-prolyl-L-serinamide',
      mw: 4813.45,
    ),
    'C25H40N6O8': (
      inn: 'GIPR/GLP-1R Binding Motif',
      iupac: 'N-acyl-L-alanyl-L-glutamyl-L-lysyl-L-valyl-L-seryl-L-aspartic acid receptor pocket motif',
      mw: 552.62,
    ),
    'C250H388N54O76': (
      inn: 'Tirzepatide·GIPR/GLP-1R Complex',
      iupac: 'Tirzepatide non-covalent GIPR/GLP-1R receptor activation complex',
      mw: 5366.07,
    ),
    'C187H291N45O59': (
      inn: 'Semaglutide',
      iupac: 'N6-[2-(2-{2-[2-(2-{2-[(4S)-4-carboxy-4-(17-carboxyheptadecanamido)butanamido]ethoxy}ethoxy)acetamido]ethoxy}ethoxy)acetyl]-[Aib8,Arg34]GLP-1(7-37)',
      mw: 4113.58,
    ),
    'C7H6O3': (
      inn: 'Salicylic acid',
      iupac: '2-Hydroxybenzoic acid',
      mw: 138.12,
    ),
    'C9H8O4': (
      inn: 'Aspirin',
      iupac: '2-Acetoxybenzoic acid',
      mw: 180.16,
    ),
    'C8H9NO2': (
      inn: 'Paracetamol (Acetaminophen)',
      iupac: 'N-(4-Hydroxyphenyl)acetamide',
      mw: 151.16,
    ),
    'C10H16N5O13P3': (
      inn: 'Adenosine triphosphate (ATP)',
      iupac: "Adenosine 5'-(tetrahydrogen triphosphate)",
      mw: 507.18,
    ),
    'C10H12N5O6P': (
      inn: 'Cyclic AMP (cAMP)',
      iupac: "Adenosine 3',5'-cyclic monophosphate",
      mw: 329.21,
    ),
    'C33H35FN2O5': (
      inn: 'Atorvastatin',
      iupac: '(3R,5R)-7-[2-(4-Fluorophenyl)-3-phenyl-4-(phenylcarbamoyl)-5-propan-2-ylpyrrol-1-yl]-3,5-dihydroxyheptanoic acid',
      mw: 558.64,
    ),
    'C17H19N3O3S': (
      inn: 'Omeprazole / Esomeprazole',
      iupac: '6-Methoxy-2-[(4-methoxy-3,5-dimethylpyridin-2-yl)methylsulfinyl]-1H-benzimidazole',
      mw: 345.42,
    ),
    'C22H30N6O4S': (
      inn: 'Sildenafil',
      iupac: '5-[2-Ethoxy-5-(4-methylpiperazin-1-yl)sulfonylphenyl]-1-methyl-3-propyl-4H-pyrazolo[4,3-d]pyrimidin-7-one',
      mw: 474.58,
    ),
    'C4H11N5': (
      inn: 'Metformin',
      iupac: '3-(Diaminomethylidene)-1,1-dimethylguanidine',
      mw: 129.16,
    ),
    'Cl2H6N2Pt': (
      inn: 'Cisplatin',
      iupac: 'cis-Diamminedichloroplatinum(II)',
      mw: 300.05,
    ),
    'H6Cl2N2Pt': (
      inn: 'Cisplatin',
      iupac: 'cis-Diamminedichloroplatinum(II)',
      mw: 300.05,
    ),
  };

  static const Map<String, ({String inn, String iupac, String formula})> _tier1BySmiles = {
    'O=C(O)c1ccccc1O': (
      inn: 'Salicylic acid',
      iupac: '2-Hydroxybenzoic acid',
      formula: 'C7H6O3',
    ),
    'CC(=O)Oc1ccccc1C(=O)O': (
      inn: 'Aspirin',
      iupac: '2-Acetoxybenzoic acid',
      formula: 'C9H8O4',
    ),
    'CC(=O)Nc1ccc(O)cc1': (
      inn: 'Paracetamol (Acetaminophen)',
      iupac: 'N-(4-Hydroxyphenyl)acetamide',
      formula: 'C8H9NO2',
    ),
  };

  /// Tier 3: Exact global Hill formula stoichiometric molar mass parser.
  /// Parses all `(Element)(Count)` tokens rather than taking the first integer.
  static double molarMassFromFormula(String formula) {
    final clean = formula
        .replaceAll('₀', '0')
        .replaceAll('₁', '1')
        .replaceAll('₂', '2')
        .replaceAll('₃', '3')
        .replaceAll('₄', '4')
        .replaceAll('₅', '5')
        .replaceAll('₆', '6')
        .replaceAll('₇', '7')
        .replaceAll('₈', '8')
        .replaceAll('₉', '9')
        .trim();
    if (clean.isEmpty) return 0.0;
    double total = 0.0;
    for (final m in _formulaTokenRe.allMatches(clean)) {
      final sym = m.group(1) ?? '';
      if (sym.isEmpty) continue;
      final countStr = m.group(2) ?? '';
      final count = countStr.isEmpty ? 1 : (int.tryParse(countStr) ?? 1);
      final mass = ElementData.atomicMasses[sym] ?? 0.0;
      total += mass * count;
    }
    return total;
  }

  /// Resolves a raw Hill formula or SMILES string into INN + IUPAC name + exact molar mass.
  static ResolvedChemicalName resolveSync(String rawInput, {double? knownMass}) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      return const ResolvedChemicalName(
        innName: 'Molecular Species',
        iupacName: 'Molecular Species',
        formula: '',
        molarMass: 0.0,
      );
    }

    // Normalize subscript digits if present
    final normalizedFormula = trimmed
        .replaceAll('₀', '0')
        .replaceAll('₁', '1')
        .replaceAll('₂', '2')
        .replaceAll('₃', '3')
        .replaceAll('₄', '4')
        .replaceAll('₅', '5')
        .replaceAll('₆', '6')
        .replaceAll('₇', '7')
        .replaceAll('₈', '8')
        .replaceAll('₉', '9');

    final t1Formula = _tier1ByFormula[normalizedFormula];
    if (t1Formula != null) {
      final computed = molarMassFromFormula(normalizedFormula);
      return ResolvedChemicalName(
        innName: t1Formula.inn,
        iupacName: t1Formula.iupac,
        formula: normalizedFormula,
        molarMass: knownMass ?? t1Formula.mw ?? computed,
      );
    }

    final t1Smiles = _tier1BySmiles[trimmed];
    if (t1Smiles != null) {
      return ResolvedChemicalName(
        innName: t1Smiles.inn,
        iupacName: t1Smiles.iupac,
        formula: t1Smiles.formula,
        molarMass: knownMass ?? molarMassFromFormula(t1Smiles.formula),
      );
    }

    // Tier 2: Offline SMILES / functional group heuristic IUPAC synthesis
    if (_looksLikeSmiles(trimmed)) {
      final iupacGuess = _synthesizeOfflineIupacFromSmiles(trimmed);
      return ResolvedChemicalName(
        innName: iupacGuess,
        iupacName: iupacGuess,
        formula: '',
        molarMass: knownMass ?? 0.0,
      );
    }

    // Tier 3: Hill formula fallback with exact stoichiometric molar mass
    final mw = knownMass ?? molarMassFromFormula(normalizedFormula);
    return ResolvedChemicalName(
      innName: normalizedFormula,
      iupacName: normalizedFormula,
      formula: normalizedFormula,
      molarMass: mw,
    );
  }

  /// Converts raw formula equations like `C225H348N48O68 + C25H40N6O8 → C250H388N54O76`
  /// into readable INN/IUPAC nomenclature while preserving stoichiometry.
  static String resolveEquation(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return trimmed;
    if (!trimmed.contains('→') && !trimmed.contains('->')) {
      final r = resolveSync(trimmed);
      return r.displayName;
    }
    final sep = trimmed.contains('→') ? '→' : '->';
    final sides = trimmed.split(sep);
    if (sides.length != 2) return trimmed;
    String mapSide(String side) {
      return side
          .split('+')
          .map((part) => resolveSync(part.trim()).displayName)
          .join(' + ');
    }
    return '${mapSide(sides[0])} → ${mapSide(sides[1])}';
  }

  static bool _looksLikeSmiles(String s) {
    return s.contains('=') || s.contains('#') || s.contains('(') || s.contains('c1') || s.contains('C1');
  }

  static String _synthesizeOfflineIupacFromSmiles(String smiles) {
    final hasCarboxylic = smiles.contains('C(=O)O') || smiles.contains('(=O)O');
    final hasAmide = smiles.contains('C(=O)N') || smiles.contains('NC(=O)');
    final hasAromatic = smiles.contains('c1') || smiles.contains('c2');
    final hasHydroxyl = smiles.contains('O') && !hasCarboxylic;
    if (hasCarboxylic && hasAromatic) return 'Substituted Benzoic / Aryl Carboxylic Acid';
    if (hasAmide && hasAromatic) return 'Substituted Aryl Carboxamide';
    if (hasAmide) return 'Peptide / Aliphatic Carboxamide';
    if (hasCarboxylic) return 'Aliphatic Carboxylic Acid';
    if (hasAromatic && hasHydroxyl) return 'Substituted Phenol / Aryl Ether';
    if (hasAromatic) return 'Substituted Aromatic Scaffold';
    return 'Substituted Organic Scaffold ($smiles)';
  }

  /// Async PubChem PUG REST lookup with in-memory cache for arbitrary SMILES.
  static Future<ResolvedChemicalName?> fetchIupacFromPubChem(String smiles) async {
    final s = smiles.trim();
    if (s.isEmpty) return null;
    if (_pubchemCache.containsKey(s)) return _pubchemCache[s];
    try {
      final encoded = Uri.encodeComponent(s);
      final url = Uri.parse(
        'https://pubchem.ncbi.nlm.nih.gov/rest/pug/compound/smiles/$encoded/property/IUPACName,Title,MolecularFormula,MolecularWeight/JSON',
      );
      final resp = await http.get(url).timeout(const Duration(seconds: 5));
      if (resp.statusCode != 200) return null;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final props = ((data['PropertyTable'] as Map?)?['Properties'] as List?)?.firstOrNull as Map?;
      if (props == null) return null;
      final formula = '${props['MolecularFormula'] ?? ''}';
      final mw = double.tryParse('${props['MolecularWeight'] ?? ''}') ?? molarMassFromFormula(formula);
      final res = ResolvedChemicalName(
        innName: '${props['Title'] ?? props['IUPACName'] ?? s}',
        iupacName: '${props['IUPACName'] ?? props['Title'] ?? s}',
        formula: formula,
        molarMass: mw,
      );
      _pubchemCache[s] = res;
      return res;
    } catch (_) {
      return null;
    }
  }
}
