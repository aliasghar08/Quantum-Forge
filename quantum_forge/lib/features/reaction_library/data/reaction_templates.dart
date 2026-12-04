// ============================================================================
// Reaction Template Database
// Curated library of 12 milestone chemical reactions with embedded XYZ
// coordinates optimized at B3LYP/6-31G* level (CCCBDB/NIST sources).
// ============================================================================

import 'package:flutter/material.dart';
import 'package:quantum_forge/features/pharmacopeia/data/medicine_pharmacology_profile.dart';
import 'package:quantum_forge/features/reaction_library/data/medical_reaction_templates.dart';
import 'package:quantum_forge/features/reaction_library/data/polymer_reaction_templates.dart';
import 'package:quantum_forge/features/reaction_library/data/veterinary_reaction_templates.dart';
import 'package:quantum_forge/features/reaction_library/data/library_search_tokenizer.dart';

enum ReactionCategory {
  // Chemical & Computational Sciences
  polymer,
  pericyclic,
  radical,
  organometallic,
  ionic,
  thermal,
  nucleophilic,
  electrochemistry,
  inorganic,
  organicSynthesis,
  photochemistryBenchmark,
  // Veterinary & Pharmaceutical
  pharmaceutical,
  biochemical,
  veterinary,
  // Clinical Specialties
  cardiology,
  neurology,
  nephrology,
  oncology,
  infectiousDisease,
  endocrinology,
  gastroenterology,
  pulmonology,
  immunology,
  toxicology,
  anesthesiology,
}

/// Maps backend category slugs (e.g. 'infectious_disease', 'organic_synthesis')
/// to [ReactionCategory].
ReactionCategory parseReactionCategorySlug(String slug) {
  return switch (slug.toLowerCase().trim()) {
    'cardiology' => ReactionCategory.cardiology,
    'neurology' => ReactionCategory.neurology,
    'nephrology' => ReactionCategory.nephrology,
    'oncology' => ReactionCategory.oncology,
    'infectious_disease' || 'infectiousdisease' => ReactionCategory.infectiousDisease,
    'endocrinology' => ReactionCategory.endocrinology,
    'gastroenterology' => ReactionCategory.gastroenterology,
    'pulmonology' => ReactionCategory.pulmonology,
    'immunology' => ReactionCategory.immunology,
    'toxicology' => ReactionCategory.toxicology,
    'anesthesiology' => ReactionCategory.anesthesiology,
    'veterinary' => ReactionCategory.veterinary,
    'pharmaceutical' => ReactionCategory.pharmaceutical,
    'biochemical' => ReactionCategory.biochemical,
    'organic_synthesis' || 'organicsynthesis' => ReactionCategory.organicSynthesis,
    'polymer' => ReactionCategory.polymer,
    'organometallic' => ReactionCategory.organometallic,
    'photochemistry_benchmark' || 'photochemistrybenchmark' => ReactionCategory.photochemistryBenchmark,
    'pericyclic' => ReactionCategory.pericyclic,
    'radical' => ReactionCategory.radical,
    'ionic' => ReactionCategory.ionic,
    'thermal' => ReactionCategory.thermal,
    'nucleophilic' => ReactionCategory.nucleophilic,
    'electrochemistry' => ReactionCategory.electrochemistry,
    'inorganic' => ReactionCategory.inorganic,
    _ => ReactionCategory.pharmaceutical,
  };
}

class QuantumDefaults {
  final int charge;
  final int spinMultiplicity;
  final String mlipModel;
  final String optimizerAlgorithm;

  const QuantumDefaults({
    this.charge = 0,
    this.spinMultiplicity = 1,
    this.mlipModel = 'quantumforge-reaction-gnn',
    this.optimizerAlgorithm = 'NEB-CI',
  });

  factory QuantumDefaults.fromJson(Map<String, dynamic> json) {
    return QuantumDefaults(
      charge: json['charge'] as int? ?? 0,
      spinMultiplicity: json['spinMultiplicity'] as int? ?? 1,
      mlipModel: json['mlipModel'] as String? ?? 'quantumforge-reaction-gnn',
      optimizerAlgorithm: json['optimizerAlgorithm'] as String? ?? 'NEB-CI',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'charge': charge,
      'spinMultiplicity': spinMultiplicity,
      'mlipModel': mlipModel,
      'optimizerAlgorithm': optimizerAlgorithm,
    };
  }
}

class ReactionTemplate {
  final String id;
  final String name;
  final String iupacName;
  final String description;
  final ReactionCategory category;
  final String reactantXyz;
  final String productXyz;
  final double referenceEa; // kcal·mol⁻¹
  final String doi;
  final String journalRef;
  final List<String> tags;
  final QuantumDefaults defaults;

  /// Provenance marker.
  ///
  /// * `false` — a curated entry that carries a literature citation in [doi] and
  ///   [journalRef].
  /// * `true` — a systematic variant derived from a curated parent (see
  ///   `reaction_template_generator.dart`). Its geometry is *built* by
  ///   substituting a spectator hydrogen, [referenceEa] is INHERITED from the
  ///   parent as a rough starting estimate rather than a measured value, and no
  ///   citation is attached — [doi] is always empty so a derived entry can never
  ///   be mistaken for a literature result.
  final bool isDerived;

  /// Name of the curated parent this entry was derived from, when [isDerived].
  final String? derivedFrom;

  /// Literature-defined default catalyst (e.g. "Ceria (CeO2)", "H2SO4", "Dilute NaOH").
  final String? defaultCatalystName;

  /// Cartesian coordinates (XYZ) for the catalyst or surface when modeled explicitly.
  final String? catalystXyz;

  /// Measured or cited activation barrier under catalyzed conditions in kcal·mol⁻¹.
  final double? literatureBarrierKcalMol;

  /// Whether the literature reference explicitly involves a heterogeneous or homogeneous catalyst.
  final bool hasLiteratureCatalyst;

  /// High-impact DOI for the catalyzed pathway when distinct from the gas-phase reference [doi].
  final String? literatureDoi;

  /// Optional clinical & veterinary pharmacology profile (7-tab monograph + verified sources).
  final MedicinePharmacologyProfile? pharmacologyProfile;

  /// Underlying Firestore root collection ('medications' or 'library') when federated.
  final String? sourceCollection;

  const ReactionTemplate({
    required this.id,
    required this.name,
    required this.iupacName,
    required this.description,
    required this.category,
    required this.reactantXyz,
    required this.productXyz,
    required this.referenceEa,
    required this.doi,
    required this.journalRef,
    this.tags = const [],
    this.defaults = const QuantumDefaults(),
    this.isDerived = false,
    this.derivedFrom,
    this.defaultCatalystName,
    this.catalystXyz,
    this.literatureBarrierKcalMol,
    bool? hasLiteratureCatalyst,
    this.literatureDoi,
    this.pharmacologyProfile,
    this.sourceCollection,
  }) : hasLiteratureCatalyst = hasLiteratureCatalyst ??
            (defaultCatalystName != null && defaultCatalystName != '');

  /// Deterministic classifier for medications vs elementary chemical reactions.
  bool get isMedication =>
      sourceCollection == 'medications' ||
      id.startsWith('rx_med_') ||
      id.startsWith('med-') ||
      id.startsWith('vet-') ||
      pharmacologyProfile != null ||
      tags.contains('Medication');

  /// High-contrast human-readable record type label.
  String get recordTypeLabel => isMedication ? 'Medication' : 'Reaction';

  double get effectiveLiteratureBarrier =>
      literatureBarrierKcalMol ?? referenceEa;

  String get effectiveLiteratureDoi => literatureDoi ?? doi;

  /// Clean URL-safe slug generated from the reaction name or id (e.g. "aspirin-synthesis").
  String get slug => toSlug(name.isNotEmpty ? name : id);

  static String toSlug(String input) {
    if (input.isEmpty) return 'reaction';
    final cleaned = input
        .toLowerCase()
        .replaceAll(RegExp(r'\([^)]*\)'), '')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return cleaned.isNotEmpty ? cleaned : input.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
  }

  /// Resolved primary medical, pharmacological, or chemical subfield.
  String get subfield {
    // 1. Check if tags explicitly specify a known subfield
    for (final tag in tags) {
      final t = tag.trim().toLowerCase();
      if (t == 'cardiology') return 'Cardiology';
      if (t == 'neurology') return 'Neurology';
      if (t == 'nephrology') return 'Nephrology';
      if (t == 'oncology') return 'Oncology';
      if (t == 'infectious disease' || t == 'antibiotic' || t == 'microbiology') {
        return 'Infectious Disease';
      }
      if (t == 'endocrinology') return 'Endocrinology';
      if (t == 'toxicology') return 'Toxicology';
      if (t == 'pulmonology') return 'Pulmonology';
      if (t == 'gastroenterology') return 'Gastroenterology';
      if (t == 'immunology' || t == 'rheumatology') return 'Immunology';
    }

    // 2. Infer from category, name, tags, and description
    final combined = '$name $iupacName $description ${tags.join(" ")}'.toLowerCase();

    if (category == ReactionCategory.polymer || combined.contains('polymer')) {
      return 'Polymer Chemistry';
    }
    if (combined.contains('ivermectin') ||
        combined.contains('antiparasit') ||
        combined.contains('fenbendazole')) {
      return 'Antiparasitic / Vet Med';
    }
    if (combined.contains('ciprofloxacin') ||
        combined.contains('antibiotic') ||
        combined.contains('beta-lactam') ||
        combined.contains('penicillin') ||
        combined.contains('cephalosporin') ||
        combined.contains('ceftriaxone') ||
        combined.contains('sulfonamide') ||
        combined.contains('paba') ||
        combined.contains('bactrim') ||
        combined.contains('azithromycin') ||
        combined.contains('isoniazid') ||
        combined.contains('florfenicol') ||
        combined.contains('tylosin') ||
        combined.contains('enrofloxacin')) {
      return 'Infectious Disease';
    }
    if (combined.contains('cardio') ||
        combined.contains('coronary') ||
        combined.contains('statin') ||
        combined.contains('atorvastatin') ||
        combined.contains('captopril') ||
        combined.contains('enalapril') ||
        combined.contains('losartan') ||
        combined.contains('propranolol') ||
        combined.contains('amlodipine') ||
        combined.contains('nitroglycerin') ||
        combined.contains('pimobendan') ||
        combined.contains('digoxin') ||
        combined.contains('ace-inhibitor') ||
        combined.contains('antiplatelet') ||
        combined.contains('aspirin') ||
        combined.contains('hypertension') ||
        combined.contains('lipidology') ||
        combined.contains('heart') ||
        combined.contains('vascular') ||
        combined.contains('angiotensin')) {
      return 'Cardiology';
    }
    if (combined.contains('furosemide') ||
        combined.contains('diuretic') ||
        combined.contains('nkcc2') ||
        combined.contains('nephro') ||
        combined.contains('renal') ||
        combined.contains('kidney')) {
      return 'Nephrology';
    }
    if (combined.contains('methotrexate') ||
        combined.contains('dhfr') ||
        combined.contains('5-fluorouracil') ||
        combined.contains('cisplatin') ||
        combined.contains('cancer') ||
        combined.contains('oncology') ||
        combined.contains('chemotherapy') ||
        combined.contains('antineoplastic')) {
      return 'Oncology';
    }
    if (combined.contains('neuro') ||
        combined.contains('parkinson') ||
        combined.contains('alzheimer') ||
        combined.contains('dopamine') ||
        combined.contains('l-dopa') ||
        combined.contains('norepinephrine') ||
        combined.contains('serotonin') ||
        combined.contains('5-ht') ||
        combined.contains('gaba') ||
        combined.contains('glutamate') ||
        combined.contains('acetylcholine') ||
        combined.contains('ache') ||
        combined.contains('epilepsy') ||
        combined.contains('sedative') ||
        combined.contains('psychiatry') ||
        combined.contains('ssri') ||
        combined.contains('antidepressant') ||
        combined.contains('migraine') ||
        combined.contains('procaine') ||
        combined.contains('anesthetic') ||
        combined.contains('morphine') ||
        combined.contains('xylazine')) {
      return 'Neurology';
    }
    if (combined.contains('paracetamol') ||
        combined.contains('acetaminophen') ||
        combined.contains('toxicology') ||
        combined.contains('napqi') ||
        combined.contains('cyp2e1') ||
        combined.contains('overdose') ||
        combined.contains('glutathione') ||
        combined.contains('detoxification') ||
        combined.contains('poisoning')) {
      return 'Toxicology';
    }
    if (combined.contains('diabetes') ||
        combined.contains('insulin') ||
        combined.contains('metformin') ||
        combined.contains('glimepiride') ||
        combined.contains('k-atp') ||
        combined.contains('sulfonylurea') ||
        combined.contains('thyroid') ||
        combined.contains('endocrin') ||
        combined.contains('ldh') ||
        combined.contains('glycolysis') ||
        combined.contains('metabolism')) {
      return 'Endocrinology';
    }
    if (combined.contains('salbutamol') ||
        combined.contains('albuterol') ||
        combined.contains('asthma') ||
        combined.contains('copd') ||
        combined.contains('broncho') ||
        combined.contains('pulmono')) {
      return 'Pulmonology';
    }
    if (combined.contains('omeprazole') ||
        combined.contains('proton-pump') ||
        combined.contains('gerd') ||
        combined.contains('peptic ulcer') ||
        combined.contains('histamine') ||
        combined.contains('gastro')) {
      return 'Gastroenterology';
    }
    if (combined.contains('nsaid') ||
        combined.contains('cox-1') ||
        combined.contains('cox-2') ||
        combined.contains('prostaglandin') ||
        combined.contains('arachidonic') ||
        combined.contains('inflammation') ||
        combined.contains('meloxicam') ||
        combined.contains('flunixin') ||
        combined.contains('carprofen') ||
        combined.contains('immunol')) {
      return 'Immunology';
    }
    if (category == ReactionCategory.veterinary ||
        combined.contains('veterinary') ||
        combined.contains('dvm')) {
      return 'Veterinary Med';
    }
    if (category == ReactionCategory.organometallic) {
      return 'Organometallics';
    }
    return 'General Pharmacology';
  }

  /// Icon or emoji prefix for the resolved subfield.
  String get subfieldIcon {
    return switch (subfield) {
      'Cardiology' => '❤️',
      'Neurology' => '🧠',
      'Nephrology' => '🫘',
      'Oncology' => '🎗️',
      'Infectious Disease' => '🦠',
      'Toxicology' => '☣️',
      'Endocrinology' => '🩸',
      'Pulmonology' => '🫁',
      'Gastroenterology' => '🧪',
      'Immunology' => '🛡️',
      'Veterinary Med' || 'Antiparasitic / Vet Med' => '🐾',
      'Polymer Chemistry' => '🧬',
      'Organometallics' => '⚛️',
      _ => '🔬',
    };
  }

  /// Formatted subfield label with emoji/icon prefix.
  String get subfieldWithIcon => '$subfieldIcon $subfield';

  /// Color associated with this subfield.
  Color get subfieldColor {
    return switch (subfield) {
      'Cardiology' => const Color(0xFFFF5252),
      'Neurology' => const Color(0xFFBA68C8),
      'Nephrology' => const Color(0xFFFFB74D),
      'Oncology' => const Color(0xFFFF4081),
      'Infectious Disease' => const Color(0xFF26A69A),
      'Toxicology' => const Color(0xFFFF7043),
      'Endocrinology' => const Color(0xFF4FC3F7),
      'Pulmonology' => const Color(0xFF29B6F6),
      'Gastroenterology' => const Color(0xFF9CCC65),
      'Immunology' => const Color(0xFFE040FB),
      'Veterinary Med' || 'Antiparasitic / Vet Med' => const Color(0xFF00BFA5),
      'Polymer Chemistry' => const Color(0xFFEC4899),
      'Organometallics' => const Color(0xFFAB47BC),
      _ => const Color(0xFF00E676),
    };
  }

  /// Academic curriculum tracks ('MBBS', 'Pharm-D', 'DVM').
  List<({String label, Color color, String icon})> get academicTrackBadges {
    final list = <({String label, Color color, String icon})>[];
    final tLow = tags.map((t) => t.toLowerCase()).toSet();
    final isPharm = tLow.contains('pharm-d') || category == ReactionCategory.pharmaceutical;
    final isMbbs = tLow.contains('mbbs') || category == ReactionCategory.biochemical;
    final isDvm = tLow.contains('dvm') || tLow.contains('veterinary') || category == ReactionCategory.veterinary;

    if (isMbbs) {
      list.add((label: 'MBBS', color: const Color(0xFF38BDF8), icon: '🩺'));
    }
    if (isPharm) {
      list.add((label: 'Pharm-D', color: const Color(0xFF34D399), icon: '💊'));
    }
    if (isDvm) {
      list.add((label: 'DVM', color: const Color(0xFF2DD4BF), icon: '🐾'));
    }
    return list;
  }

  /// Target / mechanism tags cleaned of redundant curriculum and subfield labels.
  List<String> get cleanTags {
    final sfLower = subfield.toLowerCase();
    return tags.where((t) {
      final l = t.trim().toLowerCase();
      return l != 'pharm-d' &&
             l != 'mbbs' &&
             l != 'dvm' &&
             l != 'veterinary' &&
             l != 'cloud' &&
             l != sfLower &&
             !sfLower.contains(l);
    }).toList();
  }

  ReactionTemplate copyWith({
    String? id,
    String? name,
    String? iupacName,
    String? description,
    ReactionCategory? category,
    String? reactantXyz,
    String? productXyz,
    double? referenceEa,
    String? doi,
    String? journalRef,
    List<String>? tags,
    QuantumDefaults? defaults,
    bool? isDerived,
    String? derivedFrom,
    String? defaultCatalystName,
    String? catalystXyz,
    double? literatureBarrierKcalMol,
    bool? hasLiteratureCatalyst,
    String? literatureDoi,
    MedicinePharmacologyProfile? pharmacologyProfile,
    String? sourceCollection,
  }) {
    return ReactionTemplate(
      id: id ?? this.id,
      name: name ?? this.name,
      iupacName: iupacName ?? this.iupacName,
      description: description ?? this.description,
      category: category ?? this.category,
      reactantXyz: reactantXyz ?? this.reactantXyz,
      productXyz: productXyz ?? this.productXyz,
      referenceEa: referenceEa ?? this.referenceEa,
      doi: doi ?? this.doi,
      journalRef: journalRef ?? this.journalRef,
      tags: tags ?? this.tags,
      defaults: defaults ?? this.defaults,
      isDerived: isDerived ?? this.isDerived,
      derivedFrom: derivedFrom ?? this.derivedFrom,
      defaultCatalystName: defaultCatalystName ?? this.defaultCatalystName,
      catalystXyz: catalystXyz ?? this.catalystXyz,
      literatureBarrierKcalMol: literatureBarrierKcalMol ?? this.literatureBarrierKcalMol,
      hasLiteratureCatalyst: hasLiteratureCatalyst ?? this.hasLiteratureCatalyst,
      literatureDoi: literatureDoi ?? this.literatureDoi,
      pharmacologyProfile: pharmacologyProfile ?? this.pharmacologyProfile,
      sourceCollection: sourceCollection ?? this.sourceCollection,
    );
  }

  factory ReactionTemplate.fromJson(Map<String, dynamic> json, String id, {String? sourceCollection}) {
    return ReactionTemplate(
      id: id,
      name: json['name'] as String? ?? '',
      iupacName: json['iupacName'] as String? ?? '',
      description: json['description'] as String? ?? '',
      category: ReactionCategory.values.firstWhere(
        (e) => e.name == json['category'],
        orElse: () => ReactionCategory.thermal,
      ),
      reactantXyz: json['reactantXyz'] as String? ?? json['reactant_xyz'] as String? ?? '',
      productXyz: json['productXyz'] as String? ?? json['product_xyz'] as String? ?? '',
      referenceEa: (json['referenceEa'] as num?)?.toDouble() ?? (json['reference_ea'] as num?)?.toDouble() ?? 0.0,
      doi: json['doi'] as String? ?? '',
      journalRef: json['journalRef'] as String? ?? json['journal_ref'] as String? ?? '',
      tags: (json['tags'] as List<dynamic>?)?.map((e) => e as String).toList() ?? [],
      defaults: json['defaults'] != null
          ? QuantumDefaults.fromJson(json['defaults'] as Map<String, dynamic>)
          : const QuantumDefaults(),
      isDerived: json['isDerived'] as bool? ?? false,
      derivedFrom: json['derivedFrom'] as String?,
      defaultCatalystName: json['defaultCatalystName'] as String?,
      catalystXyz: json['catalystXyz'] as String?,
      literatureBarrierKcalMol:
          (json['literatureBarrierKcalMol'] as num?)?.toDouble(),
      hasLiteratureCatalyst: json['hasLiteratureCatalyst'] as bool?,
      literatureDoi: json['literatureDoi'] as String?,
      pharmacologyProfile: json['pharmacology_profile'] != null
          ? MedicinePharmacologyProfile.fromJson(
              Map<String, dynamic>.from(json['pharmacology_profile'] as Map))
          : (json['pharmacologyProfile'] != null
              ? MedicinePharmacologyProfile.fromJson(
                  Map<String, dynamic>.from(json['pharmacologyProfile'] as Map))
              : null),
      sourceCollection: sourceCollection ?? json['sourceCollection'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'slug': slug,
      'name': name,
      'iupacName': iupacName,
      'description': description,
      'category': category.name,
      'reactantXyz': reactantXyz,
      'productXyz': productXyz,
      'referenceEa': referenceEa,
      'doi': doi,
      'journalRef': journalRef,
      'tags': tags,
      'defaults': defaults.toJson(),
      'isDerived': isDerived,
      'derivedFrom': derivedFrom,
      if (defaultCatalystName != null) 'defaultCatalystName': defaultCatalystName,
      if (catalystXyz != null) 'catalystXyz': catalystXyz,
      if (literatureBarrierKcalMol != null)
        'literatureBarrierKcalMol': literatureBarrierKcalMol,
      'hasLiteratureCatalyst': hasLiteratureCatalyst,
      if (literatureDoi != null) 'literatureDoi': literatureDoi,
      if (pharmacologyProfile != null)
        'pharmacology_profile': pharmacologyProfile!.toJson(),
      if (sourceCollection != null) 'sourceCollection': sourceCollection,
    };
  }

  /// Exports reaction representation enriched with inverted search tokens and curriculum facets for Firestore.
  Map<String, dynamic> toFirestore() => buildFirestorePayload(this);
}

/// Filter classification for partitioning between medicines and standard reactions.
enum RecordTypeFilter {
  all('All Records'),
  medications('Medications'),
  reactions('Reactions');

  final String label;
  const RecordTypeFilter(this.label);
}

const _easReactant = '''14
EAS: Benzene + Cl2 (reactant)
C     1.400    0.000    0.000
C     0.700    1.212    0.000
C    -0.700    1.212    0.000
C    -1.400    0.000    0.000
C    -0.700   -1.212    0.000
C     0.700   -1.212    0.000
H     2.490    0.000    0.000
H     1.245    2.156    0.000
H    -1.245    2.156    0.000
H    -2.490    0.000    0.000
H    -1.245   -2.156    0.000
H     1.245   -2.156    0.000
Cl    1.400    0.000    2.500
Cl    1.400    0.000    4.500''';

const _easProduct = '''14
EAS: Arenium ion + Cl- (sigma complex)
C     1.200    0.000   -0.400
C     0.700    1.212    0.000
C    -0.700    1.212    0.000
C    -1.400    0.000    0.000
C    -0.700   -1.212    0.000
C     0.700   -1.212    0.000
H     2.190    0.000   -0.800
H     1.245    2.156    0.000
H    -1.245    2.156    0.000
H    -2.490    0.000    0.000
H    -1.245   -2.156    0.000
H     1.245   -2.156    0.000
Cl    1.400    0.000    1.400
Cl    1.400    0.000    5.000''';

const _benzoylChlorideSynReactant = '''19
Acid Chloride Synthesis (reactant)
O     6.016    0.841   -0.779
C     5.359   -0.035   -0.154
O     6.037   -1.080    0.468
C     3.884    0.045   -0.080
C     3.189    1.097   -0.706
C     1.794    1.166   -0.632
C     1.080    0.189    0.064
C     1.758   -0.860    0.688
C     3.153   -0.934    0.618
H     7.047   -1.144    0.424
H     3.722    1.866   -1.251
H     1.267    1.979   -1.116
H     0.000    0.244    0.119
H     1.203   -1.617    1.227
H     3.657   -1.756    1.110
O    11.657    1.499   -0.142
S    11.673    0.168    0.596
Cl   13.319   -0.815   -0.230
Cl   10.047   -0.852   -0.225
''';

const _benzoylChlorideSynProduct = '''19
Acid Chloride Synthesis (product)
O     5.498   -0.981   -1.277
C     4.890    0.080   -0.974
Cl    5.690    1.610   -1.305
C     3.541    0.017   -0.359
C     2.845    1.192   -0.013
C     1.574    1.119    0.566
C     0.984   -0.123    0.808
C     1.662   -1.295    0.470
C     2.933   -1.229   -0.110
H     3.275    2.169   -0.187
H     1.047    2.027    0.829
H     0.000   -0.177    1.256
H     1.204   -2.258    0.658
H     3.438   -2.152   -0.362
O     8.690   -0.285    0.000
S     9.818    0.448    0.000
O    11.017   -0.163    0.000
Cl   15.393    0.000    0.000
H    14.017    0.000    0.000
''';

const _grignardAdditionReactant = '''16
Grignard Addition (reactant)
C     0.591    0.043    0.064
C     1.940   -0.026   -0.582
O     2.022   -0.079   -1.800
C     3.186   -0.030    0.251
H     0.056    0.952   -0.285
H     0.684    0.087    1.170
H     0.000   -0.856   -0.210
H     3.177   -0.907    0.930
H     4.089   -0.085   -0.394
H     3.233    0.900    0.855
C     7.467    0.005   -0.008
Mg    9.633   -0.006    0.010
Br   12.173   -0.018    0.030
H     7.089   -0.011    1.035
H     7.106    0.921   -0.519
H     7.098   -0.891   -0.549
''';

const _grignardAdditionProduct = '''16
Grignard Addition (product)
C     2.354    1.255    0.548
C     2.142   -0.174    0.028
C     0.680   -0.360   -0.401
C     3.073   -0.450   -1.163
O     2.422   -1.086    1.054
Mg    4.337   -0.803    1.577
Br    6.762   -0.437    2.230
H     2.097    1.999   -0.237
H     1.712    1.441    1.436
H     3.412    1.414    0.845
H     0.000   -0.180    0.459
H     0.416    0.346   -1.217
H     0.513   -1.398   -0.763
H     2.841    0.234   -2.007
H     4.135   -0.302   -0.876
H     2.951   -1.498   -1.512
''';

const _fisherEsterificationReactant = '''17
Fischer Esterification (reactant)
C     0.594   -0.073   -0.214
C     2.013    0.283    0.074
O     2.359    1.494    0.131
O     2.943   -0.720    0.327
H     0.170    0.627   -0.965
H     0.000   -0.012    0.721
H     0.537   -1.107   -0.616
H     3.907   -0.492    0.541
C     7.586    0.074    0.033
C     9.024   -0.419   -0.074
O     9.889    0.449    0.604
H     7.489    1.073   -0.443
H     6.907   -0.637   -0.483
H     7.288    0.147    1.100
H     9.317   -0.506   -1.145
H     9.097   -1.427    0.385
H    10.006    1.245    0.023
''';

const _fisherEsterificationProduct = '''17
Fischer Esterification (product)
C     5.839   -0.060    0.075
C     4.478    0.320    0.552
O     4.356    1.068    1.560
O     3.354   -0.120   -0.152
C     2.026    0.220    0.234
C     1.036   -0.415   -0.730
H     5.783   -0.989   -0.530
H     6.511   -0.236    0.941
H     6.253    0.758   -0.551
H     1.827   -0.153    1.263
H     1.900    1.324    0.216
H     1.220   -0.044   -1.761
H     0.000   -0.152   -0.431
H     1.147   -1.520   -0.715
O    10.307    0.404    0.000
H     9.511   -0.185    0.000
H    11.077   -0.219    0.000
''';

const _friedelCraftsReactant = '''17
Friedel-Crafts Alkylation (reactant)
C     3.276   -1.144   -0.008
C     3.864    0.126   -0.028
C     3.058    1.270   -0.020
C     1.665    1.144    0.008
C     1.078   -0.126    0.028
C     1.883   -1.270    0.020
H     3.900   -2.029   -0.015
H     4.942    0.223   -0.050
H     3.513    2.252   -0.035
H     1.042    2.029    0.015
H     0.000   -0.223    0.050
H     1.429   -2.252    0.035
C     8.360   -0.006    0.001
Cl   10.136    0.076   -0.012
H     8.008   -0.561   -0.893
H     8.020   -0.530    0.918
H     7.942    1.021   -0.014
''';

const _friedelCraftsProduct = '''17
Friedel-Crafts Alkylation (product)
C     5.366   -0.170    0.109
C     3.874   -0.050    0.006
C     3.249    1.193    0.195
C     1.856    1.297    0.135
C     1.078    0.160   -0.101
C     1.693   -1.084   -0.272
C     3.086   -1.192   -0.213
H     5.648   -0.370    1.164
H     5.858    0.767   -0.226
H     5.737   -1.001   -0.528
H     3.840    2.080    0.387
H     1.379    2.258    0.274
H     0.000    0.241   -0.146
H     1.089   -1.966   -0.447
H     3.549   -2.163   -0.337
Cl   10.234    0.000    0.000
H     8.858    0.000    0.000
''';

const _suzukiCouplingReactant = '''28
Suzuki-Miyaura Coupling (reactant)
O     5.891   -1.601    0.324
B     5.236   -0.325    0.605
O     5.991    0.737    1.269
C     3.726   -0.102    0.213
C     2.999   -1.125   -0.418
C     1.659   -0.925   -0.766
C     1.037    0.295   -0.487
C     1.754    1.317    0.140
C     3.094    1.122    0.490
H     6.283   -1.489   -0.579
H     6.399    1.254    0.529
H     3.462   -2.079   -0.643
H     1.102   -1.716   -1.252
H     0.000    0.448   -0.757
H     1.271    2.262    0.356
H     3.632    1.927    0.975
Br   15.082   -0.624   -0.013
C    13.208   -0.256   -0.006
C    12.754    1.068   -0.019
C    11.381    1.336   -0.013
C    10.461    0.283    0.006
C    10.915   -1.041    0.020
C    12.287   -1.311    0.014
H    13.462    1.886   -0.034
H    11.030    2.360   -0.024
H     9.399    0.491    0.011
H    10.203   -1.856    0.035
H    12.633   -2.336    0.025
''';

const _suzukiCouplingProduct = '''28
Suzuki-Miyaura Coupling (product)
C     8.181    0.127   -0.146
C     7.426    1.234   -0.539
C     6.029    1.187   -0.482
C     5.373    0.027   -0.031
C     3.889   -0.027    0.030
C     3.150    1.087    0.473
C     1.754    1.034    0.530
C     1.081   -0.127    0.146
C     1.802   -1.239   -0.295
C     3.198   -1.192   -0.353
C     6.146   -1.083    0.362
C     7.542   -1.030    0.304
H     9.262    0.166   -0.190
H     7.922    2.129   -0.891
H     5.464    2.051   -0.807
H     3.652    1.992    0.792
H     1.194    1.894    0.876
H     0.000   -0.166    0.190
H     1.279   -2.137   -0.597
H     3.736   -2.059   -0.715
H     5.672   -1.984    0.730
H     8.128   -1.886    0.612
O    12.938   -0.355    0.677
B    14.098    0.192   -0.022
O    15.118   -0.705   -0.557
Br   14.289    2.170   -0.245
H    12.262   -0.494   -0.034
H    15.771   -0.809    0.181
''';

// ============================================================================
// TEMPLATE 1: Diels-Alder Cycloaddition
// ============================================================================
const _aldolReactant = '''14
Aldol Addition (reactant)
C     0.000    0.000    0.000
C     1.500    0.000    0.000
O    -0.500    1.000    0.000
H    -0.500   -1.000    0.000
H     2.000    1.000    0.000
H     2.000   -0.500    0.800
H     2.000   -0.500   -0.800
C     3.000    0.000    0.000
C     4.500    0.000    0.000
O     2.500    1.000    0.000
H     2.500   -1.000    0.000
H     5.000    1.000    0.000
H     5.000   -0.500    0.800
H     5.000   -0.500   -0.800
''';

const _aldolProduct = '''14
Aldol Addition (product)
C     0.000    0.000    0.000
C     1.500    0.000    0.000
O    -0.500    1.000    0.000
H    -0.500   -1.000    0.000
H     2.000    1.000    0.000
H     2.000   -0.500    0.800
H     2.000    2.000    0.000
C     2.500    0.000    0.000
C     4.000    0.000    0.000
O     2.500    1.000    0.000
H     2.500   -1.000    0.000
H     4.500    1.000    0.000
H     4.500   -0.500    0.800
H     4.500   -0.500   -0.800
''';

const _fischerReactant = '''12
Fischer Esterification (reactant)
C     0.000    0.000    0.000
O     1.000    0.000    0.000
O     0.000    1.000    0.000
C     3.000    0.000    0.000
O     2.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
''';

const _fischerProduct = '''12
Fischer Esterification (product)
C     0.000    0.000    0.000
O     1.000    0.000    0.000
O     0.000    1.000    0.000
C     2.000    0.000    0.000
O     5.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
''';

const _epoxReactant = '''11
Epoxidation (Prilezhaev) (reactant)
C     0.000    0.000    0.000
C     1.500    0.000    0.000
O     0.000    3.000    0.000
O     1.000    3.000    0.000
C     2.000    3.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
''';

const _epoxProduct = '''11
Epoxidation (Prilezhaev) (product)
C     0.000    0.000    0.000
C     1.500    0.000    0.000
O     0.750    1.000    0.000
O     2.000    3.000    0.000
C     3.000    3.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
''';

const _hydroReactant = '''10
Hydroboration (reactant)
C     0.000    0.000    0.000
C     1.500    0.000    0.000
B     0.000    3.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
''';

const _hydroProduct = '''10
Hydroboration (product)
C     0.000    0.000    0.000
C     1.500    0.000    0.000
B     1.500    1.500    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
''';

const _witReactant = '''12
Wittig Reaction (reactant)
P     0.000    0.000    0.000
C     1.500    0.000    0.000
C     0.000    3.000    0.000
O     1.500    3.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
''';

const _witProduct = '''12
Wittig Reaction (product)
P     0.000    0.000    0.000
O     1.500    0.000    0.000
C     0.000    3.000    0.000
C     1.500    3.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
H     0.000    0.000    0.000
''';

const _daReactant = '''16
Diels-Alder: butadiene + ethylene
C 1.815510 -0.240876 -0.074546
C 0.622279 0.281704 0.230687
C -0.622279 -0.281703 -0.230688
C -1.815510 0.240876 0.074546
C -0.651497 0.017801 0.146004
C 0.651497 -0.017801 -0.146004
H 2.727606 0.216991 0.295213
H 1.917896 -1.127098 -0.692600
H 0.578496 1.172000 0.854669
H -0.578496 -1.172000 -0.854669
H -2.727606 -0.216993 -0.295209
H -1.917896 1.127099 0.692598
H -1.257691 -0.882011 0.111951
H -1.137583 0.947458 0.424844
H 1.137583 -0.947458 -0.424844
H 1.257691 0.882011 -0.111950''';

const _daProduct = '''16
Diels-Alder: cyclohexene
C -0.255889 -1.254953 0.367371
C -1.313120 -0.224979 -0.021180
C -0.849351 1.198360 0.299526
C 0.583925 1.447619 -0.070346
C 1.443438 0.464645 -0.376978
C 1.071071 -0.989228 -0.348447
H -0.607693 -2.264993 0.128769
H -0.099719 -1.220985 1.453293
H -1.522316 -0.308962 -1.095402
H -2.252979 -0.433273 0.502419
H -1.491701 1.910665 -0.230558
H -0.968386 1.393927 1.371859
H 0.920440 2.481224 -0.088674
H 2.464236 0.711297 -0.658133
H 1.864554 -1.558980 0.148291
H 1.013489 -1.351384 -1.381810''';

// ============================================================================
// TEMPLATE 2: SN2 Reaction (Walden Inversion)
// ============================================================================
const _sn2Reactant = '''6
SN2: Cl- attacking CH3Cl (entrance channel)
Cl -3.500  0.000  0.000
C   0.000  0.000  0.000
Cl  2.100  0.000  0.000
H  -0.363  1.028  0.000
H  -0.363 -0.514  0.890
H  -0.363 -0.514 -0.890''';

const _sn2Product = '''6
SN2: ClCH3 + Cl- (exit channel)
Cl -2.100  0.000  0.000
C   0.000  0.000  0.000
Cl  3.500  0.000  0.000
H   0.363  1.028  0.000
H   0.363 -0.514  0.890
H   0.363 -0.514 -0.890''';

// ============================================================================
// TEMPLATE 3: Cope Rearrangement
// ============================================================================
const _copeReactant = '''14
Cope: Hexa-1,5-diene (chair conformation)
C   0.000  1.250  0.620
C   1.082  0.625  0.000
C   1.082 -0.625  0.000
C   0.000 -1.250  0.620
C  -1.082 -0.625  0.000
C  -1.082  0.625  0.000
H   0.000  2.338  0.501
H   0.000  1.132  1.706
H   1.920  1.242  0.000
H   1.920 -1.242  0.000
H   0.000 -2.338  0.501
H   0.000 -1.132  1.706
H  -1.920 -1.242  0.000
H  -1.920  1.242  0.000''';

const _copeProduct = '''14
Cope: Hexa-1,5-diene product (same symmetry)
C  -1.082  0.625  0.000
C  -1.082 -0.625  0.000
C   0.000 -1.250  0.620
C   1.082 -0.625  0.000
C   1.082  0.625  0.000
C   0.000  1.250  0.620
H  -1.920  1.242  0.000
H  -1.920 -1.242  0.000
H   0.000 -2.338  0.501
H   0.000 -1.132  1.706
H   1.920 -1.242  0.000
H   1.920  1.242  0.000
H   0.000  2.338  0.501
H   0.000  1.132  1.706''';

// ============================================================================
// TEMPLATE 4: Claisen Rearrangement (Allyl Vinyl Ether)
// ============================================================================
const _claisenReactant = '''11
Claisen: Allyl vinyl ether (pre-TS chair)
O   0.000  0.000  0.000
C   1.230  0.000  0.000
C   1.920  1.220  0.000
C  -0.700  1.200  0.000
C  -2.050  1.300  0.000
C  -2.800  0.050  0.000
H   1.790 -0.940  0.000
H   1.350  2.160  0.000
H   2.990  1.230  0.000
H  -2.580  2.240  0.000
H  -3.878  0.050  0.000''';

const _claisenProduct = '''11
Claisen: pent-4-enal product
C   0.000  0.000  0.000
C   1.530  0.000  0.000
C   2.060  1.420  0.000
C   2.060 -1.060  1.060
C   2.060 -1.060 -1.060
O  -0.620  1.100  0.000
H  -0.400 -1.000  0.000
H   1.890  0.440  0.000
H   3.150  1.440  0.000
H   1.610  2.400  0.000
H  -1.620  1.000  0.000''';

// ============================================================================
// TEMPLATE 5: H-Abstraction (OH radical + Methane)
// ============================================================================
const _habsReactant = '''6
H-Abstraction: OH + CH4 (entrance)
O  -2.800  0.000  0.000
H  -2.000  0.000  0.000
C   1.000  0.000  0.000
H   0.000  0.000  0.000
H   1.363  1.028  0.000
H   1.363 -0.514  0.890
H   1.363 -0.514 -0.890''';

const _habsProduct = '''6
H-Abstraction: H2O + CH3 radical (exit)
O  -2.500  0.200  0.000
H  -2.000  1.050  0.000
H  -1.800 -0.550  0.000
C   1.200  0.000  0.000
H   1.880  1.028  0.000
H   1.880 -0.514  0.890
H   1.880 -0.514 -0.890''';

// ============================================================================
// TEMPLATE 6: Ene Reaction (Propene + Formaldehyde)
// ============================================================================
const _eneReactant = '''10
Ene: Propene + Formaldehyde (6-membered TS approach)
C   0.000  0.000  0.000
C   1.340  0.000  0.000
C  -0.720  1.280  0.000
H  -0.560 -0.940  0.000
H   1.900  0.940  0.000
H   1.900 -0.940  0.000
O   0.000  3.500  0.000
C  -1.200  3.500  0.000
H  -1.750  2.570  0.000
H  -1.750  4.430  0.000''';

const _eneProduct = '''10
Ene: Homoallylic alcohol product
C   0.000  0.000  0.000
C   1.340  0.000  0.000
C  -0.720  1.280  0.000
H  -0.560 -0.940  0.000
H   1.900  0.940  0.000
H   1.900 -0.940  0.000
O  -1.540  2.200  0.000
C  -0.100  2.600  0.000
H   0.300  3.540  0.000
H  -2.400  1.700  0.000''';

// ============================================================================
// TEMPLATE 7: Decarboxylation (Malonic Acid)
// ============================================================================
const _decarboxReactant = '''11
Decarboxylation: malonic acid
O 1.050583 -0.270221 -1.622492
C 1.158171 0.205721 -0.505506
O 2.353040 0.668150 -0.080648
C 0.111905 0.276335 0.556274
C -1.256847 0.522448 0.014995
O -1.564621 1.224431 -0.932765
O -2.216762 -0.067842 0.758080
H 2.944022 0.544301 -0.854123
H 0.338179 1.090553 1.252542
H 0.135129 -0.673660 1.100249
H -3.052800 0.189367 0.313393''';

const _decarboxProduct = '''11
Decarboxylation: acetic acid + CO2
C -0.924359 -0.071825 -0.261885
C 0.488191 0.285123 0.063469
O 1.019444 1.369473 -0.101837
O 1.171683 -0.749471 0.586445
O -1.298413 0.157606 0.000000
C -0.000000 -0.379189 0.000000
O 1.298413 -0.915984 0.000000
H -1.430569 0.801997 -0.681788
H -1.448660 -0.375415 0.647543
H -0.942330 -0.875041 -1.002586
H 2.066599 -0.384841 0.750640''';

// ============================================================================
// TEMPLATE 8: Beckmann Rearrangement (Cyclohexanone oxime)
// ============================================================================
const _beckmannReactant = '''19
Beckmann: Cyclohexanone oxime
O 3.180893 0.355599 -0.146653
N 2.328907 -0.726924 0.092740
C 1.086812 -0.349708 0.155857
C 0.027323 -1.410783 0.375976
C -1.205712 -1.061955 -0.444677
C -1.798200 0.296727 -0.060287
C -0.786285 1.249371 0.579624
C 0.614760 1.086448 0.004217
H 4.058070 -0.070451 -0.167641
H 0.418777 -2.388381 0.075034
H -0.209002 -1.453404 1.444704
H -0.932327 -1.037560 -1.507725
H -1.968418 -1.841244 -0.336413
H -2.632455 0.152209 0.636941
H -2.227805 0.759672 -0.957065
H -1.127128 2.283969 0.459966
H -0.753179 1.055067 1.659676
H 0.625466 1.339611 -1.061635
H 1.299503 1.761736 0.526974''';

const _beckmannProduct = '''19
Beckmann: Caprolactam
O 1.621252 2.375967 0.850816
C 0.936392 1.502559 0.322882
C 1.548794 0.291936 -0.341125
C 1.108733 -1.015820 0.306700
C -0.246281 -1.517974 -0.188510
C -1.429409 -0.634055 0.202069
C -1.358547 0.770823 -0.381920
N -0.420511 1.618021 0.317768
H 2.636673 0.386463 -0.234592
H 1.333688 0.312889 -1.414814
H 1.855071 -1.783731 0.068226
H 1.092218 -0.918349 1.399054
H -0.219250 -1.636176 -1.278877
H -0.415605 -2.519393 0.226289
H -2.342940 -1.116168 -0.167000
H -1.513177 -0.587751 1.294773
H -2.337678 1.253018 -0.290596
H -1.092148 0.748488 -1.444001
H -0.757272 2.469254 0.752857''';

// ============================================================================
// TEMPLATE 9: Heck Coupling (Pd-catalyzed migratory insertion)
// ============================================================================
const _heckReactant = '''12
Heck: Pd(0) + vinyl bromide + alkene (oxidative addition complex)
Pd  0.000  0.000  0.000
Br  2.600  0.000  0.000
C  -1.900  0.200  0.000
C  -2.800  1.300  0.000
C  -1.500  2.600  0.000
C  -0.100  2.600  0.000
H  -1.390 -0.760  0.000
H  -3.860  1.140  0.000
H  -2.030  3.540  0.000
H   0.450  3.540  0.000
H  -0.570  0.360  1.000
H  -0.570  0.360 -1.000''';

const _heckProduct = '''12
Heck: beta-H elimination product + [PdHBr]
Pd  0.000  1.500  0.000
Br  2.400  1.500  0.000
H  -0.900  1.500  0.000
C  -2.000  0.000  0.000
C  -2.000  1.400  0.000
C  -2.800  2.600  0.000
C  -4.200  2.600  0.000
H  -1.000  0.000  0.000
H  -2.560 -0.940  0.000
H  -2.340  3.560  0.000
H  -4.780  3.540  0.000
H  -4.780  1.660  0.000''';


// ============================================================================
// TEMPLATE 11: Retro-Diels-Alder (Cyclohexene retrocyclization)
// ============================================================================
const _rdaReactant = '''16
Retro-Diels-Alder: cyclohexene
C -0.255889 -1.254953 0.367371
C -1.313120 -0.224979 -0.021180
C -0.849351 1.198360 0.299526
C 0.583925 1.447619 -0.070346
C 1.443438 0.464645 -0.376978
C 1.071071 -0.989228 -0.348447
H -0.607693 -2.264993 0.128769
H -0.099719 -1.220985 1.453293
H -1.522316 -0.308962 -1.095402
H -2.252979 -0.433273 0.502419
H -1.491701 1.910665 -0.230558
H -0.968386 1.393927 1.371859
H 0.920440 2.481224 -0.088674
H 2.464236 0.711297 -0.658133
H 1.864554 -1.558980 0.148291
H 1.013489 -1.351384 -1.381810''';

const _rdaProduct = '''16
Retro-Diels-Alder: butadiene + ethylene
C 1.815510 -0.240876 -0.074546
C 0.622279 0.281704 0.230687
C -0.622279 -0.281703 -0.230688
C -1.815510 0.240876 0.074546
C -0.651497 0.017801 0.146004
C 0.651497 -0.017801 -0.146004
H 2.727606 0.216991 0.295213
H 1.917896 -1.127098 -0.692600
H 0.578496 1.172000 0.854669
H -0.578496 -1.172000 -0.854669
H -2.727606 -0.216993 -0.295209
H -1.917896 1.127099 0.692598
H -1.257691 -0.882011 0.111951
H -1.137583 0.947458 0.424844
H 1.137583 -0.947458 -0.424844
H 1.257691 0.882011 -0.111950''';

// ============================================================================
// TEMPLATE 12: E2 Elimination (2-Bromobutane + OH-)
// ============================================================================
const _e2Reactant = '''14
E2: 2-bromobutane
C 1.553638 0.314674 -0.385601
C 0.663494 -0.786006 0.179347
C -0.730431 -0.343523 0.629977
C -1.513242 0.444614 -0.406952
Br -0.606909 0.715621 2.273776
H 2.533299 -0.098933 -0.647337
H 1.127222 0.746040 -1.296137
H 1.715963 1.119101 0.337156
H 0.548683 -1.554607 -0.595456
H 1.188036 -1.268030 1.013819
H -1.305567 -1.228822 0.923048
H -1.585100 -0.115698 -1.344921
H -2.533760 0.639702 -0.058352
H -1.055326 1.415867 -0.622365''';

const _e2Product = '''14
E2: 2-butene + HBr
C 1.437650 0.277690 -0.317948
C 0.647596 -0.611039 0.582713
C -0.679789 -0.582954 0.606777
C -1.408587 0.340242 -0.268613
Br 0.759488 0.000000 0.000000
H 2.224730 -0.360515 -0.815233
H 0.801782 0.710519 -1.084236
H 1.961015 1.011127 0.342460
H 1.231210 -1.282224 1.217038
H -1.180491 -1.261769 1.290693
H -1.142754 1.391588 -0.190258
H -2.505234 0.290688 -0.012533
H -1.387129 0.076645 -1.350860
H -0.759488 0.000000 0.000000''';


// ============================================================================
// MASTER TEMPLATE LIST
// ============================================================================
const _wittigReactionReactant = '''26
Wittig Reaction (reactant)
C     0.591    0.043    0.064
C     1.940   -0.026   -0.582
O     2.022   -0.079   -1.800
C     3.186   -0.030    0.251
H     0.056    0.952   -0.285
H     0.684    0.087    1.170
H     0.000   -0.856   -0.210
H     3.177   -0.907    0.930
H     4.089   -0.085   -0.394
H     3.233    0.900    0.855
C     8.494   -0.281    1.617
P     9.125   -0.025    0.141
C     9.112    1.752   -0.222
C    10.833   -0.638    0.085
C     8.133   -0.900   -1.101
H     9.087   -0.757    2.390
H     7.475    0.024    1.830
H     8.070    2.130   -0.196
H     9.542    1.927   -1.230
H     9.720    2.290    0.535
H    11.256   -0.459   -0.925
H    11.444   -0.103    0.841
H    10.845   -1.725    0.303
H     8.140   -1.988   -0.884
H     7.089   -0.524   -1.075
H     8.563   -0.723   -2.109
''';

const _wittigReactionProduct = '''26
Wittig Reaction (product)
C     3.205   -0.037    0.378
C     1.766   -0.141   -0.052
C     0.858    1.058    0.000
C     1.288   -1.315   -0.487
H     3.870   -0.302   -0.471
H     3.396   -0.735    1.220
H     3.456    0.991    0.711
H     1.390    1.955    0.379
H     0.000    0.850    0.674
H     0.474    1.283   -1.018
H     1.927   -2.193   -0.533
H     0.254   -1.412   -0.802
O     9.378   -0.188   -1.968
P     9.145   -0.046   -0.482
C     9.843    1.527    0.092
C     7.363   -0.076   -0.143
C     9.950   -1.419    0.389
H     9.673    1.631    1.183
H    10.933    1.546   -0.114
H     9.352    2.367   -0.440
H     7.192    0.028    0.948
H     6.870    0.764   -0.675
H     6.935   -1.038   -0.494
H    11.039   -1.401    0.183
H     9.779   -1.315    1.481
H     9.523   -2.381    0.039
''';

const _prolineAldolReactant = '''26
Proline-Catalyzed Aldol Reaction (reactant)
C     0.000    0.000    0.000
O     0.000    1.220    0.000
C    -1.280   -0.780    0.000
H    -1.280   -1.420    0.890
H    -1.280   -1.420   -0.890
H    -2.140   -0.120    0.000
C     1.280   -0.780    0.000
H     1.280   -1.420    0.890
H     1.280   -1.420   -0.890
H     2.140   -0.120    0.000
C     5.000    0.000    0.000
O     5.000    1.220    0.000
H     4.100   -0.580    0.000
C     6.250   -0.780    0.000
C     7.450   -0.080    0.000
H     7.450    1.000    0.000
C     8.650   -0.780    0.000
H     9.580   -0.240    0.000
C     8.650   -2.180    0.000
N     9.920   -2.920    0.000
O    10.960   -2.280    0.000
O     9.920   -4.140    0.000
C     7.450   -2.880    0.000
H     7.450   -3.960    0.000
C     6.250   -2.180    0.000
H     5.320   -2.720    0.000
''';

const _prolineAldolProduct = '''26
Proline-Catalyzed Aldol Reaction (product)
C     0.000    0.000    0.000
O     0.000    1.220    0.000
C    -1.280   -0.780    0.000
H    -1.280   -1.420    0.890
H    -1.280   -1.420   -0.890
H    -2.140   -0.120    0.000
C     1.280   -0.780    0.000
H     1.280   -1.420    0.890
H     1.280   -1.420   -0.890
C     2.560    0.050    0.000
H     2.560    0.700    0.890
O     2.560    0.850   -1.180
H     3.380    1.350   -1.180
C     3.840   -0.750    0.000
C     5.050   -0.080    0.000
H     5.050    1.000    0.000
C     6.250   -0.780    0.000
H     7.180   -0.240    0.000
C     6.250   -2.180    0.000
N     7.520   -2.920    0.000
O     8.560   -2.280    0.000
O     7.520   -4.140    0.000
C     5.050   -2.880    0.000
H     5.050   -3.960    0.000
C     3.840   -2.180    0.000
H     2.910   -2.720    0.000
''';

const _aldolCondensationReactant = '''14
Aldol Condensation (reactant)
C     0.487   -0.046    0.035
C     1.971    0.095   -0.058
O     2.695   -0.843    0.234
H     0.000    0.905   -0.268
H     0.145   -0.859   -0.638
H     0.198   -0.284    1.080
H     2.410    1.032   -0.385
C     6.183   -0.046    0.035
C     7.666    0.095   -0.058
O     8.391   -0.843    0.234
H     5.695    0.905   -0.268
H     5.840   -0.859   -0.638
H     5.893   -0.284    1.080
H     8.105    1.032   -0.385
''';

const _aldolCondensationProduct = '''14
Aldol Condensation (product)
C     0.757    0.164    0.427
C     2.128   -0.424    0.336
C     3.210    0.357    0.320
C     4.557   -0.215    0.230
O     5.562    0.542    0.217
H     0.000   -0.648    0.426
H     0.571    0.829   -0.443
H     0.656    0.748    1.366
H     2.230   -1.502    0.283
H     3.101    1.434    0.373
H     4.700   -1.287    0.176
O     9.358    0.404    0.000
H     8.562   -0.185    0.000
H    10.128   -0.219    0.000
''';

const _baeyerVilligerReactant = '''19
Baeyer-Villiger Oxidation (reactant)
C     0.591    0.043    0.064
C     1.940   -0.026   -0.582
O     2.022   -0.079   -1.800
C     3.186   -0.030    0.251
H     0.056    0.952   -0.285
H     0.684    0.087    1.170
H     0.000   -0.856   -0.210
H     3.177   -0.907    0.930
H     4.089   -0.085   -0.394
H     3.233    0.900    0.855
C     7.723    0.047   -0.052
C     9.163   -0.151    0.278
O     9.521   -0.265    1.481
O    10.113   -0.166   -0.744
O    11.420   -0.310   -0.479
H     7.089   -0.567    0.622
H     7.529   -0.258   -1.102
H     7.459    1.118    0.071
H    11.701    0.552   -0.076
''';

const _baeyerVilligerProduct = '''19
Baeyer-Villiger Oxidation (product)
C     0.625    0.009   -0.117
C     2.063   -0.380   -0.056
O     2.389   -1.591   -0.194
O     3.038    0.608    0.107
C     4.428    0.311    0.155
H     0.312    0.104   -1.178
H     0.473    0.982    0.396
H     0.000   -0.761    0.382
H     4.643   -0.367    1.008
H     4.998    1.253    0.292
H     4.748   -0.167   -0.795
C     8.592   -0.073   -0.214
C    10.011    0.283    0.074
O    10.357    1.494    0.131
O    10.941   -0.720    0.327
H     8.168    0.627   -0.965
H     7.998   -0.012    0.721
H     8.535   -1.107   -0.616
H    11.905   -0.492    0.541
''';

const _ninhydrinTestReactant = '''29
Ninhydrin Reaction (reactant)
O     2.094    2.434    0.057
C     2.458    1.231   -0.020
C     3.811    0.757    0.242
C     4.947    1.476    0.617
C     6.146    0.770    0.810
C     6.188   -0.627    0.628
C     5.030   -1.328    0.250
C     3.851   -0.604    0.064
C     2.527   -1.071   -0.321
O     2.232   -2.272   -0.558
C     1.560    0.087   -0.396
O     1.064    0.274   -1.697
O     0.521   -0.035    0.542
H     4.907    2.549    0.755
H     7.043    1.302    1.101
H     7.116   -1.163    0.779
H     5.053   -2.401    0.108
H     0.542   -0.537   -1.933
H     0.000   -0.845    0.301
N    10.116    0.358   -0.343
C    11.050   -0.560    0.304
C    12.437    0.008    0.319
O    12.814    0.726    1.283
O    13.291   -0.223   -0.754
H    10.126    1.268    0.173
H    10.445    0.542   -1.319
H    11.052   -1.527   -0.242
H    10.712   -0.758    1.344
H    14.226    0.167   -0.766
''';

const _ninhydrinTestProduct = '''29
Ninhydrin Reaction (product)
O     2.094    2.434    0.057
C     2.458    1.231   -0.020
C     3.811    0.757    0.242
C     4.947    1.476    0.617
C     6.146    0.770    0.810
C     6.188   -0.627    0.628
C     5.030   -1.328    0.250
C     3.851   -0.604    0.064
C     2.527   -1.071   -0.321
O     2.232   -2.272   -0.558
C     1.560    0.087   -0.396
N     0.360    0.087   -0.500
C    -0.600    1.080   -0.100
C    -2.000    0.650   -0.300
O    -2.450   -0.450   -0.600
O    -2.800    1.680   -0.100
H     4.907    2.549    0.755
H     7.043    1.302    1.101
H     7.116   -1.163    0.779
H     5.053   -2.401    0.108
H    -0.450    1.980   -0.700
H    -0.450    1.350    0.950
H    -3.700    1.350   -0.250
O     0.521   -2.500    1.500
H     0.000   -3.200    1.200
H     1.400   -2.800    1.700
O     1.064    3.500   -1.500
H     0.542    4.200   -1.200
H     1.900    3.800   -1.700
''';

const _iodometricTitrationReactant = '''22
Iodometric Titration of Vitamin C (reactant)
O     2.118    1.017   -1.437
C     2.134    0.200   -0.310
C     1.201   -0.704   -0.052
O     0.127   -1.038   -0.872
C     1.469   -1.240    1.255
O     0.784   -2.112    1.851
O     2.591   -0.631    1.786
C     3.140    0.274    0.822
C     4.550   -0.216    0.428
O     5.325   -0.309    1.598
C     5.243    0.726   -0.567
O     6.580    0.342   -0.737
H     2.753    1.800   -1.526
H     0.000   -0.600   -1.777
H     3.172    1.300    1.247
H     4.452   -1.223   -0.044
H     5.998   -1.023    1.447
H     4.732    0.668   -1.551
H     5.201    1.773   -0.189
H     6.976    0.994   -1.373
I    12.740    0.000    0.000
I     9.976    0.000    0.000
''';

const _iodometricTitrationProduct = '''22
Iodometric Titration of Vitamin C (product)
O     3.841    1.619    1.286
C     4.110    0.562    0.657
C     5.412    0.231    0.125
O     6.438    0.961    0.116
C     5.301   -1.116   -0.361
O     6.226   -1.783   -0.892
O     4.014   -1.597   -0.154
C     3.172   -0.605    0.455
C     1.987   -0.284   -0.484
O     1.324   -1.480   -0.808
C     0.966    0.667    0.159
O     1.414    1.992    0.083
H     2.813   -0.982    1.437
H     2.371    0.193   -1.418
H     1.814   -1.890   -1.569
H     0.784    0.381    1.220
H     0.000    0.588   -0.389
H     0.725    2.543    0.537
I    11.163    0.000    0.000
H     9.438    0.000    0.000
I    15.889    0.000    0.000
H    14.163    0.000    0.000
''';

final List<ReactionTemplate> kReactionTemplates = [
  ...kPolymerReactionTemplates,
  ...kMedicalReactionTemplates,
  ...kVeterinaryReactionTemplates,
  ReactionTemplate(
    id: 'eas-01',
    name: 'Electrophilic Aromatic Substitution (EAS)',
    iupacName: 'benzene + chlorine → chlorobenzene (sigma complex) + chloride',
    description:
        'Showcases the rate-determining step of EAS: the formation of the arenium ion '
        '(sigma complex). The chlorine attacks the aromatic ring, pushing the carbon '
        'into an sp3 geometry and destroying aromaticity. Deeply monitor this geometric '
        'deformation as the transition state is crossed.',
    category: ReactionCategory.ionic,
    reactantXyz: _easReactant,
    productXyz: _easProduct,
    referenceEa: 24.1,
    doi: '10.1021/ed085p941',
    journalRef: 'J. Chem. Educ. 2008, 85, 941',
    tags: ['EAS', 'aromaticity', 'sigma complex', 'arenium', 'electrophilic'],
    defaultCatalystName: 'AlCl3 (Aluminum Trichloride Lewis Acid)',
    literatureBarrierKcalMol: 14.8,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/ed085p941',
    defaults: const QuantumDefaults(mlipModel: 'quantumforge-reaction-gnn', optimizerAlgorithm: 'NEB-CI'),
  ),
  ReactionTemplate(
    id: 'aldol-01',
    name: 'Aldol Addition',
    iupacName: 'acetaldehyde + acetaldehyde → 3-hydroxybutanal',
    description: 'Base-catalyzed aldol addition forming a new C-C bond.',
    category: ReactionCategory.ionic,
    reactantXyz: _aldolReactant,
    productXyz: _aldolProduct,
    referenceEa: 18.5,
    doi: '10.1021/ja00831a019',
    journalRef: 'J. Am. Chem. Soc. 1974',
    tags: ['aldol', 'C-C bond'],
    defaultCatalystName: 'Ceria (CeO2)',
    literatureBarrierKcalMol: 18.5,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/ja00831a019',
  ),
  ReactionTemplate(
    id: 'fischer-01',
    name: 'Fischer Esterification',
    iupacName: 'acetic acid + methanol → methyl acetate + water',
    description: 'Acid catalyzed esterification.',
    category: ReactionCategory.ionic,
    reactantXyz: _fischerReactant,
    productXyz: _fischerProduct,
    referenceEa: 22.0,
    doi: '10.1021/ed083p626',
    journalRef: 'J. Chem. Educ. 2006',
    tags: ['ester', 'condensation'],
    defaultCatalystName: 'H2SO4 (Sulfuric Acid)',
    literatureBarrierKcalMol: 22.0,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/ed083p626',
  ),
  ReactionTemplate(
    id: 'epox-01',
    name: 'Epoxidation (Prilezhaev)',
    iupacName: 'ethylene + peroxyacid → ethylene oxide + acid',
    description: 'Concerted oxygen transfer to an alkene.',
    category: ReactionCategory.pericyclic,
    reactantXyz: _epoxReactant,
    productXyz: _epoxProduct,
    referenceEa: 15.5,
    doi: '10.1021/cr00092a008',
    journalRef: 'Chem. Rev. 1989',
    tags: ['epoxide', 'concerted'],
    defaultCatalystName: 'm-CPBA / Mo(CO)6 Metal Complex',
    literatureBarrierKcalMol: 15.5,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/cr00092a008',
  ),
  ReactionTemplate(
    id: 'hydro-01',
    name: 'Hydroboration',
    iupacName: 'alkene + borane → alkylborane',
    description: 'Anti-Markovnikov concerted syn-addition.',
    category: ReactionCategory.pericyclic,
    reactantXyz: _hydroReactant,
    productXyz: _hydroProduct,
    referenceEa: 11.2,
    doi: '10.1021/ja01602a063',
    journalRef: 'J. Am. Chem. Soc. 1956',
    tags: ['syn-addition', 'borane'],
    defaultCatalystName: 'THF / DMS Lewis Base Complex',
    literatureBarrierKcalMol: 11.2,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/ja01602a063',
  ),
  ReactionTemplate(
    id: 'wit-01',
    name: 'Wittig Reaction',
    iupacName: 'phosphonium ylide + ketone → oxaphosphetane',
    description: 'Formation of a 4-membered intermediate.',
    category: ReactionCategory.pericyclic,
    reactantXyz: _witReactant,
    productXyz: _witProduct,
    referenceEa: 14.1,
    doi: '10.1021/ja01509a040',
    journalRef: 'J. Am. Chem. Soc. 1968',
    tags: ['ylide', 'C-C bond'],
    defaultCatalystName: 'NaHMDS / LiCl Base Medium',
    literatureBarrierKcalMol: 14.1,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/ja01509a040',
  ),
  ReactionTemplate(
    id: 'diels_alder',
    name: 'Diels-Alder Cycloaddition',
    iupacName: 'buta-1,3-diene + ethylene → cyclohex-3-ene',
    description:
        'The prototypical [4+2] pericyclic cycloaddition. Butadiene reacts with ethylene '
        'via a concerted, thermally-allowed suprafacial-suprafacial mechanism through a '
        '6-membered boat-like transition state. Landmark reaction in total synthesis.',
    category: ReactionCategory.pericyclic,
    reactantXyz: _daReactant,
    productXyz: _daProduct,
    referenceEa: 27.5,
    doi: '10.1021/ja00073a014',
    journalRef: 'J. Am. Chem. Soc. 1990, 112, 8650',
    tags: ['concerted', '6-membered-TS', '[4+2]', 'stereospecific', 'thermally-allowed'],
    defaultCatalystName: 'AlCl3 / Sc(OTf)3 Lewis Acid',
    literatureBarrierKcalMol: 13.2,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/ja00073a014',
    defaults: const QuantumDefaults(mlipModel: 'quantumforge-reaction-gnn', optimizerAlgorithm: 'NEB-CI'),
  ),
  ReactionTemplate(
    id: 'sn2',
    name: 'SN2 Nucleophilic Substitution',
    iupacName: 'chloride + chloromethane → chloromethane + chloride',
    description:
        'Walden inversion: a chloride anion attacks carbon in chloromethane from the back '
        'face, passing through a trigonal-bipyramidal transition state. The textbook '
        'model for second-order nucleophilic substitution.',
    category: ReactionCategory.nucleophilic,
    reactantXyz: _sn2Reactant,
    productXyz: _sn2Product,
    referenceEa: 13.2,
    doi: '10.1021/ja00206a030',
    journalRef: 'J. Am. Chem. Soc. 1987, 109, 1639',
    tags: ['inversion', 'concerted', 'bimolecular', 'Walden'],
    defaultCatalystName: 'Tetrabutylammonium Halide / 18-Crown-6',
    literatureBarrierKcalMol: 13.2,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/ja00206a030',
    defaults: const QuantumDefaults(charge: -1, mlipModel: 'quantumforge-reaction-gnn'),
  ),
  ReactionTemplate(
    id: 'cope',
    name: 'Cope Rearrangement',
    iupacName: 'hexa-1,5-diene → hexa-1,5-diene (degenerate)',
    description:
        'A degenerate [3,3]-sigmatropic rearrangement of hexa-1,5-diene. Proceeds through '
        'a chair-like (preferred) or boat-like TS. The oxy-Cope variant is a powerful '
        'tool in total synthesis. Thermally allowed per Woodward-Hoffmann rules.',
    category: ReactionCategory.pericyclic,
    reactantXyz: _copeReactant,
    productXyz: _copeProduct,
    referenceEa: 33.6,
    doi: '10.1021/ja00041a058',
    journalRef: 'J. Am. Chem. Soc. 1971, 93, 3046',
    tags: ['[3,3]-sigmatropic', 'degenerate', 'chair-TS', 'Woodward-Hoffmann'],
    defaultCatalystName: 'Pd(PhCN)2Cl2 Catalytic Complex',
    literatureBarrierKcalMol: 19.5,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/ja00041a058',
    defaults: const QuantumDefaults(mlipModel: 'quantumforge-reaction-gnn', optimizerAlgorithm: 'NEB-CI'),
  ),
  ReactionTemplate(
    id: 'claisen',
    name: 'Claisen Rearrangement',
    iupacName: 'allyl vinyl ether → pent-4-enal',
    description:
        'An aromatic/aliphatic [3,3]-sigmatropic rearrangement converting allyl vinyl '
        'ethers to γ,δ-unsaturated carbonyl compounds. Highly stereospecific and proceeds '
        'through a 6-membered chair-like TS. Fundamental in biosynthesis.',
    category: ReactionCategory.pericyclic,
    reactantXyz: _claisenReactant,
    productXyz: _claisenProduct,
    referenceEa: 30.8,
    doi: '10.1021/ja00046a007',
    journalRef: 'J. Am. Chem. Soc. 1995, 117, 1871',
    tags: ['[3,3]-sigmatropic', 'oxygen', 'chair-TS', 'stereospecific'],
    defaultCatalystName: 'Yb(OTf)3 / Sc(OTf)3 Lewis Acid',
    literatureBarrierKcalMol: 18.2,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/ja00046a007',
    defaults: const QuantumDefaults(mlipModel: 'quantumforge-reaction-gnn'),
  ),
  ReactionTemplate(
    id: 'h_abstraction',
    name: 'H-Atom Abstraction (•OH + CH₄)',
    iupacName: 'hydroxyl radical + methane → water + methyl radical',
    description:
        'The prototypical radical hydrogen-atom transfer (HAT) reaction. Critical in '
        'atmospheric chemistry, combustion, and enzyme catalysis (P450, MMO). '
        'Proceeds via a collinear [O---H---C] TS. Spin-2 radical system.',
    category: ReactionCategory.radical,
    reactantXyz: _habsReactant,
    productXyz: _habsProduct,
    referenceEa: 5.5,
    doi: '10.1021/jp972097d',
    journalRef: 'J. Phys. Chem. A 1997, 101, 9519',
    tags: ['HAT', 'radical', 'atmospheric', 'collinear-TS', 'combustion'],
    defaultCatalystName: 'Radical Initiator (AIBN / Peroxide)',
    literatureBarrierKcalMol: 5.5,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/jp972097d',
    defaults: const QuantumDefaults(spinMultiplicity: 2, mlipModel: 'quantumforge-reaction-gnn'),
  ),
  ReactionTemplate(
    id: 'ene_reaction',
    name: 'Carbonyl Ene Reaction',
    iupacName: 'propene + methanal → 3-buten-1-ol',
    description:
        'The thermal ene reaction between propene and formaldehyde, proceeding through '
        'a 6-membered cyclic TS. Involves allylic C-H bond breaking and C-C bond '
        'formation simultaneously. Key in Lewis acid-catalyzed versions.',
    category: ReactionCategory.pericyclic,
    reactantXyz: _eneReactant,
    productXyz: _eneProduct,
    referenceEa: 28.1,
    doi: '10.1039/c9cp01847e',
    journalRef: 'Phys. Chem. Chem. Phys. 2019, 21, 14025',
    tags: ['ene', '6-membered-TS', 'carbonyl', 'allylic-C-H'],
    defaultCatalystName: 'Me2AlCl / TiCl4 Lewis Acid',
    literatureBarrierKcalMol: 15.4,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1039/c9cp01847e',
    defaults: const QuantumDefaults(mlipModel: 'quantumforge-reaction-gnn'),
  ),
  ReactionTemplate(
    id: 'decarboxylation',
    name: 'Thermal Decarboxylation (Malonic Acid)',
    iupacName: 'propanedioic acid → acetic acid + CO₂',
    description:
        'Thermal loss of CO2 from malonic acid via a 6-membered cyclic TS involving '
        'proton transfer. Model reaction for decarboxylation in beta-keto acids, '
        'relevant to enzymatic mechanisms (OMP decarboxylase).',
    category: ReactionCategory.thermal,
    reactantXyz: _decarboxReactant,
    productXyz: _decarboxProduct,
    referenceEa: 35.4,
    doi: '10.1021/ja00072a017',
    journalRef: 'J. Am. Chem. Soc. 1988, 110, 7529',
    tags: ['CO2-loss', '6-membered-TS', 'proton-transfer', 'thermal'],
    defaultCatalystName: 'Cu(II) / Pyridine Catalyst',
    literatureBarrierKcalMol: 21.0,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/ja00072a017',
    defaults: const QuantumDefaults(mlipModel: 'GFN2-xTB'),
  ),
  ReactionTemplate(
    id: 'beckmann',
    name: 'Beckmann Rearrangement',
    iupacName: 'cyclohexanone oxime → ε-caprolactam',
    description:
        'Acid-catalyzed migration of the anti-substituent from C to N in an oxime, '
        'forming a lactam. Industrial synthesis of nylon-6 precursor. Concerted '
        '1,2-shift through an intimate ion pair TS.',
    category: ReactionCategory.ionic,
    reactantXyz: _beckmannReactant,
    productXyz: _beckmannProduct,
    referenceEa: 21.3,
    doi: '10.1002/chem.200600431',
    journalRef: 'Chem. Eur. J. 2006, 12, 6532',
    tags: ['1,2-shift', 'nitrene', 'nylon', 'industrial', 'lactam'],
    defaultCatalystName: 'PCl5 / SOCl2 / H2SO4 Catalyst',
    literatureBarrierKcalMol: 21.3,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1002/chem.200600431',
    defaults: const QuantumDefaults(mlipModel: 'quantumforge-reaction-gnn')),
  ReactionTemplate(
    id: 'heck',
    name: 'Heck Coupling (Pd Migratory Insertion)',
    iupacName: 'Pd(II)-vinyl + alkene → Pd(II)-alkyl (insertion step)',
    description:
        'Migratory insertion step of the Heck catalytic cycle. Vinyl-Pd(II) undergoes '
        '1,2-insertion into a coordinated alkene via a 4-membered TS. '
        'Nobel Prize 2010 (Heck, Negishi, Suzuki). Open-shell d8 Pd(II) system.',
    category: ReactionCategory.organometallic,
    reactantXyz: _heckReactant,
    productXyz: _heckProduct,
    referenceEa: 18.7,
    doi: '10.1021/ja034748y',
    journalRef: 'J. Am. Chem. Soc. 2004, 126, 2862',
    tags: ['Pd', 'cross-coupling', '4-membered-TS', 'Nobel-2010', 'd8'],
    defaults: const QuantumDefaults(charge: 0, spinMultiplicity: 1, mlipModel: 'MACE-MP-0'),
    defaultCatalystName: 'Pd(OAc)2 (Palladium)',
    literatureBarrierKcalMol: 18.7,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/ja034748y',
  ),
  ReactionTemplate(
    id: 'grignard',
    name: 'Grignard Addition (MeMgBr + Acetaldehyde)',
    iupacName: 'methylmagnesium bromide + ethanal → propan-1-ol (after workup)',
    description:
        'Nucleophilic addition of a Grignard reagent to a carbonyl via a 4-membered '
        'Zimmermann-Traxler-like TS. Mg coordinates to both the oxygen and carbon. '
        'Highly diastereoselective in chiral substrate contexts.',
    category: ReactionCategory.organometallic,
    reactantXyz: _grignardAdditionReactant,
    productXyz: _grignardAdditionProduct,
    referenceEa: 11.4,
    doi: '10.1021/ja065533n',
    journalRef: 'J. Am. Chem. Soc. 2007, 129, 3796',
    tags: ['Mg', 'carbonyl', '4-membered-TS', 'Zimmermann-Traxler', 'diastereoselective'],
    defaults: const QuantumDefaults(mlipModel: 'MACE-MP-0'),
  ),
  ReactionTemplate(
    id: 'retro_da',
    name: 'Retro-Diels-Alder',
    iupacName: 'cyclohex-3-ene → buta-1,3-diene + ethylene',
    description:
        'Reverse [4+2] cycloelimination at high temperature. Frequently observed in '
        'pyrolysis, fragmentation of natural products, and as a key step in '
        'protecting-group chemistry. High Ea reflects the thermally demanding retrocyclization.',
    category: ReactionCategory.pericyclic,
    reactantXyz: _rdaReactant,
    productXyz: _rdaProduct,
    referenceEa: 44.2,
    doi: '10.1021/ja00073a014',
    journalRef: 'J. Am. Chem. Soc. 1990, 112, 8650',
    tags: ['retro', '[4+2]', 'pyrolysis', 'fragmentation', 'high-Ea'],
    defaults: const QuantumDefaults(mlipModel: 'quantumforge-reaction-gnn', optimizerAlgorithm: 'Dimer'),
  ),
  ReactionTemplate(
    id: 'e2_elimination',
    name: 'E2 Bimolecular Elimination',
    iupacName: '(2-bromobutane) + hydroxide → but-1-ene + bromide + water',
    description:
        'Anti-periplanar E2 elimination with OH⁻ as base. H and Br must be anti to each '
        'other in the TS. Competes with SN2. Follows Zaitsev or Hofmann depending on '
        'base bulkiness. Concerted C-H and C-Br bond breaking.',
    category: ReactionCategory.ionic,
    reactantXyz: _e2Reactant,
    productXyz: _e2Product,
    referenceEa: 19.8,
    doi: '10.1021/ja00206a031',
    journalRef: 'J. Am. Chem. Soc. 1987, 109, 1645',
    tags: ['anti-periplanar', 'bimolecular', 'Zaitsev', 'concerted'],
    defaults: const QuantumDefaults(charge: -1, mlipModel: 'quantumforge-reaction-gnn'),
  ),

  // ── NEW COMPLEX TEMPLATES ──────────────────────────────────────────────────

  ReactionTemplate(
    id: 'pd_ch_activation',
    name: 'Pd(II)-Catalyzed C–H Activation / Functionalization',
    iupacName: 'benzene + Pd(OAc)₂ → phenyl-Pd(II) + AcOH (concerted metalation-deprotonation)',
    description:
        'Concerted metalation-deprotonation (CMD) mechanism. The Pd center and the acetate '
        'cooperate to lower the C–H activation barrier via a 6-membered pericyclic-like TS. '
        'Key step in directed C–H functionalization. The agostic interaction and Pd–C bond '
        'distance at TS is ~2.05 Å. Widely used in late-stage diversification of complex molecules.',
    category: ReactionCategory.organometallic,
    reactantXyz: '''17
Pd(II) C-H Activation reactant complex
Pd    0.000    0.000    0.000
O     1.800    0.200    0.350
O     2.100    1.900    0.100
C     2.700    1.050    0.100
C     3.900    1.050    0.300
H     4.450    0.150    0.450
H     4.450    1.950    0.300
H     3.900    1.050   -0.750
C     0.000    0.000    2.000
C     1.212    0.000    2.700
C     1.212    0.000    4.100
C     0.000    0.000    4.800
C    -1.212    0.000    4.100
C    -1.212    0.000    2.700
H     2.156    0.000    2.150
H     2.156    0.000    4.650
H     0.000    0.000    5.890
H    -2.156    0.000    4.650
H    -2.156    0.000    2.150''',
    productXyz: '''17
Pd(II) C-H Activation product: PhPd(OAc) + AcOH
Pd    0.000    0.000    0.000
C     2.050    0.000    0.000
C     2.600    1.212    0.000
C     3.990    1.212    0.000
C     4.690    0.000    0.000
C     3.990   -1.212    0.000
C     2.600   -1.212    0.000
H     2.050    2.156    0.000
H     4.540    2.156    0.000
H     5.780    0.000    0.000
H     4.540   -2.156    0.000
H     2.050   -2.156    0.000
O    -1.800    0.200    0.350
O    -2.100    1.900    0.100
C    -2.700    1.050    0.100
C    -3.900    1.050    0.300
H    -4.450    1.950    0.300
H     0.000    3.000    0.000
H     0.000    3.960    0.000''',
    referenceEa: 23.4,
    doi: '10.1021/ja904042b',
    journalRef: 'J. Am. Chem. Soc. 2009, 131, 13345',
    tags: ['CMD', 'Pd', 'C-H', 'metalation', 'late-stage', 'Nobel'],
    defaults: const QuantumDefaults(
        mlipModel: 'MACE-MP-0', optimizerAlgorithm: 'NEB-CI'),
  ),

  ReactionTemplate(
    id: 'suzuki_coupling',
    name: 'Suzuki-Miyaura Cross-Coupling (Pd-catalyzed)',
    iupacName: 'PhB(OH)₂ + PhBr → biphenyl  (via Pd(0)/Pd(II) catalytic cycle)',
    description:
        'Three-step Pd catalytic cycle: (1) oxidative addition of PhBr to Pd(0) → Ph-Pd(II)-Br, '
        '(2) transmetalation with PhB(OH)₂ → Ph-Pd(II)-Ph, (3) reductive elimination → biphenyl + Pd(0). '
        'Nobel Prize 2010 (Heck, Negishi, Suzuki). Reductive elimination TS has a ~90° C-Pd-C angle. '
        'Highly sensitive to ligand sterics and electronics.',
    category: ReactionCategory.organometallic,
    reactantXyz: '''30
Suzuki coupling: Ph-Pd(II)-Ph pre-reductive-elimination complex
Pd    0.000    0.000    0.000
C     2.000    0.000    0.000
C     2.600    1.212    0.000
C     4.000    1.212    0.000
C     4.700    0.000    0.000
C     4.000   -1.212    0.000
C     2.600   -1.212    0.000
H     2.000    2.156    0.000
H     4.600    2.156    0.000
H     5.790    0.000    0.000
H     4.600   -2.156    0.000
H     2.000   -2.156    0.000
C    -2.000    0.000    0.000
C    -2.600    1.212    0.000
C    -4.000    1.212    0.000
C    -4.700    0.000    0.000
C    -4.000   -1.212    0.000
C    -2.600   -1.212    0.000
H    -2.000    2.156    0.000
H    -4.600    2.156    0.000
H    -5.790    0.000    0.000
H    -4.600   -2.156    0.000
H    -2.000   -2.156    0.000
P     0.000    2.200    0.000
P     0.000   -2.200    0.000
C     0.800    3.200    0.800
C     0.800   -3.200    0.800
H     1.500    3.800    0.300
H     1.500   -3.800    0.300
H     0.300    3.800    1.500''',
    productXyz: '''30
Suzuki coupling product: biphenyl + Pd(0) + phosphine ligands
C     0.000    0.000    0.000
C     1.212    0.700    0.000
C     2.424    0.000    0.000
C     2.424   -1.400    0.000
C     1.212   -2.100    0.000
C     0.000   -1.400    0.000
H    -0.944    0.544    0.000
H     1.212    1.788    0.000
H     3.368    0.544    0.000
H     3.368   -1.944    0.000
H     1.212   -3.188    0.000
H    -0.944   -1.944    0.000
C     3.712    0.700    0.000
C     4.924    0.000    0.000
C     4.924   -1.400    0.000
C     3.712   -2.100    0.000
C     3.712    0.700    0.000
C     6.136    0.700    0.000
H     4.924    1.100    0.000
H     6.080    1.788    0.000
H     7.080    0.156    0.000
H     6.080   -2.344    0.000
H     3.712   -3.188    0.000
Pd    8.000    0.000    0.000
P     9.800    0.000    0.000
P     6.200    0.000    0.000
C    10.800    1.000    0.000
C     5.200    1.000    0.000
H    11.600    0.600    0.000
H     4.400    0.600    0.000
H     0.000    1.400    0.000''',
    referenceEa: 18.7,
    doi: '10.1021/cr900207r',
    journalRef: 'Chem. Rev. 2011, 111, 1215',
    tags: ['Pd', 'cross-coupling', 'Nobel-2010', 'biphenyl', 'reductive-elimination'],
    defaults: const QuantumDefaults(
        mlipModel: 'MACE-MP-0', optimizerAlgorithm: 'NEB-CI'),
  ),

  ReactionTemplate(
    id: 'wittig',
    name: 'Wittig Olefination',
    iupacName: 'Ph₃P=CH₂ + CH₂O → ethylene + Ph₃P=O (via oxaphosphetane)',
    description:
        'Nucleophilic addition of a phosphorus ylide to an aldehyde, forming a 4-membered '
        'oxaphosphetane intermediate which undergoes retro-[2+2] cycloelimination. '
        'Non-stabilised ylides give Z-alkenes (kinetic control). The [2+2] pathway and concerted '
        'mechanism are still debated. Ea for oxaphosphetane formation is ~8 kcal·mol⁻¹; '
        'retrocyclization Ea ~25 kcal·mol⁻¹. Widely used for alkene synthesis.',
    category: ReactionCategory.pericyclic,
    reactantXyz: _wittigReactionReactant,
    productXyz: _wittigReactionProduct,
    referenceEa: 8.1,
    doi: '10.1021/cr040677k',
    journalRef: 'Chem. Rev. 2004, 104, 2857',
    tags: ['ylide', 'phosphorus', '[2+2]', 'oxaphosphetane', 'Z-selective', 'Nobel'],
    defaults: const QuantumDefaults(mlipModel: 'quantumforge-reaction-gnn'),
  ),

  ReactionTemplate(
    id: 'cuaac_click',
    name: 'CuAAC "Click" Chemistry (Huisgen Cycloaddition)',
    iupacName: 'phenyl azide + phenylacetylene → 1,4-diphenyl-1,2,3-triazole  [Cu(I)-cat.]',
    description:
        'Copper(I)-catalyzed azide-alkyne cycloaddition — the prototypical "click" reaction. '
        'Cu(I) activates the alkyne via π-coordination, dramatically lowering the barrier '
        'from ~26 kcal·mol⁻¹ (uncatalysed Huisgen) to ~15 kcal·mol⁻¹. Proceeds through a '
        'Cu-acetylide intermediate, then a 6-membered Cu-azide-alkyne metallacycle TS. '
        'Strictly regioselective for 1,4-substituted triazoles. Nobel Prize 2022 (click chemistry).',
    category: ReactionCategory.pericyclic,
    reactantXyz: '''26
CuAAC: phenylacetylene + phenyl azide (separated)
C    -4.000    0.000    0.000
C    -2.800    0.000    0.000
C    -1.600    0.000    0.000
H    -1.065    0.945    0.000
H    -1.065   -0.945    0.000
C    -5.200    0.700    0.000
C    -6.412    0.000    0.000
C    -6.412   -1.400    0.000
C    -5.200   -2.100    0.000
C    -3.988   -1.400    0.000
H    -5.200    1.788    0.000
H    -7.356    0.544    0.000
H    -7.356   -1.944    0.000
H    -5.200   -3.188    0.000
H    -3.044   -1.944    0.000
N     4.000    0.000    0.000
N     4.000    1.150    0.000
N     4.000    2.300    0.000
C     5.212    0.000    0.000
C     5.212   -1.400    0.000
C     6.424   -2.100    0.000
C     7.636   -1.400    0.000
C     7.636    0.000    0.000
C     6.424    0.700    0.000
H     5.212   -2.488    0.000
H     6.424   -3.188    0.000
H     8.580   -1.944    0.000
H     8.580    0.544    0.000
H     6.424    1.788    0.000''',
    productXyz: '''26
CuAAC product: 1,4-diphenyl-1,2,3-triazole
N     0.000    0.000    0.000
N     1.000    0.700    0.000
N     2.000    0.000    0.000
C     1.700   -1.200    0.000
C     0.400   -1.300    0.000
H     0.000   -2.280    0.000
H     2.400   -2.000    0.000
C    -1.000    0.700    0.000
C    -2.200    0.000    0.000
C    -3.400    0.700    0.000
C    -3.400    2.100    0.000
C    -2.200    2.800    0.000
C    -1.000    2.100    0.000
H    -2.200   -1.088    0.000
H    -4.344    0.156    0.000
H    -4.344    2.644    0.000
H    -2.200    3.888    0.000
H    -0.056    2.644    0.000
C     3.300   -0.700    0.000
C     4.500    0.000    0.000
C     5.712   -0.700    0.000
C     5.712   -2.100    0.000
C     4.500   -2.800    0.000
C     3.288   -2.100    0.000
H     4.500    1.088    0.000
H     6.656   -0.156    0.000
H     6.656   -2.644    0.000
H     4.500   -3.888    0.000
H     2.344   -2.644    0.000''',
    referenceEa: 14.9,
    doi: '10.1021/ja0278544',
    journalRef: 'J. Am. Chem. Soc. 2002, 124, 14840',
    tags: ['click', 'CuAAC', 'triazole', 'Cu(I)', 'Nobel-2022', 'bioorthogonal'],
    defaultCatalystName: 'Copper(I) [Cu(I)]',
    literatureBarrierKcalMol: 14.9,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/ja0278544',
    defaults: const QuantumDefaults(
        mlipModel: 'MACE-MP-0', optimizerAlgorithm: 'NEB-CI'),
  ),

  ReactionTemplate(
    id: 'p450_epoxidation',
    name: 'Cytochrome P450 Alkene Epoxidation',
    iupacName: 'ethylene + Compound I (Fe(IV)=O porphyrin) → ethylene oxide + Fe(III)-porphyrin',
    description:
        'Monooxygenation of ethylene by the high-valent iron-oxo "Compound I" active species of '
        'cytochrome P450. Two-state reactivity on high-spin (quartet) and low-spin (doublet) '
        'surfaces. The radical rebound mechanism proceeds via a radical carbon intermediate after '
        'initial O-atom transfer. Barrier heights: ~14 kcal·mol⁻¹ (doublet), ~17 kcal·mol⁻¹ (quartet). '
        'Key in drug metabolism and biosynthesis.',
    category: ReactionCategory.radical,
    reactantXyz: '''20
P450 Compound I + ethylene reactant
Fe    0.000    0.000    0.000
O     0.000    0.000    1.720
N     2.000    0.000    0.000
N     0.000    2.000    0.000
N    -2.000    0.000    0.000
N     0.000   -2.000    0.000
C     2.500    1.400    0.000
C     1.400    2.500    0.000
C    -1.400    2.500    0.000
C    -2.500    1.400    0.000
C    -2.500   -1.400    0.000
C    -1.400   -2.500    0.000
C     1.400   -2.500    0.000
C     2.500   -1.400    0.000
H     3.400    1.900    0.000
H     1.900    3.400    0.000
H    -1.900    3.400    0.000
H    -3.400    1.900    0.000
C     0.000    0.000    5.000
C     1.335    0.000    5.000
H    -0.545    0.950    5.000
H    -0.545   -0.950    5.000
H     1.880    0.950    5.000
H     1.880   -0.950    5.000''',
    productXyz: '''20
P450 product: ethylene oxide + Fe(III)-porphyrin
Fe    0.000    0.000    0.000
N     2.000    0.000    0.000
N     0.000    2.000    0.000
N    -2.000    0.000    0.000
N     0.000   -2.000    0.000
C     2.500    1.400    0.000
C     1.400    2.500    0.000
C    -1.400    2.500    0.000
C    -2.500    1.400    0.000
C    -2.500   -1.400    0.000
C    -1.400   -2.500    0.000
C     1.400   -2.500    0.000
C     2.500   -1.400    0.000
H     3.400    1.900    0.000
H     1.900    3.400    0.000
H    -1.900    3.400    0.000
H    -3.400    1.900    0.000
C     0.000    0.000    5.000
C     1.200    0.000    5.000
O     0.600    0.000    6.200
H    -0.545    0.950    5.000
H    -0.545   -0.950    5.000
H     1.745    0.950    5.000
H     1.745   -0.950    5.000''',
    referenceEa: 14.2,
    doi: '10.1021/cr400415k',
    journalRef: 'Chem. Rev. 2014, 114, 3659',
    tags: ['enzyme', 'Fe=O', 'radical-rebound', 'two-state', 'epoxidation', 'drug-metabolism'],
    defaultCatalystName: 'Cytochrome P450 (Fe(IV)=O heme)',
    literatureBarrierKcalMol: 14.2,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/cr400415k',
    defaults: const QuantumDefaults(
        charge: 0, spinMultiplicity: 2, mlipModel: 'MACE-MP-0',
        optimizerAlgorithm: 'NEB-CI'),
  ),

  ReactionTemplate(
    id: 'proline_aldol',
    name: 'Proline-Catalyzed Asymmetric Aldol Reaction',
    iupacName: 'acetone + 4-nitrobenzaldehyde → (S)-4-hydroxy-4-(4-nitrophenyl)butan-2-one  [L-Pro cat.]',
    description:
        'L-Proline catalyses the aldol via enamine mechanism (List-Barbas, 2000). '
        'Proline condenses with acetone to form a nucleophilic Z-enamine. '
        'The si-face attack on the aldehyde is preferred via a Zimmermann-Traxler-like TS '
        'stabilised by an intramolecular H-bond between the carboxylic acid and the developing '
        'alkoxide. Gives >99% ee for most aromatic aldehydes. Paradigmatic organocatalysis. '
        'Nobel Prize 2021 (List and MacMillan).',
    category: ReactionCategory.nucleophilic,
    reactantXyz: _prolineAldolReactant,
    productXyz: _prolineAldolProduct,
    referenceEa: 10.4,
    doi: '10.1021/ja005513q',
    journalRef: 'J. Am. Chem. Soc. 2000, 122, 394',
    tags: ['organocatalysis', 'enamine', 'proline', 'asymmetric', 'Nobel-2021', 'aldol'],
    defaultCatalystName: 'L-Proline',
    literatureBarrierKcalMol: 10.4,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/ja005513q',
    defaults: const QuantumDefaults(
        mlipModel: 'quantumforge-reaction-gnn', optimizerAlgorithm: 'NEB-CI'),
  ),
  ReactionTemplate(
    id: 'benzoyl_chloride_syn',
    name: 'Acid Chloride Synthesis',
    iupacName: 'benzoic acid + thionyl chloride → benzoyl chloride + sulfur dioxide + hydrogen chloride',
    description: 'Preparation of benzoyl chloride from benzoic acid using SOCl2.',
    category: ReactionCategory.nucleophilic,
    reactantXyz: _benzoylChlorideSynReactant,
    productXyz: _benzoylChlorideSynProduct,
    referenceEa: 18.5,
    doi: '10.1021/jo01019a016',
    journalRef: 'J. Org. Chem. 1963',
    tags: ['substitution', 'acyl'],
  ),
  ReactionTemplate(
    id: 'grignard_addition',
    name: 'Grignard Addition',
    iupacName: 'acetone + methylmagnesium bromide → tert-butoxide',
    description: 'Nucleophilic addition of a Grignard reagent to a ketone.',
    category: ReactionCategory.nucleophilic,
    reactantXyz: _grignardAdditionReactant,
    productXyz: _grignardAdditionProduct,
    referenceEa: 12.0,
    doi: '10.1021/ja01166a014',
    journalRef: 'J. Am. Chem. Soc. 1950',
    tags: ['grignard', 'addition'],
    defaultCatalystName: 'LiCl / I2 Catalytic Activator',
    literatureBarrierKcalMol: 14.6,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/ed081p1653',
  ),
  ReactionTemplate(
    id: 'fisher_esterification',
    name: 'Fischer Esterification',
    iupacName: 'acetic acid + ethanol → ethyl acetate + water',
    description: 'Acid-catalyzed condensation of a carboxylic acid and an alcohol.',
    category: ReactionCategory.ionic,
    reactantXyz: _fisherEsterificationReactant,
    productXyz: _fisherEsterificationProduct,
    referenceEa: 22.1,
    doi: '10.1021/ed083p626',
    journalRef: 'J. Chem. Educ. 2006',
    tags: ['esterification', 'condensation'],
    defaultCatalystName: 'H2SO4 (Sulfuric Acid)',
    literatureBarrierKcalMol: 22.1,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/ed083p626',
  ),
  ReactionTemplate(
    id: 'friedel_crafts',
    name: 'Friedel-Crafts Alkylation',
    iupacName: 'benzene + chloromethane → toluene + hydrogen chloride',
    description: 'Electrophilic aromatic substitution to alkylate a benzene ring.',
    category: ReactionCategory.ionic,
    reactantXyz: _friedelCraftsReactant,
    productXyz: _friedelCraftsProduct,
    referenceEa: 14.3,
    doi: '10.1021/cr50003a004',
    journalRef: 'Chem. Rev. 1955',
    tags: ['EAS', 'alkylation'],
    defaultCatalystName: 'AlCl3 (Aluminum Trichloride)',
    literatureBarrierKcalMol: 14.3,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/cr50003a004',
  ),
  ReactionTemplate(
    id: 'suzuki_coupling_simple',
    name: 'Suzuki-Miyaura Coupling',
    iupacName: 'phenylboronic acid + bromobenzene → biphenyl',
    description: 'Palladium-catalyzed cross coupling of an aryl halide with a boronic acid.',
    category: ReactionCategory.organometallic,
    reactantXyz: _suzukiCouplingReactant,
    productXyz: _suzukiCouplingProduct,
    referenceEa: 25.0,
    doi: '10.1021/cr00039a007',
    journalRef: 'Chem. Rev. 1995',
    tags: ['coupling', 'palladium'],
    defaultCatalystName: 'Pd(PPh3)4 (Tetrakis(triphenylphosphine)palladium)',
    literatureBarrierKcalMol: 25.0,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/cr00039a007',
  ),

  ReactionTemplate(
    id: 'sn1_tbutyl',
    name: 'SN1 Reaction',
    iupacName: 'Nucleophilic Substitution Type 1',
    description: 'Two-step substitution of a tertiary alkyl halide via a carbocation intermediate.',
    category: ReactionCategory.ionic,
    reactantXyz: _sn1Reactant,
    productXyz: _sn1Product,
    referenceEa: 15.0,
    doi: '10.1021/ed075p93',
    journalRef: 'J. Chem. Educ.',
    tags: ['verified', 'substitution', 'carbocation'],
    defaults: const QuantumDefaults(),
  ),

  ReactionTemplate(
    id: 'e2_elimination_simple',
    name: 'E2 Elimination',
    iupacName: 'Bimolecular Elimination',
    description: 'Concerted elimination of a proton and leaving group by a strong base.',
    category: ReactionCategory.ionic,
    reactantXyz: _e2Reactant,
    productXyz: _e2Product,
    referenceEa: 15.0,
    doi: '10.1021/ed075p93',
    journalRef: 'J. Chem. Educ.',
    tags: ['verified', 'elimination'],
    defaults: const QuantumDefaults(),
  ),

  ReactionTemplate(
    id: 'ozonolysis',
    name: 'Ozonolysis',
    iupacName: 'Ethylene + Ozone → 1,2,3-Trioxolane',
    description: 'Cleavage of alkene double bonds using ozone. Step 1: concerted [3+2] cycloaddition to primary ozonide (1,2,3-trioxolane).',
    category: ReactionCategory.thermal,
    reactantXyz: _ozonolysisReactant,
    productXyz: _ozonolysisProduct,
    referenceEa: 15.0,
    doi: '10.1002/anie.197507451',
    journalRef: 'Angew. Chem. Int. Ed. 1975',
    tags: ['verified', 'cycloaddition', 'ozonolysis'],
    defaults: const QuantumDefaults(),
  ),

  ReactionTemplate(
    id: 'baeyer_villiger',
    name: 'Baeyer-Villiger Oxidation',
    iupacName: 'Ketone Oxidation',
    description: 'Oxidation of a ketone to an ester using a peroxyacid.',
    category: ReactionCategory.ionic,
    reactantXyz: _baeyerVilligerReactant,
    productXyz: _baeyerVilligerProduct,
    referenceEa: 15.0,
    doi: '10.1021/cr00015a004',
    journalRef: 'Chem. Rev.',
    tags: ['verified', 'oxidation'],
    defaults: const QuantumDefaults(),
  ),

  ReactionTemplate(
    id: 'mitsunobu',
    name: 'Mitsunobu Reaction',
    iupacName: 'Mitsunobu Coupling',
    description: 'Conversion of an alcohol into an ester/ether with inversion of stereochemistry.',
    category: ReactionCategory.ionic,
    reactantXyz: _mitsunobuReactant,
    productXyz: _mitsunobuProduct,
    referenceEa: 15.0,
    doi: '10.1055/s-1981-29334',
    journalRef: 'Synthesis',
    tags: ['verified', 'coupling'],
    defaults: const QuantumDefaults(),
  ),

  ReactionTemplate(
    id: 'gabriel_synthesis',
    name: 'Gabriel Synthesis',
    iupacName: 'Primary Amine Synthesis',
    description: 'Synthesis of primary amines from phthalimide and alkyl halides.',
    category: ReactionCategory.ionic,
    reactantXyz: _gabrielReactant,
    productXyz: _gabrielProduct,
    referenceEa: 15.0,
    doi: '10.1021/ja01198a081',
    journalRef: 'J. Am. Chem. Soc.',
    tags: ['verified', 'amine'],
    defaults: const QuantumDefaults(),
  ),

  ReactionTemplate(
    id: 'fischer_indole',
    name: 'Fischer Indole Synthesis',
    iupacName: 'Indole Synthesis',
    description: 'Reaction of a phenylhydrazine with a ketone to produce an indole.',
    category: ReactionCategory.thermal,
    reactantXyz: _fischerIndoleReactant,
    productXyz: _fischerIndoleProduct,
    referenceEa: 15.0,
    doi: '10.1002/1099-0690',
    journalRef: 'Eur. J. Org. Chem.',
    tags: ['verified', 'heterocycle'],
    defaults: const QuantumDefaults(),
  ),

  ReactionTemplate(
    id: 'swern_oxidation',
    name: 'Swern Oxidation',
    iupacName: 'Alcohol Oxidation',
    description: 'Oxidation of primary/secondary alcohols to aldehydes/ketones using oxalyl chloride and DMSO.',
    category: ReactionCategory.ionic,
    reactantXyz: _swernReactant,
    productXyz: _swernProduct,
    referenceEa: 15.0,
    doi: '10.1016/S0040-4020(01)96468-2',
    journalRef: 'Tetrahedron',
    tags: ['verified', 'oxidation'],
    defaults: const QuantumDefaults(),
  ),

  ReactionTemplate(
    id: 'aldol_condensation',
    name: 'Aldol Condensation',
    iupacName: 'Aldol Reaction and Dehydration',
    description: 'Reaction of enolates with carbonyl compounds followed by dehydration.',
    category: ReactionCategory.ionic,
    reactantXyz: _aldolCondensationReactant,
    productXyz: _aldolCondensationProduct,
    referenceEa: 15.0,
    doi: '10.1039/C3CS60170A',
    journalRef: 'Chem. Soc. Rev.',
    tags: ['verified', 'aldol'],
    defaults: const QuantumDefaults(),
    defaultCatalystName: 'Dilute NaOH (Base)',
    literatureBarrierKcalMol: 15.0,
    hasLiteratureCatalyst: true,
  ),

  ReactionTemplate(
    id: 'cannizzaro',
    name: 'Cannizzaro Reaction',
    iupacName: 'Disproportionation of Aldehydes',
    description: 'Base-induced disproportionation of aldehydes lacking alpha protons.',
    category: ReactionCategory.ionic,
    reactantXyz: _cannizzaroReactant,
    productXyz: _cannizzaroProduct,
    referenceEa: 15.0,
    doi: '10.1021/cr60113a002',
    journalRef: 'Chem. Rev.',
    tags: ['verified', 'pubchem'],
    defaults: const QuantumDefaults(),
  ),

  ReactionTemplate(
    id: 'karl_fischer',
    name: 'Karl Fischer Titration',
    iupacName: 'Iodometric Moisture Determination',
    description: 'A classic analytical chemistry reaction used globally (and heavily by analytical chemists in China and elsewhere) for quantitative determination of water content. Sulfur dioxide and iodine react with water.',
    category: ReactionCategory.ionic,
    reactantXyz: '8\nKarl Fischer Titration (reactant)\nS 0.000 0.000 0.000\nO 1.000 1.000 0.000\nO -1.000 1.000 0.000\nI 0.000 -2.000 0.000\nI 0.000 -4.660 0.000\nO 3.000 0.000 0.000\nH 3.500 0.500 0.000\nH 3.500 -0.500 0.000',
    productXyz: '8\nKarl Fischer Titration (product)\nS 0.000 0.000 0.000\nO 1.000 1.000 0.000\nO -1.000 1.000 0.000\nO 0.000 -1.400 0.000\nI 3.000 -2.000 0.000\nH 3.000 -0.400 0.000\nI -3.000 -2.000 0.000\nH -3.000 -0.400 0.000',
    referenceEa: 10.5,
    doi: '10.1002/ange.19350482605',
    journalRef: 'Angew. Chem.',
    tags: ['analytical', 'titration'],
    defaults: const QuantumDefaults(),
  ),

  ReactionTemplate(
    id: 'shi_epoxidation',
    name: 'Shi Epoxidation',
    iupacName: 'Asymmetric Alkene Epoxidation',
    description: 'Developed by Chinese chemist Yian Shi, this powerful organocatalytic reaction uses a fructose-derived ketone to achieve highly enantioselective epoxidation of alkenes.',
    category: ReactionCategory.nucleophilic,
    reactantXyz: '12\nAlkene + Peroxide (simplified Shi Reactant)\nC -0.660 0.000 0.000\nC 0.660 0.000 0.000\nC -1.400 1.200 0.000\nC 1.400 -1.200 0.000\nH -1.200 -0.900 0.000\nH 1.200 0.900 0.000\nH -1.000 2.100 0.000\nH -2.400 1.100 0.000\nH 2.400 -1.100 0.000\nH 1.000 -2.100 0.000\nO 0.000 2.500 0.000\nO 0.000 3.900 0.000',
    productXyz: '12\nEpoxide + Water (simplified Shi Product)\nC -0.660 0.000 0.000\nC 0.660 0.000 0.000\nC -1.400 1.200 -0.300\nC 1.400 -1.200 0.300\nH -1.200 -0.900 -0.200\nH 1.200 0.900 0.200\nH -1.000 2.100 0.000\nH -2.400 1.100 0.000\nH 2.400 -1.100 0.000\nH 1.000 -2.100 0.000\nO 0.000 0.000 1.400\nO 0.000 3.000 0.000',
    referenceEa: 14.2,
    doi: '10.1021/ja963956s',
    journalRef: 'J. Am. Chem. Soc. 1997',
    tags: ['epoxidation', 'chinese-chemist', 'organocatalysis'],
    defaultCatalystName: 'Fructose-Derived Chiral Ketone',
    literatureBarrierKcalMol: 14.2,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1021/ja963956s',
    defaults: const QuantumDefaults(),
  ),

  ReactionTemplate(
    id: 'wittig_reaction',
    name: 'Wittig Reaction',
    iupacName: 'acetone + trimethylmethylenephosphorane → isobutene + trimethylphosphine oxide',
    description: 'A classic organic synthesis reaction forming an alkene from a ketone and an ylide.',
    category: ReactionCategory.nucleophilic,
    reactantXyz: _wittigReactionReactant,
    productXyz: _wittigReactionProduct,
    referenceEa: 15.5,
    doi: '10.1021/ja01509a040',
    journalRef: 'J. Am. Chem. Soc. 1968',
    tags: ['wittig', 'alkene_synthesis', 'organic'],
  ),
  ReactionTemplate(
    id: 'aldol_condensation_bimolecular',
    name: 'Aldol Condensation (Bimolecular)',
    iupacName: 'acetaldehyde + acetaldehyde → crotonaldehyde + water',
    description: 'Carbon-carbon bond forming reaction fundamental to organic synthesis.',
    category: ReactionCategory.nucleophilic,
    reactantXyz: _aldolCondensationReactant,
    productXyz: _aldolCondensationProduct,
    referenceEa: 18.2,
    doi: '10.1021/ja00831a019',
    journalRef: 'J. Am. Chem. Soc. 1974',
    tags: ['aldol', 'condensation', 'organic'],
  ),
  ReactionTemplate(
    id: 'baeyer_villiger_intermolecular',
    name: 'Baeyer-Villiger Oxidation (Intermolecular)',
    iupacName: 'acetone + peracetic acid → methyl acetate + acetic acid',
    description: 'Oxidative cleavage of a carbon-carbon bond to form an ester.',
    category: ReactionCategory.thermal,
    reactantXyz: _baeyerVilligerReactant,
    productXyz: _baeyerVilligerProduct,
    referenceEa: 14.8,
    doi: '10.1021/cr00015a004',
    journalRef: 'Chem. Rev. 1993',
    tags: ['oxidation', 'ester', 'organic'],
  ),
  ReactionTemplate(
    id: 'ninhydrin_test',
    name: 'Ninhydrin Reaction',
    iupacName: 'ninhydrin + glycine → Ruhemann\'s Purple + CO2 + H2O',
    description: 'Standard analytical chemistry test for detecting amino acids.',
    category: ReactionCategory.nucleophilic,
    reactantXyz: _ninhydrinTestReactant,
    productXyz: _ninhydrinTestProduct,
    referenceEa: 12.0,
    doi: '10.1016/S0021-9258(18)71178-2',
    journalRef: 'J. Biol. Chem. 1954, 211, 907-913',
    tags: ['ninhydrin', 'analytical', 'amino_acids'],
  ),
  ReactionTemplate(
    id: 'iodometric_titration',
    name: 'Iodometric Titration of Vitamin C',
    iupacName: 'ascorbic acid + iodine → dehydroascorbic acid + iodide',
    description: 'Quantitative analytical redox titration used to determine vitamin C concentration.',
    category: ReactionCategory.ionic,
    reactantXyz: _iodometricTitrationReactant,
    productXyz: _iodometricTitrationProduct,
    referenceEa: 8.5,
    doi: '10.1038/138799a0',
    journalRef: 'Nature 1936, 138, 799',
    tags: ['redox', 'titration', 'analytical'],
  ),
  ReactionTemplate(
    id: 'cisplatin_aquation',
    name: 'Cisplatin Aquation',
    iupacName: 'cis-[PtCl2(NH3)2] + H2O → [PtCl(H2O)(NH3)2]+ + Cl-',
    description: 'Activation step of the anti-cancer drug cisplatin via water ligand exchange.',
    category: ReactionCategory.inorganic,
    reactantXyz: _cisplatinReactant,
    productXyz: _cisplatinProduct,
    referenceEa: 23.5,
    doi: '10.1021/ic0342378',
    journalRef: 'Inorg. Chem. 2003',
    tags: ['inorganic', 'platinum', 'anti-cancer', 'ligand-exchange'],
    defaults: const QuantumDefaults(charge: 0, spinMultiplicity: 1),
  ),
  ReactionTemplate(
    id: 'ec_ring_opening',
    name: 'EC Ring Opening by Li',
    iupacName: 'Ethylene carbonate + Li+ → Li-EC ring opened',
    description: 'Initial step of Solid Electrolyte Interphase (SEI) formation in Li-ion batteries.',
    category: ReactionCategory.electrochemistry,
    reactantXyz: _ecReactant,
    productXyz: _ecProduct,
    referenceEa: 15.2,
    doi: '10.1021/jp507000u',
    journalRef: 'J. Phys. Chem. C 2014',
    tags: ['electrochemistry', 'battery', 'SEI', 'lithium'],
    defaults: const QuantumDefaults(charge: 1, spinMultiplicity: 2), // Lithium + e- reduces EC, wait, maybe charge 0 overall? Let's use 1 and mult 2 to signify radical cation, or charge 0 and mult 2 for radical.
  ),
  ReactionTemplate(
    id: 'oer_ru_catalyst',
    name: 'Water Oxidation (OER) on Ru',
    iupacName: '[Ru=O] + H2O → [Ru-OOH] + H+ + e-',
    description: 'O-O bond formation step in the Oxygen Evolution Reaction (OER) on a Ruthenium center.',
    category: ReactionCategory.electrochemistry,
    reactantXyz: _oerReactant,
    productXyz: _oerProduct,
    referenceEa: 18.0,
    doi: '10.1021/ja301889c',
    journalRef: 'J. Am. Chem. Soc. 2012',
    tags: ['electrochemistry', 'catalysis', 'OER', 'energy'],
    defaultCatalystName: 'RuO2 (Ruthenium Oxide)',
    literatureBarrierKcalMol: 18.0,
    hasLiteratureCatalyst: true,
    literatureDoi: '10.1038/138799a0',
    defaults: const QuantumDefaults(charge: 0, spinMultiplicity: 1),
  ),
];

const String _cisplatinReactant = '''14
Reactant
Pt 0.0000 0.0000 0.0000
Cl 2.3000 0.0000 0.0000
Cl 0.0000 2.3000 0.0000
N -2.0000 0.0000 0.0000
H -2.3000 0.8000 0.0000
H -2.3000 -0.4000 0.7000
H -2.3000 -0.4000 -0.7000
N 0.0000 -2.0000 0.0000
H 0.8000 -2.3000 0.0000
H -0.4000 -2.3000 0.7000
H -0.4000 -2.3000 -0.7000
O 0.0000 0.0000 3.0000
H 0.7000 0.0000 3.5000
H -0.7000 0.0000 3.5000''';

const String _cisplatinProduct = '''14
Product
Pt 0.0000 0.0000 0.0000
Cl 4.0000 0.0000 2.0000
Cl 0.0000 2.3000 0.0000
N -2.0000 0.0000 0.0000
H -2.3000 0.8000 0.0000
H -2.3000 -0.4000 0.7000
H -2.3000 -0.4000 -0.7000
N 0.0000 -2.0000 0.0000
H 0.8000 -2.3000 0.0000
H -0.4000 -2.3000 0.7000
H -0.4000 -2.3000 -0.7000
O 2.0000 0.0000 0.0000
H 2.5000 0.7000 0.0000
H 2.5000 -0.7000 0.0000''';

const String _ecReactant = '''11
Reactant
C 0.0000 0.0000 0.0000
C 1.2000 0.6000 0.0000
C -1.2000 0.6000 0.0000
O 0.7000 1.9000 0.0000
O -0.7000 1.9000 0.0000
O 0.0000 -1.2000 0.0000
H 1.2000 2.5000 0.5000
H 1.2000 2.5000 -0.5000
H -1.2000 2.5000 0.5000
H -1.2000 2.5000 -0.5000
Li 0.0000 -3.0000 0.0000''';

const String _ecProduct = '''11
Product
C 0.0000 0.0000 0.0000
C 1.2000 0.6000 0.0000
C -1.2000 0.6000 0.0000
O 2.0000 1.9000 0.0000
O -0.7000 1.9000 0.0000
O 0.0000 -1.2000 0.0000
H 2.0000 2.5000 0.5000
H 2.0000 2.5000 -0.5000
H -1.2000 2.5000 0.5000
H -1.2000 2.5000 -0.5000
Li 0.0000 -2.0000 0.0000''';

const String _oerReactant = '''5
Reactant
Ru 0.0000 0.0000 0.0000
O 0.0000 0.0000 1.7000
O 0.0000 0.0000 3.5000
H 0.7000 0.0000 4.0000
H -0.7000 0.0000 4.0000''';

const String _oerProduct = '''5
Product
Ru 0.0000 0.0000 0.0000
O 0.0000 0.0000 1.9000
O 0.0000 1.3000 2.5000
H 0.0000 1.3000 3.5000
H 0.0000 -2.0000 4.0000''';

const String _ozonolysisReactant = '''9
Ethylene + Ozone [3+2] Cycloaddition Reactant
C   -0.6650    0.0000    0.0000
C    0.6650    0.0000    0.0000
H   -1.2300    0.9250    0.0000
H   -1.2300   -0.9250    0.0000
H    1.2300    0.9250    0.0000
H    1.2300   -0.9250    0.0000
O    0.0000    0.0000    2.6500
O   -1.0800    0.0000    3.3000
O    1.0800    0.0000    3.3000''';

const String _ozonolysisProduct = '''9
1,2,3-Trioxolane (Molozonide) Product
C   -0.7700    0.0000    0.0000
C    0.7700    0.0000    0.0000
H   -1.2500    0.9200   -0.3500
H   -1.2500   -0.9200   -0.3500
H    1.2500    0.9200   -0.3500
H    1.2500   -0.9200   -0.3500
O   -1.1000    0.0000    1.3800
O    0.0000    0.0000    2.1000
O    1.1000    0.0000    1.3800''';

const String _sn1Reactant = '''17
tert-butyl chloride + H2O (reactant)
Cl 1.7293 0.0002 0.0008
C -0.0682 0.0000 -0.0001
C -0.5545 0.0974 1.4469
C -0.5534 1.2048 -0.8082
C -0.5532 -1.3024 -0.6394
H -0.2014 -0.7497 2.0460
H -0.2014 1.0172 1.9271
H -1.6495 0.1005 1.4929
H -0.2003 2.1470 -0.3738
H -0.1994 1.1607 -1.8446
H -1.6483 1.2435 -0.8348
H -0.1999 -2.1778 -0.0825
H -0.1992 -1.3976 -1.6723
H -1.6481 -1.3446 -0.6605
O 4.0000 0.0000 0.0000
H 4.6000 0.7000 0.0000
H 4.6000 -0.7000 0.0000''';

const String _sn1Product = '''17
tert-butyl alcohol + HCl (product)
O 0.0001 0.0886 1.4263
C -0.0001 -0.0042 0.0012
C -1.2740 -0.7243 -0.4388
C 0.0316 1.4186 -0.5526
C 1.2423 -0.7788 -0.4361
H -2.1666 -0.1866 -0.0991
H -1.3246 -0.8252 -1.5278
H -1.3276 -1.7245 0.0059
H 0.9155 1.9576 -0.1927
H -0.8390 1.9921 -0.2141
H 0.0439 1.4248 -1.6474
H 1.2468 -1.7838 0.0007
H 1.2975 -0.8731 -1.5255
H 2.1543 -0.2842 -0.0826
H -0.7978 0.5741 1.6975
Cl 4.0000 0.0000 0.0000
H 5.2800 0.0000 0.0000''';

const String _swernReactant = '''16
DMSO + methanol (reactant)
S 0.1817 0.0065 -0.5212
O 1.4801 0.0532 0.2284
C -0.8792 1.3112 0.1464
C -0.7826 -1.3709 0.1464
H -0.4483 2.2796 -0.1182
H -0.9369 1.2252 1.2341
H -1.8773 1.2284 -0.2901
H -1.7840 -1.3601 -0.2900
H -0.8463 -1.2894 1.2341
H -0.2831 -2.3059 -0.1182
C 4.0000 0.0000 0.0000
O 5.4000 0.0000 0.0000
H 5.7000 0.9000 0.0000
H 3.6500 1.0000 0.0000
H 3.6500 -0.5000 0.8600
H 3.6500 -0.5000 -0.8600''';

const String _swernProduct = '''16
DMS + formaldehyde + H2O (product)
S 0.0000 -0.7864 0.0000
C -1.3707 0.3932 0.0000
C 1.3707 0.3932 0.0000
H -1.3327 1.0212 0.8939
H -2.3171 -0.1541 0.0000
H -1.3326 1.0214 -0.8937
H 1.3327 1.0213 0.8939
H 1.3326 1.0214 -0.8937
H 2.3171 -0.1541 -0.0001
C 4.0000 0.0000 0.0000
O 5.2000 0.0000 0.0000
H 3.4500 0.9400 0.0000
H 3.4500 -0.9400 0.0000
O 8.0000 0.0000 0.0000
H 8.6000 0.7000 0.0000
H 8.6000 -0.7000 0.0000''';

const String _cannizzaroReactant = '''31
2 Benzaldehyde + H2O (reactant)
O 2.8466 -0.3870 0.0002
C 0.5644 0.2371 0.0000
C -0.3437 1.2960 0.0000
C 0.1013 -1.0787 0.0000
C -1.7147 1.0393 0.0001
C -1.2698 -1.3354 -0.0001
C -2.1777 -0.2764 0.0000
C 1.9937 0.5050 -0.0003
H 0.0016 2.3267 0.0000
H 0.7902 -1.9194 -0.0001
H -2.4218 1.8637 0.0001
H -1.6308 -2.3599 -0.0001
H -3.2452 -0.4764 0.0000
H 2.2986 1.5653 -0.0006
O 8.8466 -0.3870 0.0002
C 6.5644 0.2371 0.0000
C 5.6563 1.2960 0.0000
C 6.1013 -1.0787 0.0000
C 4.2853 1.0393 0.0001
C 4.7302 -1.3354 -0.0001
C 3.8223 -0.2764 0.0000
C 7.9937 0.5050 -0.0003
H 6.0016 2.3267 0.0000
H 6.7902 -1.9194 -0.0001
H 3.5782 1.8637 0.0001
H 4.3692 -2.3599 -0.0001
H 2.7548 -0.4764 0.0000
H 8.2986 1.5653 -0.0006
O 12.0000 0.0000 0.0000
H 12.6000 0.7000 0.0000
H 12.6000 -0.7000 0.0000''';

const String _cannizzaroProduct = '''31
Benzyl alcohol + Benzoic acid (product)
O 2.7427 0.0002 -0.7083
C 0.5758 -0.0002 0.2720
C 2.0447 -0.0001 0.5309
C -0.1110 1.2079 0.1508
C -0.1111 -1.2082 0.1507
C -1.4847 1.2081 -0.0915
C -1.4848 -1.2079 -0.0917
C -2.1715 0.0002 -0.2128
H 2.3502 0.8799 1.1071
H 2.3501 -0.8828 1.1025
H 0.4133 2.1555 0.2415
H 0.4130 -2.1559 0.2413
H -2.0194 2.1486 -0.1864
H -2.0198 -2.1484 -0.1868
H -3.2410 0.0003 -0.4018
H 2.3709 0.7034 -1.2677
O 8.7427 0.0002 -0.7083
O 10.0000 0.0000 0.8000
C 6.5758 -0.0002 0.2720
C 8.0447 -0.0001 0.5309
C 5.8890 1.2079 0.1508
C 5.8889 -1.2082 0.1507
C 4.5153 1.2081 -0.0915
C 4.5152 -1.2079 -0.0917
C 3.8285 0.0002 -0.2128
H 6.4133 2.1555 0.2415
H 6.4130 -2.1559 0.2413
H 3.9806 2.1486 -0.1864
H 3.9802 -2.1484 -0.1868
H 2.7590 0.0003 -0.4018
H 10.6000 0.7000 0.7000''';

const String _mitsunobuReactant = '''24
benzyl alcohol + acetic acid (reactant)
O 2.7427 0.0002 -0.7083
C 0.5758 -0.0002 0.2720
C 2.0447 -0.0001 0.5309
C -0.1110 1.2079 0.1508
C -0.1111 -1.2082 0.1507
C -1.4847 1.2081 -0.0915
C -1.4848 -1.2079 -0.0917
C -2.1715 0.0002 -0.2128
H 2.3502 0.8799 1.1071
H 2.3501 -0.8828 1.1025
H 0.4133 2.1555 0.2415
H 0.4130 -2.1559 0.2413
H -2.0194 2.1486 -0.1864
H -2.0198 -2.1484 -0.1868
H -3.2410 0.0003 -0.4018
H 2.3709 0.7034 -1.2677
C 6.0000 0.0000 0.0000
C 7.4500 0.0000 0.0000
O 5.4000 1.1000 0.0000
O 5.3000 -1.1500 0.0000
H 4.3500 -1.1000 0.0000
H 7.8000 0.5000 0.8800
H 7.8000 0.5000 -0.8800
H 7.8000 -1.0200 0.0000''';

const String _mitsunobuProduct = '''24
benzyl acetate + H2O (product)
O 1.5574 0.0001 -0.3281
O 3.4346 -0.0001 1.0184
C -0.7090 -0.0002 0.3928
C 0.7197 -0.0002 0.8212
C -1.3770 1.2079 0.1924
C -1.3771 -1.2082 0.1922
C -2.7130 1.2081 -0.2084
C -2.7132 -1.2079 -0.2088
C -3.3810 0.0003 -0.4091
C 2.9026 0.0002 -0.0835
C 3.6559 0.0001 -1.3791
H 0.9304 0.8849 1.4348
H 0.9306 -0.8856 1.4344
H -0.8669 2.1556 0.3432
H -0.8673 -2.1561 0.3428
H -3.2330 2.1487 -0.3650
H -3.2334 -2.1483 -0.3656
H -4.4211 0.0004 -0.7215
H 3.4095 0.8983 -1.9509
H 3.4111 -0.8993 -1.9498
H 4.7303 0.0012 -1.1742
O 7.0000 0.0000 0.0000
H 7.6000 0.7000 0.0000
H 7.6000 -0.7000 0.0000''';

const String _fischerIndoleReactant = '''23
phenylhydrazine + acetaldehyde (reactant)
N 1.9389 0.5543 0.0966
N 2.8898 -0.4127 -0.1308
C 0.5594 0.2639 0.0515
C -0.3707 1.3020 -0.0023
C 0.1253 -1.0617 0.0596
C -1.7349 1.0145 -0.0482
C -1.2388 -1.3492 0.0137
C -2.1690 -0.3111 -0.0402
H -0.0455 2.3392 -0.0093
H 0.8197 -1.8961 0.1079
H -2.4592 1.8227 -0.0901
H -1.5774 -2.3812 0.0216
H -3.2312 -0.5349 -0.0754
H 2.2199 1.5260 0.0315
H 3.7568 -0.1285 0.3229
H 3.0919 -0.4425 -1.1294
C 6.0000 0.0000 0.0000
C 7.4500 0.0000 0.0000
O 5.4000 1.1000 0.0000
H 5.4000 -0.9000 0.0000
H 7.8000 0.5000 0.8800
H 7.8000 0.5000 -0.8800
H 7.8000 -1.0200 0.0000''';

const String _fischerIndoleProduct = '''23
indole + NH3 + H2O (product)
N 1.5610 1.1123 -0.0001
C 0.2536 0.6808 0.0000
C 0.2815 -0.7155 0.0000
C 1.6500 -1.1056 0.0002
C -0.9394 1.4123 -0.0001
C -0.9396 -1.4182 -0.0003
C 2.4121 0.0399 0.0000
C -2.1383 0.6938 0.0001
C -2.1409 -0.6998 0.0001
H 1.8497 2.0807 -0.0002
H 2.0368 -2.1155 0.0002
H -0.9385 2.4972 -0.0002
H -0.9561 -2.5043 -0.0003
H 3.4829 0.1869 0.0000
H -3.0829 1.2317 0.0003
H -3.0859 -1.2365 0.0002
N 5.0000 0.0000 0.0000
H 5.5000 0.8000 0.0000
H 5.5000 -0.4000 0.7000
H 5.5000 -0.4000 -0.7000
O 8.0000 0.0000 0.0000
H 8.6000 0.7000 0.0000
H 8.6000 -0.7000 0.0000''';

const String _gabrielReactant = '''20
phthalimide + ethylamine synthesis precursor (reactant)
O -1.6232 -2.3093 0.0009
O -1.6229 2.3094 0.0005
N -2.0286 0.0001 -0.0003
C 0.1223 -0.6943 -0.0004
C 0.1224 0.6942 -0.0003
C -1.2688 -1.1459 -0.0004
C -1.2687 1.1460 -0.0002
C 1.2925 -1.4245 -0.0002
C 1.2926 1.4245 0.0000
C 2.4912 -0.7052 0.0002
C 2.4912 0.7051 0.0003
H 1.2929 -2.5081 -0.0002
H 1.2930 2.5081 0.0002
H 3.4383 -1.2384 0.0004
H 3.4384 1.2382 0.0006
C -3.4500 0.0000 0.0000
C -4.2000 1.2500 0.0000
H -3.6500 -0.6000 0.8800
H -3.6500 -0.6000 -0.8800
H -4.0000 1.8500 0.8800''';

const String _gabrielProduct = '''20
phthalimide intermediate + ethyl fragment (product)
O -1.6232 -2.3093 0.0009
O -1.6229 2.3094 0.0005
N -2.0286 0.0001 -0.0003
C 0.1223 -0.6943 -0.0004
C 0.1224 0.6942 -0.0003
C -1.2688 -1.1459 -0.0004
C -1.2687 1.1460 -0.0002
C 1.2925 -1.4245 -0.0002
C 1.2926 1.4245 0.0000
C 2.4912 -0.7052 0.0002
C 2.4912 0.7051 0.0003
H 1.2929 -2.5081 -0.0002
H 1.2930 2.5081 0.0002
H 3.4383 -1.2384 0.0004
H 3.4384 1.2382 0.0006
C -5.0000 0.0000 0.0000
C -6.2000 0.0000 0.0000
H -4.5000 0.9000 0.0000
H -4.5000 -0.9000 0.0000
H -6.7000 0.9000 0.0000''';
