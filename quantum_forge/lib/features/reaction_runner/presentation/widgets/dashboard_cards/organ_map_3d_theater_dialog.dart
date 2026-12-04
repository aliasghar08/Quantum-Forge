import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quantum_forge/screens/cardio_cath_screen.dart';
import 'package:quantum_forge/screens/nephro_lab_screen.dart';
import 'package:quantum_forge/screens/neuro_lab_screen.dart';
import 'package:quantum_forge/screens/pulmo_vent_screen.dart';
import 'medical_dossier_diagrams.dart';
import 'organ_map_three_engine.dart';

/// Full-Screen 100vw x 100vh 3D Multi-Organ Physics Theater with Esc dismissal,
/// PBR mode switcher, coronal cutaway slider, 3D tags toggle, and 1-click workstation launch.
class OrganMap3dTheaterDialog extends StatefulWidget {
  final String medicineName;
  final List<OrganProfileSpec> organProfiles;
  final int initialSelectedOrgan;
  final List<int> highlightedOrgans;
  final Map<String, dynamic> initialTwinState;

  const OrganMap3dTheaterDialog({
    super.key,
    required this.medicineName,
    required this.organProfiles,
    this.initialSelectedOrgan = 1,
    this.highlightedOrgans = const [],
    this.initialTwinState = const {},
  });

  static Future<void> open(
    BuildContext context, {
    required String medicineName,
    required List<OrganProfileSpec> organProfiles,
    int initialSelectedOrgan = 1,
    List<int> highlightedOrgans = const [],
    Map<String, dynamic> initialTwinState = const {},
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
      ),
    );
  }

  @override
  State<OrganMap3dTheaterDialog> createState() => _OrganMap3dTheaterDialogState();
}

class _OrganMap3dTheaterDialogState extends State<OrganMap3dTheaterDialog> {
  late int _selectedOrgan;
  String _renderMode = 'photorealistic';
  double _cutaway = 0.0;
  bool _showTags = true;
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

  void _launchOrganWorkstation(BuildContext context, int organIdx) {
    Widget? screen;
    switch (organIdx) {
      case 0:
        screen = const NeuroLabScreen();
      case 3:
        screen = const CardioCathScreen();
      case 4:
        screen = const NephroLabScreen();
      default:
        screen = const PulmoVentScreen();
    }
    Navigator.of(context).pop();
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen!));
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.organProfiles[_selectedOrgan.clamp(0, widget.organProfiles.length - 1)];

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).pop(),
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
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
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
                          const Icon(Icons.view_in_ar_rounded, color: Color(0xFF00E5FF), size: 20),
                          const SizedBox(width: 8),
                          Text(
                            '3D MULTI-ORGAN PHYSICS THEATER • ${widget.medicineName.toUpperCase()}',
                            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800),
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
                              label: Text(m.$2, style: const TextStyle(fontSize: 11)),
                              selected: _renderMode == m.$1,
                              selectedColor: const Color(0xFF00E5FF).withValues(alpha: 0.25),
                              onSelected: (_) {
                                setState(() => _renderMode = m.$1);
                                _bridge?.setRenderMode(m.$1);
                              },
                            ),
                          FilterChip(
                            label: const Text('🏷️ Organ Tags', style: TextStyle(fontSize: 11)),
                            selected: _showTags,
                            onSelected: (v) {
                              setState(() => _showTags = v);
                              _bridge?.setShowTags(v);
                            },
                          ),
                          IconButton(
                            tooltip: 'Zoom In',
                            icon: const Icon(Icons.zoom_in_rounded, color: Colors.white70),
                            onPressed: () => _bridge?.zoomBy(0.82),
                          ),
                          IconButton(
                            tooltip: 'Zoom Out',
                            icon: const Icon(Icons.zoom_out_rounded, color: Colors.white70),
                            onPressed: () => _bridge?.zoomBy(1.22),
                          ),
                          IconButton(
                            tooltip: 'Reset 3D Camera',
                            icon: const Icon(Icons.center_focus_strong_rounded, color: Color(0xFF00E5FF)),
                            onPressed: () => _bridge?.resetCamera(),
                          ),
                          IconButton(
                            tooltip: 'Close Theater (Esc)',
                            icon: const Icon(Icons.close_rounded, color: Colors.white),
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
                                      if (mounted) setState(() => _selectedOrgan = idx);
                                    };
                                    Future<void>.delayed(const Duration(milliseconds: 120), () {
                                      b.setRenderMode(_renderMode);
                                      b.setShowTags(_showTags);
                                      b.updateTwinState({
                                        ...widget.initialTwinState,
                                        'drugName': widget.medicineName,
                                        'selectedOrgan': _selectedOrgan,
                                        'highlightedOrgans': widget.highlightedOrgans,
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
                                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                                ),
                              ),
                            Positioned(
                              left: 16,
                              bottom: 16,
                              child: Container(
                                width: 260,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.white12),
                                ),
                                child: Row(
                                  children: [
                                    const Text('Cutaway:', style: TextStyle(color: Colors.white70, fontSize: 11)),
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
                          border: Border(left: BorderSide(color: Colors.white12)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: List.generate(widget.organProfiles.length, (i) {
                                final p = widget.organProfiles[i];
                                final isSel = _selectedOrgan == i;
                                return ChoiceChip(
                                  label: Text(p.organ.split(' ').first, style: const TextStyle(fontSize: 11)),
                                  selected: isSel,
                                  selectedColor: p.color.withValues(alpha: 0.25),
                                  onSelected: (_) {
                                    setState(() => _selectedOrgan = i);
                                    _bridge?.focusOrgan(i);
                                  },
                                );
                              }),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              active.organ,
                              style: TextStyle(color: active.color, fontSize: 16, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              active.primarySign,
                              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 10),
                            Expanded(
                              child: SingleChildScrollView(
                                child: Text(
                                  '${active.pathophysiology}\n\nManagement: ${active.clinicalManagement}',
                                  style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.45),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: () => _launchOrganWorkstation(context, _selectedOrgan),
                                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                                label: const Text('Launch 3D Organ Workstation ↗'),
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
}
