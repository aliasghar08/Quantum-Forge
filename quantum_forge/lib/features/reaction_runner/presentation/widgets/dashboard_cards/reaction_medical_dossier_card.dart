// ============================================================================
// Reaction Medical Dossier Card — Main Reaction Simulation Workspace
// ----------------------------------------------------------------------------
// A dedicated, research-grade clinical and veterinary pharmacology section
// rendered directly on the main reaction simulation page for MBBS, Pharm-D,
// DVM, and specialist medical researchers.
// Overhauled with color-coded, infographic-style visual components.
// ============================================================================

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:quantum_forge/core/services/editorial_guide_linker.dart';
import 'package:quantum_forge/core/services/url_service.dart';
import 'package:quantum_forge/core/theme/theme_provider.dart';
import 'package:quantum_forge/features/clinical_core/data/multi_organ_patient_state.dart';
import 'package:quantum_forge/features/organ_articles/presentation/organ_structure_article_screen.dart';
import 'package:quantum_forge/features/pharmacopeia/data/medicine_pharmacology_profile.dart';
import 'package:quantum_forge/features/pharmacogenomics/presentation/widgets/pharmacogenomics_mutator.dart';
import 'package:quantum_forge/screens/pharmacogenomics_screen.dart';
import 'package:quantum_forge/features/osce/data/osce_scenarios.dart';
import 'package:quantum_forge/screens/osce_sandbox_screen.dart';
import 'package:quantum_forge/features/ddi/presentation/widgets/split_molecular_viewer.dart';
import 'package:quantum_forge/screens/ddi_split_screen.dart';
import 'package:quantum_forge/core/widgets/ngl/ngl_engine.dart';
import 'package:quantum_forge/features/education/presentation/widgets/study_card_export_dialog.dart';
import '../domain_of_applicability_advisory_widget.dart';
import 'dossier_drug_twin_resolver.dart';
import 'medical_dossier_diagrams.dart';
import 'organ_map_3d_theater_dialog.dart';
import 'research_ui.dart';

class ReactionMedicalDossierCard extends StatefulWidget {
  final MedicinePharmacologyProfile profile;
  final bool initiallyExpanded;
  final List<MedicinePharmacologyProfile>? availableProfiles;
  final ValueChanged<MedicinePharmacologyProfile>? onProfileSelected;

  const ReactionMedicalDossierCard({
    super.key,
    required this.profile,
    this.initiallyExpanded = true,
    this.availableProfiles,
    this.onProfileSelected,
  });

  @override
  State<ReactionMedicalDossierCard> createState() => _ReactionMedicalDossierCardState();
}

class _ReactionMedicalDossierCardState extends State<ReactionMedicalDossierCard> {
  /// Testing flag for rapid UI mock inspection without backend/database delays.
  /// Set to `false` for production data.
  static const bool _isTestingUI = false;

  late bool _isExpanded;
  int _activeTabIndex = 0;

  // ── Living Drug Twin Interactive State ───────────────────────────────────
  DossierComplexityMode _complexityMode = DossierComplexityMode.clinical;
  bool _showPipDock = false;

  // Ask This Drug inline bar
  final TextEditingController _askController = TextEditingController();
  GroundedDrugAnswer? _activeAskAnswer;

  // Tab 0: Indications & Organ Sync
  int? _selectedIndicationIndex;
  List<int> _highlightedOrgans = const [];
  TwinVitalsSnapshot? _activeVitalsSnapshot;

  // Tab 1: Synthesis Morphing
  int _selectedSynthesisStep = 2;

  // Tab 2: Mode of Action Occupancy
  double _receptorOccupancy = 0.78;

  // Tab 3: Bedside PK Simulator
  double _pkDoseMultiplier = 1.0;
  double _pkEgfrMlMin = 95.0;
  String _pkHepaticChildPugh = 'A';
  String _pkCypPhenotype = 'EM';
  String _pkSpecies = 'Human';

  // Tab 4: In-Silico Alanine Scanning
  final Set<String> _mutatedResidues = <String>{};

  // Tab 5: Antidote Rescue Simulation
  bool _antidoteAdministered = false;

  // Tab 6: Blur-to-Reveal & SM-2 Spaced Repetition
  bool _blurStudyMode = false;
  final Set<int> _revealedPearlIndices = <int>{};
  final Map<int, int> _sm2Ratings = <int, int>{}; // 1=Again, 3=Good, 5=Easy

  static const List<({String title, IconData icon})> _tabs = [
    (title: 'Indications & Use', icon: Icons.flag_rounded),
    (title: 'Source & Origin', icon: Icons.eco_rounded),
    (title: 'Mode of Action', icon: Icons.biotech_rounded),
    (title: 'ADME & Species', icon: Icons.pets_rounded),
    (title: 'Quantum TS & Residues', icon: Icons.science_rounded),
    (title: 'Toxicology & Rescue', icon: Icons.warning_amber_rounded),
    (title: 'Evidence & Pearls', icon: Icons.school_rounded),
  ];

  MedicinePharmacologyProfile get _effectiveProfile {
    if (_isTestingUI) {
      return const MedicinePharmacologyProfile(
        id: 'mock-aspirin',
        genericName: 'Aspirin (Mock)',
        iupacName: '2-acetoxybenzoic acid',
        brandNames: ['Bayer Aspirin', 'Disprin', 'Ecotrin'],
        targetDisciplines: [
          TargetDiscipline.mbbs,
          TargetDiscipline.pharmD,
          TargetDiscipline.dvm,
        ],
        specialty: PharmacologicalSpecialty.cardiology,
        chemicalClass: 'NSAID / Irreversible COX Inhibitor',
        therapeuticIndications:
            '• Mild to moderate pain\n• Inflammation\n• Acute Coronary Syndrome (STEMI / NSTEMI)',
        clinicalStaging: 'ACC/AHA Class I indication for acute coronary syndromes (162–325 mg loading).',
        sourceAndOrigin:
            'Natural product origin: Salicin from willow bark (Salix alba) -> Kolbe-Schmitt carboxylation -> Acetylation with acetic anhydride.',
        discoveryHistory:
            'Described by Edward Stone in 1763; pure salicylic acid synthesized in 1853 and stabilized by Felix Hoffmann in 1897.',
        syntheticRoute:
            'Sodium phenolate + CO₂ → Sodium salicylate → Salicylic acid + (CH₃CO)₂O → Acetylsalicylic acid + CH₃COOH',
        molecularTarget: 'Cyclooxygenase COX-1 and COX-2',
        pdbAccession: '1PTH / 1CX2',
        modeOfAction:
            'Enters COX hydrophobic tunnel -> Covalently transfers acetyl to Serine-530 -> Irreversible TXA2 inhibition -> Decreased platelet aggregation',
        downstreamSignaling:
            'Suppression of TXA2 synthesis -> Blockade of GPIIb/IIIa integrin activation -> Preservation of endothelial PGI2',
        absorptionAndDistribution:
            'Absorption: Rapid passive diffusion (Stomach & Duodenum, bioavailability ~65%)\nDistribution: High protein binding (albumin 85%), Vd: 0.17 L/kg',
        metabolismAndElimination:
            'Metabolism: Rapid esterase hydrolysis to salicylate (t1/2 15-20m) -> Hepatic glucuronidation\nExcretion: Renal excretion of free salicylate (pH-dependent)',
        eliminationHalfLifeHours: 0.33,
        comparativeSpeciesPharmacology:
            '🐾 DVM Warning: Felines have a marked deficiency in UGT1A6 glucuronidation; prolonged t1/2 of 38-45h requires 48-72h dosing intervals.',
        transitionStateDescription:
            'Nucleophilic addition of Ser530 hydroxyl oxygen to the acetyl carbonyl carbon, forming a tetrahedral intermediate stabilized by the catalytic oxyanion hole.',
        activationBarrierKcalMol: 18.2,
        catalyticResidues: 'Ser-530, Tyr-385, Arg-120, Val-523',
        associatedReactionId: 'med-aspirin-01',
        contraindications:
            '• Active peptic ulcer disease\n• Bleeding diatheses\n• Third trimester pregnancy\n• Children with viral prodrome',
        adverseEffectsAndToxicity:
            '⚠️ WARNING: Reye\'s Syndrome in children.\n⚠️ GI Bleeding risk.\n• Tinnitus as earliest marker of salicylism.',
        blackBoxWarning:
            'Reye Syndrome in pediatric and teenage patients with viral prodromes (varicella, influenza); acute microvesicular fatty liver with encephalopathy.',
        antidoteAndRescue:
            'Sodium bicarbonate IV (urinary alkalinization to pH > 7.5 promotes ion trapping and renal elimination); hemodialysis for severe poisoning.',
        clinicalGuidelines: [
          'ACC/AHA Guidelines for Acute Coronary Syndromes',
          'ESC Cardiovascular Disease Prevention Guidelines',
          'ACVIM Consensus: Feline Arterial Thromboembolism',
        ],
        primaryDoi: '10.1056/NEJMra052711',
        pubmedId: '16339097',
        highYieldExamPearls: [
          'Tinnitus is an early sign of toxicity.',
          'Causes respiratory alkalosis followed by metabolic acidosis.',
          'Only irreversible NSAID via covalent acetylation of Ser-530.',
        ],
      );
    }
    return widget.profile;
  }

  @override
  void initState() {
    super.initState();
    _isExpanded = widget.initiallyExpanded;
  }

  @override
  void didUpdateWidget(covariant ReactionMedicalDossierCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.id != widget.profile.id) {
      _selectedIndicationIndex = null;
      _highlightedOrgans = const [];
      _activeVitalsSnapshot = null;
      _selectedSynthesisStep = 2;
      _receptorOccupancy = 0.78;
      _pkDoseMultiplier = 1.0;
      _pkEgfrMlMin = 95.0;
      _pkHepaticChildPugh = 'A';
      _pkCypPhenotype = 'EM';
      _pkSpecies = 'Human';
      _mutatedResidues.clear();
      _antidoteAdministered = false;
      _activeAskAnswer = null;
      _revealedPearlIndices.clear();
      _sm2Ratings.clear();
    }
  }

  @override
  void dispose() {
    _askController.dispose();
    super.dispose();
  }

  void _syncNephroClearanceToPatientState() {
    try {
      final renalFactor = (_pkEgfrMlMin / 95.0).clamp(0.15, 1.35);
      final hepFactor = switch (_pkHepaticChildPugh) {
        'B' => 0.7,
        'C' => 0.45,
        _ => 1.0,
      };
      final clRatio = (renalFactor * 0.65 + hepFactor * 0.35).clamp(0.1, 1.4);
      MultiOrganPatientState.instance.nephroVitals.setManualValues(
        egfr: _pkEgfrMlMin,
        clearanceRatio: clRatio,
      );
    } catch (_) {
      // Safe no-op in isolated widget tests
    }
  }

  void _syncVitalsSnapshotToPatientState(TwinVitalsSnapshot v) {
    try {
      MultiOrganPatientState.instance.cardiacVitals.setHeartRate(v.hrBpm.toDouble());
      MultiOrganPatientState.instance.cardiacVitals.setBloodPressure(
        v.sbpMmHg.toDouble(),
        v.dbpMmHg.toDouble(),
      );
      MultiOrganPatientState.instance.cardiacVitals.setRespRate(v.rrBpm.toDouble());
      MultiOrganPatientState.instance.nephroVitals.setManualValues(ph: v.ph);
    } catch (_) {
      // Safe no-op in isolated widget tests
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThemeNotifier.paletteOf(context);
    final p = _effectiveProfile;
    final twin = DossierDrugTwinResolver.resolve(p);
    const accentColor = Color(0xFF00BFA5);

    final effectiveProfiles = widget.availableProfiles != null && widget.availableProfiles!.isNotEmpty
        ? () {
            final list = <MedicinePharmacologyProfile>[
              if (!widget.availableProfiles!.any((x) => x.id == p.id)) p,
              ...widget.availableProfiles!,
            ];
            final seen = <String>{};
            return list.where((prof) => seen.add(prof.id)).toList();
          }()
        : null;

    return ResearchCard(
      accent: accentColor,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header Bar ──────────────────────────────────────────────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: accentColor.withValues(alpha: 0.5)),
                ),
                child: const Icon(Icons.local_pharmacy_rounded, color: accentColor, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: accentColor.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: accentColor.withValues(alpha: 0.6)),
                          ),
                          child: const Text(
                            'CLINICAL & VETERINARY PHARMACOLOGY DOSSIER',
                            style: TextStyle(
                              color: accentColor,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF00E676).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'RESEARCH GRADE (MBBS / PHARM-D / DVM)',
                            style: TextStyle(
                              color: Color(0xFF00E676),
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (_isTestingUI)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFF9100).withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: const Color(0xFFFF9100)),
                            ),
                            child: const Text(
                              'TESTING MOCK DATA',
                              style: TextStyle(
                                color: Color(0xFFFF9100),
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (effectiveProfiles != null && effectiveProfiles.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: accentColor.withValues(alpha: 0.4)),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: p.id,
                            isDense: true,
                            dropdownColor: palette.panel,
                            icon: const Icon(Icons.arrow_drop_down, color: accentColor, size: 20),
                            style: TextStyle(color: palette.textPrimary, fontSize: 13, fontWeight: FontWeight.bold),
                            items: effectiveProfiles.map((prof) {
                              return DropdownMenuItem<String>(
                                value: prof.id,
                                child: Text(
                                  '${prof.specialty.icon} ${prof.genericName}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }).toList(),
                            onChanged: (newId) {
                              if (newId != null && widget.onProfileSelected != null) {
                                final selected = effectiveProfiles.firstWhere((x) => x.id == newId);
                                widget.onProfileSelected!(selected);
                              }
                            },
                          ),
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 6),
                      Text(
                        '${p.genericName} ${p.brandNames.isNotEmpty ? "(${p.brandNames.take(3).join(', ')})" : ""}',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ],
                    const SizedBox(height: 2),
                    Text(
                      '${p.chemicalClass} • IUPAC: ${p.iupacName}',
                      style: TextStyle(
                        color: palette.textMuted,
                        fontSize: 11.5,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Builder(
                      builder: (context) {
                        final guide = EditorialGuideLinker.resolveGuideForReaction(
                          '${p.id} ${p.genericName} ${p.chemicalClass}',
                        );
                        return OutlinedButton.icon(
                          key: const Key('dossier_read_monograph_button'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF00E5FF),
                            side: BorderSide(
                              color: const Color(0xFF00E5FF).withValues(alpha: 0.65),
                            ),
                            backgroundColor: const Color(0xFF00E5FF).withValues(alpha: 0.08),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          icon: const Icon(Icons.open_in_new_rounded, size: 14),
                          label: Text(
                            guide.slug == 'index'
                                ? '📖 Browse All 26 Monographs ↗'
                                : '📖 Read Full Peer-Reviewed Monograph ↗',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          onPressed: () => UrlService.launch(guide.url),
                        );
                      },
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(
                  _isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                  color: accentColor,
                  size: 26,
                ),
                tooltip: _isExpanded ? 'Collapse Medical Section' : 'Expand Medical Section',
                onPressed: () => setState(() => _isExpanded = !_isExpanded),
              ),
            ],
          ),

          // ── Quick Meta Badges Row ──────────────────────────────────────────────
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                decoration: BoxDecoration(
                  color: palette.scaffold,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: palette.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(p.specialty.icon, style: const TextStyle(fontSize: 12)),
                    const SizedBox(width: 5),
                    Text(
                      p.specialty.label,
                      style: TextStyle(color: palette.textPrimary, fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                decoration: BoxDecoration(
                  color: palette.scaffold,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: palette.border),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.hub_outlined, color: Color(0xFF00E5FF), size: 13),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          'Target: ${p.molecularTarget}',
                          style: const TextStyle(color: Color(0xFF00E5FF), fontSize: 11, fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (p.pdbAccession.isNotEmpty)
                Tooltip(
                  message: 'View 3D Macromolecular Structure on RCSB PDB (${p.pdbAccession})',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () {
                      final code = p.pdbAccession.split(RegExp(r'[\s/]+')).first;
                      UrlService.launch('https://www.rcsb.org/structure/$code');
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                      decoration: BoxDecoration(
                        color: palette.scaffold,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: palette.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.view_in_ar_rounded, color: Color(0xFFFFD600), size: 13),
                          const SizedBox(width: 5),
                          Text(
                            'PDB: ${p.pdbAccession}',
                            style: const TextStyle(color: Color(0xFFFFD600), fontSize: 11, fontFamily: 'monospace', fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.open_in_new_rounded, color: Color(0xFFFFD600), size: 10),
                        ],
                      ),
                    ),
                  ),
                ),
              for (final disc in p.targetDisciplines)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: accentColor.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    disc.label.split(' ').first,
                    style: const TextStyle(color: accentColor, fontSize: 10.5, fontWeight: FontWeight.w700),
                  ),
                ),
              OutlinedButton.icon(
                icon: const Icon(Icons.school_rounded, color: Color(0xFF00E676), size: 14),
                label: const Text(
                  'Export Ward Study Card & Anki',
                  style: TextStyle(color: Color(0xFF00E676), fontSize: 10.5, fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFF00E676), width: 0.9),
                  backgroundColor: const Color(0xFF00E676).withValues(alpha: 0.1),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  showDialog<void>(
                    context: context,
                    builder: (_) => StudyCardExportDialog(
                      title: '${p.genericName} Pharmacology Dossier',
                      subtitle: '${p.chemicalClass} • IUPAC: ${p.iupacName}',
                      presentation: p.therapeuticIndications,
                      ecgWaveformFindings:
                          'Molecular Target: ${p.molecularTarget} • PDB: ${p.pdbAccession.isNotEmpty ? p.pdbAccession : "N/A"}',
                      hemodynamics: p.absorptionAndDistribution,
                      mechanism: p.modeOfAction,
                      boardPearls: p.clinicalStaging,
                      contraindications: p.blackBoxWarning.isNotEmpty
                          ? '${p.blackBoxWarning}\n${p.contraindications}'
                          : p.contraindications,
                      firstLineManagement: p.downstreamSignaling,
                      citations: [
                        if (p.primaryDoi.isNotEmpty) 'DOI: ${p.primaryDoi}',
                        if (p.pubmedId.isNotEmpty) 'PubMed ID: ${p.pubmedId}',
                        'Goodman & Gilman\'s The Pharmacological Basis of Therapeutics (14th Ed)',
                        'FDA Approved Drug Labeling Database',
                      ],
                      disciplineBadge: 'PHARMACOLOGY & PHARM-D HIGH-YIELD',
                    ),
                  );
                },
              ),
            ],
          ),

          if (_isExpanded) ...[
            const SizedBox(height: 16),
            const Divider(color: Colors.white12, height: 1),
            const SizedBox(height: 12),

            // ── In-App Educational & Medical Disclaimer Banner ───────────────────
            _buildClinicalDisclaimerBanner(palette),
            const SizedBox(height: 10),

            // ── Verified Data Provenance Status Bar ───────────────────────────────
            _buildProvenanceStatusBar(context, p),
            const SizedBox(height: 10),

            // ── Domain of Applicability (DoA) Advisory ───────────────────────────
            DomainOfApplicabilityAdvisoryWidget(
              chemicalName: '${p.genericName} ${p.iupacName} ${p.chemicalClass}',
            ),
            const SizedBox(height: 12),

            // ── Cognitive Depth Switcher + PiP Dock Toggle ───────────────────────
            _buildCognitiveDepthAndPipBar(palette, accentColor),
            const SizedBox(height: 10),

            // ── Grounded "Ask This Drug" Inline Bar ──────────────────────────────
            _buildAskThisDrugBar(palette, p, accentColor),
            const SizedBox(height: 12),

            // ── Unified Picture-in-Picture (PiP) 3D Viewport Dock ───────────────
            if (_showPipDock) ...[
              _buildPipViewportDock(palette, p, twin),
              const SizedBox(height: 12),
            ],

            // ── Segmented Navigation Tabs ─────────────────────────────────────────
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(_tabs.length, (index) {
                  final tab = _tabs[index];
                  final isActive = _activeTabIndex == index;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      onTap: () => setState(() => _activeTabIndex = index),
                      borderRadius: BorderRadius.circular(6),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: isActive ? accentColor.withValues(alpha: 0.2) : palette.scaffold,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: isActive ? accentColor : palette.border,
                            width: isActive ? 1.5 : 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(tab.icon, size: 14, color: isActive ? accentColor : palette.textMuted),
                            const SizedBox(width: 6),
                            Text(
                              tab.title,
                              style: TextStyle(
                                color: isActive ? accentColor : palette.textSecondary,
                                fontSize: 11,
                                fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),

            const SizedBox(height: 14),

            // ── Tab Content Container ─────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: palette.scaffold.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: palette.border),
              ),
              child: _buildActiveTabContent(palette, p, twin),
            ),
            const SizedBox(height: 10),
            Text(
              'Trademarks & Nominative Fair Use: Commercial drug brand names cited herein are property of their respective trademark owners and used solely for academic identification under nominative fair use. Educational in-silico simulation only — not for medical diagnosis, prescribing, or clinical care.',
              style: TextStyle(
                color: palette.textMuted.withValues(alpha: 0.7),
                fontSize: 9.5,
                fontStyle: FontStyle.italic,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Tab Content Switcher ───────────────────────────────────────────────────

  Widget _buildActiveTabContent(dynamic palette, MedicinePharmacologyProfile p, DrugTwinSpec twin) {
    switch (_activeTabIndex) {
      case 0:
        return _buildIndicationsTab(palette, p, twin);
      case 1:
        return _buildSourceAndOriginTab(palette, p, twin);
      case 2:
        return _buildModeOfActionTab(palette, p, twin);
      case 3:
        return _buildAdmeTab(palette, p, twin);
      case 4:
        return _buildQuantumTsTab(palette, p, twin);
      case 5:
        return _buildToxicologyTab(palette, p, twin);
      case 6:
      default:
        return _buildEvidenceAndPearlsTab(palette, p, twin);
    }
  }

  // ── Tab 0: Indications & Clinical Use ──────────────────────────────────────

  Widget _buildIndicationsTab(dynamic palette, MedicinePharmacologyProfile p, DrugTwinSpec twin) {
    const greenColor = Color(0xFF00E676);
    final rawIndications = _splitItems(p.therapeuticIndications);
    final firstDoi = p.primaryDoi.trim();
    final firstPmid = p.pubmedId.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('1. Primary Therapeutic Indications & Organ-Twin Sync', Icons.flag_rounded),
        const SizedBox(height: 8),

        // Interactive Indication-to-Organ Sync Pills
        if (twin.indicationPresets.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: List.generate(twin.indicationPresets.length, (i) {
              final preset = twin.indicationPresets[i];
              final isSelected = _selectedIndicationIndex == i;
              return InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () {
                  setState(() {
                    _selectedIndicationIndex = i;
                    _highlightedOrgans = preset.targetOrgans;
                    _activeVitalsSnapshot = preset.vitals;
                  });
                  _syncVitalsSnapshotToPatientState(preset.vitals);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? greenColor.withValues(alpha: 0.22)
                        : palette.scaffold,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isSelected ? greenColor : palette.border,
                      width: isSelected ? 1.5 : 1.0,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isSelected ? Icons.my_location_rounded : Icons.touch_app_rounded,
                        size: 13,
                        color: isSelected ? greenColor : palette.textMuted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        preset.label,
                        style: TextStyle(
                          color: isSelected ? Colors.white : palette.textPrimary,
                          fontSize: 11,
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
          if (_activeVitalsSnapshot != null) ...[
            const SizedBox(height: 8),
            _buildVitalsRibbon(_activeVitalsSnapshot!, greenColor),
          ],
          const SizedBox(height: 10),
        ],

        _buildDepthCallout(
          palette: palette,
          foundational: 'Why this matters: ${p.genericName} targets ${p.molecularTarget} to treat the primary conditions below.',
          clinical: 'Clinical Staging & Dosing: ${p.clinicalStaging}',
          quantum: 'Target Engagement: ${p.engagementType.label} • Barrier Ea = ${p.activationBarrierKcalMol.toStringAsFixed(1)} kcal/mol (PDB: ${p.pdbAccession.isNotEmpty ? p.pdbAccession : "Predicted"})',
        ),
        const SizedBox(height: 10),

        _buildCardsGrid(
          children: rawIndications.map((ind) {
            final isVet = ind.toLowerCase().contains('veterinary') || ind.contains('🐾');
            final isHuman = ind.toLowerCase().contains('human');
            final color = isVet ? const Color(0xFF26A69A) : greenColor;
            final badge = isVet ? 'VETERINARY' : (isHuman ? 'HUMAN CLINICAL' : 'INDICATION');
            final icon = isVet ? Icons.pets_rounded : Icons.check_circle_outline_rounded;

            return _buildVisualTile(
              icon: icon,
              color: color,
              title: badge,
              data: ind,
              palette: palette,
            );
          }).toList(),
        ),
        const SizedBox(height: 14),

        // Dynamic Three.js WebGL Multi-Organ Physics Twin & Clinical Poster
        AnatomicalClinicalInfographicDiagram(
          palette: palette,
          medicineName: p.genericName,
          customOrganProfiles: twin.organProfiles,
          pharmacologyProfile: p,
          twinSpec: twin,
          highlightedOrgans: _highlightedOrgans,
          externalSelectedOrganIndex:
              _highlightedOrgans.isNotEmpty ? _highlightedOrgans.first : null,
          twinState: {
            'occupancy': _receptorOccupancy,
            'egfr': _pkEgfrMlMin,
            'dose': _pkDoseMultiplier,
            'cyp': _pkCypPhenotype,
            'hepatic': _pkHepaticChildPugh,
            'species': _pkSpecies,
            'toxicAlert': p.blackBoxWarning.isNotEmpty && !_antidoteAdministered,
            'antidoteActive': _antidoteAdministered,
            'heartRate': (_activeVitalsSnapshot?.hrBpm ?? 74).toDouble(),
            'respiratoryRate': (_activeVitalsSnapshot?.rrBpm ?? 16).toDouble(),
          },
        ),
        const SizedBox(height: 14),

        _sectionLabel('Clinical Staging & Line of Therapy', Icons.format_list_numbered_rounded),
        const SizedBox(height: 8),
        _buildVisualTile(
          icon: Icons.stairs_rounded,
          color: const Color(0xFF00BFA5),
          title: 'PROTOCOL & DOSING STRATIFICATION',
          data: p.clinicalStaging,
          citationBadge: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              if (firstDoi.isNotEmpty)
                _buildCitationChip(type: 'DOI', id: firstDoi, label: p.genericName),
              if (firstPmid.isNotEmpty)
                _buildCitationChip(type: 'PMID', id: firstPmid, label: p.genericName),
            ],
          ),
          palette: palette,
        ),
        if (p.clinicalGuidelines.isNotEmpty) ...[
          const SizedBox(height: 14),
          _sectionLabel('Key Consensus Guidelines', Icons.verified_rounded),
          const SizedBox(height: 8),
          _buildCardsGrid(
            children: p.clinicalGuidelines.map((guideline) {
              return _buildVisualTile(
                icon: Icons.verified_rounded,
                color: const Color(0xFF00E5FF),
                title: 'CONSENSUS GUIDELINE',
                data: guideline,
                citationBadge: _buildCitationChip(
                  type: 'CONSENSUS',
                  id: 'Guideline',
                  label: guideline,
                  url: 'https://scholar.google.com/scholar?q=${Uri.encodeComponent(guideline)}',
                ),
                palette: palette,
              );
            }).toList(),
          ),
        ],
      ],
    );
  }

  // ── Tab 1: Source & Origin ─────────────────────────────────────────────────

  Widget _buildSourceAndOriginTab(dynamic palette, MedicinePharmacologyProfile p, DrugTwinSpec twin) {
    final firstDoi = p.primaryDoi.trim();
    final firstPmid = p.pubmedId.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('2. Source, Discovery & Step-by-Step Structure Morphing', Icons.eco_rounded),
        const SizedBox(height: 10),
        _buildVisualTile(
          icon: Icons.eco_rounded,
          color: const Color(0xFF00E676),
          title: 'BOTANICAL & NATURAL ORIGIN',
          data: p.sourceAndOrigin,
          citationBadge: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              if (firstDoi.isNotEmpty)
                _buildCitationChip(type: 'DOI', id: firstDoi, label: '${p.genericName} Discovery & Synthesis'),
              if (firstPmid.isNotEmpty)
                _buildCitationChip(type: 'PMID', id: firstPmid, label: p.genericName),
            ],
          ),
          palette: palette,
        ),
        const SizedBox(height: 12),
        BotanicalSynthesisCycleDiagram(
          palette: palette,
          customSteps: twin.synthesisSteps,
          selectedStepIndex: _selectedSynthesisStep,
          onStepSelected: (idx) => setState(() => _selectedSynthesisStep = idx),
          title: 'INTERACTIVE SYNTHESIS MORPHING (${p.genericName.toUpperCase()})',
          primaryReference: '${p.genericName} Medicinal Chemistry Evolution',
          citations: [
            if (firstDoi.isNotEmpty)
              DiagramSourceCitation(label: p.genericName, type: 'DOI', identifier: firstDoi),
            if (firstPmid.isNotEmpty)
              DiagramSourceCitation(label: 'PubMed', type: 'PMID', identifier: firstPmid),
          ],
        ),
        const SizedBox(height: 14),
        _sectionLabel('Historical Discovery & Milestones', Icons.history_edu_rounded),
        const SizedBox(height: 8),
        _buildVisualTile(
          icon: Icons.history_edu_rounded,
          color: const Color(0xFFFFD54F),
          title: 'HISTORICAL MILESTONES',
          data: p.discoveryHistory,
          palette: palette,
        ),
        const SizedBox(height: 14),
        _sectionLabel('Synthetic Organic Chemistry Pathway', Icons.science_outlined),
        const SizedBox(height: 8),
        _buildVisualTile(
          icon: Icons.science_rounded,
          color: const Color(0xFF00E5FF),
          title: 'SYNTHESIS FLOWCHART',
          data: p.syntheticRoute,
          customChild: _buildFlowchart(p.syntheticRoute, color: const Color(0xFF00E5FF), palette: palette),
          palette: palette,
        ),
      ],
    );
  }

  // ── Tab 2: Mode of Action (MoA) ────────────────────────────────────────────

  Widget _buildModeOfActionTab(dynamic palette, MedicinePharmacologyProfile p, DrugTwinSpec twin) {
    const blueColor = Color(0xFF00E5FF);
    final pdbCode = p.pdbAccession.split(RegExp(r'[\s/]+')).first;
    final firstDoi = p.primaryDoi.trim();
    final firstPmid = p.pubmedId.trim();
    final occPct = (_receptorOccupancy * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('3. Molecular Target, 3D Pocket Contacts & Occupancy Twin', Icons.biotech_rounded),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: blueColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: blueColor.withValues(alpha: 0.4)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: blueColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.hub_rounded, color: blueColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Target: ${p.molecularTarget}',
                      style: const TextStyle(color: blueColor, fontSize: 13, fontWeight: FontWeight.w800),
                    ),
                    if (p.pdbAccession.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'PDB Crystallography Code: ${p.pdbAccession}',
                            style: TextStyle(color: palette.textMuted, fontSize: 11, fontFamily: 'monospace'),
                          ),
                          _buildCitationChip(
                            type: 'PDB',
                            id: pdbCode,
                            label: '${p.molecularTarget} PDB $pdbCode',
                          ),
                          if (firstDoi.isNotEmpty)
                            _buildCitationChip(
                              type: 'DOI',
                              id: firstDoi,
                              label: '${p.genericName} Structural Pharmacology',
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Live 3D Pocket Contacts + Receptor Occupancy Slider
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A).withValues(alpha: 0.75),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: blueColor.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'LIGAND-RECEPTOR OCCUPANCY & POCKET CONTACTS',
                    style: TextStyle(color: blueColor, fontSize: 11, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    '$occPct% Occupied',
                    style: const TextStyle(color: Color(0xFF00E676), fontSize: 11.5, fontFamily: 'monospace', fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              Slider(
                value: _receptorOccupancy,
                min: 0.0,
                max: 1.0,
                divisions: 20,
                activeColor: blueColor,
                label: '$occPct%',
                onChanged: (v) => setState(() => _receptorOccupancy = v),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: twin.pocketContacts.map((c) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: c.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: c.color.withValues(alpha: 0.45)),
                    ),
                    child: Text(
                      '${c.residue} • ${c.interactionType} (${c.distanceAngstrom.toStringAsFixed(1)} Å)',
                      style: TextStyle(color: c.color, fontSize: 10.5, fontFamily: 'monospace', fontWeight: FontWeight.w700),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),
        BiochemicalCascadeCycleDiagram(
          palette: palette,
          isAspirin: twin.archetype == DrugClassArchetype.salicylateNsaid,
          customNodes: twin.cascadeNodes,
          drugName: p.genericName,
          receptorOccupancy: _receptorOccupancy,
          secondMessengerName: twin.secondMessengerName,
          primaryReference: '${p.genericName} Target Cascade',
          citations: [
            if (firstDoi.isNotEmpty) DiagramSourceCitation(label: p.genericName, type: 'DOI', identifier: firstDoi),
            if (pdbCode.isNotEmpty) DiagramSourceCitation(label: 'Pocket Crystal', type: 'PDB', identifier: pdbCode),
          ],
        ),
        const SizedBox(height: 14),
        _sectionLabel('Mechanism of Action (MoA)', Icons.lock_open_rounded),
        const SizedBox(height: 8),
        _buildVisualTile(
          icon: Icons.account_tree_rounded,
          color: blueColor,
          title: 'PATHWAY FLOWCHART',
          data: p.modeOfAction,
          customChild: _buildFlowchart(p.modeOfAction, color: blueColor, palette: palette),
          citationBadge: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              if (firstDoi.isNotEmpty)
                _buildCitationChip(type: 'DOI', id: firstDoi, label: p.genericName),
              if (firstPmid.isNotEmpty)
                _buildCitationChip(type: 'PMID', id: firstPmid, label: p.genericName),
            ],
          ),
          palette: palette,
        ),
        const SizedBox(height: 14),
        _sectionLabel('Downstream Cellular & Biochemical Cascade', Icons.account_tree_rounded),
        const SizedBox(height: 8),
        _buildVisualTile(
          icon: Icons.bubble_chart_rounded,
          color: const Color(0xFF80D8FF),
          title: 'BIOCHEMICAL CASCADE',
          data: p.downstreamSignaling,
          customChild: _buildFlowchart(p.downstreamSignaling, color: const Color(0xFF80D8FF), palette: palette),
          palette: palette,
        ),
        const SizedBox(height: 18),
        _sectionLabel('Antimicrobial Resistance (AMR) & Split-Screen DDI Sandbox', Icons.splitscreen_rounded),
        const SizedBox(height: 8),
        _buildSplitScreenDdiSection(palette, p),
      ],
    );
  }

  // ── Tab 3: ADME & Species Pharmacology ─────────────────────────────────────

  Widget _buildAdmeTab(dynamic palette, MedicinePharmacologyProfile p, DrugTwinSpec twin) {
    const orangeColor = Color(0xFFFF9100);
    final firstDoi = p.primaryDoi.trim();
    final firstPmid = p.pubmedId.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('4. Inline Bedside PK Simulator & Comparative Species Profile', Icons.pets_rounded),
        const SizedBox(height: 10),

        // Inline Bedside PK & Organ-Clearance Controls
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A).withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: orangeColor.withValues(alpha: 0.4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'BEDSIDE PK & ORGAN-CLEARANCE SIMULATOR',
                style: TextStyle(color: orangeColor, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.4),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dose Multiplier: ${_pkDoseMultiplier.toStringAsFixed(2)}x',
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontFamily: 'monospace'),
                        ),
                        Slider(
                          value: _pkDoseMultiplier,
                          min: 0.25,
                          max: 3.0,
                          divisions: 11,
                          activeColor: orangeColor,
                          onChanged: (v) => setState(() => _pkDoseMultiplier = v),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'eGFR (Renal): ${_pkEgfrMlMin.round()} mL/min',
                          style: const TextStyle(color: Color(0xFF00E5FF), fontSize: 11, fontFamily: 'monospace'),
                        ),
                        Slider(
                          value: _pkEgfrMlMin,
                          min: 15.0,
                          max: 120.0,
                          divisions: 21,
                          activeColor: const Color(0xFF00E5FF),
                          onChanged: (v) {
                            setState(() => _pkEgfrMlMin = v);
                            _syncNephroClearanceToPatientState();
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Species:', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600)),
                  for (final sp in const ['Human', 'Canine', 'Feline', 'Equine'])
                    ChoiceChip(
                      label: Text(sp, style: const TextStyle(fontSize: 10.5)),
                      selected: _pkSpecies == sp,
                      selectedColor: orangeColor.withValues(alpha: 0.3),
                      onSelected: (_) => setState(() => _pkSpecies = sp),
                    ),
                  const SizedBox(width: 6),
                  const Text('CYP450:', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600)),
                  for (final cyp in const ['PM', 'IM', 'EM', 'UM'])
                    ChoiceChip(
                      label: Text(cyp, style: const TextStyle(fontSize: 10.5, fontFamily: 'monospace')),
                      selected: _pkCypPhenotype == cyp,
                      selectedColor: const Color(0xFF00E5FF).withValues(alpha: 0.3),
                      onSelected: (_) => setState(() => _pkCypPhenotype = cyp),
                    ),
                  const SizedBox(width: 6),
                  const Text('Hepatic:', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600)),
                  for (final cp in const ['A', 'B', 'C'])
                    ChoiceChip(
                      label: Text('Child-Pugh $cp', style: const TextStyle(fontSize: 10.5)),
                      selected: _pkHepaticChildPugh == cp,
                      selectedColor: const Color(0xFFBA68C8).withValues(alpha: 0.3),
                      onSelected: (_) {
                        setState(() => _pkHepaticChildPugh = cp);
                        _syncNephroClearanceToPatientState();
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Dynamic 48h PK Plasma Concentration Curve
        PkPlasmaCurveDiagram(
          palette: palette,
          halfLifeHours: p.eliminationHalfLifeHours,
          doseMultiplier: _pkDoseMultiplier,
          egfrMlMin: _pkEgfrMlMin,
          hepaticChildPugh: _pkHepaticChildPugh,
          cypPhenotype: _pkCypPhenotype,
          species: _pkSpecies,
          mec: twin.mec,
          mtc: twin.mtc,
          cMaxBase: twin.cMaxBase,
          tMaxHours: twin.tMaxHours,
          unit: twin.concentrationUnit,
          drugName: p.genericName,
          primaryReference: twin.admePrimaryReference,
          citations: twin.admeCitations,
        ),
        const SizedBox(height: 12),

        // 4-Quadrant ADME Infographic
        _buildCardsGrid(
          minCardWidth: 240,
          children: [
            _buildVisualTile(
              icon: Icons.call_received_rounded,
              color: orangeColor,
              title: 'ABSORPTION [A]',
              data: p.absorptionAndDistribution,
              palette: palette,
            ),
            _buildVisualTile(
              icon: Icons.alt_route_rounded,
              color: const Color(0xFFFFAB40),
              title: 'DISTRIBUTION [D]',
              data: p.absorptionAndDistribution,
              palette: palette,
            ),
            _buildVisualTile(
              icon: Icons.biotech_rounded,
              color: const Color(0xFFFF6D00),
              title: 'METABOLISM [M]',
              data: p.metabolismAndElimination,
              palette: palette,
            ),
            _buildVisualTile(
              icon: Icons.call_made_rounded,
              color: const Color(0xFFFFAB00),
              title: 'EXCRETION [E]',
              data: p.metabolismAndElimination,
              palette: palette,
            ),
          ],
        ),

        const SizedBox(height: 12),
        AdmeOrganFlowDiagram(
          palette: palette,
          customStages: twin.admeStages,
          primaryReference: twin.admePrimaryReference,
          citations: twin.admeCitations,
        ),
        const SizedBox(height: 14),

        // Comparative Species Warning Box
        _buildWarningBox(
          p.comparativeSpeciesPharmacology,
          title: 'Comparative Species Risks (MBBS vs. DVM Critical Alert)',
          icon: Icons.pets_rounded,
          palette: palette,
        ),
        if (firstDoi.isNotEmpty || firstPmid.isNotEmpty) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (firstDoi.isNotEmpty)
                  _buildCitationChip(type: 'DOI', id: firstDoi, label: p.genericName),
                if (firstPmid.isNotEmpty)
                  _buildCitationChip(type: 'PMID', id: firstPmid, label: p.genericName),
              ],
            ),
          ),
        ],
        const SizedBox(height: 18),
        _sectionLabel('Interactive Pharmacogenomics Mutator & Barrier Shift', Icons.biotech_rounded),
        const SizedBox(height: 8),
        _buildPharmacogenomicsSection(palette, p),
      ],
    );
  }

  // ── Tab 4: Quantum TS & Residues ───────────────────────────────────────────

  Widget _buildQuantumTsTab(dynamic palette, MedicinePharmacologyProfile p, DrugTwinSpec twin) {
    const purpleColor = Color(0xFF7C4DFF);
    final isNonCovalent = p.engagementType == TargetEngagementType.nonCovalentReceptorBinding;

    final rawResidues = isNonCovalent
        ? (p.activeSitePocketResidues ?? p.catalyticResidues)
        : p.catalyticResidues;
    final residues = rawResidues
        .split(RegExp(r'[,;]\s*'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final mutatedDeltaEa = _mutatedResidues.length * 3.4;
    final baseEa = p.activationBarrierKcalMol;
    final effectiveEa = baseEa + mutatedDeltaEa;
    final baseDeltaG = p.bindingFreeEnergyDeltaGKcalMol ?? -11.8;
    final effectiveDeltaG = baseDeltaG + (_mutatedResidues.length * 2.1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel(
          isNonCovalent
              ? '5. Non-Covalent Pocket Binding & In-Silico Alanine Scanning'
              : '5. Quantum Reaction, Activation Barrier & In-Silico Alanine Scanning',
          Icons.science_rounded,
        ),
        const SizedBox(height: 10),

        // Energy / Binding affinity card
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: (mutatedDeltaEa > 0 ? Colors.amberAccent : purpleColor).withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: (mutatedDeltaEa > 0 ? Colors.amberAccent : purpleColor).withValues(alpha: 0.45),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: purpleColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  isNonCovalent ? Icons.auto_awesome_rounded : Icons.bolt_rounded,
                  color: purpleColor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isNonCovalent
                          ? 'Target Binding Free Energy (ΔG_bind)'
                          : 'Activation Barrier (Ea)',
                      style: const TextStyle(color: purpleColor, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isNonCovalent
                          ? '${effectiveDeltaG.toStringAsFixed(1)} kcal/mol${_mutatedResidues.isNotEmpty ? " (Mutated +${(_mutatedResidues.length * 2.1).toStringAsFixed(1)})" : ""}'
                          : '${effectiveEa.toStringAsFixed(1)} kcal/mol${mutatedDeltaEa > 0 ? " (+${mutatedDeltaEa.toStringAsFixed(1)} Ala Scan)" : ""}',
                      style: TextStyle(
                        color: mutatedDeltaEa > 0 ? Colors.amberAccent : palette.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        fontFamily: 'monospace',
                      ),
                    ),
                    if (isNonCovalent && p.bindingAffinityKiOrIc50 != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Affinity: ${p.bindingAffinityKiOrIc50}',
                        style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 10, fontFamily: 'monospace'),
                      ),
                    ],
                  ],
                ),
              ),
              if (p.pdbAccession.isNotEmpty)
                _buildCitationChip(
                  type: 'PDB',
                  id: p.pdbAccession.split(RegExp(r'[\s/]+')).first,
                  label: 'RCSB PDB Pocket Structure',
                ),
            ],
          ),
        ),

        if (_complexityMode == DossierComplexityMode.quantum) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: purpleColor.withValues(alpha: 0.4)),
            ),
            child: Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                Text(
                  'ΔH‡: ${twin.deltaHKcalMol.toStringAsFixed(2)} kcal/mol',
                  style: const TextStyle(color: Color(0xFF00E5FF), fontSize: 11, fontFamily: 'monospace', fontWeight: FontWeight.w700),
                ),
                Text(
                  'ΔS‡: ${twin.deltaSCalMolK.toStringAsFixed(1)} cal/(mol·K)',
                  style: const TextStyle(color: Color(0xFF00E676), fontSize: 11, fontFamily: 'monospace', fontWeight: FontWeight.w700),
                ),
                Text(
                  'PDB RMSD: ${twin.pdbRmsdAngstrom.toStringAsFixed(2)} Å',
                  style: const TextStyle(color: Colors.amberAccent, fontSize: 11, fontFamily: 'monospace', fontWeight: FontWeight.w700),
                ),
                Text(
                  'MLIP Ensemble σ: ±${twin.mlipUncertaintySigma.toStringAsFixed(2)} kcal/mol',
                  style: const TextStyle(color: Color(0xFFB388FF), fontSize: 11, fontFamily: 'monospace', fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 14),

        // Reaction Coordinate Energy Diagram (always visible for Alanine scan feedback!)
        ReactionCoordinateEnergyDiagram(
          palette: palette,
          eaKcalMol: baseEa,
          mutatedDeltaEa: mutatedDeltaEa,
          reactantsLabel: twin.reactantsLabel,
          tsLabel: twin.tsLabel,
          productsLabel: twin.productsLabel,
          primaryReference: '${p.genericName} Potential Energy Surface',
          citations: twin.admeCitations,
        ),

        if (isNonCovalent) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF334155)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.water_drop_rounded, size: 16, color: Color(0xFF38BDF8)),
                    SizedBox(width: 8),
                    Text(
                      'Henderson-Hasselbalch Plasma pH 7.4 Ionization State',
                      style: TextStyle(color: Color(0xFF38BDF8), fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'pKa: ${p.pKa?.toStringAsFixed(1) ?? "9.4"}',
                      style: TextStyle(color: palette.textPrimary, fontSize: 12, fontFamily: 'monospace'),
                    ),
                    Text(
                      'Ionized @ pH 7.4: ${p.ionizedFractionAtPh74 != null ? "${p.ionizedFractionAtPh74!.toStringAsFixed(1)}%" : ">98%"}',
                      style: const TextStyle(color: Color(0xFF4ADE80), fontSize: 12, fontFamily: 'monospace', fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                if (p.pharmaceuticalSaltForm != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Salt Form: ${p.pharmaceuticalSaltForm}',
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
        ],

        const SizedBox(height: 14),

        // Interactive In-Silico Alanine Scanning Residue Chips
        _sectionLabel(
          'In-Silico Alanine Scanning (Tap Residue to Toggle WT ↔ Ala Mutant)',
          Icons.scatter_plot_rounded,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: residues.map((res) {
            final isMutated = _mutatedResidues.contains(res);
            return InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () {
                setState(() {
                  if (isMutated) {
                    _mutatedResidues.remove(res);
                  } else {
                    _mutatedResidues.add(res);
                  }
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: (isMutated ? Colors.amberAccent : purpleColor).withValues(alpha: isMutated ? 0.22 : 0.15),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: (isMutated ? Colors.amberAccent : purpleColor).withValues(alpha: isMutated ? 0.9 : 0.5),
                    width: isMutated ? 1.6 : 1.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isMutated ? Icons.warning_amber_rounded : Icons.hub_rounded,
                      size: 14,
                      color: isMutated ? Colors.amberAccent : purpleColor,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isMutated ? '$res → Ala (Mutant)' : res,
                      style: TextStyle(
                        color: isMutated ? Colors.amberAccent : const Color(0xFFD1C4E9),
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
        if (_mutatedResidues.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.amberAccent.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.4)),
            ),
            child: Text(
              'Alanine Scan Impact (${_mutatedResidues.join(", ")} → Ala): Loss of ${_mutatedResidues.length} critical H-bond/polar contact(s), raising activation barrier by +${mutatedDeltaEa.toStringAsFixed(1)} kcal/mol and destabilizing the transition state.',
              style: const TextStyle(color: Colors.amberAccent, fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ),
        ],

        const SizedBox(height: 14),

        // TS Description
        _sectionLabel('Transition State Quantum Mechanism', Icons.timeline_rounded),
        const SizedBox(height: 8),
        _buildVisualTile(
          icon: Icons.timeline_rounded,
          color: const Color(0xFFB388FF),
          title: 'QUANTUM MECHANISM',
          data: p.transitionStateDescription,
          palette: palette,
        ),
        const SizedBox(height: 18),
        _sectionLabel('WebXR Immersive Anatomy (VR)', Icons.vrpano_rounded),
        const SizedBox(height: 8),
        _buildWebXrSection(palette),
      ],
    );
  }

  // ── Tab 5: Toxicology & Emergency Rescue ───────────────────────────────────

  Widget _buildToxicologyTab(dynamic palette, MedicinePharmacologyProfile p, DrugTwinSpec twin) {
    final firstDoi = p.primaryDoi.trim();
    final firstPmid = p.pubmedId.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (p.blackBoxWarning.isNotEmpty) ...[
          _buildWarningBox(
            p.blackBoxWarning,
            title: 'FDA / EMA BLACK BOX WARNING',
            icon: Icons.report_problem_rounded,
            palette: palette,
          ),
          if (firstDoi.isNotEmpty || firstPmid.isNotEmpty) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (firstDoi.isNotEmpty)
                    _buildCitationChip(type: 'DOI', id: firstDoi, label: '${p.genericName} Boxed Warning'),
                  if (firstPmid.isNotEmpty)
                    _buildCitationChip(type: 'PMID', id: firstPmid, label: p.genericName),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
        ],

        // 100% Drug-Matched Toxicology Progression & Rescue Diagram
        ToxicologyBiphasicCycleDiagram(
          palette: palette,
          diagramTitle: twin.toxicologyDiagramTitle,
          phase1: twin.toxPhase1,
          phase2: twin.toxPhase2,
          rescue: twin.toxRescue,
          primaryReference: twin.toxicologyPrimaryRef,
          citations: twin.toxicologyCitations,
          antidoteAdministered: _antidoteAdministered,
        ),
        const SizedBox(height: 14),

        _sectionLabel('6. Contraindications & Drug-Drug Interactions (DDI)', Icons.do_not_disturb_on_rounded),
        const SizedBox(height: 8),
        _buildVisualTile(
          icon: Icons.do_not_disturb_on_rounded,
          color: const Color(0xFFFF5252),
          title: 'CONTRAINDICATIONS',
          data: p.contraindications,
          citationBadge: _buildCitationChip(
            type: 'FDA',
            id: p.genericName.split(' ').first,
            label: 'FDA Prescribing Information & Contraindications',
          ),
          palette: palette,
        ),

        const SizedBox(height: 14),

        _sectionLabel('Adverse Drug Reactions (ADR) & Toxicity Profile', Icons.health_and_safety_rounded),
        const SizedBox(height: 8),
        _buildVisualTile(
          icon: Icons.medical_services_rounded,
          color: const Color(0xFFFF1744),
          title: 'ADVERSE EFFECTS',
          data: p.adverseEffectsAndToxicity,
          citationBadge: firstPmid.isNotEmpty
              ? _buildCitationChip(type: 'PMID', id: firstPmid, label: '${p.genericName} Safety Ledger')
              : null,
          palette: palette,
        ),

        const SizedBox(height: 14),

        _sectionLabel('Antidote, Reversal Agents & Emergency Rescue', Icons.medication_liquid_rounded),
        const SizedBox(height: 8),
        _buildVisualTile(
          icon: Icons.medication_liquid_rounded,
          color: const Color(0xFF00E676),
          title: 'EMERGENCY RESCUE PROTOCOL',
          data: p.antidoteAndRescue,
          citationBadge: firstDoi.isNotEmpty
              ? _buildCitationChip(type: 'DOI', id: firstDoi, label: '${p.genericName} Antidote Protocol')
              : null,
          palette: palette,
        ),
        const SizedBox(height: 18),
        _sectionLabel('Interactive OSCE Emergency Simulation & 1-Tap Antidote Rescue', Icons.emergency_rounded),
        const SizedBox(height: 8),
        _buildOsceRescueSection(palette, p, twin),
      ],
    );
  }

  // ── Tab 6: Evidence & High-Yield Pearls ─────────────────────────────────────

  Widget _buildEvidenceAndPearlsTab(dynamic palette, MedicinePharmacologyProfile p, DrugTwinSpec twin) {
    final totalPearls = p.highYieldExamPearls.length;
    final masteredCount = _sm2Ratings.values.where((r) => r >= 3).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: _sectionLabel('7. High-Yield Board Exam & Clinical Practice Pearls', Icons.school_rounded),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (totalPearls > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00E676).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.45)),
                    ),
                    child: Text(
                      'SM-2 Mastery: $masteredCount/$totalPearls',
                      style: const TextStyle(color: Color(0xFF00E676), fontSize: 10.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Blur-to-Reveal Study Mode', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                  avatar: Icon(
                    _blurStudyMode ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                    size: 14,
                    color: _blurStudyMode ? Colors.amberAccent : const Color(0xFF00E5FF),
                  ),
                  selected: _blurStudyMode,
                  selectedColor: Colors.amberAccent.withValues(alpha: 0.2),
                  onSelected: (val) => setState(() {
                    _blurStudyMode = val;
                    if (!val) _revealedPearlIndices.clear();
                  }),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (int idx = 0; idx < p.highYieldExamPearls.length; idx++) ...[
          _buildStudyPearlCard(palette, idx, p.highYieldExamPearls[idx]),
        ],

        const SizedBox(height: 14),

        _sectionLabel('Primary Peer-Reviewed Evidence & Native Literature Reader', Icons.menu_book_rounded),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            if (p.primaryDoi.isNotEmpty)
              Tooltip(
                message: 'Open ${p.genericName} inside Native Multi-Source Article Reader (DOI: ${p.primaryDoi})',
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => _openNativeArticleReader(
                    p,
                    badgeTitle: 'Primary DOI: ${p.primaryDoi}',
                    externalUrl: 'https://doi.org/${p.primaryDoi}',
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00E5FF).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.verified_rounded, color: Color(0xFF00E5FF), size: 14),
                        const SizedBox(width: 6),
                        Text(
                          'Primary DOI: ${p.primaryDoi}',
                          style: TextStyle(color: palette.textPrimary, fontSize: 11, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.menu_book_rounded, size: 12, color: Color(0xFF00E5FF)),
                      ],
                    ),
                  ),
                ),
              ),
            if (p.pubmedId.isNotEmpty)
              Tooltip(
                message: 'Open ${p.genericName} inside Native Multi-Source Article Reader (PMID: ${p.pubmedId})',
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => _openNativeArticleReader(
                    p,
                    badgeTitle: 'PubMed ID: PMID: ${p.pubmedId}',
                    externalUrl: 'https://pubmed.ncbi.nlm.nih.gov/${p.pubmedId}/',
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00E676).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.local_library_rounded, color: Color(0xFF00E676), size: 14),
                        const SizedBox(width: 6),
                        Text(
                          'PubMed ID: PMID: ${p.pubmedId}',
                          style: TextStyle(color: palette.textPrimary, fontSize: 11, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.menu_book_rounded, size: 12, color: Color(0xFF00E676)),
                      ],
                    ),
                  ),
                ),
              ),
            _buildCitationChip(
              type: 'FDA',
              id: p.genericName.split(' ').first,
              label: 'FDA Orange Book / AccessData Approved Products',
            ),
            if (p.pdbAccession.isNotEmpty)
              _buildCitationChip(
                type: 'PDB',
                id: p.pdbAccession.split(RegExp(r'[\s/]+')).first,
                label: 'RCSB Protein Data Bank Entry',
              ),
          ],
        ),

        if (p.citations.isNotEmpty) ...[
          const SizedBox(height: 16),
          _sectionLabel('Comprehensive Verified Citation Ledger', Icons.verified_user_rounded),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.scaffold,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: p.citations.map((c) {
                final title = c['title'] ?? '';
                final journal = c['journal'] ?? '';
                final doi = c['doi'] ?? '';
                final pmid = c['pmid'] ?? '';
                final url = c['url'] ?? (doi.isNotEmpty ? 'https://doi.org/$doi' : null);

                return Padding(
                  padding: const EdgeInsets.only(bottom: 8.0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.bookmark_added_rounded, size: 14, color: Color(0xFF00E676)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (journal.isNotEmpty)
                              Text(
                                journal,
                                style: TextStyle(
                                  color: palette.textMuted,
                                  fontSize: 10.5,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Wrap(
                        spacing: 4,
                        children: [
                          if (doi.isNotEmpty)
                            _buildCitationChip(
                              type: 'DOI',
                              id: doi,
                              label: title,
                              url: url,
                              onNativeOpen: () => _openNativeArticleReader(
                                p,
                                badgeTitle: '$title (DOI: $doi)',
                                externalUrl: url ?? 'https://doi.org/$doi',
                              ),
                            ),
                          if (pmid.isNotEmpty)
                            _buildCitationChip(
                              type: 'PMID',
                              id: pmid,
                              label: title,
                              onNativeOpen: () => _openNativeArticleReader(
                                p,
                                badgeTitle: '$title (PMID: $pmid)',
                                externalUrl: 'https://pubmed.ncbi.nlm.nih.gov/$pmid/',
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ],
    );
  }

  // ── Infographic Helper Widgets ─────────────────────────────────────────────

  Widget _buildCitationChip({
    required String type, // 'PMID', 'DOI', 'PDB', 'FDA', 'GUIDELINE'
    required String id,
    required String label,
    String? url,
    VoidCallback? onNativeOpen,
  }) {
    final targetUrl = url ??
        switch (type.toUpperCase()) {
          'PMID' => 'https://pubmed.ncbi.nlm.nih.gov/$id/',
          'DOI' => 'https://doi.org/$id',
          'PDB' => 'https://www.rcsb.org/structure/$id',
          'FDA' => 'https://www.accessdata.fda.gov/scripts/cder/daf/',
          _ => 'https://scholar.google.com/scholar?q=${Uri.encodeComponent("$label $id")}',
        };

    return Tooltip(
      message: 'Verify on official peer-reviewed database: $label ($type: $id)',
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onNativeOpen ?? () => UrlService.launch(targetUrl),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
          decoration: BoxDecoration(
            color: const Color(0xFF00E5FF).withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.45)),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 200),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.verified_rounded, size: 11, color: Color(0xFF00E676)),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    '$type: $id',
                    style: const TextStyle(
                      color: Color(0xFF00E5FF),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'monospace',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.open_in_new_rounded, size: 10, color: Colors.white70),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVisualTile({
    required IconData icon,
    required Color color,
    required String title,
    required String data,
    Widget? customChild,
    String? badge,
    Widget? citationBadge,
    required dynamic palette,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(icon, color: color, size: 14),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: Text(
                      title,
                      style: TextStyle(
                        color: color,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.3,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: color.withValues(alpha: 0.5)),
                      ),
                      child: Text(
                        badge,
                        style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ],
              ),
              ?citationBadge,
            ],
          ),
          const SizedBox(height: 8),
          customChild ?? _bodyText(data, palette),
        ],
      ),
    );
  }

  Widget _buildWarningBox(
    String text, {
    String title = 'BLACK BOX WARNING',
    IconData icon = Icons.report_problem_rounded,
    required dynamic palette,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.7), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: Colors.redAccent, size: 18),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.redAccent,
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            text,
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 12,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFlowchartStep(
    String step, {
    required Color color,
    int? stepNumber,
    IconData? icon,
    required dynamic palette,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (stepNumber != null) ...[
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
              ),
              child: Text(
                '$stepNumber',
                style: const TextStyle(color: Colors.black87, fontSize: 9.5, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 6),
          ] else if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              step.trim(),
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFlowchart(String rawText, {required Color color, required dynamic palette}) {
    final parts = rawText
        .split(RegExp(r'\s*(?:->|→)\s*'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    if (parts.length <= 1) {
      return _bodyText(rawText, palette);
    }

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (int i = 0; i < parts.length; i++) ...[
          _buildFlowchartStep(
            parts[i],
            color: color,
            stepNumber: i + 1,
            palette: palette,
          ),
          if (i < parts.length - 1)
            Icon(Icons.arrow_forward_rounded, color: color, size: 14),
        ],
      ],
    );
  }

  List<String> _splitItems(String text) {
    return text
        .split(RegExp(r'(?:•|\n|\r\n)\s*'))
        .map((s) => s.replaceAll(RegExp(r'^\s*[-*•]\s*'), '').trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  Widget _buildCardsGrid({
    required List<Widget> children,
    double minCardWidth = 260,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = (constraints.maxWidth / minCardWidth).floor().clamp(1, 4);
        if (crossAxisCount == 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          );
        }
        final itemWidth = (constraints.maxWidth - (crossAxisCount - 1) * 8) / crossAxisCount - 1;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: children.map((c) => SizedBox(width: itemWidth, child: c)).toList(),
        );
      },
    );
  }

  Widget _sectionLabel(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 14, color: const Color(0xFF00BFA5)),
        const SizedBox(width: 6),
        Text(
          title,
          style: const TextStyle(
            color: Color(0xFF00BFA5),
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
        ),
      ],
    );
  }

  Widget _bodyText(String text, dynamic palette) {
    return Text(
      text,
      style: TextStyle(
        color: palette.textPrimary,
        fontSize: 12,
        height: 1.45,
      ),
    );
  }

  // ── In-App Educational & Medical Disclaimer Banner ─────────────────────────
  Widget _buildClinicalDisclaimerBanner(dynamic palette) {
    const amberColor = Color(0xFFFFB300);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: amberColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: amberColor.withValues(alpha: 0.4),
          width: 1.0,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            color: amberColor,
            size: 16,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Educational Simulation Only — Not for Clinical Diagnosis, Prescribing, or Patient Care.',
              style: TextStyle(
                color: amberColor.withValues(alpha: 0.95),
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

  // ── Data Provenance Status Bar & Modal Ledger ─────────────────────────────
  Widget _buildProvenanceStatusBar(BuildContext context, MedicinePharmacologyProfile profile) {
    final verifiedCount = profile.verifiedSources.length;
    final hasPdb = profile.verifiedSources.any((s) => s.repositoryType == VerifiedRepositoryType.rcsbPdb);
    final hasPubMed = profile.verifiedSources.any((s) => s.repositoryType == VerifiedRepositoryType.pubmed);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0D1B2A).withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.verified_user_rounded, color: Color(0xFF00E676), size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: const TextStyle(fontSize: 12, color: Colors.white70),
                children: [
                  const TextSpan(text: 'Verified Data Provenance: '),
                  TextSpan(
                    text: '$verifiedCount Primary Sources ',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                  TextSpan(
                    text: '(${hasPubMed ? "PubMed • " : ""}${hasPdb ? "RCSB PDB • " : ""}CrossRef)',
                    style: const TextStyle(color: Color(0xFF00E676)),
                  ),
                ],
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton.icon(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              visualDensity: VisualDensity.compact,
              backgroundColor: Colors.white.withValues(alpha: 0.05),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            ),
            icon: const Icon(Icons.account_tree_outlined, size: 14, color: Colors.cyanAccent),
            label: const Text('View Source Ledger', style: TextStyle(fontSize: 11, color: Colors.cyanAccent)),
            onPressed: () => _showSourceLedgerModal(context, profile),
          ),
        ],
      ),
    );
  }

  void _showSourceLedgerModal(BuildContext context, MedicinePharmacologyProfile profile) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0A0F1D),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: Color(0xFF1E293B)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.verified_rounded, color: Color(0xFF00E676), size: 24),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Data Origin & Verification Ledger (${profile.genericName})',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white54),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'All facts, transition states, active-site residues, and clinical lines are retrieved exclusively from indexed, peer-reviewed, and regulatory databases.',
                style: TextStyle(fontSize: 12, color: Colors.white60),
              ),
              const Divider(color: Color(0xFF1E293B), height: 24),
              Expanded(
                child: ListView.separated(
                  itemCount: profile.verifiedSources.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, idx) {
                    final src = profile.verifiedSources[idx];
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF131D31),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              _buildRepositoryTag(src.repositoryType),
                              const SizedBox(width: 8),
                              if (src.isPeerReviewed)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.green.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    'PEER-REVIEWED',
                                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF00E676)),
                                  ),
                                ),
                              const Spacer(),
                              if (src.citationCount != null)
                                Text(
                                  '${src.citationCount} Citations',
                                  style: const TextStyle(fontSize: 11, color: Colors.white54),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            src.title,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${src.journalOrSource} (${src.publicationYear})',
                            style: const TextStyle(fontSize: 11, color: Colors.white70),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if (src.doi != null)
                                _buildActionBadge('DOI: ${src.doi}', src.url),
                              if (src.pmid != null)
                                _buildActionBadge('PMID: ${src.pmid}', 'https://pubmed.ncbi.nlm.nih.gov/${src.pmid}/'),
                              if (src.pdbId != null)
                                _buildActionBadge('PDB: ${src.pdbId}', 'https://www.rcsb.org/structure/${src.pdbId}'),
                              if (src.regulatoryCode != null)
                                _buildActionBadge('REG: ${src.regulatoryCode}', src.url),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRepositoryTag(VerifiedRepositoryType type) {
    Color color;
    String label;
    switch (type) {
      case VerifiedRepositoryType.pubmed:
        color = const Color(0xFF0288D1);
        label = 'NCBI PubMed';
        break;
      case VerifiedRepositoryType.crossref:
        color = const Color(0xFFFF9800);
        label = 'CrossRef Registry';
        break;
      case VerifiedRepositoryType.rcsbPdb:
        color = const Color(0xFFAB47BC);
        label = 'RCSB Protein Data Bank';
        break;
      case VerifiedRepositoryType.fdaAccessData:
        color = const Color(0xFF26A69A);
        label = 'FDA Regulatory Label';
        break;
      case VerifiedRepositoryType.emaEpar:
        color = const Color(0xFF3F51B5);
        label = 'EMA EPAR Record';
        break;
      case VerifiedRepositoryType.openAlex:
        color = const Color(0xFF00ACC1);
        label = 'OpenAlex Scholarly';
        break;
      case VerifiedRepositoryType.textbookBenchmark:
        color = const Color(0xFF8D6E63);
        label = 'Pharmacology Benchmark';
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
      child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color)),
    );
  }

  Widget _buildActionBadge(String label, String url) {
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: () => UrlService.launch(url),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
        decoration: BoxDecoration(
          color: const Color(0xFF00E5FF).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.45)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: Color(0xFF00E5FF),
                fontFamily: 'monospace',
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.open_in_new_rounded, size: 10, color: Color(0xFF00E5FF)),
          ],
        ),
      ),
    );
  }

  // ── Synced Clinical Decision & Education Engine Integrations ───────────────

  Widget _buildSplitScreenDdiSection(dynamic palette, MedicinePharmacologyProfile p) {
    final presetIdx = _resolveDdiPresetForProfile(p);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.splitscreen_rounded, color: Color(0xFF00E5FF), size: 18),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'ANTIMICROBIAL RESISTANCE (AMR) & DDI SANDBOX',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.open_in_new_rounded, size: 13),
                label: const Text('Fullscreen Sandbox', style: TextStyle(fontSize: 11)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF00E5FF),
                  side: const BorderSide(color: Color(0xFF00E5FF)),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const DdiSplitScreen()),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          SplitMolecularViewerWidget(initialPresetIndex: presetIdx),
        ],
      ),
    );
  }

  Widget _buildPharmacogenomicsSection(dynamic palette, MedicinePharmacologyProfile p) {
    final enzyme = _resolveEnzymeForProfile(p);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.biotech_rounded, color: Color(0xFF69F0AE), size: 18),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'PHARMACOGENOMIC MUTATOR & CLEARANCE CURVE',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.open_in_new_rounded, size: 13),
                label: const Text('Dedicated Module', style: TextStyle(fontSize: 11)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF69F0AE),
                  side: const BorderSide(color: Color(0xFF69F0AE)),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const PharmacogenomicsScreen()),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          PharmacogenomicsMutatorWidget(
            initialEnzyme: enzyme,
            autoPromptLiability: false,
          ),
        ],
      ),
    );
  }

  Widget _buildWebXrSection(dynamic palette) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.vrpano_rounded, color: Color(0xFF00E5FF), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'WebXR Immersive Transition State Anatomy (VR)',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Experience 6DoF stereoscopic headset walkthrough of active transition states, catalytic binding pockets, and covalent bond distances in virtual reality.',
            style: TextStyle(color: palette.textSecondary, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              ElevatedButton.icon(
                icon: const Icon(Icons.view_in_ar_rounded, size: 16),
                label: const Text('Enter WebXR Immersive VR Session'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00E5FF),
                  foregroundColor: Colors.black,
                  textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
                onPressed: () async {
                  final success = await NglEngine.forView(0)?.requestWebXRSession() ?? false;
                  if (!success && mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('WebXR VR session requires a WebXR-compatible VR headset or browser (e.g. Meta Quest, Apple Vision Pro, or Chrome WebXR emulator).'),
                        duration: Duration(seconds: 4),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOsceRescueSection(dynamic palette, MedicinePharmacologyProfile p, DrugTwinSpec twin) {
    final scenarioId = twin.matchedOsceScenarioId;
    final OsceScenario? matchedPreset = scenarioId == null
        ? null
        : kOscePresetScenarios.where((s) => s.id == scenarioId).firstOrNull;

    final title = matchedPreset?.title ?? twin.osceTitle;
    final brief = matchedPreset?.patientBrief ?? twin.oscePatientBrief;
    final antidote = matchedPreset?.correctRescueAgentName ?? twin.antidoteName;
    final mechanism = matchedPreset?.mechanismOfRescue ?? twin.antidoteMechanism;
    final vitals = _antidoteAdministered ? twin.rescuedVitals : twin.toxicVitals;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: (_antidoteAdministered ? const Color(0xFF00E676) : const Color(0xFFFF5252))
              .withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      _antidoteAdministered ? Icons.verified_rounded : Icons.emergency_rounded,
                      color: _antidoteAdministered ? const Color(0xFF00E676) : const Color(0xFFFF5252),
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        title.toUpperCase(),
                        style: TextStyle(
                          color: _antidoteAdministered ? const Color(0xFF00E676) : const Color(0xFFFF5252),
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  ElevatedButton.icon(
                    icon: Icon(
                      _antidoteAdministered ? Icons.restart_alt_rounded : Icons.medication_liquid_rounded,
                      size: 15,
                    ),
                    label: Text(
                      _antidoteAdministered ? 'Reset Crisis' : 'Simulate Antidote Rescue',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _antidoteAdministered ? Colors.blueGrey : const Color(0xFF00E676),
                      foregroundColor: _antidoteAdministered ? Colors.white : Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () {
                      setState(() {
                        _antidoteAdministered = !_antidoteAdministered;
                        final nextVitals = _antidoteAdministered ? twin.rescuedVitals : twin.toxicVitals;
                        _activeVitalsSnapshot = nextVitals;
                        _syncVitalsSnapshotToPatientState(nextVitals);
                      });
                    },
                  ),
                  if (matchedPreset != null)
                    ElevatedButton.icon(
                      icon: const Icon(Icons.play_arrow_rounded, size: 15),
                      label: const Text('Start 3D OSCE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFF5252),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => OsceSandboxScreen(initialScenarioId: matchedPreset.id),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: palette.scaffold,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CLINICAL PRESENTATION & LIVE DIGITAL-TWIN VITALS:',
                  style: TextStyle(
                    color: palette.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  brief,
                  style: TextStyle(color: palette.textPrimary, fontSize: 12, height: 1.4),
                ),
                const SizedBox(height: 8),
                _buildVitalsRibbon(
                  vitals,
                  _antidoteAdministered ? const Color(0xFF00E676) : const Color(0xFFFF5252),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.check_circle_rounded, color: Color(0xFF00E676), size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'First-Line Antidote / Rescue: $antidote',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(left: 22),
            child: Text(
              mechanism,
              style: TextStyle(color: palette.textSecondary, fontSize: 11.5, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  // ── Living Drug Twin Header & Study Helpers ────────────────────────────────

  Widget _buildCognitiveDepthAndPipBar(dynamic palette, Color accentColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: palette.scaffold,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'DEPTH:',
                style: TextStyle(
                  color: palette.textMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
              for (final mode in DossierComplexityMode.values)
                ChoiceChip(
                  label: Text(mode.label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
                  selected: _complexityMode == mode,
                  selectedColor: accentColor.withValues(alpha: 0.25),
                  onSelected: (_) => setState(() => _complexityMode = mode),
                ),
            ],
          ),
          FilterChip(
            label: const Text('PiP 3D Twin Dock', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
            avatar: Icon(
              Icons.picture_in_picture_alt_rounded,
              size: 14,
              color: _showPipDock ? const Color(0xFF00E5FF) : palette.textMuted,
            ),
            selected: _showPipDock,
            selectedColor: const Color(0xFF00E5FF).withValues(alpha: 0.2),
            onSelected: (v) => setState(() => _showPipDock = v),
          ),
        ],
      ),
    );
  }

  Widget _buildAskThisDrugBar(dynamic palette, MedicinePharmacologyProfile p, Color accentColor) {
    final quickPrompts = const [
      'Mechanism & target?',
      'Renal / CYP450 dosing?',
      'Key toxicity & rescue?',
    ];

    void submitQuery(String query) {
      if (query.trim().isEmpty) return;
      setState(() {
        _activeAskAnswer = DossierDrugTwinResolver.answerQuestion(p, query);
      });
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.scaffold.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accentColor.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 15, color: accentColor),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: _askController,
                  style: TextStyle(color: palette.textPrimary, fontSize: 12),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    hintText: 'Ask ${p.genericName.split(" ").first} (grounded in verified PubMed / DOI / FDA ledger)...',
                    hintStyle: TextStyle(color: palette.textMuted, fontSize: 11),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide(color: palette.border),
                    ),
                  ),
                  onSubmitted: submitQuery,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () => submitQuery(_askController.text),
                style: FilledButton.styleFrom(
                  backgroundColor: accentColor,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  minimumSize: Size.zero,
                ),
                child: const Text('Ask', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: quickPrompts.map((qp) {
              return ActionChip(
                label: Text(qp, style: const TextStyle(fontSize: 10)),
                padding: EdgeInsets.zero,
                onPressed: () {
                  _askController.text = qp;
                  submitQuery(qp);
                },
              );
            }).toList(),
          ),
          if (_activeAskAnswer != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: accentColor.withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _activeAskAnswer!.answer,
                    style: TextStyle(color: palette.textPrimary, fontSize: 11.5, height: 1.4),
                  ),
                  if (_activeAskAnswer!.citations.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: _activeAskAnswer!.citations
                          .map((c) => _buildCitationChip(type: c.type, id: c.id, label: c.label))
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPipViewportDock(dynamic palette, MedicinePharmacologyProfile p, DrugTwinSpec twin) {
    final occPct = (_receptorOccupancy * 100).round();
    final mutCount = _mutatedResidues.length;
    final stepName = twin.synthesisSteps[_selectedSynthesisStep.clamp(0, twin.synthesisSteps.length - 1)].name;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1220),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 96,
            height: 76,
            child: CustomPaint(
              painter: _PipMoleculePainter(
                occupancy: _receptorOccupancy,
                mutatedCount: mutCount,
                antidoteActive: _antidoteAdministered,
                morphStep: _selectedSynthesisStep,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'LIVE PiP 3D DRUG TWIN • ${p.genericName.split(" ").first.toUpperCase()}',
                  style: const TextStyle(color: Color(0xFF00E5FF), fontSize: 10.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    Text('Morph: $stepName', style: const TextStyle(color: Colors.white70, fontSize: 10.5)),
                    Text('Occupancy: $occPct%', style: const TextStyle(color: Color(0xFF00E676), fontSize: 10.5, fontFamily: 'monospace')),
                    Text('eGFR: ${_pkEgfrMlMin.round()} mL/min ($_pkSpecies)', style: const TextStyle(color: Color(0xFFFF9100), fontSize: 10.5, fontFamily: 'monospace')),
                    Text(
                      mutCount > 0 ? 'Ala Mutants: $mutCount (+${(mutCount * 3.4).toStringAsFixed(1)} kcal)' : 'Pocket: Wild-Type',
                      style: TextStyle(color: mutCount > 0 ? Colors.amberAccent : Colors.white70, fontSize: 10.5),
                    ),
                    if (_antidoteAdministered)
                      const Text('ANTIDOTE DISPLACED', style: TextStyle(color: Color(0xFF00E676), fontSize: 10.5, fontWeight: FontWeight.bold)),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Open Full-Screen 3D Organ Theater',
            icon: const Icon(Icons.fullscreen_rounded, color: Color(0xFF00E5FF)),
            onPressed: () => OrganMap3dTheaterDialog.open(
              context,
              medicineName: p.genericName,
              organProfiles: twin.organProfiles,
              initialSelectedOrgan: _highlightedOrgans.isNotEmpty ? _highlightedOrgans.first : 1,
              highlightedOrgans: _highlightedOrgans,
              initialTwinState: {
                'occupancy': _receptorOccupancy,
                'egfr': _pkEgfrMlMin,
                'dose': _pkDoseMultiplier,
                'antidoteActive': _antidoteAdministered,
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDepthCallout({
    required dynamic palette,
    required String foundational,
    required String clinical,
    required String quantum,
  }) {
    final text = switch (_complexityMode) {
      DossierComplexityMode.foundational => foundational,
      DossierComplexityMode.clinical => clinical,
      DossierComplexityMode.quantum => quantum,
    };
    final color = switch (_complexityMode) {
      DossierComplexityMode.foundational => const Color(0xFF00E676),
      DossierComplexityMode.clinical => const Color(0xFF00E5FF),
      DossierComplexityMode.quantum => const Color(0xFFB388FF),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        '${_complexityMode.label.toUpperCase()} VIEW: $text',
        style: TextStyle(color: palette.textPrimary, fontSize: 11, fontWeight: FontWeight.w600, height: 1.35),
      ),
    );
  }

  Widget _buildVitalsRibbon(TwinVitalsSnapshot v, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 4,
        children: [
          Text(v.summaryLabel, style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w800)),
          Text('HR ${v.hrBpm} bpm', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontFamily: 'monospace')),
          Text('BP ${v.sbpMmHg}/${v.dbpMmHg}', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontFamily: 'monospace')),
          Text('RR ${v.rrBpm}', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontFamily: 'monospace')),
          Text('SpO₂ ${v.spo2Pct}%', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontFamily: 'monospace')),
          Text('pH ${v.ph.toStringAsFixed(2)}', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontFamily: 'monospace')),
        ],
      ),
    );
  }

  Widget _buildStudyPearlCard(dynamic palette, int idx, String pearl) {
    final isMasked = _blurStudyMode && !_revealedPearlIndices.contains(idx);
    final rating = _sm2Ratings[idx];

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFD600).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFFFD600).withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: isMasked
                ? () => setState(() => _revealedPearlIndices.add(idx))
                : null,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  isMasked ? Icons.visibility_off_rounded : Icons.star_rounded,
                  color: const Color(0xFFFFD600),
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: isMasked
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white10,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Tap to reveal board exam pearl & active-recall mechanism...',
                            style: TextStyle(color: Colors.amberAccent, fontSize: 12, fontStyle: FontStyle.italic),
                          ),
                        )
                      : Text(
                          pearl,
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 12.5,
                            height: 1.45,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                ),
              ],
            ),
          ),
          if (_blurStudyMode && !isMasked) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                for (final opt in const [(1, 'Again'), (3, 'Good'), (5, 'Easy')])
                  ChoiceChip(
                    label: Text(opt.$2, style: const TextStyle(fontSize: 10)),
                    selected: rating == opt.$1,
                    selectedColor: const Color(0xFF00E676).withValues(alpha: 0.25),
                    onSelected: (_) => setState(() => _sm2Ratings[idx] = opt.$1),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _openNativeArticleReader(
    MedicinePharmacologyProfile p, {
    required String badgeTitle,
    required String externalUrl,
  }) {
    OrganStructureArticleScreen.open(
      context,
      structureId: p.id,
      structureName: p.genericName,
      organSystem: p.specialty.label,
      contextPearl: '$badgeTitle • Target: ${p.molecularTarget}. ${p.modeOfAction}',
    );
  }

  String _resolveEnzymeForProfile(MedicinePharmacologyProfile p) {
    final lowerName = p.genericName.toLowerCase();
    final lowerMeta = p.metabolismAndElimination.toLowerCase();
    final lowerComp = p.comparativeSpeciesPharmacology.toLowerCase();

    if (lowerName.contains('acetaminophen') ||
        lowerName.contains('paracetamol') ||
        p.id.contains('paracetamol') ||
        lowerMeta.contains('cyp2e1')) {
      return 'CYP2E1';
    }
    if (lowerName.contains('warfarin') || lowerMeta.contains('cyp2c9')) {
      return 'CYP2C9';
    }
    if (lowerName.contains('codeine') || lowerMeta.contains('cyp2d6')) {
      return 'CYP2D6';
    }
    if (lowerName.contains('aspirin') ||
        lowerComp.contains('feline') ||
        lowerComp.contains('cat') ||
        lowerMeta.contains('ugt1a6')) {
      return 'UGT1A6';
    }
    if (lowerName.contains('statin') ||
        lowerName.contains('cyclosporine') ||
        lowerMeta.contains('cyp3a4')) {
      return 'CYP3A4';
    }
    return 'CYP2E1';
  }

  int _resolveDdiPresetForProfile(MedicinePharmacologyProfile p) {
    final lowerName = p.genericName.toLowerCase();
    final lowerTarget = p.molecularTarget.toLowerCase();

    if (lowerName.contains('amoxicillin') ||
        lowerName.contains('methicillin') ||
        lowerTarget.contains('transpeptidase') ||
        lowerTarget.contains('pbp')) {
      return 0; // MRSA PBP2a
    }
    if (lowerName.contains('cephalosporin') ||
        lowerName.contains('cefotaxime') ||
        lowerTarget.contains('tem')) {
      return 1; // TEM-52 ESBL
    }
    if (lowerName.contains('carbapenem') ||
        lowerName.contains('meropenem') ||
        lowerTarget.contains('kpc')) {
      return 2; // KPC-2 Carbapenemase
    }
    return 0;
  }
}

class _PipMoleculePainter extends CustomPainter {
  final double occupancy;
  final int mutatedCount;
  final bool antidoteActive;
  final int morphStep;

  const _PipMoleculePainter({
    required this.occupancy,
    required this.mutatedCount,
    required this.antidoteActive,
    required this.morphStep,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // Binding pocket halo
    final haloColor = antidoteActive
        ? const Color(0xFF00E676)
        : (mutatedCount > 0 ? Colors.amberAccent : const Color(0xFF00E5FF));
    canvas.drawCircle(
      Offset(cx, cy),
      26 + occupancy * 6,
      Paint()..color = haloColor.withValues(alpha: 0.14 + occupancy * 0.16),
    );
    canvas.drawCircle(
      Offset(cx, cy),
      24,
      Paint()
        ..color = haloColor.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Ligand nodes
    final bondPaint = Paint()
      ..color = Colors.white54
      ..strokeWidth = 1.6;
    final nodeCount = 4 + (morphStep % 3);
    final pts = <Offset>[];
    for (int i = 0; i < nodeCount; i++) {
      final ang = (i * 2 * math.pi / nodeCount) + (antidoteActive ? 0.6 : 0.0);
      final r = 13.0 + (i.isEven ? 3.0 : 0.0);
      pts.add(Offset(cx + math.cos(ang) * r, cy + math.sin(ang) * r));
    }
    for (int i = 0; i < pts.length; i++) {
      canvas.drawLine(pts[i], pts[(i + 1) % pts.length], bondPaint);
    }
    for (int i = 0; i < pts.length; i++) {
      canvas.drawCircle(
        pts[i],
        3.6,
        Paint()..color = i == 0 ? const Color(0xFFFF5252) : haloColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PipMoleculePainter oldDelegate) =>
      oldDelegate.occupancy != occupancy ||
      oldDelegate.mutatedCount != mutatedCount ||
      oldDelegate.antidoteActive != antidoteActive ||
      oldDelegate.morphStep != morphStep;
}
