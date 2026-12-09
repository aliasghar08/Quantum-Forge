// ============================================================================
// Real-Time X-Ray Fluoroscopy Viewport — CardioCath 3D
// ----------------------------------------------------------------------------
// Inverted monochrome fluoroscopy engine simulating Cath Lab X-ray projection.
// Rotates vessel tree along C-arm LAO/RAO and Cranial/Caudal vectors,
// displaying pulsatile radiopaque contrast dye advection and stenosis cutoffs.
// ============================================================================

import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../data/cardiac_pathology_models.dart';
import '../../data/coronary_hemodynamics_engine.dart';
import '../../data/cardiac_master_vitals_state.dart';
import 'cardiac_three_engine.dart';
import 'cardiac_clinical_info_system.dart';
import 'cardiac_full_screen_fluo_theater.dart';

class CardiacFluoroscopyViewport extends StatefulWidget {
  final CardiacPathologyScenario scenario;
  final double laoRaoAngle; // Negative = RAO, Positive = LAO
  final double cranCaudAngle; // Negative = Caudal, Positive = Cranial
  final double contrastIntensity; // 0.0 to 1.0 (opacity of radiopaque dye)
  final double cardiacPhase;
  final VoidCallback onInjectContrast;
  final bool isInjecting;
  final CoronaryDominance dominance;
  final bool isRevascularized;
  final VoidCallback? onSimulatePci;
  final CardiacMasterVitalsState? masterVitals;
  final ValueChanged<double>? onLaoRaoChanged;
  final ValueChanged<double>? onCranCaudChanged;

  const CardiacFluoroscopyViewport({
    super.key,
    required this.scenario,
    required this.laoRaoAngle,
    required this.cranCaudAngle,
    required this.contrastIntensity,
    required this.cardiacPhase,
    required this.onInjectContrast,
    this.isInjecting = false,
    this.dominance = CoronaryDominance.rightDominant,
    this.isRevascularized = false,
    this.onSimulatePci,
    this.masterVitals,
    this.onLaoRaoChanged,
    this.onCranCaudChanged,
  });

  @override
  State<CardiacFluoroscopyViewport> createState() => _CardiacFluoroscopyViewportState();
}

class _CardiacFluoroscopyViewportState extends State<CardiacFluoroscopyViewport> {
  CardioCathThreeBridge? _threeBridge;
  CardiacFsiTrajectory? _trajectory;
  bool _showTags = false;
  AngiographicLandmarkTag? _selectedTag;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      CardioCathThreeBridge.ensureViewFactories();
    }
    _computeTrajectory();

    // Auto-run an initial 4-second contrast puff on initial page load / mount
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.contrastIntensity <= 0.05 && !widget.isInjecting) {
        widget.onInjectContrast();
      }
    });
  }

  void _computeTrajectory() {
    _trajectory = ComputationalHemodynamicsEngine.solveFsiTrajectory(
      scenario: widget.scenario,
      dominance: widget.dominance,
      isRevascularized: widget.isRevascularized,
    );
  }

  void _syncBridge() {
    if (_threeBridge == null) return;
    _threeBridge!.setGantryAngles(widget.laoRaoAngle, widget.cranCaudAngle);
    _threeBridge!.setDominance(widget.dominance);
    _threeBridge!.setRevascularized(widget.isRevascularized);
    if (widget.contrastIntensity > 0.05) {
      _threeBridge!.injectContrast();
    }
    _syncCurrentFrame();
  }

  void _syncCurrentFrame() {
    if (_threeBridge == null || _trajectory == null || _trajectory!.frames.isEmpty) return;
    final int frameIdx = ((widget.cardiacPhase * (_trajectory!.frames.length - 1)).round())
        .clamp(0, _trajectory!.frames.length - 1);
    final frame = _trajectory!.frames[frameIdx];
    _threeBridge!.applyFsiFrame(frame);
  }

  @override
  void didUpdateWidget(covariant CardiacFluoroscopyViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.laoRaoAngle != oldWidget.laoRaoAngle || widget.cranCaudAngle != oldWidget.cranCaudAngle) {
      _threeBridge?.setGantryAngles(widget.laoRaoAngle, widget.cranCaudAngle);
    }
    if (widget.dominance != oldWidget.dominance) {
      _computeTrajectory();
      _threeBridge?.setDominance(widget.dominance);
    }
    if (widget.isRevascularized != oldWidget.isRevascularized || widget.scenario != oldWidget.scenario) {
      _computeTrajectory();
      _threeBridge?.setRevascularized(widget.isRevascularized);
      if (widget.scenario.id != oldWidget.scenario.id) {
        _threeBridge?.injectContrast();
      }
    }
    if (widget.contrastIntensity > 0.05 && oldWidget.contrastIntensity <= 0.05) {
      _threeBridge?.injectContrast();
    }
    if (widget.cardiacPhase != oldWidget.cardiacPhase) {
      _syncCurrentFrame();
    }
  }

  @override
  void dispose() {
    _threeBridge?.dispose();
    super.dispose();
  }

  void _openFullScreenTheater() {
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: true,
        pageBuilder: (context, animation, secondaryAnimation) {
          return FadeTransition(
            opacity: animation,
            child: CardiacFullScreenFluoTheater(
              scenario: widget.scenario,
              laoRaoAngle: widget.laoRaoAngle,
              cranCaudAngle: widget.cranCaudAngle,
              contrastIntensity: widget.contrastIntensity,
              cardiacPhase: widget.cardiacPhase,
              onInjectContrast: widget.onInjectContrast,
              isInjecting: widget.isInjecting,
              dominance: widget.dominance,
              isRevascularized: widget.isRevascularized,
              onSimulatePci: widget.onSimulatePci,
              masterVitals: widget.masterVitals,
              onLaoRaoChanged: widget.onLaoRaoChanged,
              onCranCaudChanged: widget.onCranCaudChanged,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb && _threeBridge == null) {
      _threeBridge = CardioCathThreeBridge.latestFluoroBridge;
      if (_threeBridge != null) {
        _syncBridge();
      }
    }
    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF0A0D12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.5),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          children: [
            // ── Inverted Monochromatic Fluoroscopy Screen ───────────────────
            Positioned.fill(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // High-contrast, authentic silver-gray hospital X-ray detector (shared with Full-Screen Theater)
                  CustomPaint(
                    painter: FullScreenFluoAngioPainter(
                      scenario: widget.scenario,
                      laoRaoAngle: widget.laoRaoAngle,
                      cranCaudAngle: widget.cranCaudAngle,
                      contrastIntensity: widget.contrastIntensity,
                      cardiacPhase: widget.cardiacPhase,
                      dominance: widget.dominance,
                      isRevascularized: widget.isRevascularized,
                      isInjecting: widget.isInjecting,
                      showSternotomyWires: false,
                    ),
                  ),
                  // WebGL Accelerated Three.js Viewport (if supported)
                  if (kIsWeb && CardioCathThreeBridge.isSupported && !(_threeBridge?.hasFailed ?? false))
                    HtmlElementView(
                      viewType: CardioCathThreeBridge.fluoroViewType,
                      onPlatformViewCreated: (int id) {
                        _threeBridge = CardioCathThreeBridge.forFluoroView(id);
                        _syncBridge();
                      },
                    ),
                  // Optional Embedded Anatomical Tags Overlay
                  if (_showTags)
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final cx = constraints.maxWidth / 2;
                        final cy = constraints.maxHeight / 2;
                        final scale = constraints.maxHeight / 360.0;
                        final rotY = (widget.laoRaoAngle * math.pi / 180.0) + 0.15;
                        final rotX = (-widget.cranCaudAngle * math.pi / 180.0) + 0.05;
                        final cosY = math.cos(rotY);
                        final sinY = math.sin(rotY);
                        final cosX = math.cos(rotX);
                        final sinX = math.sin(rotX);

                        return Stack(
                          children: FullScreenFluoAngioPainter.angioTags.map((tag) {
                            final p = FullScreenFluoAngioPainter.projectPoint(
                              tag.x3D,
                              tag.y3D,
                              tag.z3D,
                              cx,
                              cy,
                              scale,
                              cosY,
                              sinY,
                              cosX,
                              sinX,
                            );
                            if (p.dx < 24 ||
                                p.dx > constraints.maxWidth - 48 ||
                                p.dy < 36 ||
                                p.dy > constraints.maxHeight - 44) {
                              return const SizedBox.shrink();
                            }
                            final isSelected = _selectedTag?.id == tag.id;
                            return Positioned(
                              left: p.dx - 8,
                              top: p.dy - 8,
                              child: InkWell(
                                onTap: () => setState(() => _selectedTag = isSelected ? null : tag),
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? tag.badgeColor
                                        : Colors.black.withValues(alpha: 0.78),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: tag.badgeColor,
                                      width: isSelected ? 1.5 : 0.9,
                                    ),
                                  ),
                                  child: Text(
                                    tag.shortCode,
                                    style: TextStyle(
                                      color: isSelected ? Colors.black : Colors.white,
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        );
                      },
                    ),
                ],
              ),
            ),

            // ── Circular Intensifier Reticle Mask & Grid ────────────────────
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _CollimatorReticlePainter(),
                ),
              ),
            ),

            // ── Top Fluoroscopy Telemetry Overlay ───────────────────────────
            Positioned(
              top: 10,
              left: 12,
              right: 12,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.videocam_rounded,
                              color: Colors.greenAccent, size: 13),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              'FLUO ${widget.laoRaoAngle < 0 ? 'RAO ${(-widget.laoRaoAngle).round()}°' : (widget.laoRaoAngle > 0 ? 'LAO ${widget.laoRaoAngle.round()}°' : 'AP 0°')} / '
                              '${widget.cranCaudAngle < 0 ? 'CAUD ${(-widget.cranCaudAngle).round()}°' : (widget.cranCaudAngle > 0 ? 'CRAN ${widget.cranCaudAngle.round()}°' : '0°')}',
                              style: const TextStyle(
                                color: Colors.greenAccent,
                                fontSize: 10.5,
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const CardiacInfoButton(
                    topicId: 'viewport_fluoroscopy',
                    customLabel: 'X-Ray Info',
                    size: 12,
                  ),
                  const SizedBox(width: 4),
                  Tooltip(
                    message: 'Toggle Anatomical Vessel & Spine Tags',
                    child: InkWell(
                      key: const Key('toggle_embedded_fluo_tags'),
                      onTap: () => setState(() => _showTags = !_showTags),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                          color: _showTags
                              ? const Color(0xFF00E5FF).withValues(alpha: 0.22)
                              : Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: _showTags ? const Color(0xFF00E5FF) : Colors.white24,
                          ),
                        ),
                        child: Text(
                          _showTags ? 'Tags ON' : 'Tags',
                          style: TextStyle(
                            color: _showTags ? const Color(0xFF00E5FF) : Colors.white70,
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Tooltip(
                    message: 'Full-Screen Coronary Angiography Theater',
                    child: InkWell(
                      key: const Key('launch_fullscreen_fluo_theater'),
                      onTap: _openFullScreenTheater,
                      borderRadius: BorderRadius.circular(4),
                      child: const Padding(
                        padding: EdgeInsets.all(2.0),
                        child: Icon(Icons.fullscreen_rounded,
                            color: Color(0xFF00E5FF), size: 16),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: const Text(
                      '7.5 FPS | 68 kVp',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 9.5,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Bottom Contrast Injection Trigger ───────────────────────────
            Positioned(
              bottom: 12,
              left: 12,
              right: 12,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                      decoration: BoxDecoration(
                        color: widget.isInjecting
                            ? Colors.cyanAccent.withValues(alpha: 0.25)
                            : Colors.black.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: widget.isInjecting
                              ? Colors.cyanAccent
                              : Colors.white24,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.water_drop_rounded,
                            size: 12,
                            color: widget.isInjecting
                                ? Colors.cyanAccent
                                : Colors.white38,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            widget.isInjecting
                                ? 'DYE: OPACIFIED (PULSATILE)'
                                : 'DYE: CLEAR',
                            style: TextStyle(
                              color: widget.isInjecting
                                  ? Colors.cyanAccent
                                  : Colors.white60,
                              fontSize: 9.5,
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (widget.onSimulatePci != null &&
                        (widget.scenario.ladStenosisFraction > 0 || widget.scenario.rcaStenosisFraction > 0)) ...[
                      Tooltip(
                        message: widget.isRevascularized
                            ? 'TIMI 3 flow restored via balloon angioplasty and stent'
                            : (widget.contrastIntensity <= 0.05 && !widget.isInjecting
                                ? 'Angiographic visualization recommended — Inject contrast dye before stenting'
                                : 'Deploy drug-eluting coronary stent at target lesion'),
                        child: ElevatedButton.icon(
                          icon: Icon(
                            widget.isRevascularized ? Icons.check_circle_rounded : Icons.expand_circle_down_rounded,
                            size: 14,
                          ),
                          label: Text(
                            widget.isRevascularized ? 'TIMI 3 (Stented)' : 'Simulate PCI Stent',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: widget.isRevascularized
                                ? const Color(0xFF10B981)
                                : const Color(0xFFF59E0B),
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: widget.onSimulatePci,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    ElevatedButton.icon(
                      icon: const Icon(Icons.colorize_rounded, size: 14),
                      label: Text(
                        widget.isInjecting ? 'Dye Flowing...' : 'Inject Contrast Dye',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: widget.isInjecting
                            ? const Color(0xFF00E5FF)
                            : const Color(0xFF263238),
                        foregroundColor:
                            widget.isInjecting ? Colors.black : Colors.cyanAccent,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: const BorderSide(color: Color(0xFF00E5FF)),
                        ),
                      ),
                      onPressed: widget.onInjectContrast,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  }
}


class _CollimatorReticlePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final radius = math.min(size.width, size.height) * 0.46;

    // Darkened circular vignette outside active detector field
    final vignettePaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 24.0;
    canvas.drawCircle(Offset(cx, cy), radius + 12.0, vignettePaint);

    final borderPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(Offset(cx, cy), radius, borderPaint);

    // Subtle center crosshairs
    final reticlePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.18)
      ..strokeWidth = 0.8;

    canvas.drawLine(
      Offset(cx - 15, cy),
      Offset(cx + 15, cy),
      reticlePaint,
    );
    canvas.drawLine(
      Offset(cx, cy - 15),
      Offset(cx, cy + 15),
      reticlePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
