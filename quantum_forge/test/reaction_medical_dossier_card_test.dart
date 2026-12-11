import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantum_forge/core/state/quantum_provider.dart';
import 'package:quantum_forge/core/theme/theme_provider.dart';
import 'package:quantum_forge/features/pharmacopeia/data/pharmacopeia_database.dart';
import 'package:quantum_forge/features/pharmacopeia/data/medicine_pharmacology_profile.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_templates.dart';
import 'package:quantum_forge/features/reaction_library/data/medical_reaction_templates.dart';
import 'package:quantum_forge/features/reaction_library/data/veterinary_reaction_templates.dart';
import 'package:quantum_forge/features/reaction_runner/presentation/widgets/dashboard_cards/dossier_drug_twin_resolver.dart';
import 'package:quantum_forge/features/reaction_runner/presentation/widgets/dashboard_cards/organ_map_3d_theater_dialog.dart';
import 'package:quantum_forge/features/reaction_runner/presentation/widgets/dashboard_cards/reaction_medical_dossier_card.dart';

void main() {
  testWidgets('ReactionMedicalDossierCard renders all medicine info and switches tabs', (tester) async {
    tester.view.physicalSize = const Size(1280, 1024);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final profile = kClinicalPharmacopeiaDatabase.first; // Aspirin

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeNotifier()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReactionMedicalDossierCard(profile: profile),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify Title and Badges
    expect(find.text('CLINICAL & VETERINARY PHARMACOLOGY DOSSIER'), findsOneWidget);
    expect(find.textContaining('Aspirin'), findsWidgets);
    expect(find.textContaining('Target:'), findsWidgets);
    expect(find.textContaining('PDB: 1PTH'), findsWidgets);
    expect(find.textContaining('CLINICAL PRESENTATION, SIGNS & PATHOPHYSIOLOGY'), findsOneWidget);

    // Verify Verified Data Provenance status bar and modal
    expect(find.textContaining('Verified Data Provenance:'), findsOneWidget);
    expect(find.text('View Source Ledger'), findsOneWidget);
    await tester.tap(find.text('View Source Ledger'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Data Origin & Verification Ledger'), findsOneWidget);
    expect(find.textContaining('PEER-REVIEWED'), findsWidgets);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    // Verify Tab 1 (Indications & Use) content
    expect(find.textContaining('Primary Therapeutic Indications'), findsOneWidget);
    expect(find.textContaining('Secondary prevention of myocardial infarction'), findsOneWidget);

    // Switch to Mode of Action Tab
    final moaTab = find.text('Mode of Action');
    expect(moaTab, findsOneWidget);
    await tester.ensureVisible(moaTab);
    await tester.tap(moaTab);
    await tester.pumpAndSettle();

    expect(find.textContaining('Mechanism of Action (MoA)'), findsOneWidget);
    expect(find.textContaining('enters the COX active site'), findsOneWidget);

    // Switch to ADME & Species Tab
    final admeTab = find.text('ADME & Species');
    expect(admeTab, findsOneWidget);
    await tester.ensureVisible(admeTab);
    await tester.tap(admeTab);
    await tester.pumpAndSettle();

    expect(find.textContaining('Comparative Species Risks'), findsOneWidget);
    expect(find.textContaining('Felines have a marked deficiency'), findsOneWidget);

    // Switch to Quantum TS Tab
    final tsTab = find.text('Quantum TS & Residues');
    expect(tsTab, findsOneWidget);
    await tester.ensureVisible(tsTab);
    await tester.tap(tsTab);
    await tester.pumpAndSettle();

    expect(find.textContaining('Activation Barrier (Ea)'), findsOneWidget);
    expect(find.textContaining('18.2 kcal/mol'), findsOneWidget);
    expect(find.textContaining('Ser-530'), findsOneWidget);

    // Switch to Toxicology & Rescue Tab
    final toxTab = find.text('Toxicology & Rescue');
    expect(toxTab, findsOneWidget);
    await tester.ensureVisible(toxTab);
    await tester.tap(toxTab);
    await tester.pumpAndSettle();

    expect(find.textContaining('BLACK BOX WARNING'), findsOneWidget);
    expect(find.textContaining('Reye Syndrome'), findsOneWidget);
    expect(find.textContaining('Sodium bicarbonate IV'), findsOneWidget);

    // Collapse toggle test
    final collapseBtn = find.byTooltip('Collapse Medical Section');
    expect(collapseBtn, findsOneWidget);
    await tester.ensureVisible(collapseBtn);
    await tester.tap(collapseBtn);
    await tester.pumpAndSettle();

    // Content should be collapsed
    expect(find.text('Mode of Action'), findsNothing);
  });

  group('Dynamic Medicine Qualification Tests', () {
    const medicalKeywords = [
      'PHARM',
      'MBBS',
      'DVM',
      'VET',
      'MEDICINE',
      'MEDICINAL',
      'PHARMACEUTICAL',
      'PHARMACOLOGY',
      'DRUG',
      'ANTIBIOTIC',
      'NSAID',
      'ANALGESIC',
      'CARDIO',
      'ONCOLOGY',
      'NEURO',
      'PSYCH',
      'GASTRO',
      'NEPHRO',
      'ENDOCRIN',
      'ANTIVIRAL',
      'CHEMOTHERAPY',
      'ANTIHISTAMINE',
      'BETA-BLOCKER',
      'ACE-INHIBITOR',
      'STATIN',
      'DIURETIC',
      'ANESTHESIA',
      'TOXICOLOGY',
      'PHARMACOKINETICS',
      'BETA-LACTAM',
      'FLUOROQUINOLONE',
      'MACROLIDE',
      'CEPHALOSPORIN',
      'OPIOID',
      'SEDATIVE',
      'PRODRUG',
      'ANTI-INFLAMMATORY',
      'ANTIPYRETIC',
      'ANTICOAGULANT',
      'ANTIPLATELET',
      'ANTHELMINTIC',
    ];

    bool isMedicineTemplate(ReactionTemplate template) {
      if (template.category == ReactionCategory.pharmaceutical ||
          template.category == ReactionCategory.veterinary) {
        return true;
      }
      return template.tags.any((t) {
        final upper = t.toUpperCase().trim();
        return medicalKeywords.any((kw) => upper.contains(kw));
      });
    }

    test('Non-medical templates (e.g. EAS, Aldol) do not qualify as medicine', () {
      final eas = kReactionTemplates.firstWhere((t) => t.id == 'eas-01');
      expect(isMedicineTemplate(eas), isFalse);

      final aldol = kReactionTemplates.firstWhere((t) => t.id == 'aldol-01');
      expect(isMedicineTemplate(aldol), isFalse);
    });

    test('Curated medical reaction templates qualify via MBBS / Pharm-D tags and category', () {
      for (final template in kMedicalReactionTemplates) {
        expect(isMedicineTemplate(template), isTrue,
            reason: '${template.name} (${template.id}) must qualify as a medicine');
      }
    });

    test('Curated veterinary reaction templates qualify via DVM / Veterinary tags and category', () {
      for (final template in kVeterinaryReactionTemplates) {
        expect(isMedicineTemplate(template), isTrue,
            reason: '${template.name} (${template.id}) must qualify as a veterinary medicine');
      }
    });
  });

  testWidgets('ReactionMedicalDossierCard with dynamic candidate profile displays candidate in dropdown and does not default to Aspirin', (tester) async {
    tester.view.physicalSize = const Size(1280, 1024);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final dopamineTemplate = kMedicalReactionTemplates.firstWhere((t) => t.id == 'med-dopamine-01');
    final dopamineProfile = MedicinePharmacologyProfile(
      id: 'dyn-${dopamineTemplate.id}',
      genericName: dopamineTemplate.name,
      iupacName: dopamineTemplate.iupacName,
      brandNames: const ['Investigational Medicinal Candidate'],
      targetDisciplines: const [TargetDiscipline.mbbs, TargetDiscipline.pharmD],
      specialty: PharmacologicalSpecialty.neurology,
      chemicalClass: 'Neurotransmitter Catecholamine Precursor',
      therapeuticIndications: dopamineTemplate.description,
      clinicalStaging: 'Biochemical pathway milestone',
      sourceAndOrigin: 'Endogenous neuronal biosynthesis',
      discoveryHistory: 'Discovered by Kathleen Montagu',
      syntheticRoute: 'L-DOPA -> Dopamine -> Norepinephrine',
      molecularTarget: 'Dopamine beta-hydroxylase',
      pdbAccession: '4ZEL',
      modeOfAction: dopamineTemplate.description,
      downstreamSignaling: 'Adrenergic signaling',
      absorptionAndDistribution: 'CNS & peripheral circulation',
      metabolismAndElimination: 'MAO & COMT degradation',
      eliminationHalfLifeHours: 2.0,
      comparativeSpeciesPharmacology: 'Mammalian CNS',
      transitionStateDescription: 'TS barrier 16.7 kcal/mol',
      activationBarrierKcalMol: 16.7,
      catalyticResidues: 'Cu(II) / Ascorbate',
      associatedReactionId: dopamineTemplate.id,
      contraindications: 'Pheochromocytoma, uncorrected tachyarrhythmias',
      adverseEffectsAndToxicity: 'Tachycardia, hypertension',
      blackBoxWarning: '',
      antidoteAndRescue: 'Phentolamine IV',
      clinicalGuidelines: const ['Neuropharmacology Curriculum'],
      primaryDoi: '10.1074/jbc.270.36.21188',
      pubmedId: '38291044',
      highYieldExamPearls: const ['DBH uses copper and Vitamin C to hydroxylate dopamine.'],
    );

    // Pass static curated list (which only contains Aspirin, Atorvastatin, etc.)
    final staticProfiles = kClinicalPharmacopeiaDatabase;

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeNotifier()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReactionMedicalDossierCard(
                profile: dopamineProfile,
                availableProfiles: staticProfiles,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The dropdown MUST display Dopamine, and must NOT display Aspirin
    expect(find.textContaining('Dopamine to Norepinephrine'), findsWidgets);
    expect(find.text('Neurology, Psychiatry & Neuropharmacology'), findsOneWidget);
    // Aspirin should not be selected in the active card
    expect(find.text('❤️ Aspirin (Acetylsalicylic Acid)'), findsNothing);
  });

  group('Living Drug Twin Interactive Upgrades', () {
    MedicinePharmacologyProfile buildSemaglutideProfile() {
      return const MedicinePharmacologyProfile(
        id: 'pharma-semaglutide',
        genericName: 'Semaglutide',
        iupacName: 'GLP-1 (7-37) Aib8 Arg34 Lys26-(C18-diacid) analog',
        brandNames: ['Ozempic', 'Wegovy', 'Rybelsus'],
        targetDisciplines: [TargetDiscipline.mbbs, TargetDiscipline.pharmD],
        specialty: PharmacologicalSpecialty.cardiology,
        chemicalClass: 'GLP-1 Receptor Agonist (Incretin Mimetic)',
        engagementType: TargetEngagementType.nonCovalentReceptorBinding,
        therapeuticIndications:
            '• Type 2 Diabetes Mellitus (T2DM)\n• Cardiovascular Risk Reduction\n• Chronic Weight Management',
        clinicalStaging: '0.25 mg SC weekly x4w -> 0.5 mg -> 1.0–2.4 mg SC weekly.',
        sourceAndOrigin: 'Engineered from native human GLP-1 (7-37) incretin hormone.',
        discoveryHistory: 'Developed to resist DPP-4 cleavage and bind serum albumin.',
        syntheticRoute: 'Native GLP-1 -> Aib8 DPP-4 shield -> C18 fatty diacid tether',
        molecularTarget: 'Glucagon-like Peptide-1 Receptor (GLP-1R)',
        pdbAccession: '7KI0',
        modeOfAction: 'Binds GLP-1R extracellular domain -> Gs coupling -> cAMP/PKA insulinotropic cascade.',
        downstreamSignaling: 'Glucose-dependent insulin secretion, glucagon suppression, delayed gastric emptying.',
        absorptionAndDistribution: 'SC bioavailability ~89%; >99% albumin bound via C18 fatty diacid.',
        metabolismAndElimination: 'Proteolytic cleavage of peptide backbone and beta-oxidation of fatty diacid; renal & fecal excretion.',
        eliminationHalfLifeHours: 168.0,
        comparativeSpeciesPharmacology: 'Primarily human clinical therapy; monitor GI motility.',
        transitionStateDescription: 'Induced-fit GPCR TM6 outward swing stabilizing Gs alpha subunit.',
        activationBarrierKcalMol: 14.5,
        catalyticResidues: 'Arg-380, Glu-364, Tyr-152',
        activeSitePocketResidues: 'Arg-380, Glu-364, Tyr-152',
        bindingFreeEnergyDeltaGKcalMol: -12.4,
        bindingAffinityKiOrIc50: 'EC50 = 6.2 pM',
        associatedReactionId: 'med-semaglutide-01',
        contraindications: 'Personal or family history of medullary thyroid carcinoma (MTC) or MEN2.',
        adverseEffectsAndToxicity: 'Nausea, vomiting, delayed gastric emptying, acute pancreatitis risk.',
        blackBoxWarning: 'Risk of Thyroid C-Cell Tumors (MTC) observed in rodent studies.',
        antidoteAndRescue: 'No specific antidote; supportive IV crystalloids, ondansetron, and dextrose if hypoglycemic.',
        clinicalGuidelines: ['ADA Standards of Care in Diabetes'],
        primaryDoi: '10.1056/NEJMoa1607141',
        pubmedId: '27633186',
        highYieldExamPearls: [
          'Aib8 substitution prevents DPP-4 degradation while C18 diacid enables weekly dosing.',
          'Contraindicated in MEN2 and medullary thyroid carcinoma.',
        ],
      );
    }

    Widget wrapDossier(MedicinePharmacologyProfile profile) {
      return MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeNotifier()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReactionMedicalDossierCard(profile: profile),
            ),
          ),
        ),
      );
    }

    testWidgets('Semaglutide Tab 6 never leaks Salicylate or Feline APAP and supports 1-tap antidote rescue', (tester) async {
      tester.view.physicalSize = const Size(1280, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(wrapDossier(buildSemaglutideProfile()));
      await tester.pumpAndSettle();

      // Verify Cognitive Depth Switcher & Ask This Drug bar
      expect(find.text('Foundational'), findsOneWidget);
      expect(find.text('Clinical / USMLE'), findsOneWidget);
      expect(find.text('Quantum / Research'), findsOneWidget);
      await tester.tap(find.text('Mechanism & target?'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Mechanism & Target'), findsOneWidget);

      // Switch to Toxicology & Rescue Tab
      final toxTab = find.text('Toxicology & Rescue');
      await tester.ensureVisible(toxTab);
      await tester.tap(toxTab);
      await tester.pumpAndSettle();

      // Must NOT leak Salicylate or Feline APAP OSCE
      expect(find.textContaining('BIPHASIC ACID-BASE TOXICOLOGY'), findsNothing);
      expect(find.textContaining('FELINE'), findsNothing);
      expect(find.textContaining('GLP-1 AGONIST GI MOTILITY'), findsOneWidget);

      // 1-Tap Antidote Rescue
      final rescueBtn = find.text('Simulate Antidote Rescue');
      await tester.ensureVisible(rescueBtn);
      await tester.tap(rescueBtn);
      await tester.pumpAndSettle();
      expect(find.text('RESCUE ACTIVE'), findsOneWidget);
      expect(find.text('Reset Crisis'), findsOneWidget);
    });

    testWidgets('Tab 4 PK simulator recalculates across CYP450/Species, Tab 5 Alanine scan shifts barrier, Tab 7 Blur-to-Reveal works', (tester) async {
      tester.view.physicalSize = const Size(1280, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(wrapDossier(kClinicalPharmacopeiaDatabase.first));
      await tester.pumpAndSettle();

      // Tab 4: ADME & Species PK Simulator
      final admeTab = find.text('ADME & Species');
      await tester.ensureVisible(admeTab);
      await tester.tap(admeTab);
      await tester.pumpAndSettle();

      expect(find.textContaining('48h PLASMA CONCENTRATION'), findsOneWidget);
      await tester.tap(find.text('Feline'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('PM'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Feline (PM)'), findsOneWidget);

      // Tab 5: Quantum TS & In-Silico Alanine Scanning
      final tsTab = find.text('Quantum TS & Residues');
      await tester.ensureVisible(tsTab);
      await tester.tap(tsTab);
      await tester.pumpAndSettle();

      expect(find.text('Ser-530'), findsOneWidget);
      await tester.tap(find.text('Ser-530'));
      await tester.pumpAndSettle();
      expect(find.text('Ser-530 → Ala (Mutant)'), findsOneWidget);
      expect(find.textContaining('+3.4 Ala Scan'), findsOneWidget);

      // Tab 7: Blur-to-Reveal Study Mode
      final evidenceTab = find.text('Evidence & Pearls');
      await tester.ensureVisible(evidenceTab);
      await tester.tap(evidenceTab);
      await tester.pumpAndSettle();

      final blurToggle = find.text('Blur-to-Reveal Study Mode');
      await tester.ensureVisible(blurToggle);
      await tester.tap(blurToggle);
      await tester.pumpAndSettle();
      expect(find.textContaining('Tap to reveal board exam pearl'), findsWidgets);

      await tester.tap(find.textContaining('Tap to reveal board exam pearl').first);
      await tester.pumpAndSettle();
      expect(find.text('Good'), findsOneWidget);
      await tester.tap(find.text('Good'));
      await tester.pumpAndSettle();
      expect(find.textContaining('SM-2 Mastery: 1/'), findsOneWidget);
    });

    testWidgets('3D Multi-Organ Physics Twin supports PBR mode switching, organ tags toggle, and Full-Screen 3D Theater launch/dismissal', (tester) async {
      tester.view.physicalSize = const Size(1280, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(wrapDossier(buildSemaglutideProfile()));
      await tester.pumpAndSettle();

      // Verify 3D Organ PBR Mode chips & Tags toggle
      expect(find.text('🥩 Tissue'), findsOneWidget);
      expect(find.text('💎 Glass'), findsOneWidget);
      expect(find.text('📐 Schematic'), findsOneWidget);
      expect(find.text('🏷️ Tags'), findsOneWidget);
      expect(find.text('Open 3D Organ Lab ↗'), findsOneWidget);

      await tester.ensureVisible(find.text('💎 Glass'));
      await tester.tap(find.text('💎 Glass'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('🏷️ Tags'));
      await tester.pumpAndSettle();

      // Launch Full-Screen 3D Multi-Organ Theater
      final fullscreenBtn = find.byIcon(Icons.fullscreen_rounded).first;
      await tester.ensureVisible(fullscreenBtn);
      await tester.tap(fullscreenBtn);
      await tester.pumpAndSettle();

      expect(find.textContaining('3D MULTI-ORGAN PHYSICS THEATER'), findsOneWidget);
      expect(find.text('Full Article & Verified Papers 📖'), findsOneWidget);

      // Close Theater
      await tester.tap(find.byTooltip('Close Theater (Esc)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('3D MULTI-ORGAN PHYSICS THEATER'), findsNothing);
    });

    testWidgets('Paracetamol Tab 1 renders drug-specific organ profiles without Salicylate leakage', (tester) async {
      tester.view.physicalSize = const Size(1280, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const paracetamolProfile = MedicinePharmacologyProfile(
        id: 'pharma-paracetamol',
        genericName: 'Paracetamol (Acetaminophen)',
        iupacName: 'N-(4-hydroxyphenyl)acetamide',
        brandNames: ['Tylenol', 'Panadol', 'Calpol'],
        targetDisciplines: [TargetDiscipline.mbbs, TargetDiscipline.pharmD, TargetDiscipline.dvm],
        specialty: PharmacologicalSpecialty.cardiology,
        chemicalClass: 'Aniline Analgesic / Antipyretic',
        engagementType: TargetEngagementType.nonCovalentReceptorBinding,
        therapeuticIndications: '• Mild-to-moderate pain\n• Antipyresis',
        clinicalStaging: '500–1000 mg PO q4–6h PRN (max 4 g/day).',
        sourceAndOrigin: 'Synthetic aniline derivative (acetanilide/phenacetin metabolite).',
        discoveryHistory: 'Identified as the active analgesic metabolite of phenacetin.',
        syntheticRoute: '4-Aminophenol + Acetic anhydride -> Paracetamol',
        molecularTarget: 'CNS COX Peroxidase Site',
        pdbAccession: '1PTH',
        modeOfAction: 'Reduces oxidized ferryl protoporphyrin IX at the COX peroxidase site in the CNS.',
        downstreamSignaling: 'Decreases central prostaglandin E2 synthesis and hypothalamic fever set-point.',
        absorptionAndDistribution: 'Rapid oral absorption; Vd ~ 0.9 L/kg.',
        metabolismAndElimination: 'Hepatic UGT1A6 glucuronidation, sulfation, and CYP2E1 NAPQI oxidation; renal excretion.',
        eliminationHalfLifeHours: 2.5,
        comparativeSpeciesPharmacology: 'Felines lack functional UGT1A6 -> high risk of methemoglobinemia and Heinz body hemolytic anemia.',
        transitionStateDescription: 'Hydrogen atom abstraction from phenolic OH by ferryl heme radical.',
        activationBarrierKcalMol: 16.5,
        catalyticResidues: 'Tyr-385, His-388, Heme Fe',
        activeSitePocketResidues: 'Tyr-385, His-388, Gln-203',
        bindingFreeEnergyDeltaGKcalMol: -8.9,
        bindingAffinityKiOrIc50: 'IC50 = 4.2 µM (CNS)',
        associatedReactionId: 'med-paracetamol-01',
        contraindications: 'Severe hepatic impairment or active liver failure.',
        adverseEffectsAndToxicity: 'Centrilobular hepatic necrosis in overdose (NAPQI glutathione depletion).',
        blackBoxWarning: 'Hepatotoxicity above 4 g/day in adults.',
        antidoteAndRescue: 'N-Acetylcysteine (NAC) IV/PO per Rumack-Matthew nomogram.',
        clinicalGuidelines: ['FDA Acetaminophen Hepatotoxicity Guidance'],
        primaryDoi: '10.1056/NEJMra052711',
        pubmedId: '16339097',
        highYieldExamPearls: [
          'N-Acetylcysteine replenishes hepatic glutathione stores to detoxify NAPQI.',
          'Felines lack UGT1A6 and develop methemoglobinemia.',
        ],
      );

      await tester.pumpWidget(wrapDossier(paracetamolProfile));
      await tester.pumpAndSettle();

      // Verify zero Salicylate/Aspirin leakage on Tab 1 AnatomicalClinicalInfographicDiagram
      expect(find.textContaining('loss of PGE2 mucosal cytoprotection'), findsNothing);
      expect(find.textContaining('Earliest marker of salicylism'), findsNothing);
      expect(find.textContaining('salicylate neuroglycopenia'), findsNothing);
      expect(find.textContaining('Aspirin is the ONLY irreversible NSAID'), findsNothing);
      expect(find.textContaining('Reye syndrome'), findsNothing);

      // Verify CardioCath-level 3D playback controls & Full Organ Dossier navigation CTA
      expect(find.byKey(const Key('organ_map_play_pause_btn')), findsOneWidget);
      expect(find.byKey(const Key('organ_map_reset_camera_btn')), findsOneWidget);
      expect(find.text('0.25x'), findsOneWidget);
      expect(find.text('1.5x'), findsOneWidget);
      expect(find.byKey(const Key('open_full_organ_dossier_btn')), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('open_full_organ_dossier_btn')));
      await tester.tap(find.byKey(const Key('open_full_organ_dossier_btn')));
      await tester.pumpAndSettle();

      expect(find.text('1. Mechanism & Local Receptor Target'), findsOneWidget);
      expect(find.textContaining('DRUG:'), findsOneWidget);
      expect(find.textContaining('Paracetamol'), findsWidgets);
    });

    testWidgets('OrganMap3dTheaterDialog shows floating Click-to-Inspect card and opens OrganStructureArticleScreen', (tester) async {
      final aspirin = kClinicalPharmacopeiaDatabase.first;
      final twin = DossierDrugTwinResolver.resolve(aspirin);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OrganMap3dTheaterDialog(
              medicineName: aspirin.genericName,
              organProfiles: twin.organProfiles,
              initialSelectedOrgan: 1,
              pharmacologyProfile: aspirin,
              twinSpec: twin,
              initialTwinState: const {
                'occupancy': 0.84,
                'egfr': 88.0,
                'dose': 1.0,
                'cyp': 'EM',
                'hepatic': 'A',
                'species': 'Human',
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify floating Click-to-Inspect card & separate Lungs / Pancreas chips
      expect(find.byKey(const Key('theater_inspect_card')), findsOneWidget);
      expect(find.byKey(const Key('theater_inspect_full_article_btn')), findsOneWidget);
      expect(find.byKey(const Key('theater_sidebar_full_article_btn')), findsOneWidget);
      expect(find.text('Lungs'), findsOneWidget);
      expect(find.text('Pancreas'), findsOneWidget);

      // Tap Full Article & Research CTA -> pushes OrganStructureArticleScreen
      await tester.tap(find.byKey(const Key('theater_inspect_full_article_btn')));
      await tester.pumpAndSettle();

      expect(find.text('1. Mechanism & Local Receptor Target'), findsOneWidget);
      expect(find.textContaining('DRUG:'), findsOneWidget);
      expect(find.textContaining('Aspirin'), findsWidgets);

      // Pop back to 3D Multi-Organ Physics Theater
      await tester.tap(find.byKey(const Key('organ_article_back_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('theater_inspect_card')), findsOneWidget);
    });
  });
}

