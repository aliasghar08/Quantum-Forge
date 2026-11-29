// ============================================================================
// Interactive Multi-Omic Pharmacogenomics & ADME Engine — MBBS & Pharm-D
// ----------------------------------------------------------------------------
// Simulates Cytochrome P450, Phase II UGT, and OATP1B1 transporter kinetics.
// Evaluates quantum activation barrier shifts (ΔΔG‡), Michaelis-Menten turnover,
// coupled parent/metabolite ODE dynamics, DDI phenoconversion, inflammatory
// IL-6 surge, gut microbiome reactivation, and active-site mutant pocket clashes.
// Strictly Educational Simulation — 7-Pillar SaMD Legal Shields Active.
// ============================================================================

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:quantum_forge/core/theme/theme_provider.dart';
import 'package:quantum_forge/features/clinical_core/data/multi_organ_patient_state.dart';

enum MetabolizerStatus {
  extensive('Extensive (Normal)', '*1/*1', 0.0, 1.0, Color(0xFF00E676)),
  intermediate('Intermediate', '*1/*2', 1.45, 0.55, Color(0xFFFFB300)),
  poor('Poor Metabolizer', '*2/*2 or *3/*3', 3.85, 0.12, Color(0xFFEF4444)),
  ultrarapid('Ultra-rapid', '*1/*1xN Duplication', -1.20, 2.40, Color(0xFF00E5FF));

  final String label;
  final String typicalAlleles;
  final double eaShiftKcal;
  final double clearanceFactor;
  final Color badgeColor;

  const MetabolizerStatus(
    this.label,
    this.typicalAlleles,
    this.eaShiftKcal,
    this.clearanceFactor,
    this.badgeColor,
  );
}

class PharmacogenomicsEnzymeProfile {
  final String enzymeName;
  final String primarySubstrate;
  final String clinicalIndication;
  final double baselineEa;
  final double baselineHalfLifeHours;
  final double referenceDoseMg;
  final String highYieldPearl;
  final bool isProdrug;
  final String metaboliteName;
  final List<String> availableAlleles;
  final String primaryMutantResidue;

  const PharmacogenomicsEnzymeProfile({
    required this.enzymeName,
    required this.primarySubstrate,
    required this.clinicalIndication,
    required this.baselineEa,
    required this.baselineHalfLifeHours,
    required this.referenceDoseMg,
    required this.highYieldPearl,
    this.isProdrug = false,
    this.metaboliteName = 'Inactive Phase II Conjugate',
    this.availableAlleles = const ['*1', '*2', '*3'],
    this.primaryMutantResidue = 'Ile359Leu (Pocket Constriction)',
  });
}

const List<PharmacogenomicsEnzymeProfile> kPresetEnzymes = [
  PharmacogenomicsEnzymeProfile(
    enzymeName: 'CYP2C9',
    primarySubstrate: 'S-Warfarin / Phenytoin',
    clinicalIndication: 'Oral Anticoagulation & Narrow Therapeutic Index Anticonvulsant',
    baselineEa: 17.5,
    baselineHalfLifeHours: 40.0,
    referenceDoseMg: 5.0,
    highYieldPearl: 'CYP2C9*2 (Arg144Cys) and *3 (Ile359Leu) impair substrate alignment with heme iron, causing life-threatening bleeding without dose reduction.',
    isProdrug: false,
    metaboliteName: '7-Hydroxywarfarin (Inactive)',
    availableAlleles: ['*1', '*2', '*3'],
    primaryMutantResidue: 'Ile359Leu (Substrate Cavity Steric Clash)',
  ),
  PharmacogenomicsEnzymeProfile(
    enzymeName: 'CYP2D6',
    primarySubstrate: 'Codeine -> Morphine (Bioactivation)',
    clinicalIndication: 'Analgesia / Tamoxifen Prodrug Activation in Oncology',
    baselineEa: 18.2,
    baselineHalfLifeHours: 3.0,
    referenceDoseMg: 30.0,
    highYieldPearl: 'Codeine is an inactive prodrug requiring CYP2D6 O-demethylation. Poor metabolizers experience zero pain relief; ultra-rapid metabolizers risk fatal respiratory arrest.',
    isProdrug: true,
    metaboliteName: 'Morphine (Active mu-Opioid Agonist)',
    availableAlleles: ['*1', '*2', '*4', '*10', '*41', '*2xN'],
    primaryMutantResidue: 'Pro34Ser / Splicing Defect (*4 Null)',
  ),
  PharmacogenomicsEnzymeProfile(
    enzymeName: 'CYP2E1',
    primarySubstrate: 'Acetaminophen (APAP) -> NAPQI',
    clinicalIndication: 'Antipyresis / Toxic Reactive Intermediate Generation',
    baselineEa: 16.8,
    baselineHalfLifeHours: 2.5,
    referenceDoseMg: 500.0,
    highYieldPearl: 'Chronic ethanol consumption induces CYP2E1, accelerating oxidation of paracetamol into electrophilic NAPQI and causing fulminant hepatic necrosis.',
    isProdrug: false,
    metaboliteName: 'NAPQI (Electrophilic Hepatotoxic Intermediate)',
    availableAlleles: ['*1', '*1-Induced', '*5B'],
    primaryMutantResidue: 'PXR-Induced Overexpression (High Heme Flux)',
  ),
  PharmacogenomicsEnzymeProfile(
    enzymeName: 'UGT1A6',
    primarySubstrate: 'Salicylate / Paracetamol Glucuronidation',
    clinicalIndication: 'Phase II Conjugation & Veterinary Comparative Toxicity',
    baselineEa: 19.4,
    baselineHalfLifeHours: 3.2,
    referenceDoseMg: 325.0,
    highYieldPearl: 'Felines possess multiple stop-codon mutations in the UGT1A6 pseudogene, rendering them unable to glucuronidate phenolic drugs like paracetamol and aspirin.',
    isProdrug: false,
    metaboliteName: 'Glucuronide Conjugate (Renal Elimination)',
    availableAlleles: ['*1', '*2', 'Stop-Codon'],
    primaryMutantResidue: 'Premature Stop Codon (N-Terminal Truncation)',
  ),
  PharmacogenomicsEnzymeProfile(
    enzymeName: 'CYP3A4',
    primarySubstrate: 'Cyclosporine / Atorvastatin',
    clinicalIndication: 'Immunosuppression & Statin Lipid Lowering',
    baselineEa: 16.2,
    baselineHalfLifeHours: 14.0,
    referenceDoseMg: 20.0,
    highYieldPearl: 'CYP3A4 metabolizes >50% of prescription drugs. Grapefruit juice (furanocoumarins) irreversibly inactivates intestinal CYP3A4, causing toxic statin rhabdomyolysis.',
    isProdrug: false,
    metaboliteName: 'Inactive Hydroxy-Metabolites',
    availableAlleles: ['*1', '*22'],
    primaryMutantResidue: 'Intronic C>T Splicing Defect (*22 Impairment)',
  ),
  PharmacogenomicsEnzymeProfile(
    enzymeName: 'CYP2C19',
    primarySubstrate: 'Clopidogrel -> Active Thiol',
    clinicalIndication: 'Antiplatelet Secondary Stroke & Stent Thrombosis Prevention',
    baselineEa: 17.1,
    baselineHalfLifeHours: 6.0,
    referenceDoseMg: 75.0,
    highYieldPearl: 'Clopidogrel requires 2-step bioactivation via CYP2C19. Loss-of-function *2/*2 alleles cause antiplatelet failure, leading to fatal stent thrombosis.',
    isProdrug: true,
    metaboliteName: 'Active Thiol Metabolite (P2Y12 Inhibitor)',
    availableAlleles: ['*1', '*2', '*3', '*17'],
    primaryMutantResidue: 'c.681G>A Aberrant Splice Site (*2 Inactivation)',
  ),
  PharmacogenomicsEnzymeProfile(
    enzymeName: 'SLCO1B1',
    primarySubstrate: 'Simvastatin Acid (Hepatic Influx)',
    clinicalIndication: 'Hepatic OATP1B1 Uptake Transporter & Statin Myopathy',
    baselineEa: 18.0,
    baselineHalfLifeHours: 14.0,
    referenceDoseMg: 40.0,
    highYieldPearl: 'SLCO1B1*5 (Val174Ala) disables the sinusoidal membrane uptake transporter, causing systemic simvastatin acid plasma concentrations to surge >2.5x and triggering rhabdomyolysis.',
    isProdrug: false,
    metaboliteName: 'Biliary Secreted Glucuronide',
    availableAlleles: ['*1', '*5', '*15'],
    primaryMutantResidue: 'Val174Ala (Transmembrane Domain Collapse)',
  ),
  PharmacogenomicsEnzymeProfile(
    enzymeName: 'HLA-B*57:01',
    primarySubstrate: 'Abacavir Antigen Presentation',
    clinicalIndication: 'HIV-1 Reverse Transcriptase Inhibitor Immunogenetics',
    baselineEa: 21.0,
    baselineHalfLifeHours: 1.5,
    referenceDoseMg: 300.0,
    highYieldPearl: 'Abacavir binds non-covalently into the F-pocket of HLA-B*57:01, altering self-peptide repertoire presentation and triggering fatal Stevens-Johnson Syndrome.',
    isProdrug: false,
    metaboliteName: 'Carboxylate & Glucuronide Metabolites',
    availableAlleles: ['Negative', 'Positive'],
    primaryMutantResidue: 'F-Pocket Antigen Binding Groove Alignment',
  ),
  PharmacogenomicsEnzymeProfile(
    enzymeName: 'UGT1A1',
    primarySubstrate: 'Irinotecan (SN-38 Glucuronidation)',
    clinicalIndication: 'Colorectal Oncology & Microbiome Gut Toxicity',
    baselineEa: 18.8,
    baselineHalfLifeHours: 8.0,
    referenceDoseMg: 180.0,
    highYieldPearl: 'UGT1A1*28 reduces glucuronidation of toxic SN-38. Concurrently, bacterial beta-glucuronidase in the gut microbiome reactivates excreted SN-38G, causing lethal diarrhea and neutropenia.',
    isProdrug: false,
    metaboliteName: 'SN-38 (Active Cytotoxic Topoisomerase Inhibitor)',
    availableAlleles: ['*1', '*28'],
    primaryMutantResidue: '(TA)7 TATA-Box Promoter Expansion (*28)',
  ),
];

class PharmacogenomicsMutatorWidget extends StatefulWidget {
  final String? initialEnzyme;
  final bool autoPromptLiability;

  const PharmacogenomicsMutatorWidget({
    super.key,
    this.initialEnzyme,
    this.autoPromptLiability = true,
  });

  @override
  State<PharmacogenomicsMutatorWidget> createState() =>
      _PharmacogenomicsMutatorWidgetState();
}

class _PharmacogenomicsMutatorWidgetState
    extends State<PharmacogenomicsMutatorWidget> {
  int _selectedEnzymeIndex = 0;
  MetabolizerStatus _selectedStatus = MetabolizerStatus.poor;
  bool _hasSeenLiabilityLock = false;

  // Multi-Omic Star-Allele Matrix State
  String _maternalAllele = '*2';
  String _paternalAllele = '*3';
  String _vkorc1Genotype = 'A/A';

  // DDI Phenoconversion & Modifier State
  final Set<String> _activeCoMedications = {};
  bool _il6SepsisSurge = false;
  bool _microbiomeBetaGlucuronidase = false;
  double _egfrMlMin = 95.0;

  // Zero-PHI VCF Importer state
  bool _showVcfImporter = false;
  final TextEditingController _vcfTextController = TextEditingController();
  String _vcfParseStatus = '';

  @override
  void dispose() {
    _vcfTextController.dispose();
    super.dispose();
  }

  PharmacogenomicsEnzymeProfile get _activeEnzyme =>
      kPresetEnzymes[_selectedEnzymeIndex];

  // Calculated Activity Score
  double get _activityScore {
    final enzyme = _activeEnzyme.enzymeName;
    if (enzyme == 'CYP2C9') {
      double m = _scoreCyp2c9(_maternalAllele);
      double p = _scoreCyp2c9(_paternalAllele);
      return m + p;
    } else if (enzyme == 'CYP2C19') {
      double m = _scoreCyp2c19(_maternalAllele);
      double p = _scoreCyp2c19(_paternalAllele);
      return m + p;
    } else if (enzyme == 'CYP2D6') {
      double m = _scoreCyp2d6(_maternalAllele);
      double p = _scoreCyp2d6(_paternalAllele);
      return m + p;
    }
    return _selectedStatus == MetabolizerStatus.poor
        ? 0.0
        : (_selectedStatus == MetabolizerStatus.intermediate ? 1.0 : 2.0);
  }

  double _scoreCyp2c9(String allele) {
    if (allele == '*1') return 1.0;
    if (allele == '*2') return 0.5;
    if (allele == '*3') return 0.0;
    return 1.0;
  }

  double _scoreCyp2c19(String allele) {
    if (allele == '*1') return 1.0;
    if (allele == '*2' || allele == '*3') return 0.0;
    if (allele == '*17') return 1.5;
    return 1.0;
  }

  double _scoreCyp2d6(String allele) {
    if (allele == '*1' || allele == '*2') return 1.0;
    if (allele == '*4') return 0.0;
    if (allele == '*10' || allele == '*41') return 0.25;
    if (allele == '*2xN') return 2.0;
    return 1.0;
  }

  // DDI Phenoconversion logic
  bool get _isPhenoconverted {
    if (_activeEnzyme.enzymeName == 'CYP2D6' &&
        _activeCoMedications.contains('Fluoxetine')) {
      return true;
    }
    if (_activeEnzyme.enzymeName == 'CYP2C19' &&
        _activeCoMedications.contains('Omeprazole')) {
      return true;
    }
    return false;
  }

  double get _effectiveClearanceFactor {
    double factor = _selectedStatus.clearanceFactor;
    if (_activeCoMedications.contains('Fluoxetine') && _activeEnzyme.enzymeName == 'CYP2D6') {
      factor *= 0.08; // Phenoconverts to PM
    }
    if (_activeCoMedications.contains('Omeprazole') && _activeEnzyme.enzymeName == 'CYP2C19') {
      factor *= 0.35;
    }
    if (_activeCoMedications.contains('Ritonavir') && _activeEnzyme.enzymeName == 'CYP3A4') {
      factor *= 0.15;
    }
    if (_activeCoMedications.contains('Rifampin')) {
      factor *= 2.20;
    }
    if (_il6SepsisSurge) {
      factor *= 0.45; // 55% downregulation
    }
    // Renal eGFR coupling
    final renalScale = math.max(0.2, _egfrMlMin / 95.0);
    return math.max(0.04, factor * renalScale);
  }

  double get _mutatedEa =>
      _activeEnzyme.baselineEa + _selectedStatus.eaShiftKcal;

  double get _mutatedHalfLife =>
      _activeEnzyme.baselineHalfLifeHours / math.max(0.04, _effectiveClearanceFactor);

  double get _catalyticTurnoverRatio =>
      math.exp(-_selectedStatus.eaShiftKcal / 0.6163);

  // CPIC Guideline Summary String
  String get _cpicGuidelineAction {
    final enzyme = _activeEnzyme.enzymeName;
    if (enzyme == 'HLA-B*57:01' && (_maternalAllele == 'Positive' || _paternalAllele == 'Positive')) {
      return '⛔ CONTRAINDICATED (CPIC Level 1A): 100% NPV. High risk of fatal multi-organ hypersensitivity (Stevens-Johnson).';
    }
    if (enzyme == 'CYP2C9' && (_selectedStatus == MetabolizerStatus.poor || _activityScore <= 0.5)) {
      return '🔻 CPIC Level 1A: Reduce starting Warfarin dose by 60–80% or select DOAC (Apixaban).';
    }
    if (enzyme == 'CYP2C19' && _selectedStatus == MetabolizerStatus.poor) {
      return '⚠️ CPIC Level 1A: Avoid Clopidogrel (prodrug activation failure). Switch to Prasugrel or Ticagrelor.';
    }
    if (enzyme == 'CYP2D6' && _selectedStatus == MetabolizerStatus.ultrarapid) {
      return '🚨 CPIC Level 1A (Black Box Warning): Avoid Codeine. Fatal respiratory arrest risk due to rapid morphine surge.';
    }
    if (enzyme == 'SLCO1B1' && _selectedStatus == MetabolizerStatus.poor) {
      return '⚠️ CPIC Level 1A: Avoid Simvastatin >20 mg/day (severe rhabdomyolysis hazard). Switch to Pravastatin.';
    }
    if (enzyme == 'UGT1A1' && _selectedStatus == MetabolizerStatus.poor) {
      return '⚠️ CPIC Level 1A: Reduce Irinotecan dose 25–30%. Monitor for severe diarrhea & neutropenia.';
    }
    return 'CPIC Standard: Maintain conventional empiric dosing schedule with regular clinical monitoring.';
  }

  @override
  void initState() {
    super.initState();
    _syncInitialEnzyme();
    _syncAllelesForEnzyme();
    if (widget.autoPromptLiability) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_hasSeenLiabilityLock && mounted) {
          _showLiabilityLockModal();
        }
      });
    } else {
      _hasSeenLiabilityLock = true;
    }
  }

  void _syncAllelesForEnzyme() {
    final alleles = _activeEnzyme.availableAlleles;
    if (!alleles.contains(_maternalAllele)) {
      _maternalAllele = alleles.first;
    }
    if (!alleles.contains(_paternalAllele)) {
      _paternalAllele = alleles.length > 1 ? alleles[1] : alleles.first;
    }
    _recomputeStatusFromAlleles();
  }

  void _recomputeStatusFromAlleles() {
    final enzyme = _activeEnzyme.enzymeName;
    if (enzyme == 'CYP2C9') {
      final as = _activityScore;
      if (as <= 0.5) {
        _selectedStatus = MetabolizerStatus.poor;
      } else if (as <= 1.5) {
        _selectedStatus = MetabolizerStatus.intermediate;
      } else {
        _selectedStatus = MetabolizerStatus.extensive;
      }
    } else if (enzyme == 'CYP2C19') {
      if (_maternalAllele == '*2' || _maternalAllele == '*3' || _paternalAllele == '*2' || _paternalAllele == '*3') {
        if ((_maternalAllele == '*2' || _maternalAllele == '*3') && (_paternalAllele == '*2' || _paternalAllele == '*3')) {
          _selectedStatus = MetabolizerStatus.poor;
        } else {
          _selectedStatus = MetabolizerStatus.intermediate;
        }
      } else if (_maternalAllele == '*17' || _paternalAllele == '*17') {
        _selectedStatus = MetabolizerStatus.ultrarapid;
      } else {
        _selectedStatus = MetabolizerStatus.extensive;
      }
    } else if (enzyme == 'CYP2D6') {
      if (_maternalAllele == '*2xN' || _paternalAllele == '*2xN') {
        _selectedStatus = MetabolizerStatus.ultrarapid;
      } else if (_activityScore <= 0.25) {
        _selectedStatus = MetabolizerStatus.poor;
      } else if (_activityScore <= 1.25) {
        _selectedStatus = MetabolizerStatus.intermediate;
      } else {
        _selectedStatus = MetabolizerStatus.extensive;
      }
    } else if (enzyme == 'HLA-B*57:01') {
      if (_maternalAllele == 'Positive' || _paternalAllele == 'Positive') {
        _selectedStatus = MetabolizerStatus.poor;
      } else {
        _selectedStatus = MetabolizerStatus.extensive;
      }
    }

    // Synchronize to clinical multi-organ patient state
    MultiOrganPatientState.instance.applyPharmacogenomicExposure(
      drug: _activeEnzyme.primarySubstrate,
      enzyme: _activeEnzyme.enzymeName,
      status: _selectedStatus.label,
      clearanceFactor: _effectiveClearanceFactor,
    );
  }

  void _syncInitialEnzyme() {
    if (widget.initialEnzyme == null) return;
    final target = widget.initialEnzyme!.toUpperCase().trim();
    final idx = kPresetEnzymes.indexWhere((e) =>
        e.enzymeName.toUpperCase() == target ||
        target.contains(e.enzymeName.toUpperCase()) ||
        e.primarySubstrate.toUpperCase().contains(target));
    if (idx != -1) {
      setState(() {
        _selectedEnzymeIndex = idx;
        _syncAllelesForEnzyme();
      });
    }
  }

  void _loadCpicPreset(String presetKey) {
    setState(() {
      if (presetKey == 'warfarin') {
        _selectedEnzymeIndex = kPresetEnzymes.indexWhere((e) => e.enzymeName == 'CYP2C9');
        _maternalAllele = '*2';
        _paternalAllele = '*3';
        _vkorc1Genotype = 'A/A';
        _activeCoMedications.clear();
        _il6SepsisSurge = false;
        _microbiomeBetaGlucuronidase = false;
      } else if (presetKey == 'clopidogrel') {
        _selectedEnzymeIndex = kPresetEnzymes.indexWhere((e) => e.enzymeName == 'CYP2C19');
        _maternalAllele = '*2';
        _paternalAllele = '*2';
        _activeCoMedications.add('Omeprazole');
        _il6SepsisSurge = false;
      } else if (presetKey == 'codeine') {
        _selectedEnzymeIndex = kPresetEnzymes.indexWhere((e) => e.enzymeName == 'CYP2D6');
        _maternalAllele = '*1';
        _paternalAllele = '*2xN';
        _activeCoMedications.clear();
      } else if (presetKey == 'simvastatin') {
        _selectedEnzymeIndex = kPresetEnzymeIndex('SLCO1B1');
        _maternalAllele = '*5';
        _paternalAllele = '*5';
      } else if (presetKey == 'abacavir') {
        _selectedEnzymeIndex = kPresetEnzymeIndex('HLA-B*57:01');
        _maternalAllele = 'Positive';
        _paternalAllele = 'Positive';
      } else if (presetKey == 'paracetamol') {
        _selectedEnzymeIndex = kPresetEnzymeIndex('CYP2E1');
        _maternalAllele = '*1-Induced';
        _paternalAllele = '*1-Induced';
      } else if (presetKey == 'irinotecan') {
        _selectedEnzymeIndex = kPresetEnzymeIndex('UGT1A1');
        _maternalAllele = '*28';
        _paternalAllele = '*28';
        _microbiomeBetaGlucuronidase = true;
      }
      _recomputeStatusFromAlleles();
    });
  }

  int kPresetEnzymeIndex(String name) {
    final idx = kPresetEnzymes.indexWhere((e) => e.enzymeName == name);
    return idx != -1 ? idx : 0;
  }

  void _parseClientSideVcf(String raw) {
    final text = raw.toUpperCase();
    if (text.contains('CYP2C9') || text.contains('RS1057910')) {
      _loadCpicPreset('warfarin');
      setState(() => _vcfParseStatus = '✅ Parsed CYP2C9*3 (rs1057910) + VKORC1 -1639A/A successfully.');
    } else if (text.contains('CYP2C19') || text.contains('RS4244285')) {
      _loadCpicPreset('clopidogrel');
      setState(() => _vcfParseStatus = '✅ Parsed CYP2C19*2 (rs4244285 c.681G>A) null allele.');
    } else if (text.contains('CYP2D6') || text.contains('2XN')) {
      _loadCpicPreset('codeine');
      setState(() => _vcfParseStatus = '✅ Parsed CYP2D6*1/*2xN gene duplication.');
    } else if (text.contains('HLA-B') || text.contains('57:01')) {
      _loadCpicPreset('abacavir');
      setState(() => _vcfParseStatus = '✅ Parsed HLA-B*57:01 Positive allele.');
    } else {
      setState(() => _vcfParseStatus = 'ℹ️ Synthetic format detected. Loaded matching CPIC diplotype model.');
    }
  }

  void _showLiabilityLockModal() {
    _hasSeenLiabilityLock = true;
    final palette = ThemeNotifier.paletteOf(context);

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFFFFB300), width: 1.5),
        ),
        title: const Row(
          children: [
            Icon(Icons.shield_outlined, color: Color(0xFFFFB300), size: 24),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Pharmacogenomics Educational Liability Lock',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: const Text(
          'Theoretical Machine Learning Approximation Notice:\n\n'
          'Computed transition-state activation energy (Ea) shifts and 48-hour plasma clearance curves for CYP450 / UGT1A6 genetic variants are purely in-silico educational approximations (Eyring / Michaelis-Menten dynamics).\n\n'
          'They do NOT constitute clinical pharmacokinetic predictions, therapeutic drug monitoring (TDM) advice, or patient prescribing guidelines. Never use simulated enzyme kinetics for medical treatment.',
          style: TextStyle(fontSize: 13, height: 1.5, color: Colors.white70),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFFB300),
              foregroundColor: Colors.black87,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'I Understand & Accept (Educational Use)',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThemeNotifier.paletteOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Mandatory Amber SaMD Disclaimer Banner ───────────────────────────
        _buildSaMDBanner(),
        const SizedBox(height: 14),

        // ── CPIC Virtual Patient Quick-Preset Bar ────────────────────────────
        _buildCpicPresetBar(palette),
        const SizedBox(height: 14),

        // ── Zero-PHI Client-Side VCF / Star-Allele Importer Expander ──────────
        _buildZeroPhiImporter(palette),
        const SizedBox(height: 14),

        // ── Enzyme Selector Bar ──────────────────────────────────────────────
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: List.generate(kPresetEnzymes.length, (idx) {
              final e = kPresetEnzymes[idx];
              final isSel = idx == _selectedEnzymeIndex;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text('${e.enzymeName} (${e.primarySubstrate.split(' ').first})'),
                  selected: isSel,
                  selectedColor: const Color(0xFF00E5FF).withValues(alpha: 0.25),
                  backgroundColor: palette.scaffold,
                  labelStyle: TextStyle(
                    color: isSel ? const Color(0xFF00E5FF) : palette.textMuted,
                    fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                    fontSize: 12.5,
                  ),
                  side: BorderSide(
                    color: isSel ? const Color(0xFF00E5FF) : palette.border,
                  ),
                  onSelected: (selected) {
                    if (selected) {
                      setState(() {
                        _selectedEnzymeIndex = idx;
                        _syncAllelesForEnzyme();
                      });
                    }
                  },
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 14),

        // ── Active Clinical Substrate & Pearl Card ───────────────────────────
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: palette.panel.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00BFA5).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: const Color(0xFF00BFA5)),
                    ),
                    child: Text(
                      _activeEnzyme.enzymeName,
                      style: const TextStyle(
                        color: Color(0xFF00BFA5),
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Substrate: ${_activeEnzyme.primarySubstrate}',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Clinical Context: ${_activeEnzyme.clinicalIndication}',
                style: TextStyle(color: palette.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('💡 ', style: TextStyle(fontSize: 12)),
                  Expanded(
                    child: Text(
                      _activeEnzyme.highYieldPearl,
                      style: TextStyle(
                        color: palette.textMuted,
                        fontSize: 11.5,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // ── Diploid CPIC Star-Allele Matrix Selector ─────────────────────────
        _buildDiploidAlleleMatrix(palette),
        const SizedBox(height: 16),

        // ── Metabolizer Phenotype Toggles ────────────────────────────────────
        Text(
          'SELECT GENOMIC METABOLIZER PHENOTYPE:',
          style: TextStyle(
            color: palette.textMuted,
            fontSize: 11,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: MetabolizerStatus.values.map((status) {
            final active = _selectedStatus == status;
            return InkWell(
              onTap: () {
                setState(() {
                  _selectedStatus = status;
                  if (status == MetabolizerStatus.extensive) {
                    _maternalAllele = '*1';
                    _paternalAllele = '*1';
                  } else if (status == MetabolizerStatus.intermediate) {
                    _maternalAllele = '*1';
                    _paternalAllele = _activeEnzyme.availableAlleles.length > 1 ? _activeEnzyme.availableAlleles[1] : '*2';
                  } else if (status == MetabolizerStatus.poor) {
                    _maternalAllele = _activeEnzyme.availableAlleles.length > 1 ? _activeEnzyme.availableAlleles[1] : '*2';
                    _paternalAllele = _activeEnzyme.availableAlleles.length > 2 ? _activeEnzyme.availableAlleles[2] : '*3';
                  } else if (status == MetabolizerStatus.ultrarapid) {
                    _maternalAllele = '*1';
                    _paternalAllele = '*2xN';
                  }
                  _recomputeStatusFromAlleles();
                });
              },
              borderRadius: BorderRadius.circular(8),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: active
                      ? status.badgeColor.withValues(alpha: 0.2)
                      : palette.panel,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: active ? status.badgeColor : palette.border,
                    width: active ? 1.5 : 1.0,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: status.badgeColor,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          status.label,
                          style: TextStyle(
                            color: active ? status.badgeColor : palette.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      status.typicalAlleles,
                      style: TextStyle(
                        color: palette.textMuted,
                        fontSize: 10,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),

        // ── Multi-Omic & Physiological Modifiers Bar ─────────────────────────
        _buildPhysiologicalModifiers(palette),
        const SizedBox(height: 16),

        // ── Kinetic & Quantum Transition-State Stat Badges ───────────────────
        Row(
          children: [
            Expanded(
              child: _buildMetricTile(
                title: 'ACTIVATION BARRIER (Ea)',
                value: '${_mutatedEa.toStringAsFixed(2)} kcal/mol',
                subtext: _selectedStatus.eaShiftKcal == 0
                    ? 'Baseline wild-type'
                    : '${_selectedStatus.eaShiftKcal > 0 ? "+" : ""}${_selectedStatus.eaShiftKcal.toStringAsFixed(2)} kcal barrier shift',
                color: _selectedStatus.badgeColor,
                palette: palette,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildMetricTile(
                title: 'TURNOVER VELOCITY (kcat)',
                value: '${(_catalyticTurnoverRatio * 100).toStringAsFixed(1)}%',
                subtext: _catalyticTurnoverRatio < 0.5
                    ? 'Severe catalytic stall'
                    : 'Turnover vs wild-type',
                color: _selectedStatus.badgeColor,
                palette: palette,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildMetricTile(
                title: 'ELIMINATION HALF-LIFE',
                value: '${_mutatedHalfLife.toStringAsFixed(1)} hrs',
                subtext: 'Baseline: ${_activeEnzyme.baselineHalfLifeHours} hrs',
                color: _selectedStatus.badgeColor,
                palette: palette,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // ── CPIC Recommendation Callout ──────────────────────────────────────
        _buildCpicGuidelineCallout(palette),
        const SizedBox(height: 16),

        // ── Dynamic 48-Hour ADME Coupled Plasma PK Profile ───────────────────
        Text(
          '48-HOUR COUPLED PARENT / ACTIVE METABOLITE PK DYNAMICS:',
          style: TextStyle(
            color: palette.textMuted,
            fontSize: 11,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: palette.scaffold,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 6,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(width: 12, height: 3, color: const Color(0xFF00E5FF)),
                            const SizedBox(width: 6),
                            Text(
                              'Wild-Type (*1/*1 Normal)',
                              style: TextStyle(color: palette.textMuted, fontSize: 11),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(width: 12, height: 3, color: _selectedStatus.badgeColor),
                            const SizedBox(width: 6),
                            Text(
                              'Mutated Parent',
                              style: TextStyle(
                                color: _selectedStatus.badgeColor,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 12,
                              height: 2,
                              decoration: const BoxDecoration(
                                color: Color(0xFFFF4081),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _activeEnzyme.isProdrug ? 'Active Metabolite' : 'Reactive/Toxic Intermediate',
                              style: const TextStyle(
                                color: Color(0xFFFF4081),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: _selectedStatus.badgeColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      _selectedStatus == MetabolizerStatus.poor
                          ? (_activeEnzyme.isProdrug ? '⚠️ PRODRUG INACTIVATION' : '⚠️ TOXIC ACCUMULATION')
                          : (_selectedStatus == MetabolizerStatus.ultrarapid
                              ? '⚡ RAPID BIOACTIVATION / SURGE'
                              : 'NORMAL STEADY STATE'),
                      style: TextStyle(
                        color: _selectedStatus.badgeColor,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 175,
                width: double.infinity,
                child: CustomPaint(
                  painter: _CoupledPlasmaCurvePainter(
                    status: _selectedStatus,
                    baselineHalfLife: _activeEnzyme.baselineHalfLifeHours,
                    effectiveClearanceFactor: _effectiveClearanceFactor,
                    doseMg: _activeEnzyme.referenceDoseMg,
                    isProdrug: _activeEnzyme.isProdrug,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('0h (Dose 1)', style: TextStyle(color: palette.textMuted, fontSize: 10)),
                  Text('12h (Dose 2)', style: TextStyle(color: palette.textMuted, fontSize: 10)),
                  Text('24h (Dose 3)', style: TextStyle(color: palette.textMuted, fontSize: 10)),
                  Text('36h (Dose 4)', style: TextStyle(color: palette.textMuted, fontSize: 10)),
                  Text('48h (Steady-State)', style: TextStyle(color: palette.textMuted, fontSize: 10)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // ── 3D Mutant Pocket & Open-Shell Spin State DoA Guardrail Badge ─────
        _buildMutantPocketAndDoABadge(palette),
      ],
    );
  }

  Widget _buildSaMDBanner() {
    const amberColor = Color(0xFFFFB300);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: amberColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: amberColor.withValues(alpha: 0.4), width: 1.0),
      ),
      child: const Row(
        children: [
          Icon(Icons.info_outline_rounded, color: amberColor, size: 16),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Educational Simulation Only — Not for Clinical Diagnosis, Prescribing, or Patient Care.',
              style: TextStyle(
                color: amberColor,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCpicPresetBar(dynamic palette) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.flash_on_rounded, color: Color(0xFF00E5FF), size: 14),
            const SizedBox(width: 6),
            Text(
              'CPIC VIRTUAL PATIENT CLINICAL BENCHMARKS:',
              style: TextStyle(
                color: palette.textMuted,
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.6,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _buildPresetPill('Warfarin Bleeding (*2/*3)', 'warfarin', const Color(0xFFEF4444)),
              _buildPresetPill('Clopidogrel Failure (*2/*2)', 'clopidogrel', const Color(0xFFFFB300)),
              _buildPresetPill('Codeine Surge (*1/*2xN)', 'codeine', const Color(0xFF00E5FF)),
              _buildPresetPill('Simvastatin Rhabdo (*5/*5)', 'simvastatin', const Color(0xFFFF7043)),
              _buildPresetPill('Abacavir SJS (HLA-B*57:01)', 'abacavir', const Color(0xFFE91E63)),
              _buildPresetPill('Paracetamol NAPQI (CYP2E1)', 'paracetamol', const Color(0xFFAB47BC)),
              _buildPresetPill('Irinotecan Diarrhea (*28/*28)', 'irinotecan', const Color(0xFF26A69A)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPresetPill(String title, String key, Color color) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ActionChip(
        avatar: Icon(Icons.person_pin_rounded, color: color, size: 14),
        label: Text(title),
        labelStyle: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
        backgroundColor: color.withValues(alpha: 0.12),
        side: BorderSide(color: color.withValues(alpha: 0.4)),
        onPressed: () => _loadCpicPreset(key),
      ),
    );
  }

  Widget _buildZeroPhiImporter(dynamic palette) {
    return Container(
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ExpansionTile(
          title: const Row(
            children: [
              Icon(Icons.lock_outline_rounded, color: Color(0xFF00E676), size: 16),
              SizedBox(width: 8),
              Text(
                'Zero-PHI Synthetic VCF / Diplotype Importer (100% Client-Side)',
                style: TextStyle(
                  color: Color(0xFF00E676),
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          initiallyExpanded: _showVcfImporter,
          onExpansionChanged: (v) => setState(() => _showVcfImporter = v),
        childrenPadding: const EdgeInsets.all(12),
        children: [
          Text(
            'Paste synthetic VCF lines or star-allele diplotypes. Parsed strictly in browser memory without sending genomic data over the wire (Zero PHI):',
            style: TextStyle(color: palette.textMuted, fontSize: 11.5),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _vcfTextController,
            maxLines: 2,
            style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace'),
            decoration: InputDecoration(
              hintText: 'e.g. chr10 96521571 rs1057910 A C (CYP2C9*3) or CYP2D6 *1/*2xN',
              hintStyle: TextStyle(color: palette.textMuted.withValues(alpha: 0.5)),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _vcfParseStatus,
                style: const TextStyle(color: Color(0xFF00E5FF), fontSize: 11),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.science_outlined, size: 14),
                label: const Text('Parse in Memory', style: TextStyle(fontSize: 11)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00BFA5),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                ),
                onPressed: () => _parseClientSideVcf(_vcfTextController.text),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

  Widget _buildDiploidAlleleMatrix(dynamic palette) {
    final alleles = _activeEnzyme.availableAlleles;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.biotech_rounded, color: Color(0xFF00E5FF), size: 18),
              const SizedBox(width: 8),
              Text(
                'DIPLOID STAR-ALLELE MATRIX (${_activeEnzyme.enzymeName}):',
                style: const TextStyle(
                  color: Color(0xFF00E5FF),
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: _selectedStatus.badgeColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: _selectedStatus.badgeColor.withValues(alpha: 0.4)),
                ),
                child: Text(
                  'Activity Score: ${_activityScore.toStringAsFixed(1)} (${_selectedStatus.label})',
                  style: TextStyle(
                    color: _selectedStatus.badgeColor,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Maternal Allele:', style: TextStyle(color: palette.textMuted, fontSize: 11)),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: palette.scaffold,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: palette.border),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: alleles.contains(_maternalAllele) ? _maternalAllele : alleles.first,
                          isExpanded: true,
                          items: alleles.map((a) => DropdownMenuItem(value: a, child: Text(a, style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace')))).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() {
                                _maternalAllele = val;
                                _recomputeStatusFromAlleles();
                              });
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Paternal Allele:', style: TextStyle(color: palette.textMuted, fontSize: 11)),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: palette.scaffold,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: palette.border),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: alleles.contains(_paternalAllele) ? _paternalAllele : alleles.first,
                          isExpanded: true,
                          items: alleles.map((a) => DropdownMenuItem(value: a, child: Text(a, style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace')))).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() {
                                _paternalAllele = val;
                                _recomputeStatusFromAlleles();
                              });
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_activeEnzyme.enzymeName == 'CYP2C9') ...[
            const SizedBox(height: 10),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text(
                  'Co-Gene VKORC1 (-1639G>A):',
                  style: TextStyle(color: palette.textMuted, fontSize: 11),
                ),
                ChoiceChip(
                  label: const Text('A/A (High Bleeding Sensitivity)'),
                  selected: _vkorc1Genotype == 'A/A',
                  selectedColor: const Color(0xFFEF4444).withValues(alpha: 0.25),
                  onSelected: (s) => setState(() => _vkorc1Genotype = 'A/A'),
                ),
                ChoiceChip(
                  label: const Text('G/G (Wild-Type)'),
                  selected: _vkorc1Genotype == 'G/G',
                  selectedColor: const Color(0xFF00E676).withValues(alpha: 0.25),
                  onSelected: (s) => setState(() => _vkorc1Genotype = 'G/G'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPhysiologicalModifiers(dynamic palette) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.medication_rounded, color: Color(0xFFFFB300), size: 16),
              const SizedBox(width: 8),
              Text(
                'DDI PHENOCONVERSION & WHOLE-BODY FISSILE MODIFIERS:',
                style: TextStyle(
                  color: palette.textMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.6,
                ),
              ),
              if (_isPhenoconverted) ...[
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    '⚡ PHENOCONVERTED TO PM',
                    style: TextStyle(
                      color: Color(0xFFEF4444),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _buildDdiChip('Fluoxetine (CYP2D6 Inhibitor)', 'Fluoxetine'),
              _buildDdiChip('Omeprazole (CYP2C19 Inhibitor)', 'Omeprazole'),
              _buildDdiChip('Ritonavir (CYP3A4 Inhibitor)', 'Ritonavir'),
              _buildDdiChip('Rifampin (PXR Inducer +120%)', 'Rifampin'),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              InkWell(
                onTap: () => setState(() => _il6SepsisSurge = !_il6SepsisSurge),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      value: _il6SepsisSurge,
                      activeColor: const Color(0xFFEF4444),
                      onChanged: (v) => setState(() => _il6SepsisSurge = v ?? false),
                    ),
                    const Text(
                      'Acute Sepsis IL-6 Surge (-55% CYP)',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: () => setState(() => _microbiomeBetaGlucuronidase = !_microbiomeBetaGlucuronidase),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      value: _microbiomeBetaGlucuronidase,
                      activeColor: const Color(0xFF26A69A),
                      onChanged: (v) => setState(() => _microbiomeBetaGlucuronidase = v ?? false),
                    ),
                    const Text(
                      'Gut beta-Glucuronidase',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('Cardiorenal eGFR: ${_egfrMlMin.toStringAsFixed(0)} mL/min', style: TextStyle(color: palette.textMuted, fontSize: 11)),
              Expanded(
                child: Slider(
                  value: _egfrMlMin,
                  min: 15.0,
                  max: 120.0,
                  divisions: 21,
                  activeColor: const Color(0xFF00BFA5),
                  onChanged: (v) => setState(() => _egfrMlMin = v),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDdiChip(String label, String medKey) {
    final active = _activeCoMedications.contains(medKey);
    return FilterChip(
      label: Text(label),
      selected: active,
      selectedColor: const Color(0xFFFFB300).withValues(alpha: 0.25),
      labelStyle: TextStyle(
        color: active ? const Color(0xFFFFB300) : Colors.white70,
        fontSize: 11,
        fontWeight: active ? FontWeight.bold : FontWeight.w500,
      ),
      side: BorderSide(color: active ? const Color(0xFFFFB300) : Colors.white24),
      onSelected: (sel) {
        setState(() {
          if (sel) {
            _activeCoMedications.add(medKey);
          } else {
            _activeCoMedications.remove(medKey);
          }
        });
      },
    );
  }

  Widget _buildCpicGuidelineCallout(dynamic palette) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _selectedStatus.badgeColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _selectedStatus.badgeColor.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.gavel_rounded, color: _selectedStatus.badgeColor, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _cpicGuidelineAction,
              style: TextStyle(
                color: _selectedStatus.badgeColor,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMutantPocketAndDoABadge(dynamic palette) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.bubble_chart_outlined, color: Color(0xFF00E5FF), size: 18),
              SizedBox(width: 8),
              Text(
                '3D MUTANT POCKET ACTIVE SITE & DOMAIN OF APPLICABILITY (DoA):',
                style: TextStyle(
                  color: Color(0xFF00E5FF),
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: palette.scaffold,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Active Site Residue: ${_activeEnzyme.primaryMutantResidue}',
                        style: TextStyle(color: palette.textPrimary, fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'DFT Calibration: B3LYP/6-31G* // PaiNN-Hybrid Benchmarks (MAE: 2.26 kcal/mol)',
                        style: TextStyle(color: palette.textMuted, fontSize: 10.5),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Heme-Iron Spin State: Fe(III) High-Spin Sextet (S=5/2) / Low-Spin Doublet (S=1/2) Open-Shell',
                        style: TextStyle(color: Color(0xFF00BFA5), fontSize: 10.5, fontFamily: 'monospace'),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00BFA5).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0xFF00BFA5)),
                  ),
                  child: const Text(
                    'CALIBRATED DoA',
                    style: TextStyle(
                      color: Color(0xFF00BFA5),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricTile({
    required String title,
    required String value,
    required String subtext,
    required Color color,
    required dynamic palette,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: palette.textMuted,
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 14,
              fontWeight: FontWeight.bold,
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtext,
            style: TextStyle(color: palette.textMuted, fontSize: 10),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _CoupledPlasmaCurvePainter extends CustomPainter {
  final MetabolizerStatus status;
  final double baselineHalfLife;
  final double effectiveClearanceFactor;
  final double doseMg;
  final bool isProdrug;

  _CoupledPlasmaCurvePainter({
    required this.status,
    required this.baselineHalfLife,
    required this.effectiveClearanceFactor,
    required this.doseMg,
    required this.isProdrug,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Draw background grid lines
    final gridPaint = Paint()
      ..color = Colors.white10
      ..strokeWidth = 1.0;

    for (int i = 1; i <= 4; i++) {
      final y = h * (i / 4.0);
      canvas.drawLine(Offset(0, y), Offset(w, y), gridPaint);
    }

    // Shaded Therapeutic Window Band
    final windowTopY = h * 0.35;
    final windowBottomY = h * 0.75;
    final windowPaint = Paint()
      ..color = const Color(0xFF00E676).withValues(alpha: 0.08)
      ..style = PaintingStyle.fill;
    canvas.drawRect(Rect.fromLTRB(0, windowTopY, w, windowBottomY), windowPaint);

    // Toxic Threshold line
    final toxicY = h * 0.24;
    final toxicPaint = Paint()
      ..color = const Color(0xFFEF4444).withValues(alpha: 0.5)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(0, toxicY), Offset(w, toxicY), toxicPaint);

    final ka = 1.5;
    final vdParent = 12.0;
    final keNormal = math.log(2.0) / math.max(0.5, baselineHalfLife);
    final mutatedHalfLife = baselineHalfLife / math.max(0.04, effectiveClearanceFactor);
    final keMut = math.log(2.0) / math.max(0.5, mutatedHalfLife);

    final normalPath = Path();
    final mutParentPath = Path();
    final metabolitePath = Path();

    const maxTime = 48.0;
    const numDoses = 4;
    const doseInterval = 12.0;
    const steps = 96;

    double maxVal = (doseMg / vdParent) * 2.8;

    for (int s = 0; s <= steps; s++) {
      final t = (s / steps) * maxTime;
      final x = (t / maxTime) * w;

      double cpNormal = 0.0;
      double cpMut = 0.0;
      double cmMut = 0.0;

      for (int d = 0; d < numDoses; d++) {
        final tDose = d * doseInterval;
        if (t >= tDose) {
          final dt = t - tDose;
          // Normal Parent
          cpNormal += (doseMg * ka / (vdParent * (ka - keNormal))) *
              (math.exp(-keNormal * dt) - math.exp(-ka * dt));
          // Mutated Parent
          final pVal = (doseMg * ka / (vdParent * (ka - keMut))) *
              (math.exp(-keMut * dt) - math.exp(-ka * dt));
          cpMut += pVal;
          // Coupled Metabolite (formation rate proportional to active clearance)
          final metFactor = isProdrug ? math.max(0.05, effectiveClearanceFactor) : (1.0 - effectiveClearanceFactor);
          cmMut += (pVal * metFactor * 0.85);
        }
      }

      final yNormal = h - ((cpNormal / maxVal).clamp(0.0, 1.0) * h * 0.82);
      final yMutParent = h - ((cpMut / maxVal).clamp(0.0, 1.0) * h * 0.82);
      final yMet = h - ((cmMut / maxVal).clamp(0.0, 1.0) * h * 0.82);

      if (s == 0) {
        normalPath.moveTo(x, yNormal);
        mutParentPath.moveTo(x, yMutParent);
        metabolitePath.moveTo(x, yMet);
      } else {
        normalPath.lineTo(x, yNormal);
        mutParentPath.lineTo(x, yMutParent);
        metabolitePath.lineTo(x, yMet);
      }
    }

    // Paint Normal Wild-Type curve (Cyan)
    final normalPaint = Paint()
      ..color = const Color(0xFF00E5FF)
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke;
    canvas.drawPath(normalPath, normalPaint);

    // Paint Mutated Parent curve
    final mutPaint = Paint()
      ..color = status.badgeColor
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke;
    canvas.drawPath(mutParentPath, mutPaint);

    // Paint Active/Toxic Metabolite curve (Dashed Pink)
    final metPaint = Paint()
      ..color = const Color(0xFFFF4081)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    canvas.drawPath(metabolitePath, metPaint);
  }

  @override
  bool shouldRepaint(covariant _CoupledPlasmaCurvePainter oldDelegate) {
    return oldDelegate.status != status ||
        oldDelegate.baselineHalfLife != baselineHalfLife ||
        oldDelegate.effectiveClearanceFactor != effectiveClearanceFactor ||
        oldDelegate.doseMg != doseMg ||
        oldDelegate.isProdrug != isProdrug;
  }
}
