// ============================================================================
// ReactionEnergyChart — research-grade reaction energy profile chart
// ----------------------------------------------------------------------------
// Layers (top → bottom): header · main plot · [derivative subplot] · x-axis.
// Gestures: hover tooltip · click-to-scrub (fires onFrameScrubbed) ·
//           drag-to-pan · scroll-to-zoom · double-tap-to-reset.
// Annotations: TS marker · reactant/product level lines · ΔE & ΔG‡ arrows ·
//              reference Ea dashed line · current-frame cursor.
// ============================================================================

import 'dart:math';
import 'dart:ui' show FontFeature;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:quantum_forge/features/reaction_runner/presentation/controllers/energy_chart_controller.dart';

class ReactionEnergyChart extends StatefulWidget {
  const ReactionEnergyChart({
    super.key,
    required this.energyProfile,
    this.energyProfileEv,
    this.maxEnergyIndex,
    this.referenceEa,
    this.currentFrame,
    this.onFrameScrubbed,
    this.onPointSelected,
    this.compactMode = false,
    this.showDerivatives = true,
    this.showLegend = true,
    this.showAnnotations = true,
    this.height = 500,
    this.temperatureK = 298.15,
    this.solventName,
    this.title = 'Reaction Energy Profile',
  });

  final List<double> energyProfile;
  final List<double>? energyProfileEv;
  final int? maxEnergyIndex;
  final double? referenceEa;
  final int? currentFrame;
  final ValueChanged<int>? onFrameScrubbed;
  final void Function(int)? onPointSelected;
  final bool compactMode;
  final bool showDerivatives;
  final bool showLegend;
  final bool showAnnotations;
  final double height;
  final double temperatureK;
  final String? solventName;
  final String title;

  @override
  State<ReactionEnergyChart> createState() => _ReactionEnergyChartState();
}

class _ReactionEnergyChartState extends State<ReactionEnergyChart> {
  final EnergyChartController _ctrl = EnergyChartController();
  bool _showDeriv = false;
  bool _showSecondDeriv = false;
  int? _hoverIndex;
  double _zoom = 1.0;
  double _panX = 0.0;
  double _viewWidth = 0;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    _syncController();
  }

  @override
  void didUpdateWidget(covariant ReactionEnergyChart old) {
    super.didUpdateWidget(old);
    if (old.energyProfile != widget.energyProfile ||
        old.maxEnergyIndex != widget.maxEnergyIndex ||
        old.referenceEa != widget.referenceEa) {
      _syncController();
    }
  }

  void _syncController() {
    _ctrl.update(
      kcals: widget.energyProfile,
      evs: widget.energyProfileEv,
      tsIndex: widget.maxEnergyIndex,
      referenceEa: widget.referenceEa,
    );
  }

  int? _frameFromX(double localX, double plotLeft, double plotWidth) {
    if (!_ctrl.isValid || plotWidth <= 0) return null;
    final t = ((localX - plotLeft) / plotWidth).clamp(0.0, 1.0);
    return (t * (_ctrl.frameCount - 1)).round();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ctrl.isValid) {
      return SizedBox(
        height: widget.height,
        child: const Center(
          child: Text(
            'No energy profile available',
            style: TextStyle(color: Colors.white38, fontSize: 12),
          ),
        ),
      );
    }

    final headerH = widget.compactMode ? 24.0 : 32.0;
    final derivH = _showDeriv ? (widget.compactMode ? 60.0 : 80.0) : 0.0;
    final axisH = widget.compactMode ? 18.0 : 22.0;
    final mainH = widget.height - headerH - derivH - axisH - 8;

    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: headerH, child: _buildHeader()),
          SizedBox(
            height: mainH,
            child: LayoutBuilder(
              builder: (context, constraints) {
                _viewWidth = constraints.maxWidth;
                return Listener(
                  onPointerSignal: (event) {
                    if (event is PointerScrollEvent) {
                      setState(() {
                        final factor = exp(-event.scrollDelta.dy * 0.002);
                        _zoom = (_zoom * factor).clamp(1.0, 8.0);
                        if (_zoom == 1.0) _panX = 0.0;
                      });
                    }
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) {
                      final idx = _frameFromX(
                        d.localPosition.dx,
                        _plotPaddingL + _axisLabelWidth,
                        _viewWidth -
                            _plotPaddingL -
                            _plotPaddingR -
                            _axisLabelWidth,
                      );
                      if (idx != null) {
                        widget.onFrameScrubbed?.call(idx);
                        widget.onPointSelected?.call(idx);
                      }
                    },
                    onDoubleTap: () => setState(() {
                      _zoom = 1.0;
                      _panX = 0.0;
                    }),
                    onHorizontalDragStart: (_) => _isDragging = true,
                    onHorizontalDragUpdate: (d) {
                      if (_zoom <= 1.0) return;
                      setState(() {
                        _panX += d.delta.dx / (_viewWidth * _zoom);
                        _panX = _panX.clamp(-1.0 + 1.0 / _zoom, 0.0);
                      });
                    },
                    onHorizontalDragEnd: (_) => _isDragging = false,
                    onTapCancel: () => _isDragging = false,
                    child: MouseRegion(
                      cursor: _zoom > 1.0 && _isDragging
                          ? SystemMouseCursors.grabbing
                          : SystemMouseCursors.click,
                      onHover: (e) {
                        final idx = _frameFromX(
                          e.localPosition.dx,
                          _plotPaddingL + _axisLabelWidth,
                          _viewWidth -
                              _plotPaddingL -
                              _plotPaddingR -
                              _axisLabelWidth,
                        );
                        if (idx != _hoverIndex)
                          setState(() => _hoverIndex = idx);
                      },
                      onExit: (_) {
                        if (_hoverIndex != null)
                          setState(() => _hoverIndex = null);
                      },
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _MainChartPainter(
                            ctrl: _ctrl,
                            currentFrame: widget.currentFrame,
                            hoverIndex: _hoverIndex,
                            compact: widget.compactMode,
                            showLegend: widget.showLegend,
                            showAnnotations: widget.showAnnotations,
                            zoom: _zoom,
                            panX: _panX,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (_showDeriv)
            SizedBox(
              height: derivH,
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _DerivativePainter(
                    ctrl: _ctrl,
                    currentFrame: widget.currentFrame,
                    hoverIndex: _hoverIndex,
                    showSecond: _showSecondDeriv,
                    compact: widget.compactMode,
                    zoom: _zoom,
                    panX: _panX,
                  ),
                ),
              ),
            ),
          SizedBox(height: axisH, child: _buildAxis()),
        ],
      ),
    );
  }

  static const double _plotPaddingL = 8.0;
  static const double _plotPaddingR = 12.0;
  static const double _axisLabelWidth = 44.0;

  Widget _buildHeader() {
    final tsInfo = _ctrl.hasTS
        ? 'TS: frame ${_ctrl.tsIndex}, +${_ctrl.barrier.toStringAsFixed(1)} kcal·mol⁻¹  ·  ${_ctrl.hammondLabel}  ·  ${_ctrl.tsClassification}'
        : (_ctrl.isBarrierless ? 'Barrierless' : 'No TS');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          if (!widget.compactMode) ...[
            Text(
              widget.title,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                'ΔE ${_ctrl.deltaE >= 0 ? "+" : ""}${_ctrl.deltaE.toStringAsFixed(1)} kcal·mol⁻¹',
                style: const TextStyle(
                  color: Colors.white60,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const Spacer(),
            Text(
              tsInfo,
              style: const TextStyle(color: Colors.white54, fontSize: 10),
            ),
            const Spacer(),
          ] else
            const Spacer(),
          _togglePill(
            'dE/dξ',
            _showDeriv,
            () => setState(() => _showDeriv = !_showDeriv),
          ),
          const SizedBox(width: 4),
          if (_showDeriv)
            _togglePill(
              'd²E/dξ²',
              _showSecondDeriv,
              () => setState(() => _showSecondDeriv = !_showSecondDeriv),
            ),
          const SizedBox(width: 4),
          _iconBtn(
            Icons.zoom_out,
            () => setState(() {
              _zoom = (_zoom / 1.5).clamp(1.0, 8.0);
              if (_zoom == 1.0) _panX = 0.0;
            }),
          ),
          _iconBtn(
            Icons.zoom_in,
            () => setState(() {
              _zoom = (_zoom * 1.5).clamp(1.0, 8.0);
            }),
          ),
          _iconBtn(
            Icons.fit_screen,
            () => setState(() {
              _zoom = 1.0;
              _panX = 0.0;
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildAxis() {
    return Padding(
      padding: const EdgeInsets.only(
        left: _plotPaddingL + _axisLabelWidth,
        right: _plotPaddingR,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '0',
            style: const TextStyle(
              color: Colors.white38,
              fontSize: 9,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          if (!widget.compactMode)
            Text(
              'frame (ξ)',
              style: const TextStyle(color: Colors.white38, fontSize: 9),
            ),
          Text(
            '${_ctrl.frameCount - 1}',
            style: const TextStyle(
              color: Colors.white38,
              fontSize: 9,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _togglePill(String label, bool active, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: active
              ? const Color(0xFF00E5FF).withValues(alpha: 0.18)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? const Color(0xFF00E5FF) : Colors.white12,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w600,
            color: active ? const Color(0xFF00E5FF) : Colors.white54,
          ),
        ),
      ),
    );
  }

  Widget _iconBtn(IconData icon, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.white12),
        ),
        child: Icon(icon, size: 11, color: Colors.white60),
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────────────────────
// Main chart painter
// ────────────────────────────────────────────────────────────────────────────
class _MainChartPainter extends CustomPainter {
  _MainChartPainter({
    required this.ctrl,
    required this.currentFrame,
    required this.hoverIndex,
    required this.compact,
    required this.showLegend,
    required this.showAnnotations,
    required this.zoom,
    required this.panX,
  });

  final EnergyChartController ctrl;
  final int? currentFrame;
  final int? hoverIndex;
  final bool compact;
  final bool showLegend;
  final bool showAnnotations;
  final double zoom;
  final double panX;

  static const double _labelW = 44.0;
  static const double _padL = 8.0;
  static const double _padR = 12.0;
  static const double _padT = 12.0;
  static const double _padB = 8.0;

  @override
  void paint(Canvas canvas, Size size) {
    final plotL = _padL + _labelW;
    final plotR = size.width - _padR;
    final plotT = _padT;
    final plotB = size.height - _padB;
    final plotW = plotR - plotL;
    final plotH = plotB - plotT;
    if (plotW <= 0 || plotH <= 0) return;

    // Y range
    double eMin = ctrl.kcals.reduce(min);
    double eMax = ctrl.kcals.reduce(max);
    if (ctrl.referenceEa > eMax) eMax = ctrl.referenceEa;
    final refVal = ctrl.referenceEa;
    if (refVal > 0 && refVal < eMin) eMin = refVal;
    final range = max(1.0, eMax - eMin);
    eMin -= range * 0.10;
    eMax += range * 0.10;
    final eRange = eMax - eMin;

    double xToPx(double xi) => plotL + (xi - panX) * plotW * zoom;
    double eToPx(double e) => plotB - ((e - eMin) / eRange) * plotH;

    // Grid
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..strokeWidth = 1;
    final labelStyle = TextStyle(
      color: Colors.white.withValues(alpha: 0.45),
      fontSize: 9,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    for (int i = 0; i <= 4; i++) {
      final y = plotT + (plotH * i / 4);
      canvas.drawLine(Offset(plotL, y), Offset(plotR, y), gridPaint);
      final val = eMax - (eRange * i / 4);
      _drawText(
        canvas,
        '${val.toStringAsFixed(0)}',
        Offset(_padL, y - 5),
        labelStyle,
      );
    }

    // Spline curve (clipped to plot)
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(plotL, plotT, plotR, plotB));

    final splineX = ctrl.splineXCache;
    final splineY = ctrl.splineYCache;
    if (splineX.length >= 2) {
      // Fill under curve
      final fillPath = Path()..moveTo(xToPx(splineX.first), plotB);
      for (int i = 0; i < splineX.length; i++) {
        fillPath.lineTo(xToPx(splineX[i]), eToPx(splineY[i]));
      }
      fillPath.lineTo(xToPx(splineX.last), plotB);
      fillPath.close();
      final fillShader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFFFF4081).withValues(alpha: 0.22),
          const Color(0xFF00E5FF).withValues(alpha: 0.04),
        ],
      ).createShader(Rect.fromLTRB(plotL, plotT, plotR, plotB));
      canvas.drawPath(fillPath, Paint()..shader = fillShader);

      // Curve
      final curvePath = Path()..moveTo(xToPx(splineX[0]), eToPx(splineY[0]));
      for (int i = 1; i < splineX.length; i++) {
        curvePath.lineTo(xToPx(splineX[i]), eToPx(splineY[i]));
      }
      canvas.drawPath(
        curvePath,
        Paint()
          ..color = const Color(0xFF00E5FF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // Reference Ea line (dashed amber)
    if (ctrl.referenceEa > 0) {
      _drawDashed(
        canvas,
        Offset(plotL, eToPx(ctrl.referenceEa)),
        Offset(plotR, eToPx(ctrl.referenceEa)),
        const Color(0xFFFFB74D),
        1.0,
      );
      _drawText(
        canvas,
        'Ea ref = ${ctrl.referenceEa.toStringAsFixed(1)}',
        Offset(plotL + 4, eToPx(ctrl.referenceEa) - 12),
        const TextStyle(
          color: Color(0xFFFFB74D),
          fontSize: 8,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      );
    }

    // Reactant & product level lines
    _drawDashed(
      canvas,
      Offset(plotL, eToPx(ctrl.reactantE)),
      Offset(plotR, eToPx(ctrl.reactantE)),
      Colors.white.withValues(alpha: 0.25),
      0.6,
    );
    _drawDashed(
      canvas,
      Offset(plotL, eToPx(ctrl.productE)),
      Offset(plotR, eToPx(ctrl.productE)),
      Colors.white.withValues(alpha: 0.25),
      0.6,
    );

    // TS marker
    if (ctrl.hasTS) {
      final tsX = xToPx(ctrl.tsIndex / (ctrl.frameCount - 1));
      _drawDashed(
        canvas,
        Offset(tsX, plotT),
        Offset(tsX, plotB),
        const Color(0xFFFF4081).withValues(alpha: 0.65),
        1.0,
      );
      // Diamond at peak
      final peakY = eToPx(ctrl.kcals[ctrl.tsIndex]);
      final diamond = Path()
        ..moveTo(tsX, peakY - 5)
        ..lineTo(tsX + 5, peakY)
        ..lineTo(tsX, peakY + 5)
        ..lineTo(tsX - 5, peakY)
        ..close();
      canvas.drawPath(diamond, Paint()..color = const Color(0xFFFF4081));
      _drawText(
        canvas,
        'TS',
        Offset(tsX + 6, plotT + 2),
        const TextStyle(
          color: Color(0xFFFF4081),
          fontSize: 9,
          fontWeight: FontWeight.bold,
        ),
      );
    }

    // ΔE annotation (reactant → product)
    if (showAnnotations && !compact) {
      _drawArrowWithLabel(
        canvas,
        Offset(plotL + 8, eToPx(ctrl.reactantE)),
        Offset(plotL + 8, eToPx(ctrl.productE)),
        'ΔE ${ctrl.deltaE >= 0 ? "+" : ""}${ctrl.deltaE.toStringAsFixed(1)}',
        ctrl.isExergonic
            ? const Color(0xFF00E676)
            : (ctrl.isEndergonic ? const Color(0xFFFF5252) : Colors.white70),
        align: _ArrowLabelAlign.left,
      );
    }

    // ΔG‡ annotation (reactant → TS)
    if (showAnnotations && ctrl.hasTS && !compact) {
      final tsX = xToPx(ctrl.tsIndex / (ctrl.frameCount - 1));
      _drawArrowWithLabel(
        canvas,
        Offset(tsX - 40, eToPx(ctrl.reactantE)),
        Offset(tsX - 40, eToPx(ctrl.kcals[ctrl.tsIndex])),
        'ΔG‡ ${ctrl.barrier.toStringAsFixed(1)}',
        const Color(0xFFFF4081),
        align: _ArrowLabelAlign.right,
      );
    }

    // Current frame cursor (solid cyan)
    if (currentFrame != null &&
        currentFrame! >= 0 &&
        currentFrame! < ctrl.frameCount) {
      final cx = xToPx(currentFrame! / (ctrl.frameCount - 1));
      canvas.drawLine(
        Offset(cx, plotT),
        Offset(cx, plotB),
        Paint()
          ..color = const Color(0xFF00E5FF).withValues(alpha: 0.55)
          ..strokeWidth = 1.5,
      );
      final cy = eToPx(ctrl.kcals[currentFrame!]);
      canvas.drawCircle(
        Offset(cx, cy),
        4,
        Paint()..color = const Color(0xFF00E5FF),
      );
      canvas.drawCircle(
        Offset(cx, cy),
        4,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }

    // Hover tooltip
    if (hoverIndex != null &&
        hoverIndex! >= 0 &&
        hoverIndex! < ctrl.frameCount) {
      final hx = xToPx(hoverIndex! / (ctrl.frameCount - 1));
      final hy = eToPx(ctrl.kcals[hoverIndex!]);
      canvas.drawLine(
        Offset(hx, plotT),
        Offset(hx, plotB),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.20)
          ..strokeWidth = 1,
      );
      canvas.drawCircle(Offset(hx, hy), 3.5, Paint()..color = Colors.white);

      final lines = <String>[
        'frame ${hoverIndex!}',
        '${ctrl.kcals[hoverIndex!].toStringAsFixed(2)} kcal·mol⁻¹',
        if (ctrl.evs.isNotEmpty)
          '${ctrl.evs[hoverIndex!].toStringAsFixed(4)} eV',
        if (ctrl.isValid)
          'dE/dξ = ${ctrl.dEdFrameAt(hoverIndex!).toStringAsFixed(1)}',
      ];
      _drawTooltip(canvas, Offset(hx, hy), lines, size);
    }

    canvas.restore();

    // Legend (bottom-right)
    if (showLegend && !compact) {
      _drawLegend(canvas, plotR, plotT + 4);
    }
  }

  void _drawLegend(Canvas canvas, double right, double top) {
    final entries = <(Color, String)>[
      (const Color(0xFF00E5FF), 'profile'),
      if (ctrl.hasTS) (const Color(0xFFFF4081), 'TS'),
      if (ctrl.referenceEa > 0) (const Color(0xFFFFB74D), 'Ea ref'),
      if (currentFrame != null) (const Color(0xFF00E5FF), 'cursor'),
    ];
    double y = top;
    for (final (color, label) in entries) {
      final dot = Offset(right - 90, y + 4);
      canvas.drawCircle(dot, 3, Paint()..color = color);
      _drawText(
        canvas,
        label,
        Offset(right - 82, y),
        const TextStyle(color: Colors.white54, fontSize: 9),
      );
      y += 12;
    }
  }

  void _drawTooltip(
    Canvas canvas,
    Offset anchor,
    List<String> lines,
    Size size,
  ) {
    const pad = 6.0;
    const lineH = 12.0;
    final textStyle = const TextStyle(
      color: Colors.white,
      fontSize: 9,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    final tp = TextPainter(textDirection: TextDirection.ltr);
    double w = 0;
    for (final line in lines) {
      tp.text = TextSpan(text: line, style: textStyle);
      tp.layout();
      if (tp.width > w) w = tp.width;
    }
    final boxW = w + pad * 2;
    final boxH = lines.length * lineH + pad * 2;
    double boxX = anchor.dx + 10;
    if (boxX + boxW > size.width) boxX = anchor.dx - boxW - 10;
    double boxY = anchor.dy - boxH - 6;
    if (boxY < 0) boxY = anchor.dy + 10;

    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(boxX, boxY, boxW, boxH),
      const Radius.circular(4),
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..color = const Color(0xFF0B1018)
        ..style = PaintingStyle.fill,
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..color = const Color(0xFF00E5FF).withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    for (int i = 0; i < lines.length; i++) {
      _drawText(
        canvas,
        lines[i],
        Offset(boxX + pad, boxY + pad + i * lineH),
        textStyle,
      );
    }
  }

  void _drawDashed(
    Canvas canvas,
    Offset a,
    Offset b,
    Color color,
    double width,
  ) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = width;
    const dashLen = 4.0;
    const gap = 3.0;
    final total = (b - a).distance;
    if (total <= 0) return;
    final dir = (b - a) / total;
    double dist = 0;
    while (dist < total) {
      final end = min(dist + dashLen, total);
      canvas.drawLine(a + dir * dist, a + dir * end, paint);
      dist += dashLen + gap;
    }
  }

  void _drawArrowWithLabel(
    Canvas canvas,
    Offset from,
    Offset to,
    String label,
    Color color, {
    required _ArrowLabelAlign align,
  }) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.65)
      ..strokeWidth = 1.0;
    canvas.drawLine(from, to, paint);
    // Arrowhead
    final dir = (to - from);
    final len = dir.distance;
    if (len < 2) return;
    final u = dir / len;
    final perp = Offset(-u.dy, u.dx);
    final tip = to;
    final back = to - u * 5;
    final left = back + perp * 3;
    final right = back - perp * 3;
    canvas.drawPath(
      Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(left.dx, left.dy)
        ..lineTo(right.dx, right.dy)
        ..close(),
      Paint()..color = color,
    );

    final tx = align == _ArrowLabelAlign.left ? from.dx + 4 : from.dx - 48;
    final ty = (from.dy + to.dy) / 2 - 6;
    _drawText(
      canvas,
      label,
      Offset(tx, ty),
      TextStyle(
        color: color,
        fontSize: 9,
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }

  void _drawText(Canvas canvas, String text, Offset offset, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _MainChartPainter old) =>
      old.currentFrame != currentFrame ||
      old.hoverIndex != hoverIndex ||
      old.zoom != zoom ||
      old.panX != panX ||
      !identical(old.ctrl, ctrl);
}

enum _ArrowLabelAlign { left, right }

// ────────────────────────────────────────────────────────────────────────────
// Derivative subplot painter
// ────────────────────────────────────────────────────────────────────────────
class _DerivativePainter extends CustomPainter {
  _DerivativePainter({
    required this.ctrl,
    required this.currentFrame,
    required this.hoverIndex,
    required this.showSecond,
    required this.compact,
    required this.zoom,
    required this.panX,
  });

  final EnergyChartController ctrl;
  final int? currentFrame;
  final int? hoverIndex;
  final bool showSecond;
  final bool compact;
  final double zoom;
  final double panX;

  static const double _padL = 8.0;
  static const double _padR = 12.0;
  static const double _padT = 6.0;
  static const double _padB = 6.0;
  static const double _labelW = 44.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (ctrl.dEdXiCache.isEmpty) return;
    final plotL = _padL + _labelW;
    final plotR = size.width - _padR;
    final plotT = _padT;
    final plotB = size.height - _padB;
    final plotW = plotR - plotL;
    final plotH = plotB - plotT;
    if (plotW <= 0 || plotH <= 0) return;

    final d1 = ctrl.dEdXiCache;
    final d2 = ctrl.d2EdXi2Cache;
    final series = showSecond ? [d1, d2] : [d1];
    final colors = showSecond
        ? [const Color(0xFFFFB74D), const Color(0xFFAB47BC)]
        : [const Color(0xFFFFB74D)];

    double dMin = double.infinity, dMax = -double.infinity;
    for (final s in series) {
      for (final v in s) {
        if (v < dMin) dMin = v;
        if (v > dMax) dMax = v;
      }
    }
    if (dMax - dMin < 1e-6) {
      dMin -= 1;
      dMax += 1;
    }
    final r = dMax - dMin;
    dMin -= r * 0.10;
    dMax += r * 0.10;
    final r2 = dMax - dMin;

    double xToPx(double xi) => plotL + (xi - panX) * plotW * zoom;
    double vToPx(double v) => plotB - ((v - dMin) / r2) * plotH;

    // Zero line
    final zeroY = vToPx(0);
    canvas.drawLine(
      Offset(plotL, zeroY),
      Offset(plotR, zeroY),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.15)
        ..strokeWidth = 1,
    );

    final labelStyle = TextStyle(
      color: Colors.white.withValues(alpha: 0.40),
      fontSize: 8,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    _drawText(
      canvas,
      'dE/dξ',
      Offset(_padL, plotT + 2),
      labelStyle.copyWith(color: colors[0]),
    );
    if (showSecond) {
      _drawText(
        canvas,
        'd²E/dξ²',
        Offset(_padL, plotT + 14),
        labelStyle.copyWith(color: colors[1]),
      );
    }

    canvas.save();
    canvas.clipRect(Rect.fromLTRB(plotL, plotT, plotR, plotB));
    for (int s = 0; s < series.length; s++) {
      final path = Path();
      for (int i = 0; i < series[s].length; i++) {
        final x = xToPx(i / (series[s].length - 1));
        final y = vToPx(series[s][i]);
        if (i == 0)
          path.moveTo(x, y);
        else
          path.lineTo(x, y);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = colors[s]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..strokeJoin = StrokeJoin.round,
      );
    }
    if (currentFrame != null &&
        currentFrame! >= 0 &&
        currentFrame! < d1.length) {
      final cx = xToPx(currentFrame! / (d1.length - 1));
      canvas.drawLine(
        Offset(cx, plotT),
        Offset(cx, plotB),
        Paint()
          ..color = const Color(0xFF00E5FF).withValues(alpha: 0.55)
          ..strokeWidth = 1.2,
      );
    }
    canvas.restore();
  }

  void _drawText(Canvas canvas, String text, Offset offset, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _DerivativePainter old) =>
      old.currentFrame != currentFrame ||
      old.hoverIndex != hoverIndex ||
      old.showSecond != showSecond ||
      old.zoom != zoom ||
      old.panX != panX ||
      !identical(old.ctrl, ctrl);
}
