/// Central resolver mapping Quantum Forge reactions, drugs, chemistry topics,
/// and anatomical organ systems to their peer-reviewed static HTML monographs
/// hosted at `https://quantumforgeapp.com/guides/`.
class EditorialGuideLink {
  final String slug;
  final String title;
  final String url;

  const EditorialGuideLink({
    required this.slug,
    required this.title,
    required this.url,
  });
}

class EditorialGuideLinker {
  const EditorialGuideLinker._();

  static const String baseUrl = 'https://quantumforgeapp.com/guides';
  static const String guidesHomeUrl = '$baseUrl/';

  static const EditorialGuideLink defaultLibraryGuide = EditorialGuideLink(
    slug: 'index',
    title: 'Scientific & Clinical Monographs Library (26 Guides)',
    url: guidesHomeUrl,
  );

  // ── 26 Published Monograph Definitions ───────────────────────────────────

  static const EditorialGuideLink warfarin = EditorialGuideLink(
    slug: 'warfarin-cyp2c9-vkorc1-dosing.html',
    title: 'Warfarin Pharmacogenomics: VKORC1 & CYP2C9 Kinetics',
    url: '$baseUrl/warfarin-cyp2c9-vkorc1-dosing.html',
  );

  static const EditorialGuideLink betaLactam = EditorialGuideLink(
    slug: 'beta-lactam-resistance-tem52-mrsa.html',
    title: 'Beta-Lactams: PBP2a & ESBL Resistance',
    url: '$baseUrl/beta-lactam-resistance-tem52-mrsa.html',
  );

  static const EditorialGuideLink statin = EditorialGuideLink(
    slug: 'statin-hmg-coa-reductase-kinetics.html',
    title: 'HMG-CoA Reductase & Statin Kinetics',
    url: '$baseUrl/statin-hmg-coa-reductase-kinetics.html',
  );

  static const EditorialGuideLink aspirin = EditorialGuideLink(
    slug: 'aspirin-cox-inhibition-mechanism.html',
    title: 'Acetylsalicylic Acid: Ser-530 COX Acetylation',
    url: '$baseUrl/aspirin-cox-inhibition-mechanism.html',
  );

  static const EditorialGuideLink cyp450 = EditorialGuideLink(
    slug: 'cyp450-pharmacogenomics-adme.html',
    title: 'Cytochrome P450 Pharmacogenomics & ADME Clearance',
    url: '$baseUrl/cyp450-pharmacogenomics-adme.html',
  );

  static const EditorialGuideLink acetaminophen = EditorialGuideLink(
    slug: 'acetaminophen-napqi-hepatotoxicity.html',
    title: 'Acetaminophen NAPQI Hepatotoxicity & NAC Rescue',
    url: '$baseUrl/acetaminophen-napqi-hepatotoxicity.html',
  );

  static const EditorialGuideLink herg = EditorialGuideLink(
    slug: 'herg-channel-qt-prolongation.html',
    title: 'hERG Channel Blockade & Torsades de Pointes',
    url: '$baseUrl/herg-channel-qt-prolongation.html',
  );

  static const EditorialGuideLink circleOfWillis = EditorialGuideLink(
    slug: 'circle-of-willis-cerebral-hemodynamics.html',
    title: 'Circle of Willis & Cerebral Autoregulation',
    url: '$baseUrl/circle-of-willis-cerebral-hemodynamics.html',
  );

  static const EditorialGuideLink nephronRaas = EditorialGuideLink(
    slug: 'nephron-raas-gfr-filtration-dynamics.html',
    title: 'Nephron GFR Dynamics & RAAS Vasoconstriction',
    url: '$baseUrl/nephron-raas-gfr-filtration-dynamics.html',
  );

  static const EditorialGuideLink ardsVentilation = EditorialGuideLink(
    slug: 'ards-mechanical-ventilation-lung-mechanics.html',
    title: 'ARDS Respiratory Mechanics & Driving Pressure',
    url: '$baseUrl/ards-mechanical-ventilation-lung-mechanics.html',
  );

  static const EditorialGuideLink acidBase = EditorialGuideLink(
    slug: 'acid-base-anion-gap-henderson-hasselbalch.html',
    title: 'Acid-Base Physiology & Anion Gap Kinetics',
    url: '$baseUrl/acid-base-anion-gap-henderson-hasselbalch.html',
  );

  static const EditorialGuideLink coronaryFfr = EditorialGuideLink(
    slug: 'coronary-bifurcation-ffr-hemodynamics.html',
    title: 'Coronary Bifurcation FFR & Stent Dynamics',
    url: '$baseUrl/coronary-bifurcation-ffr-hemodynamics.html',
  );

  static const EditorialGuideLink dielsAlder = EditorialGuideLink(
    slug: 'diels-alder-pericyclic-frontier-orbitals.html',
    title: 'Diels-Alder [4+2] Cycloaddition & FMO Theory',
    url: '$baseUrl/diels-alder-pericyclic-frontier-orbitals.html',
  );

  static const EditorialGuideLink sn1Sn2 = EditorialGuideLink(
    slug: 'sn1-vs-sn2-reaction-kinetics.html',
    title: 'Nucleophilic Substitution: SN1 vs SN2 Pathways',
    url: '$baseUrl/sn1-vs-sn2-reaction-kinetics.html',
  );

  static const EditorialGuideLink transitionState = EditorialGuideLink(
    slug: 'transition-state-theory-activation-energy.html',
    title: 'Transition-State Theory & Activation Barriers',
    url: '$baseUrl/transition-state-theory-activation-energy.html',
  );

  static const EditorialGuideLink mlip = EditorialGuideLink(
    slug: 'machine-learning-interatomic-potentials.html',
    title: 'Equivariant Neural Force Fields vs MMFF94 & DFT',
    url: '$baseUrl/machine-learning-interatomic-potentials.html',
  );

  static const EditorialGuideLink opioidMor = EditorialGuideLink(
    slug: 'opioid-mu-receptor-biased-agonism-naloxone.html',
    title: 'Mu-Opioid Receptor Biased Agonism & Naloxone',
    url: '$baseUrl/opioid-mu-receptor-biased-agonism-naloxone.html',
  );

  static const EditorialGuideLink insulinDka = EditorialGuideLink(
    slug: 'insulin-receptor-tyrosine-kinase-dka-kinetics.html',
    title: 'Insulin Receptor RTK, GLUT4 & DKA Kinetics',
    url: '$baseUrl/insulin-receptor-tyrosine-kinase-dka-kinetics.html',
  );

  static const EditorialGuideLink doac = EditorialGuideLink(
    slug: 'anticoagulant-doac-factor-xa-thrombin-kinetics.html',
    title: 'DOACs: Factor Xa vs. Thrombin Kinetics',
    url: '$baseUrl/anticoagulant-doac-factor-xa-thrombin-kinetics.html',
  );

  static const EditorialGuideLink localAnesthetic = EditorialGuideLink(
    slug: 'local-anesthetic-voltage-gated-sodium-channel.html',
    title: 'Local Anesthetics: Nav1.5/1.7 Blockade & LAST',
    url: '$baseUrl/local-anesthetic-voltage-gated-sodium-channel.html',
  );

  static const EditorialGuideLink enzymeKinetics = EditorialGuideLink(
    slug: 'enzyme-kinetics-michaelis-menten-allosteric.html',
    title: 'Michaelis-Menten & Hill Cooperativity',
    url: '$baseUrl/enzyme-kinetics-michaelis-menten-allosteric.html',
  );

  static const EditorialGuideLink dftCcsd = EditorialGuideLink(
    slug: 'dft-b3lyp-vs-coupled-cluster-ccsd-t.html',
    title: 'DFT (B3LYP-D3) vs. Coupled Cluster CCSD(T)',
    url: '$baseUrl/dft-b3lyp-vs-coupled-cluster-ccsd-t.html',
  );

  static const EditorialGuideLink molecularDynamics = EditorialGuideLink(
    slug: 'molecular-dynamics-langevin-thermostat-rmsd.html',
    title: 'Molecular Dynamics: Langevin, PME & RMSD',
    url: '$baseUrl/molecular-dynamics-langevin-thermostat-rmsd.html',
  );

  static const EditorialGuideLink sepsis = EditorialGuideLink(
    slug: 'sepsis-hemodynamics-glycocalyx-vasopressors.html',
    title: 'Septic Shock: Glycocalyx & Vasopressors',
    url: '$baseUrl/sepsis-hemodynamics-glycocalyx-vasopressors.html',
  );

  static const EditorialGuideLink actionPotential = EditorialGuideLink(
    slug: 'action-potential-hodgkin-huxley-ion-channels.html',
    title: 'Hodgkin-Huxley Action Potential & Classes',
    url: '$baseUrl/action-potential-hodgkin-huxley-ion-channels.html',
  );

  static const EditorialGuideLink hepaticExtraction = EditorialGuideLink(
    slug: 'hepatic-first-pass-extraction-child-pugh.html',
    title: 'Hepatic First-Pass Extraction & Child-Pugh',
    url: '$baseUrl/hepatic-first-pass-extraction-child-pugh.html',
  );

  /// Resolves a reaction title, drug name, or slug to its matching monograph.
  /// Falls back to [defaultLibraryGuide] (`https://quantumforgeapp.com/guides/`).
  static EditorialGuideLink resolveGuideForReaction(String titleOrSlug) {
    final q = titleOrSlug.toLowerCase().trim();
    if (q.isEmpty) return defaultLibraryGuide;

    if (q.contains('warfarin') || q.contains('vkorc1') || q.contains('coumadin')) {
      return warfarin;
    }
    if (q.contains('apixaban') || q.contains('rivaroxaban') || q.contains('dabigatran') || q.contains('doac') || q.contains('factor xa') || q.contains('thrombin')) {
      return doac;
    }
    if (q.contains('aspirin') || q.contains('acetylsalicylic') || q.contains('cox-1') || q.contains('cox1') || q.contains('ser-530') || q.contains('ser530')) {
      return aspirin;
    }
    if (q.contains('acetaminophen') || q.contains('paracetamol') || q.contains('napqi') || q.contains('tylenol') || q.contains('panadol') || q.contains('acetylcysteine')) {
      return acetaminophen;
    }
    if (q.contains('amoxicillin') || q.contains('penicillin') || q.contains('cephalosporin') || q.contains('beta-lactam') || q.contains('pbp2a') || q.contains('tem-52') || q.contains('augmentin') || q.contains('mrsa')) {
      return betaLactam;
    }
    if (q.contains('statin') || q.contains('atorvastatin') || q.contains('rosuvastatin') || q.contains('simvastatin') || q.contains('hmg-coa')) {
      return statin;
    }
    if (q.contains('morphine') || q.contains('fentanyl') || q.contains('naloxone') || q.contains('opioid') || q.contains('oprm1')) {
      return opioidMor;
    }
    if (q.contains('insulin') || q.contains('glut4') || q.contains('dka') || q.contains('ketoacidosis')) {
      return insulinDka;
    }
    if (q.contains('lidocaine') || q.contains('bupivacaine') || q.contains('ropivacaine') || q.contains('local anesthetic') || q.contains('nav1.5') || q.contains('nav1.7')) {
      return localAnesthetic;
    }
    if (q.contains('herg') || q.contains('kv11.1') || q.contains('torsades') || q.contains('dofetilide') || q.contains('sotalol') || q.contains('qt')) {
      return herg;
    }
    if (q.contains('amiodarone') || q.contains('flecainide') || q.contains('hodgkin') || q.contains('antiarrhythmic') || q.contains('vaughan')) {
      return actionPotential;
    }
    if (q.contains('norepinephrine') || q.contains('vasopressin') || q.contains('sepsis') || q.contains('septic') || q.contains('glycocalyx')) {
      return sepsis;
    }
    if (q.contains('cyp2c') || q.contains('cyp2d6') || q.contains('cyp3a4') || q.contains('cyp450') || q.contains('clopidogrel') || q.contains('plavix') || q.contains('pharmacogenom')) {
      return cyp450;
    }
    if (q.contains('child-pugh') || q.contains('first-pass') || q.contains('hepatic') || q.contains('propranolol') || q.contains('cirrhosis')) {
      return hepaticExtraction;
    }
    if (q.contains('diels') || q.contains('cycloaddition') || q.contains('pericyclic') || q.contains('homo') || q.contains('lumo')) {
      return dielsAlder;
    }
    if (q.contains('sn1') || q.contains('sn2') || q.contains('walden') || q.contains('nucleophilic substitution')) {
      return sn1Sn2;
    }
    if (q.contains('michaelis') || q.contains('lineweaver') || q.contains('enzyme') || q.contains('allosteric') || q.contains('hill')) {
      return enzymeKinetics;
    }
    if (q.contains('b3lyp') || q.contains('ccsd') || q.contains('hartree') || q.contains('dft')) {
      return dftCcsd;
    }
    if (q.contains('langevin') || q.contains('molecular dynamics') || q.contains('rmsd') || q.contains('verlet') || q.contains('fep')) {
      return molecularDynamics;
    }
    if (q.contains('mace') || q.contains('painn') || q.contains('mlip') || q.contains('neural') || q.contains('mmff94')) {
      return mlip;
    }
    if (q.contains('transition state') || q.contains('ci-neb') || q.contains('eyring') || q.contains('activation energy') || q.contains('saddle')) {
      return transitionState;
    }
    if (q.contains('anion gap') || q.contains('henderson') || q.contains('acid-base') || q.contains('bicarbonate')) {
      return acidBase;
    }
    if (q.contains('ards') || q.contains('ventilation') || q.contains('peep') || q.contains('alveol')) {
      return ardsVentilation;
    }
    if (q.contains('nephron') || q.contains('glomerul') || q.contains('raas') || q.contains('gfr')) {
      return nephronRaas;
    }
    if (q.contains('willis') || q.contains('cerebral') || q.contains('autoregulation') || q.contains('mca') || q.contains('ica')) {
      return circleOfWillis;
    }
    if (q.contains('coronary') || q.contains('ffr') || q.contains('stent') || q.contains('lad') || q.contains('bifurcation')) {
      return coronaryFfr;
    }

    return defaultLibraryGuide;
  }

  /// Resolves an organ system, anatomical structure, or 3D theater tag to its
  /// matching clinical physiology monograph.
  static EditorialGuideLink resolveGuideForOrganSystem(String organSystemOrTag) {
    final q = organSystemOrTag.toLowerCase().trim();
    if (q.isEmpty) return defaultLibraryGuide;

    if (q.contains('cardio') || q.contains('cardiac') || q.contains('heart') || q.contains('coronary') || q.contains('lad') || q.contains('lcx') || q.contains('rca') || q.contains('ffr') || q.contains('stent') || q.contains('aort') || q.contains('valve')) {
      if (q.contains('ecg') || q.contains('action potential') || q.contains('purkinje') || q.contains('arrhythm') || q.contains('sa node') || q.contains('av node')) {
        return actionPotential;
      }
      if (q.contains('herg') || q.contains('qt') || q.contains('torsades')) {
        return herg;
      }
      return coronaryFfr;
    }
    if (q.contains('neuro') || q.contains('brain') || q.contains('willis') || q.contains('cerebr') || q.contains('dsa') || q.contains('mca') || q.contains('aca') || q.contains('basilar') || q.contains('spinal')) {
      return circleOfWillis;
    }
    if (q.contains('nephro') || q.contains('renal') || q.contains('kidney') || q.contains('glomerul') || q.contains('jga') || q.contains('macula') || q.contains('raas') || q.contains('tubule')) {
      return nephronRaas;
    }
    if (q.contains('pulmo') || q.contains('lung') || q.contains('ards') || q.contains('alveol') || q.contains('trachea') || q.contains('bronch') || q.contains('vent')) {
      return ardsVentilation;
    }
    if (q.contains('sepsis') || q.contains('shock') || q.contains('vasopressor') || q.contains('glycocalyx')) {
      return sepsis;
    }
    if (q.contains('hepat') || q.contains('liver') || q.contains('portal') || q.contains('first-pass')) {
      return hepaticExtraction;
    }
    if (q.contains('endocrin') || q.contains('pancrea') || q.contains('insulin') || q.contains('dka')) {
      return insulinDka;
    }
    if (q.contains('acid') || q.contains('anion gap') || q.contains('bicarbonate')) {
      return acidBase;
    }

    return defaultLibraryGuide;
  }
}
