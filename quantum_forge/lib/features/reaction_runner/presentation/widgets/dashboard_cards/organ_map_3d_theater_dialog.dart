import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quantum_forge/features/organ_articles/presentation/organ_structure_article_screen.dart';
import 'package:quantum_forge/features/pharmacopeia/data/medicine_pharmacology_profile.dart';
import 'dossier_drug_twin_resolver.dart';
import 'medical_dossier_diagrams.dart';
import 'organ_map_three_engine.dart';

/// Full-Screen 100vw x 100vh 3D Multi-Organ Physics Theater with Esc dismissal,
/// PBR mode switcher, coronal cutaway slider, floating Click-to-Inspect card,
/// smooth 3D camera focus, and native Verified Literature Article launch.
class OrganMap3dTheaterDialog extends StatefulWidget {
  final String medicineName;
  final List<OrganProfileSpec> organProfiles;
  final int initialSelectedOrgan;
  final List<int> highlightedOrgans;
  final Map<String, dynamic> initialTwinState;
  final MedicinePharmacologyProfile? pharmacologyProfile;
  final DrugTwinSpec? twinSpec;

  const OrganMap3dTheaterDialog({
    super.key,
    required this.medicineName,
    required this.organProfiles,
    this.initialSelectedOrgan = 1,
    this.highlightedOrgans = const [],
    this.initialTwinState = const {},
    this.pharmacologyProfile,
    this.twinSpec,
  });

  static Future<void> open(
    BuildContext context, {
    required String medicineName,
    required List<OrganProfileSpec> organProfiles,
    int initialSelectedOrgan = 1,
    List<int> highlightedOrgans = const [],
    Map<String, dynamic> initialTwinState = const {},
    MedicinePharmacologyProfile? pharmacologyProfile,
    DrugTwinSpec? twinSpec,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      useSafeArea: false,
      builder: (_) => OrganMap3dTheaterDialog(
        medicineName: medicineName,
        organProfiles: organProfiles,
        initialSelectedOrgan: initialSelectedOrgan,
        highlightedOrgans: highlightedOrgans,
        initialTwinState: initialTwinState,
        pharmacologyProfile: pharmacologyProfile,
        twinSpec: twinSpec,
      ),
    );
  }

  @override
  State<OrganMap3dTheaterDialog> createState() =>
      _OrganMap3dTheaterDialogState();
}

class _OrganMap3dTheaterDialogState extends State<OrganMap3dTheaterDialog> {
  static const List<({String id, String name, String latin})> _organMeta = [
    (id: 'brain', name: 'Brain & CNS', latin: 'Encephalon / BBB'),
    (id: 'stomach', name: 'Stomach & Gastric Mucosa', latin: 'Gaster / Tunica mucosa'),
    (id: 'liver', name: 'Liver (CYP450)', latin: 'Hepar / Lobulus hepaticus'),
    (id: 'heart', name: 'Heart & Aorta', latin: 'Cor et Arcus aortae'),
    (id: 'kidneys', name: 'Kidneys (eGFR)', latin: 'Renes / Nephronum'),
    (id: 'lungs', name: 'Lungs (Alveolar)', latin: 'Pulmones / Alveoli'),
    (id: 'pancreas', name: 'Pancreas (Endocrine)', latin: 'Pancreas / Insulae'),
  ];

  late int _selectedOrgan;
  String _renderMode = 'photorealistic';
  double _cutaway = 0.0;
  bool _showTags = true;
  bool _showInspectCard = true;
  OrganMapThreeBridge? _bridge;

  @override
  void initState() {
    super.initState();
    _selectedOrgan = widget.initialSelectedOrgan;
    OrganMapThreeBridge.ensureViewFactory();
  }

  @override
  void dispose() {
    _bridge?.dispose();
    super.dispose();
  }

  OrganProfileSpec _profileForIndex(int idx) {
    if (idx >= 0 && idx < widget.organProfiles.length) {
      return widget.organProfiles[idx];
    }
    if (idx == 5) {
      return const OrganProfileSpec(
        organ: 'Lungs (Alveolar)',
        badge: 'PULMONARY PERFUSION',
        icon: Icons.air_rounded,
        color: Color(0xFF38BDF8),
        primarySign: 'Alveolar-capillary gas exchange & first-pass pulmonary uptake',
        pathophysiology:
            'Pulmonary endothelial ACE activity, surfactant compliance, and hypoxic vasoconstriction govern systemic oxygenation and drug clearance.',
        clinicalManagement:
            'Monitor SpO2, respiratory rate, and bronchospasm risk; adjust beta-agonist or oxygen support.',
        citation: 'West JB, Respiratory Physiology',
        doi: '10.1152/japplphysiol.00112.2012',
      );
    }
    if (idx == 6) {
      return const OrganProfileSpec(
        organ: 'Pancreas (Endocrine)',
        badge: 'INCRETIN & ISLET AXIS',
        icon: Icons.biotech_rounded,
        color: Color(0xFFF59E0B),
        primarySign: 'Beta-cell insulin secretion & exocrine acinar enzyme tone',
        pathophysiology:
            'Glucose-dependent GLP-1R stimulation and pancreatic ductal perfusion regulate postprandial insulin-glucagon balance.',
        clinicalManagement:
            'Monitor fasting glucose, HbA1c, and evaluate severe epigastric pain for pancreatitis.',
        citation: 'Nauck MA et al., Diabetologia',
        doi: '10.1007/s00125-021-05447-x',
      );
    }
    return widget.organProfiles[idx.clamp(0, widget.organProfiles.length - 1)];
  }

  ({String id, String name, String latin}) _metaForIndex(int idx) {
    if (idx >= 0 && idx < _organMeta.length) return _organMeta[idx];
    return _organMeta[idx.clamp(0, _organMeta.length - 1)];
  }

  DynamicOrganDrugMonograph? _buildDynamicMonograph(int organIdx) {
    final profile = widget.pharmacologyProfile;
    final spec = widget.twinSpec;
    if (profile == null || spec == null) return null;
    final meta = _metaForIndex(organIdx);
    return DossierDrugTwinResolver.resolveOrganMonograph(
      profile: profile,
      spec: spec,
      organId: meta.id,
      receptorOccupancy:
          (widget.initialTwinState['occupancy'] as num?)?.toDouble() ?? 0.78,
      doseMultiplier:
          (widget.initialTwinState['dose'] as num?)?.toDouble() ?? 1.0,
      egfr: (widget.initialTwinState['egfr'] as num?)?.toDouble() ?? 95.0,
      childPugh: (widget.initialTwinState['hepatic'] ?? 'A').toString(),
      cypPhenotype: (widget.initialTwinState['cyp'] ?? 'EM').toString(),
      species: (widget.initialTwinState['species'] ?? 'Human').toString(),
    );
  }

  void _openOrganArticle(BuildContext context, int organIdx) {
    final active = _profileForIndex(organIdx);
    final meta = _metaForIndex(organIdx);
    final dyn = _buildDynamicMonograph(organIdx);
    _bridge?.focusOrgan(organIdx);

    OrganStructureArticleScreen.open(
      context,
      structureId: meta.id,
      structureName: dyn != null
          ? '${widget.medicineName} × ${active.organ}'
          : active.organ,
      organSystem: dyn?.organSystem ?? active.badge,
      latinName: meta.latin,
      contextPearl: active.clinicalManagement,
      dynamicDrugMonograph: dyn,
      curatedDrugSources:
          widget.pharmacologyProfile?.verifiedSources ?? const [],
    );
  }

  void _selectOrgan(int idx) {
    setState(() {
      _selectedOrgan = idx;
      _showInspectCard = true;
    });
    _bridge?.focusOrgan(idx);
  }

  @override
  Widget build(BuildContext context) {
    final active = _profileForIndex(_selectedOrgan);
    final meta = _metaForIndex(_selectedOrgan);
    final dyn = _buildDynamicMonograph(_selectedOrgan);
    final occPct = dyn?.occupancyPct ??
        (((widget.initialTwinState['occupancy'] as num?)?.toDouble() ?? 0.78) *
                100)
            .round();
    final localConc = dyn?.localConcentrationUm ?? 4.2;
    final egfr =
        ((widget.initialTwinState['egfr'] as num?)?.toDouble() ?? 95.0).round();
    final cyp = (widget.initialTwinState['cyp'] ?? 'EM').toString();
    final species = (widget.initialTwinState['species'] ?? 'Human').toString();

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: const Color(0xFF060B16),
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Theater Bar
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: const BoxDecoration(
                    color: Color(0xFF0B1324),
                    border: Border(bottom: BorderSide(color: Colors.white12)),
                  ),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.view_in_ar_rounded,
                              color: Color(0xFF00E5FF), size: 20),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              '3D MULTI-ORGAN PHYSICS THEATER • ${widget.medicineName.toUpperCase()}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          for (final m in const [
                            ('photorealistic', '🥩 Tissue'),
                            ('translucent', '💎 Glass'),
                            ('schematic', '📐 Schematic'),
                          ])
                            ChoiceChip(
                              label: Text(m.$2,
                                  style: const TextStyle(fontSize: 11)),
                              selected: _renderMode == m.$1,
                              selectedColor: const Color(0xFF00E5FF)
                                  .withValues(alpha: 0.25),
                              onSelected: (_) {
                                setState(() => _renderMode = m.$1);
                                _bridge?.setRenderMode(m.$1);
                              },
                            ),
                          FilterChip(
                            label: const Text('🏷️ Organ Tags',
                                style: TextStyle(fontSize: 11)),
                            selected: _showTags,
                            onSelected: (v) {
                              setState(() => _showTags = v);
                              _bridge?.setShowTags(v);
                            },
                          ),
                          IconButton(
                            tooltip: 'Zoom In',
                            icon: const Icon(Icons.zoom_in_rounded,
                                color: Colors.white70),
                            onPressed: () => _bridge?.zoomBy(0.82),
                          ),
                          IconButton(
                            tooltip: 'Zoom Out',
                            icon: const Icon(Icons.zoom_out_rounded,
                                color: Colors.white70),
                            onPressed: () => _bridge?.zoomBy(1.22),
                          ),
                          IconButton(
                            tooltip: 'Reset 3D Camera',
                            icon: const Icon(Icons.center_focus_strong_rounded,
                                color: Color(0xFF00E5FF)),
                            onPressed: () => _bridge?.resetCamera(),
                          ),
                          IconButton(
                            tooltip: 'Close Theater (Esc)',
                            icon: const Icon(Icons.close_rounded,
                                color: Colors.white),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Main 3D Viewport + Side Clinical Inspector
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        flex: 7,
                        child: Stack(
                          children: [
                            if (OrganMapThreeBridge.isSupported)
                              HtmlElementView(
                                viewType: OrganMapThreeBridge.viewType,
                                onPlatformViewCreated: (viewId) {
                                  final b = OrganMapThreeBridge.forView(viewId);
                                  _bridge = b;
                                  if (b != null) {
                                    b.onOrganSelected = (idx) {
                                      if (mounted) _selectOrgan(idx);
                                    };
                                    Future<void>.delayed(
                                        const Duration(milliseconds: 120), () {
                                      b.setRenderMode(_renderMode);
                                      b.setShowTags(_showTags);
                                      b.updateTwinState({
                                        ...widget.initialTwinState,
                                        'drugName': widget.medicineName,
                                        'selectedOrgan': _selectedOrgan,
                                        'highlightedOrgans':
                                            widget.highlightedOrgans,
                                      });
                                      b.focusOrgan(_selectedOrgan);
                                    });
                                  }
                                },
                              )
                            else
                              Center(
                                child: Text(
                                  '3D WebGL Multi-Organ Twin (${active.organ})',
                                  style: const TextStyle(
                                      color: Colors.white70, fontSize: 14),
                                ),
                              ),

                            // Floating Click-to-Inspect Organ Card (CardioCath 3D Parity)
                            if (_showInspectCard)
                              Positioned(
                                top: 14,
                                right: 14,
                                width: 310,
                                child: Container(
                                  key: const Key('theater_inspect_card'),
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0B1324)
                                        .withValues(alpha: 0.92),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: active.color.withValues(alpha: 0.7),
                                      width: 1.2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color:
                                            Colors.black.withValues(alpha: 0.5),
                                        blurRadius: 16,
                                        offset: const Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(active.icon,
                                              color: active.color, size: 17),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              active.organ,
                                              style: TextStyle(
                                                color: active.color,
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          InkWell(
                                            onTap: () => setState(
                                                () => _showInspectCard = false),
                                            child: const Icon(
                                              Icons.close_rounded,
                                              color: Colors.white54,
                                              size: 16,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${meta.latin} • ${widget.medicineName}',
                                        style: const TextStyle(
                                          color: Colors.white54,
                                          fontSize: 10.5,
                                          fontStyle: FontStyle.italic,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          _inspectPill(
                                            'Occ $occPct%',
                                            const Color(0xFFF59E0B),
                                          ),
                                          _inspectPill(
                                            '${localConc.toStringAsFixed(1)} µM',
                                            const Color(0xFFA855F7),
                                          ),
                                          _inspectPill(
                                            'eGFR $egfr · $cyp · $species',
                                            const Color(0xFF00E5FF),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        active.primarySign,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 10),
                                      SizedBox(
                                        width: double.infinity,
                                        child: FilledButton.icon(
                                          key: const Key(
                                              'theater_inspect_full_article_btn'),
                                          onPressed: () => _openOrganArticle(
                                              context, _selectedOrgan),
                                          icon: const Icon(
                                              Icons.menu_book_rounded,
                                              size: 15),
                                          label: const Text(
                                            'Full Article & Research 📖',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          style: FilledButton.styleFrom(
                                            backgroundColor:
                                                const Color(0xFF00E676),
                                            foregroundColor: Colors.black,
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 8),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                            Positioned(
                              left: 16,
                              bottom: 16,
                              child: Container(
                                width: 260,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.white12),
                                ),
                                child: Row(
                                  children: [
                                    const Text('Cutaway:',
                                        style: TextStyle(
                                            color: Colors.white70,
                                            fontSize: 11)),
                                    Expanded(
                                      child: Slider(
                                        value: _cutaway,
                                        min: 0.0,
                                        max: 1.0,
                                        onChanged: (v) {
                                          setState(() => _cutaway = v);
                                          _bridge?.setCutawayDepth(v);
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 340,
                        padding: const EdgeInsets.all(16),
                        decoration: const BoxDecoration(
                          color: Color(0xFF0B1324),
                          border:
                              Border(left: BorderSide(color: Colors.white12)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: List.generate(_organMeta.length, (i) {
                                final m = _organMeta[i];
                                final p = _profileForIndex(i);
                                final isSel = _selectedOrgan == i;
                                return ChoiceChip(
                                  label: Text(
                                    m.name.split(' ').first,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  selected: isSel,
                                  selectedColor:
                                      p.color.withValues(alpha: 0.25),
                                  onSelected: (_) => _selectOrgan(i),
                                );
                              }),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              active.organ,
                              style: TextStyle(
                                color: active.color,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              active.primarySign,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Expanded(
                              child: SingleChildScrollView(
                                child: Text(
                                  '${active.pathophysiology}\n\nManagement: ${active.clinicalManagement}',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    height: 1.45,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                key: const Key(
                                    'theater_sidebar_full_article_btn'),
                                onPressed: () =>
                                    _openOrganArticle(context, _selectedOrgan),
                                icon: const Icon(Icons.menu_book_rounded,
                                    size: 16),
                                label: const Text(
                                    'Full Article & Verified Papers 📖'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF00E5FF),
                                  foregroundColor: Colors.black,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _inspectPill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
