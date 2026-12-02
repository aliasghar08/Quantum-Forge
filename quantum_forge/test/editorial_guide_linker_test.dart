import 'package:flutter_test/flutter_test.dart';
import 'package:quantum_forge/core/services/editorial_guide_linker.dart';

void main() {
  group('EditorialGuideLinker', () {
    test('resolves reaction and drug names to exact guide URLs', () {
      expect(
        EditorialGuideLinker.resolveGuideForReaction('Warfarin VKORC1').url,
        'https://quantumforgeapp.com/guides/warfarin-cyp2c9-vkorc1-dosing.html',
      );
      expect(
        EditorialGuideLinker.resolveGuideForReaction('Acetaminophen NAPQI').url,
        'https://quantumforgeapp.com/guides/acetaminophen-napqi-hepatotoxicity.html',
      );
      expect(
        EditorialGuideLinker.resolveGuideForReaction('Fentanyl Naloxone MOR').url,
        'https://quantumforgeapp.com/guides/opioid-mu-receptor-biased-agonism-naloxone.html',
      );
      expect(
        EditorialGuideLinker.resolveGuideForReaction('Apixaban Factor Xa').url,
        'https://quantumforgeapp.com/guides/anticoagulant-doac-factor-xa-thrombin-kinetics.html',
      );
      expect(
        EditorialGuideLinker.resolveGuideForReaction('Bupivacaine Nav1.5').url,
        'https://quantumforgeapp.com/guides/local-anesthetic-voltage-gated-sodium-channel.html',
      );
      expect(
        EditorialGuideLinker.resolveGuideForReaction('Diels-Alder Cycloaddition').url,
        'https://quantumforgeapp.com/guides/diels-alder-pericyclic-frontier-orbitals.html',
      );
      expect(
        EditorialGuideLinker.resolveGuideForReaction('B3LYP-D3 vs CCSD(T)').url,
        'https://quantumforgeapp.com/guides/dft-b3lyp-vs-coupled-cluster-ccsd-t.html',
      );
      expect(
        EditorialGuideLinker.resolveGuideForReaction('Unknown Molecule').url,
        EditorialGuideLinker.guidesHomeUrl,
      );
    });

    test('resolves organ systems and 3D theaters to clinical guides', () {
      expect(
        EditorialGuideLinker.resolveGuideForOrganSystem('Cardiovascular LAD Bifurcation').url,
        'https://quantumforgeapp.com/guides/coronary-bifurcation-ffr-hemodynamics.html',
      );
      expect(
        EditorialGuideLinker.resolveGuideForOrganSystem('Cerebrovascular Circle of Willis').url,
        'https://quantumforgeapp.com/guides/circle-of-willis-cerebral-hemodynamics.html',
      );
      expect(
        EditorialGuideLinker.resolveGuideForOrganSystem('Renal Glomerulus JGA').url,
        'https://quantumforgeapp.com/guides/nephron-raas-gfr-filtration-dynamics.html',
      );
      expect(
        EditorialGuideLinker.resolveGuideForOrganSystem('Pulmonary ARDS Ventilation').url,
        'https://quantumforgeapp.com/guides/ards-mechanical-ventilation-lung-mechanics.html',
      );
      expect(
        EditorialGuideLinker.resolveGuideForOrganSystem('Cardiac Action Potential SA Node').url,
        'https://quantumforgeapp.com/guides/action-potential-hodgkin-huxley-ion-channels.html',
      );
      expect(
        EditorialGuideLinker.resolveGuideForOrganSystem('Septic Shock Vasopressors').url,
        'https://quantumforgeapp.com/guides/sepsis-hemodynamics-glycocalyx-vasopressors.html',
      );
    });
  });
}
