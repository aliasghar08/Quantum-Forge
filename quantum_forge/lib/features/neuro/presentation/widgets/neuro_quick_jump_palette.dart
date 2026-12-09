import 'package:flutter/material.dart';

enum NeuroJumpCategory {
  subLab('Sub-Lab'),
  crisis('Crisis Preset'),
  layer('3D Layer'),
  imaging('Neuroimaging'),
  drug('Pharmacology');

  final String label;
  const NeuroJumpCategory(this.label);
}

class NeuroJumpCommand {
  final String id;
  final String title;
  final String subtitle;
  final NeuroJumpCategory category;
  final IconData icon;
  final Color accentColor;
  final String keywords;

  const NeuroJumpCommand({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.icon,
    required this.accentColor,
    required this.keywords,
  });
}

const List<NeuroJumpCommand> kNeuroJumpCommands = [
  // Clinical Sub-Labs
  NeuroJumpCommand(
    id: 'lab:tcd',
    title: 'Jump to: TCD Lindegaard Vasospasm',
    subtitle: 'Bedside Transcranial Doppler MCA/ICA velocity & Lindegaard ratio',
    category: NeuroJumpCategory.subLab,
    icon: Icons.waves_rounded,
    accentColor: Color(0xFF38BDF8),
    keywords: 'tcd transcranial doppler lindegaard vasospasm mca sah',
  ),
  NeuroJumpCommand(
    id: 'lab:qeeg',
    title: 'Jump to: qEEG Spectral Power & Alpha/Delta',
    subtitle: 'Quantitative EEG spectrogram, burst suppression & seizure burden',
    category: NeuroJumpCategory.subLab,
    icon: Icons.graphic_eq_rounded,
    accentColor: Color(0xFF00E676),
    keywords: 'qeeg spectral eeg alpha delta seizure status epilepticus',
  ),
  NeuroJumpCommand(
    id: 'lab:emg',
    title: 'Jump to: EMG/NCS Conduction & H-Reflex',
    subtitle: 'Compound muscle action potentials, F-waves & neuromuscular junction',
    category: NeuroJumpCategory.subLab,
    icon: Icons.bolt_rounded,
    accentColor: Color(0xFFF59E0B),
    keywords: 'emg ncs conduction h-reflex cmap nmj',
  ),
  NeuroJumpCommand(
    id: 'lab:csf',
    title: 'Jump to: CSF & Ventricular Flow',
    subtitle: 'Monro-Kellie doctrine, EVD drainage & CSF opening pressure',
    category: NeuroJumpCategory.subLab,
    icon: Icons.water_drop_rounded,
    accentColor: Color(0xFF38BDF8),
    keywords: 'csf evd ventricle hydrocephalus monro kellie icp',
  ),
  NeuroJumpCommand(
    id: 'lab:cranial_nerves',
    title: 'Jump to: Cranial Nerves I–XII Exam',
    subtitle: 'Brainstem reflex localization & pupillary light arc',
    category: NeuroJumpCategory.subLab,
    icon: Icons.visibility_rounded,
    accentColor: Color(0xFFA78BFA),
    keywords: 'cranial nerves brainstem cn3 pupil oculomotor',
  ),
  NeuroJumpCommand(
    id: 'lab:plexus',
    title: 'Jump to: Brachial & Lumbosacral Plexus',
    subtitle: 'Erb-Duchenne, Klumpke, sciatic & cauda equina localization',
    category: NeuroJumpCategory.subLab,
    icon: Icons.account_tree_rounded,
    accentColor: Color(0xFF10B981),
    keywords: 'plexus brachial lumbosacral erb klumpke sciatic',
  ),
  NeuroJumpCommand(
    id: 'lab:dbs',
    title: 'Open: DBS STN Beta-LFP & Neuromodulation',
    subtitle: 'Subthalamic nucleus 13–30 Hz beta-band suppression & VTA',
    category: NeuroJumpCategory.subLab,
    icon: Icons.psychology_rounded,
    accentColor: Color(0xFFEC4899),
    keywords: 'dbs stn beta lfp parkinsons neuromodulation frontier',
  ),
  NeuroJumpCommand(
    id: 'lab:fno',
    title: 'Open: NeuroFNO Perfusion & Digital Twin',
    subtitle: 'Fourier Neural Operator CBF/CBV/MTT penumbra mismatch',
    category: NeuroJumpCategory.subLab,
    icon: Icons.biotech_rounded,
    accentColor: Color(0xFF38BDF8),
    keywords: 'fno perfusion research digital twin cbf mtt',
  ),
  NeuroJumpCommand(
    id: 'lab:spine',
    title: 'Open: Spinal Cord Tract Localizer',
    subtitle: 'Brown-Sequard, Anterior Cord, Central Cord & Dorsal Column syndromes',
    category: NeuroJumpCategory.subLab,
    icon: Icons.linear_scale_rounded,
    accentColor: Color(0xFFF59E0B),
    keywords: 'spinal cord localizer brown sequard anterior central syrinx',
  ),
  NeuroJumpCommand(
    id: 'lab:osce',
    title: 'Open: Timed Neurology OSCE Exam',
    subtitle: 'Masked clinical board vignettes with real-time ICU telemetry',
    category: NeuroJumpCategory.subLab,
    icon: Icons.timer_rounded,
    accentColor: Color(0xFFFFB74D),
    keywords: 'osce exam board quiz timed',
  ),

  // Crisis & Situation Triggers
  NeuroJumpCommand(
    id: 'crisis:uncal_herniation',
    title: 'Trigger: Uncal Herniation & Cushing Reflex',
    subtitle: 'Ipsilateral CN III palsy, ICP > 28 mmHg, reactive HTN + bradycardia',
    category: NeuroJumpCategory.crisis,
    icon: Icons.warning_amber_rounded,
    accentColor: Color(0xFFEF4444),
    keywords: 'uncal herniation cushing reflex icp blown pupil',
  ),
  NeuroJumpCommand(
    id: 'crisis:left_m1_stroke',
    title: 'Trigger: Acute Left M1 MCA Stroke',
    subtitle: 'Hyperdense M1 sign, core-penumbra mismatch & thrombectomy ready',
    category: NeuroJumpCategory.crisis,
    icon: Icons.flash_on_rounded,
    accentColor: Color(0xFFEF4444),
    keywords: 'm1 stroke lvo mca thrombectomy aphasia',
  ),
  NeuroJumpCommand(
    id: 'crisis:ruptured_acom_sah',
    title: 'Trigger: Ruptured ACom SAH (Fisher 3–4)',
    subtitle: 'Basal cistern hemorrhage, Day-7 vasospasm & SIADH/CSW risk',
    category: NeuroJumpCategory.crisis,
    icon: Icons.bubble_chart_rounded,
    accentColor: Color(0xFFF59E0B),
    keywords: 'sah aneurysm acom vasospasm fisher subarachnoid',
  ),
  NeuroJumpCommand(
    id: 'crisis:status_epilepticus',
    title: 'Trigger: Refractory Status Epilepticus',
    subtitle: 'Generalized 3–4 Hz spike-wave discharges & benzodiazepine protocol',
    category: NeuroJumpCategory.crisis,
    icon: Icons.electric_bolt_rounded,
    accentColor: Color(0xFFA78BFA),
    keywords: 'status epilepticus seizure eeg spike',
  ),
  NeuroJumpCommand(
    id: 'crisis:autonomic_dysreflexia',
    title: 'Trigger: T6+ Autonomic Dysreflexia',
    subtitle: 'Cross-organ paroxysmal SBP > 200 mmHg + baroreflex bradycardia',
    category: NeuroJumpCategory.crisis,
    icon: Icons.favorite_rounded,
    accentColor: Color(0xFFEC4899),
    keywords: 'autonomic dysreflexia t6 sci hypertension bradycardia',
  ),
  NeuroJumpCommand(
    id: 'crisis:phrenic_sci',
    title: 'Trigger: C3–C5 Phrenic Nerve Hypoventilation',
    subtitle: 'Cross-organ diaphragmatic weakness, rising PaCO2 & respiratory acidosis',
    category: NeuroJumpCategory.crisis,
    icon: Icons.air_rounded,
    accentColor: Color(0xFF38BDF8),
    keywords: 'c3 c4 c5 phrenic respiratory paco2 pulmovent',
  ),

  // 11 Anatomical 3D Layers
  NeuroJumpCommand(
    id: 'layer:all',
    title: 'Layer: All Nervous System Layers',
    subtitle: 'Composite glassmorphic brain, Circle of Willis, CSF & tracts',
    category: NeuroJumpCategory.layer,
    icon: Icons.layers_rounded,
    accentColor: Color(0xFF38BDF8),
    keywords: 'layer all composite',
  ),
  NeuroJumpCommand(
    id: 'layer:cortical',
    title: 'Layer: Cerebral Cortex & Lobes',
    subtitle: 'Frontal, parietal, temporal, occipital & Broca/Wernicke areas',
    category: NeuroJumpCategory.layer,
    icon: Icons.psychology_alt_rounded,
    accentColor: Color(0xFF38BDF8),
    keywords: 'layer cortical cortex lobes',
  ),
  NeuroJumpCommand(
    id: 'layer:vessels',
    title: 'Layer: Circle of Willis & Sinuses',
    subtitle: 'ICA, M1/M2 MCA, A1/A2 ACA, ACom, Basilar & PICA',
    category: NeuroJumpCategory.layer,
    icon: Icons.alt_route_rounded,
    accentColor: Color(0xFFEF4444),
    keywords: 'layer vessels circle of willis arteries mca',
  ),
  NeuroJumpCommand(
    id: 'layer:csf',
    title: 'Layer: Ventricles & CSF Flow',
    subtitle: 'Lateral, 3rd, 4th ventricles & aqueductal pulsatile flow',
    category: NeuroJumpCategory.layer,
    icon: Icons.water_rounded,
    accentColor: Color(0xFF38BDF8),
    keywords: 'layer csf ventricles',
  ),
  NeuroJumpCommand(
    id: 'layer:spine',
    title: 'Layer: C1–L5 Spinal Cord Tracts',
    subtitle: 'Corticospinal, dorsal columns & spinothalamic columns',
    category: NeuroJumpCategory.layer,
    icon: Icons.view_column_rounded,
    accentColor: Color(0xFFF59E0B),
    keywords: 'layer spine spinal cord tracts',
  ),
  NeuroJumpCommand(
    id: 'layer:cranial',
    title: 'Layer: Cranial Nerves I–XII',
    subtitle: 'Brainstem root entry zones & skull base exits',
    category: NeuroJumpCategory.layer,
    icon: Icons.hub_rounded,
    accentColor: Color(0xFFA78BFA),
    keywords: 'layer cranial nerves',
  ),
  NeuroJumpCommand(
    id: 'layer:penumbra',
    title: 'Layer: Ischemic Core vs. Penumbra',
    subtitle: 'Salvageable hypoperfused cortex vs. infarcted core',
    category: NeuroJumpCategory.layer,
    icon: Icons.blur_on_rounded,
    accentColor: Color(0xFFEF4444),
    keywords: 'layer penumbra core stroke',
  ),
  NeuroJumpCommand(
    id: 'layer:pns',
    title: 'Layer: Peripheral Nervous System (PNS)',
    subtitle: 'Brachial/lumbosacral plexuses & peripheral motor/sensory nerves',
    category: NeuroJumpCategory.layer,
    icon: Icons.polyline_rounded,
    accentColor: Color(0xFF10B981),
    keywords: 'layer pns peripheral nerve',
  ),
  NeuroJumpCommand(
    id: 'layer:ans',
    title: 'Layer: Autonomic Sympathetic & Parasympathetic',
    subtitle: 'Thoracolumbar T1–L2 chain & craniosacral vagal/pelvic outflow',
    category: NeuroJumpCategory.layer,
    icon: Icons.compare_arrows_rounded,
    accentColor: Color(0xFFEC4899),
    keywords: 'layer ans autonomic sympathetic parasympathetic',
  ),
  NeuroJumpCommand(
    id: 'layer:sensory',
    title: 'Layer: Special Senses (Visual/Auditory/Vestibular)',
    subtitle: 'Optic chiasm/radiations, CN VIII & vestibulo-ocular pathways',
    category: NeuroJumpCategory.layer,
    icon: Icons.remove_red_eye_rounded,
    accentColor: Color(0xFFF59E0B),
    keywords: 'layer sensory visual optic auditory',
  ),
  NeuroJumpCommand(
    id: 'layer:synapse',
    title: 'Layer: Synaptic Cleft & NMJ',
    subtitle: 'Presynaptic Ca2+ vesicle docking, ACh release & nAChR gating',
    category: NeuroJumpCategory.layer,
    icon: Icons.grain_rounded,
    accentColor: Color(0xFF10B981),
    keywords: 'layer synaptic cleft nmj ach',
  ),

  // Neuroimaging Correlator Presets
  NeuroJumpCommand(
    id: 'img:ncct',
    title: 'Imaging: Non-Contrast Head CT (NCCT)',
    subtitle: 'Hyperdense M1, Fisher SAH, Epidural/Subdural & Midline Shift',
    category: NeuroJumpCategory.imaging,
    icon: Icons.medical_information_rounded,
    accentColor: Color(0xFF38BDF8),
    keywords: 'imaging ncct ct head epidural subdural sah m1',
  ),
  NeuroJumpCommand(
    id: 'img:mri',
    title: 'Imaging: Brain MRI (DWI / ADC / FLAIR / T1+C)',
    subtitle: 'DWI/FLAIR penumbra mismatch, ring-enhancing glioma & MS',
    category: NeuroJumpCategory.imaging,
    icon: Icons.biotech_rounded,
    accentColor: Color(0xFFA78BFA),
    keywords: 'imaging mri dwi adc flair glioma ms dawsons',
  ),
  NeuroJumpCommand(
    id: 'img:spine_mri',
    title: 'Imaging: Sagittal T2 Spine MRI',
    subtitle: 'C5-C6 myelomalacia, holocord syrinx & L4-L5 cauda equina',
    category: NeuroJumpCategory.imaging,
    icon: Icons.view_day_rounded,
    accentColor: Color(0xFF10B981),
    keywords: 'imaging spine mri t2 myelomalacia syrinx cauda equina',
  ),

  // Molecular Neuropharmacology Bridges
  NeuroJumpCommand(
    id: 'drug:pharmacology',
    title: 'Open: Molecular Neuropharmacology & BBB Bridge',
    subtitle: 'Alteplase, Nimodipine, Mannitol, Levetiracetam & BBB logBB',
    category: NeuroJumpCategory.drug,
    icon: Icons.medication_rounded,
    accentColor: Color(0xFF38BDF8),
    keywords: 'drug pharmacology alteplase nimodipine mannitol levetiracetam bbb',
  ),
];

class NeuroQuickJumpPalette extends StatefulWidget {
  final ValueChanged<NeuroJumpCommand> onSelect;

  const NeuroQuickJumpPalette({super.key, required this.onSelect});

  static Future<void> show(
    BuildContext context, {
    required ValueChanged<NeuroJumpCommand> onSelect,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.72),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: NeuroQuickJumpPalette(
          onSelect: (cmd) {
            Navigator.of(ctx).pop();
            onSelect(cmd);
          },
        ),
      ),
    );
  }

  @override
  State<NeuroQuickJumpPalette> createState() => _NeuroQuickJumpPaletteState();
}

class _NeuroQuickJumpPaletteState extends State<NeuroQuickJumpPalette> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<NeuroJumpCommand> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return kNeuroJumpCommands;
    return kNeuroJumpCommands
        .where((c) =>
            c.title.toLowerCase().contains(q) ||
            c.subtitle.toLowerCase().contains(q) ||
            c.keywords.toLowerCase().contains(q) ||
            c.category.label.toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final items = _filtered;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640, maxHeight: 520),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF0B1120),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.45)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.65),
              blurRadius: 28,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              child: TextField(
                key: const Key('neuro_quick_jump_input'),
                controller: _searchCtrl,
                autofocus: true,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'Jump to sub-lab, crisis preset, 3D layer, imaging, or drug…',
                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                  prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF38BDF8)),
                  suffixIcon: Container(
                    margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'ESC',
                      style: TextStyle(color: Colors.white54, fontSize: 10, fontFamily: 'monospace'),
                    ),
                  ),
                  filled: true,
                  fillColor: const Color(0xFF0F172A),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFF1E293B)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFF1E293B)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFF38BDF8)),
                  ),
                ),
                onChanged: (val) => setState(() => _query = val),
                onSubmitted: (_) {
                  if (items.isNotEmpty) {
                    widget.onSelect(items.first);
                  }
                },
              ),
            ),
            const Divider(height: 1, color: Color(0xFF1E293B)),
            Flexible(
              child: items.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No matching neurology command found.',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(height: 1, color: Color(0xFF111827)),
                      itemBuilder: (context, index) {
                        final cmd = items[index];
                        return Material(
                          color: Colors.transparent,
                          child: ListTile(
                            dense: true,
                            leading: Icon(cmd.icon, color: cmd.accentColor, size: 18),
                            title: Text(
                              cmd.title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              cmd.subtitle,
                              style: const TextStyle(color: Colors.white54, fontSize: 11),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: cmd.accentColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: cmd.accentColor.withValues(alpha: 0.35)),
                              ),
                              child: Text(
                                cmd.category.label,
                                style: TextStyle(
                                  color: cmd.accentColor,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            onTap: () => widget.onSelect(cmd),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
