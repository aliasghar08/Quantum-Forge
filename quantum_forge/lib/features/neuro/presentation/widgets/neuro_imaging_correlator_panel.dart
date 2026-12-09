import 'dart:math' as math;
import 'package:flutter/material.dart';

enum NeuroImagingModality {
  ncct('Head CT (NCCT)', 'CT'),
  brainMri('Brain MRI', 'MRI'),
  spineMri('Sagittal T2 Spine', 'SPINE');

  final String label;
  final String shortCode;
  const NeuroImagingModality(this.label, this.shortCode);
}

class NeuroImagingPreset {
  final String id;
  final NeuroImagingModality modality;
  final String title;
  final String wwWlLabel;
  final double defaultWindowWidth;
  final double defaultWindowLevel;
  final String findingSummary;
  final Offset lesionNormPos;
  final double midlineShiftMm;

  const NeuroImagingPreset({
    required this.id,
    required this.modality,
    required this.title,
    required this.wwWlLabel,
    required this.defaultWindowWidth,
    required this.defaultWindowLevel,
    required this.findingSummary,
    required this.lesionNormPos,
    this.midlineShiftMm = 0.0,
  });
}

const List<NeuroImagingPreset> kNeuroImagingPresets = [
  // NCCT Presets
  NeuroImagingPreset(
    id: 'ncct_hyperdense_m1',
    modality: NeuroImagingModality.ncct,
    title: 'Hyperdense Left M1 MCA + Insular Ribbon Loss',
    wwWlLabel: 'Stroke 40 / 40 HU',
    defaultWindowWidth: 40,
    defaultWindowLevel: 40,
    findingSummary: 'Hyperdense left M1 thrombus (64 HU) with loss of left insular cortical-subcortical differentiation.',
    lesionNormPos: Offset(0.64, 0.48),
  ),
  NeuroImagingPreset(
    id: 'ncct_fisher_sah',
    modality: NeuroImagingModality.ncct,
    title: 'Fisher Grade 3–4 SAH (Basal Cisterns)',
    wwWlLabel: 'Brain 80 / 40 HU',
    defaultWindowWidth: 80,
    defaultWindowLevel: 40,
    findingSummary: 'Diffuse star-shaped hyperdense hemorrhage filling suprasellar & ambient cisterns + intraventricular extension.',
    lesionNormPos: Offset(0.50, 0.50),
  ),
  NeuroImagingPreset(
    id: 'ncct_edh',
    modality: NeuroImagingModality.ncct,
    title: 'Epidural Hematoma (Biconvex, MMA)',
    wwWlLabel: 'Subdural 130 / 50 HU',
    defaultWindowWidth: 130,
    defaultWindowLevel: 50,
    findingSummary: 'Lentiform biconvex extra-axial collection bounded by coronal & lambdoid sutures; 6.5 mm midline shift.',
    lesionNormPos: Offset(0.24, 0.44),
    midlineShiftMm: 6.5,
  ),
  NeuroImagingPreset(
    id: 'ncct_sdh',
    modality: NeuroImagingModality.ncct,
    title: 'Subdural Hematoma (Crescentic, Bridging Veins)',
    wwWlLabel: 'Subdural 130 / 50 HU',
    defaultWindowWidth: 130,
    defaultWindowLevel: 50,
    findingSummary: 'Holocranial crescentic collection crossing suture lines with sulcal effacement & 9.2 mm shift.',
    lesionNormPos: Offset(0.78, 0.42),
    midlineShiftMm: 9.2,
  ),
  NeuroImagingPreset(
    id: 'ncct_uncal',
    modality: NeuroImagingModality.ncct,
    title: 'Uncal Herniation & Midline Shift',
    wwWlLabel: 'Brain 80 / 40 HU',
    defaultWindowWidth: 80,
    defaultWindowLevel: 40,
    findingSummary: 'Right temporal uncus effacing suprasellar cistern, midbrain Duret risk & 11.4 mm subfalcine shift.',
    lesionNormPos: Offset(0.38, 0.56),
    midlineShiftMm: 11.4,
  ),

  // Brain MRI Presets
  NeuroImagingPreset(
    id: 'mri_dwi_mismatch',
    modality: NeuroImagingModality.brainMri,
    title: 'DWI/ADC Core vs. FLAIR-Negative Penumbra',
    wwWlLabel: 'DWI b=1000 / ADC',
    defaultWindowWidth: 100,
    defaultWindowLevel: 50,
    findingSummary: 'Restricted diffusion (DWI bright / ADC dark) in left MCA core with preserved FLAIR — salvageable penumbra.',
    lesionNormPos: Offset(0.66, 0.47),
  ),
  NeuroImagingPreset(
    id: 'mri_glioma',
    modality: NeuroImagingModality.brainMri,
    title: 'Ring-Enhancing High-Grade Glioma (T1+C)',
    wwWlLabel: 'T1+C / FLAIR Edema',
    defaultWindowWidth: 90,
    defaultWindowLevel: 45,
    findingSummary: 'Irregular necrotic ring-enhancing mass in right frontoparietal white matter with surrounding vasogenic edema.',
    lesionNormPos: Offset(0.32, 0.36),
    midlineShiftMm: 4.8,
  ),
  NeuroImagingPreset(
    id: 'mri_ms_dawsons',
    modality: NeuroImagingModality.brainMri,
    title: 'Multiple Sclerosis (Dawson Fingers FLAIR)',
    wwWlLabel: 'T2-FLAIR Callosal',
    defaultWindowWidth: 85,
    defaultWindowLevel: 42,
    findingSummary: 'Ovoid periventricular demyelinating plaques oriented perpendicular to the callososeptal interface.',
    lesionNormPos: Offset(0.45, 0.41),
  ),

  // Sagittal T2 Spine MRI Presets
  NeuroImagingPreset(
    id: 'spine_c5_myelomalacia',
    modality: NeuroImagingModality.spineMri,
    title: 'C5–C6 Compression & T2 Myelomalacia',
    wwWlLabel: 'T2 Sagittal CSF',
    defaultWindowWidth: 110,
    defaultWindowLevel: 55,
    findingSummary: 'Focal disc-osteophyte compression at C5–C6 with effaced ventral CSF column and intramedullary T2 hyperintensity.',
    lesionNormPos: Offset(0.50, 0.36),
  ),
  NeuroImagingPreset(
    id: 'spine_holocord_syrinx',
    modality: NeuroImagingModality.spineMri,
    title: 'Central Holocord Syringomyelia',
    wwWlLabel: 'T2 Sagittal CSF',
    defaultWindowWidth: 110,
    defaultWindowLevel: 55,
    findingSummary: 'Expanded CSF-isointense central syrinx cavity spanning C2–T8 disrupting crossing spinothalamic fibers.',
    lesionNormPos: Offset(0.50, 0.48),
  ),
  NeuroImagingPreset(
    id: 'spine_l4_cauda',
    modality: NeuroImagingModality.spineMri,
    title: 'L4–L5 Massive Disc & Cauda Equina',
    wwWlLabel: 'T2 Sagittal Lumbar',
    defaultWindowWidth: 110,
    defaultWindowLevel: 55,
    findingSummary: 'Large posterior L4–L5 disc extrusion obliterating the thecal sac and compressing cauda equina nerve roots.',
    lesionNormPos: Offset(0.50, 0.74),
  ),
];

class NeuroImagingCorrelatorPanel extends StatefulWidget {
  final String? initialPresetId;

  const NeuroImagingCorrelatorPanel({super.key, this.initialPresetId});

  @override
  State<NeuroImagingCorrelatorPanel> createState() => _NeuroImagingCorrelatorPanelState();
}

class _NeuroImagingCorrelatorPanelState extends State<NeuroImagingCorrelatorPanel> {
  late NeuroImagingModality _modality;
  late NeuroImagingPreset _preset;
  double _sliceFraction = 0.52;
  double _windowWidth = 80.0;
  double _windowLevel = 40.0;
  bool _showCrosshairs = true;
  String _mriSequence = 'DWI';

  @override
  void initState() {
    super.initState();
    _preset = kNeuroImagingPresets.firstWhere(
      (p) => p.id == widget.initialPresetId,
      orElse: () => kNeuroImagingPresets.first,
    );
    _modality = _preset.modality;
    _windowWidth = _preset.defaultWindowWidth;
    _windowLevel = _preset.defaultWindowLevel;
  }

  void _selectModality(NeuroImagingModality mod) {
    final first = kNeuroImagingPresets.firstWhere((p) => p.modality == mod);
    setState(() {
      _modality = mod;
      _preset = first;
      _windowWidth = first.defaultWindowWidth;
      _windowLevel = first.defaultWindowLevel;
    });
  }

  void _selectPreset(NeuroImagingPreset p) {
    setState(() {
      _preset = p;
      _modality = p.modality;
      _windowWidth = p.defaultWindowWidth;
      _windowLevel = p.defaultWindowLevel;
    });
  }

  @override
  Widget build(BuildContext context) {
    final modPresets = kNeuroImagingPresets.where((p) => p.modality == _modality).toList();
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF060911),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Top PACS-Style Toolbar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: const BoxDecoration(
              color: Color(0xFF0F172A),
              border: Border(bottom: BorderSide(color: Color(0xFF1E293B))),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  const Icon(Icons.medical_information_rounded, color: Color(0xFF38BDF8), size: 15),
                  const SizedBox(width: 6),
                  const Text(
                    'NEUROIMAGING CORRELATOR',
                    style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.6),
                  ),
                  const SizedBox(width: 10),
                  ...NeuroImagingModality.values.map((m) {
                    final sel = _modality == m;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(m.label, style: const TextStyle(fontSize: 10)),
                        selected: sel,
                        selectedColor: const Color(0xFF0284C7),
                        backgroundColor: const Color(0xFF1E293B),
                        labelStyle: TextStyle(color: sel ? Colors.white : Colors.white70),
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => _selectModality(m),
                      ),
                    );
                  }),
                  IconButton(
                    tooltip: 'Toggle Anatomical Crosshairs',
                    icon: Icon(
                      Icons.gps_fixed_rounded,
                      size: 15,
                      color: _showCrosshairs ? const Color(0xFF00E5FF) : Colors.white38,
                    ),
                    onPressed: () => setState(() => _showCrosshairs = !_showCrosshairs),
                  ),
                ],
              ),
            ),
          ),

          // Preset Chips + MRI Sequence Pills
          Container(
            color: const Color(0xFF0A0F1A),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ...modPresets.map((p) {
                    final sel = _preset.id == p.id;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: () => _selectPreset(p),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: sel ? const Color(0xFF00E5FF).withValues(alpha: 0.16) : const Color(0xFF111827),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: sel ? const Color(0xFF00E5FF) : const Color(0xFF1E293B)),
                          ),
                          child: Text(
                            p.title,
                            style: TextStyle(
                              color: sel ? const Color(0xFF00E5FF) : Colors.white70,
                              fontSize: 9.5,
                              fontWeight: sel ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                  if (_modality == NeuroImagingModality.brainMri)
                    ...['DWI', 'ADC', 'FLAIR', 'T1+C'].map((seq) {
                      final sel = _mriSequence == seq;
                      return Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: InkWell(
                          onTap: () => setState(() => _mriSequence = seq),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                            decoration: BoxDecoration(
                              color: sel ? const Color(0xFFA78BFA).withValues(alpha: 0.25) : const Color(0xFF1E293B),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: sel ? const Color(0xFFA78BFA) : Colors.white24),
                            ),
                            child: Text(
                              seq,
                              style: TextStyle(
                                color: sel ? const Color(0xFFE9D5FF) : Colors.white60,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),

          // Main Radiology Canvas
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _NeuroImagingSlicePainter(
                      preset: _preset,
                      sliceFraction: _sliceFraction,
                      windowWidth: _windowWidth,
                      windowLevel: _windowLevel,
                      showCrosshairs: _showCrosshairs,
                      mriSequence: _mriSequence,
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  left: 10,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_modality.shortCode} | ${_preset.wwWlLabel}',
                        style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 10, fontFamily: 'monospace', fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'Slice: ${(_sliceFraction * 100).round()}% | WW ${_windowWidth.round()} WL ${_windowLevel.round()}',
                        style: const TextStyle(color: Colors.white60, fontSize: 9, fontFamily: 'monospace'),
                      ),
                      if (_preset.midlineShiftMm > 0)
                        Text(
                          'MIDLINE SHIFT: ${_preset.midlineShiftMm.toStringAsFixed(1)} mm',
                          style: const TextStyle(color: Color(0xFFEF4444), fontSize: 10, fontFamily: 'monospace', fontWeight: FontWeight.bold),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Bottom Slice Scrubber + Finding Summary
          Container(
            color: const Color(0xFF0F172A),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text('Slice', style: TextStyle(color: Colors.white60, fontSize: 10)),
                    Expanded(
                      child: Slider(
                        value: _sliceFraction,
                        min: 0.1,
                        max: 0.9,
                        activeColor: const Color(0xFF38BDF8),
                        onChanged: (v) => setState(() => _sliceFraction = v),
                      ),
                    ),
                    const Text('WW', style: TextStyle(color: Colors.white60, fontSize: 10)),
                    SizedBox(
                      width: 90,
                      child: Slider(
                        value: _windowWidth.clamp(30.0, 200.0),
                        min: 30,
                        max: 200,
                        activeColor: const Color(0xFFA78BFA),
                        onChanged: (v) => setState(() => _windowWidth = v),
                      ),
                    ),
                  ],
                ),
                Text(
                  _preset.findingSummary,
                  style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 10.5),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NeuroImagingSlicePainter extends CustomPainter {
  final NeuroImagingPreset preset;
  final double sliceFraction;
  final double windowWidth;
  final double windowLevel;
  final bool showCrosshairs;
  final String mriSequence;

  _NeuroImagingSlicePainter({
    required this.preset,
    required this.sliceFraction,
    required this.windowWidth,
    required this.windowLevel,
    required this.showCrosshairs,
    required this.mriSequence,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), Paint()..color = Colors.black);
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final contrast = (80.0 / math.max(30.0, windowWidth)).clamp(0.5, 1.8);

    if (preset.modality == NeuroImagingModality.spineMri) {
      _paintSagittalSpine(canvas, size, cx, cy, contrast);
    } else {
      _paintAxialBrain(canvas, size, cx, cy, contrast);
    }

    if (showCrosshairs) {
      final lx = size.width * preset.lesionNormPos.dx;
      final ly = size.height * preset.lesionNormPos.dy;
      final crossPaint = Paint()
        ..color = const Color(0xFF00E5FF).withValues(alpha: 0.75)
        ..strokeWidth = 1.0;
      canvas.drawLine(Offset(lx - 18, ly), Offset(lx - 5, ly), crossPaint);
      canvas.drawLine(Offset(lx + 5, ly), Offset(lx + 18, ly), crossPaint);
      canvas.drawLine(Offset(lx, ly - 18), Offset(lx, ly - 5), crossPaint);
      canvas.drawLine(Offset(lx, ly + 5), Offset(lx, ly + 18), crossPaint);
      canvas.drawCircle(Offset(lx, ly), 6, crossPaint..style = PaintingStyle.stroke);
    }
  }

  void _paintAxialBrain(Canvas canvas, Size size, double cx, double cy, double contrast) {
    final rx = math.min(size.width * 0.34, size.height * 0.38) * (0.88 + 0.16 * math.sin(sliceFraction * math.pi));
    final ry = rx * 1.18;

    // Cranial vault (bone bright on NCCT, dark rim on MRI)
    final skullColor = preset.modality == NeuroImagingModality.ncct
        ? Colors.white.withValues(alpha: (0.85 * contrast).clamp(0.4, 1.0))
        : const Color(0xFF334155);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy), width: rx * 2.12, height: ry * 2.12),
      Paint()
        ..color = skullColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7.0,
    );

    // Brain parenchyma
    final parenShade = preset.modality == NeuroImagingModality.ncct
        ? const Color(0xFF4B5563)
        : (mriSequence == 'ADC' ? const Color(0xFF64748B) : const Color(0xFF374151));
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy), width: rx * 2.0, height: ry * 2.0),
      Paint()..color = parenShade,
    );

    // Midline falx + shift
    final shiftPx = preset.midlineShiftMm * 1.4;
    final falxPaint = Paint()
      ..color = Colors.white38
      ..strokeWidth = 1.4;
    final falxPath = Path()
      ..moveTo(cx, cy - ry * 0.96)
      ..quadraticBezierTo(cx + shiftPx, cy, cx, cy + ry * 0.96);
    canvas.drawPath(falxPath, falxPaint..style = PaintingStyle.stroke);

    // Ventricles (dark CSF on CT/DWI/FLAIR, bright on T2/ADC)
    final csfColor = (preset.modality == NeuroImagingModality.brainMri && mriSequence == 'ADC')
        ? const Color(0xFFE2E8F0)
        : const Color(0xFF0F172A);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx - rx * 0.14 + shiftPx * 0.7, cy - ry * 0.08), width: rx * 0.16, height: ry * 0.34),
      Paint()..color = csfColor,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx + rx * 0.14 + shiftPx * 0.7, cy - ry * 0.08), width: rx * 0.16, height: ry * 0.34),
      Paint()..color = csfColor,
    );

    // Pathology rendering
    final lx = size.width * preset.lesionNormPos.dx;
    final ly = size.height * preset.lesionNormPos.dy;
    switch (preset.id) {
      case 'ncct_hyperdense_m1':
        canvas.drawLine(
          Offset(cx + rx * 0.1, cy),
          Offset(lx, ly),
          Paint()
            ..color = Colors.white
            ..strokeWidth = 4.5
            ..strokeCap = StrokeCap.round,
        );
        break;
      case 'ncct_fisher_sah':
        for (int i = 0; i < 5; i++) {
          final a = i * (2 * math.pi / 5);
          canvas.drawLine(
            Offset(cx, cy),
            Offset(cx + math.cos(a) * rx * 0.35, cy + math.sin(a) * ry * 0.28),
            Paint()
              ..color = Colors.white.withValues(alpha: 0.88)
              ..strokeWidth = 5.0
              ..strokeCap = StrokeCap.round,
          );
        }
        break;
      case 'ncct_edh':
        canvas.drawOval(
          Rect.fromCenter(center: Offset(cx - rx * 0.86, cy - ry * 0.05), width: rx * 0.28, height: ry * 0.65),
          Paint()..color = Colors.white.withValues(alpha: 0.92),
        );
        break;
      case 'ncct_sdh':
        final sdhPath = Path()
          ..moveTo(cx + rx * 0.6, cy - ry * 0.78)
          ..quadraticBezierTo(cx + rx * 1.02, cy, cx + rx * 0.55, cy + ry * 0.8)
          ..quadraticBezierTo(cx + rx * 0.82, cy, cx + rx * 0.6, cy - ry * 0.78);
        canvas.drawPath(sdhPath, Paint()..color = Colors.white.withValues(alpha: 0.9));
        break;
      case 'mri_dwi_mismatch':
        final coreColor = mriSequence == 'ADC'
            ? const Color(0xFF0F172A)
            : (mriSequence == 'FLAIR' ? const Color(0xFF64748B) : Colors.white);
        canvas.drawOval(
          Rect.fromCenter(center: Offset(lx, ly), width: rx * 0.38, height: ry * 0.34),
          Paint()..color = coreColor.withValues(alpha: 0.88),
        );
        break;
      case 'mri_glioma':
        canvas.drawCircle(
          Offset(lx, ly),
          rx * 0.26,
          Paint()..color = const Color(0xFF94A3B8).withValues(alpha: 0.45),
        );
        canvas.drawCircle(
          Offset(lx, ly),
          rx * 0.14,
          Paint()
            ..color = mriSequence == 'T1+C' ? Colors.white : const Color(0xFFCBD5E1)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.5,
        );
        break;
      case 'mri_ms_dawsons':
        for (int i = -1; i <= 1; i++) {
          canvas.drawOval(
            Rect.fromCenter(center: Offset(cx - rx * 0.18, cy + i * ry * 0.18), width: rx * 0.18, height: ry * 0.08),
            Paint()..color = Colors.white.withValues(alpha: 0.85),
          );
        }
        break;
    }
  }

  void _paintSagittalSpine(Canvas canvas, Size size, double cx, double cy, double contrast) {
    final top = size.height * 0.12;
    final bottom = size.height * 0.88;
    // Vertebral bodies column
    for (int i = 0; i < 9; i++) {
      final y = top + i * ((bottom - top) / 9);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(cx - 26, y), width: 28, height: 18), const Radius.circular(3)),
        Paint()..color = const Color(0xFF475569).withValues(alpha: (0.8 * contrast).clamp(0.4, 1.0)),
      );
    }
    // Bright T2 CSF thecal sac
    canvas.drawRect(
      Rect.fromLTRB(cx - 8, top - 6, cx + 22, bottom + 6),
      Paint()..color = const Color(0xFFE2E8F0).withValues(alpha: 0.82),
    );
    // Spinal cord
    canvas.drawRect(
      Rect.fromLTRB(cx, top - 4, cx + 14, bottom - 40),
      Paint()..color = const Color(0xFF334155),
    );

    final ly = size.height * preset.lesionNormPos.dy;
    if (preset.id == 'spine_holocord_syrinx') {
      canvas.drawRect(
        Rect.fromLTRB(cx + 4, top + 20, cx + 10, bottom - 70),
        Paint()..color = Colors.white.withValues(alpha: 0.92),
      );
    } else {
      canvas.drawCircle(
        Offset(cx + 2, ly),
        10,
        Paint()..color = preset.id == 'spine_c5_myelomalacia' ? Colors.white.withValues(alpha: 0.9) : const Color(0xFF1E293B),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _NeuroImagingSlicePainter oldDelegate) =>
      oldDelegate.preset.id != preset.id ||
      oldDelegate.sliceFraction != sliceFraction ||
      oldDelegate.windowWidth != windowWidth ||
      oldDelegate.showCrosshairs != showCrosshairs ||
      oldDelegate.mriSequence != mriSequence;
}
