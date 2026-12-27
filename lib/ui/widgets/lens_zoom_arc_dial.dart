import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Semicircular rotatable zoom ring modeled on a manual lens barrel.
/// Slides up at the bottom edge of the viewfinder when the LENS tab is active.
class LensZoomArcDial extends StatefulWidget {
  const LensZoomArcDial({
    super.key,
    required this.currentZoom,
    required this.minZoom,
    required this.maxZoom,
    required this.defaultLensZoom,
    required this.effectiveFocalLengthMm,
    required this.onZoomChanged,
  });

  final double currentZoom;
  final double minZoom;
  final double maxZoom;
  final double defaultLensZoom;
  final int effectiveFocalLengthMm;
  final ValueChanged<double> onZoomChanged;

  @override
  State<LensZoomArcDial> createState() => _LensZoomArcDialState();
}

class _LensZoomArcDialState extends State<LensZoomArcDial> {
  static const List<double> _candidateStops = <double>[
    0.5,
    1.0,
    1.5,
    2.0,
    3.0,
    5.0,
    8.0,
    10.0,
  ];

  static const double _dialWidth = 248.0;
  static const double _dialHeight = 112.0;
  static const double _arcSpanRad = 1.68;

  double? _lastDetentStop;

  double get _safeMin => math.max(0.5, widget.minZoom);
  double get _safeMax => math.max(_safeMin + 0.01, widget.maxZoom);
  bool get _canZoom => widget.maxZoom - widget.minZoom > 0.05;

  double _normFromZoom(double zoom) {
    final clamped = zoom.clamp(_safeMin, _safeMax).toDouble();
    return (math.log(clamped / _safeMin) / math.log(_safeMax / _safeMin))
        .clamp(0.0, 1.0);
  }

  double _zoomFromNorm(double t) {
    final raw = _safeMin * math.pow(_safeMax / _safeMin, t.clamp(0.0, 1.0));
    return ((raw * 100).round() / 100.0).clamp(_safeMin, _safeMax).toDouble();
  }

  List<double> get _majorStops {
    final stops = <double>{
      _safeMin,
      ..._candidateStops.where((s) => s > _safeMin + 0.08 && s < _safeMax - 0.08),
      _safeMax,
    }.toList()
      ..sort();
    return stops;
  }

  void _emitZoom(double nextZoom) {
    final clamped = nextZoom.clamp(_safeMin, _safeMax).toDouble();
    for (final stop in _majorStops) {
      if ((clamped - stop).abs() <= stop * 0.035) {
        if (_lastDetentStop != stop) {
          _lastDetentStop = stop;
          HapticFeedback.selectionClick();
        }
        break;
      }
    }
    if ((clamped - widget.currentZoom).abs() >= 0.005) {
      widget.onZoomChanged(clamped);
    }
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (!_canZoom) return;
    final t = _normFromZoom(widget.currentZoom);
    // Pulling the barrel left rotates clockwise like a physical lens ring, zooming in.
    final deltaT = -details.delta.dx / 210.0;
    _emitZoom(_zoomFromNorm(t + deltaT));
  }

  void _handleStep(int direction) {
    if (!_canZoom) return;
    final t = _normFromZoom(widget.currentZoom);
    HapticFeedback.selectionClick();
    _emitZoom(_zoomFromNorm(t + direction * 0.08));
  }

  void _handleTapDown(TapDownDetails details) {
    if (!_canZoom) return;
    final local = details.localPosition;
    const cx = _dialWidth / 2;
    const cy = _dialHeight + 16.0;
    final dx = local.dx - cx;
    final dy = local.dy - cy;
    final dist = math.sqrt(dx * dx + dy * dy);
    // Only snap to a tick when tapping along the outer scale ring, not the center readout.
    if (dist < 68.0) return;

    final tapAngle = math.atan2(dy, dx);
    final currentT = _normFromZoom(widget.currentZoom);
    final angleDelta = tapAngle - (-math.pi / 2);
    final nextT = (currentT + angleDelta / _arcSpanRad).clamp(0.0, 1.0);
    HapticFeedback.selectionClick();
    _emitZoom(_zoomFromNorm(nextT));
  }

  void _handleResetZoom() {
    if (!_canZoom) return;
    final target = widget.defaultLensZoom.clamp(_safeMin, _safeMax).toDouble();
    if ((target - widget.currentZoom).abs() < 0.01) return;
    HapticFeedback.lightImpact();
    _lastDetentStop = null;
    widget.onZoomChanged(target);
  }

  String _formatZoom(double zoom) {
    final rounded = (zoom * 10).round() / 10.0;
    return rounded == rounded.roundToDouble()
        ? '${rounded.toInt()}×'
        : '${rounded.toStringAsFixed(1)}×';
  }

  @override
  Widget build(BuildContext context) {
    final norm = _normFromZoom(widget.currentZoom);
    final zoomLabel = _formatZoom(widget.currentZoom);
    final isZoomedAway =
        (widget.currentZoom - widget.defaultLensZoom).abs() >= 0.05;

    final increasedZoom = _zoomFromNorm(norm + 0.08);
    final decreasedZoom = _zoomFromNorm(norm - 0.08);
    final baseZoom =
        widget.defaultLensZoom > 0 ? widget.defaultLensZoom : 1.0;
    final incMm =
        (widget.effectiveFocalLengthMm * (increasedZoom / math.max(0.01, widget.currentZoom)))
            .round()
            .clamp(8, 2000);
    final decMm =
        (widget.effectiveFocalLengthMm * (decreasedZoom / math.max(0.01, widget.currentZoom)))
            .round()
            .clamp(8, 2000);
    // Keep Semantics values non-empty and paired for increase/decrease actions.
    final incLabel = baseZoom > 0
        ? '${incMm}mm, ${_formatZoom(increasedZoom)}'
        : _formatZoom(increasedZoom);
    final decLabel = baseZoom > 0
        ? '${decMm}mm, ${_formatZoom(decreasedZoom)}'
        : _formatZoom(decreasedZoom);

    return Semantics(
      label: 'Zoom lensa manual',
      value: '${widget.effectiveFocalLengthMm}mm, $zoomLabel',
      increasedValue: incLabel,
      decreasedValue: decLabel,
      onIncrease: () => _handleStep(1),
      onDecrease: () => _handleStep(-1),
      child: GestureDetector(
        key: const ValueKey('lens_zoom_arc_dial'),
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => _lastDetentStop = null,
        onHorizontalDragUpdate: _handleDragUpdate,
        onTapDown: _handleTapDown,
        onDoubleTap: _handleResetZoom,
        child: SizedBox(
          width: _dialWidth,
          height: _dialHeight,
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              CustomPaint(
                size: const Size(_dialWidth, _dialHeight),
                painter: _ZoomArcPainter(
                  normalizedZoom: norm,
                  minZoom: _safeMin,
                  maxZoom: _safeMax,
                  majorStops: _majorStops,
                  arcSpanRad: _arcSpanRad,
                ),
              ),
              Positioned(
                bottom: 10,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${widget.effectiveFocalLengthMm}mm',
                      style: const TextStyle(
                        fontFamily: 'Courier',
                        color: Color(0xFFF6F2EA),
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                        height: 1.05,
                      ),
                    ),
                    const SizedBox(height: 2),
                    GestureDetector(
                      key: const ValueKey('lens_zoom_reset_button'),
                      onTap: isZoomedAway ? _handleResetZoom : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        child: Text(
                          isZoomedAway ? '$zoomLabel · RESET' : zoomLabel,
                          style: TextStyle(
                            fontFamily: 'Courier',
                            color: isZoomedAway
                                ? const Color(0xFFE09F3E)
                                : const Color(0xFFB5B0A6),
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ZoomArcPainter extends CustomPainter {
  const _ZoomArcPainter({
    required this.normalizedZoom,
    required this.minZoom,
    required this.maxZoom,
    required this.majorStops,
    required this.arcSpanRad,
  });

  final double normalizedZoom;
  final double minZoom;
  final double maxZoom;
  final List<double> majorStops;
  final double arcSpanRad;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height + 16.0);
    const outerRadius = 118.0;
    const tickOuterRadius = 109.0;
    const tickMajorInner = 95.0;
    const tickMinorInner = 102.0;
    const labelRadius = 82.0;
    const topAngle = -math.pi / 2;

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, size.height));

    // Matte anodized lens barrel semicircle.
    final barrelFill = Paint()
      ..color = const Color(0xEB161513)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, outerRadius, barrelFill);

    // Subtle machined rim defining the top edge of the barrel.
    final rimPaint = Paint()
      ..color = const Color(0xFF423E37)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawCircle(center, outerRadius - 0.7, rimPaint);

    // Inner engraved knurling guide line separating ticks from readout.
    final innerGuidePaint = Paint()
      ..color = const Color(0xFF2B2823)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawCircle(center, 66.0, innerGuidePaint);

    // Fine knurled minor ticks rotated smoothly beneath the fixed amber index.
    const minorTickCount = 40;
    final minorPaint = Paint()
      ..color = const Color(0xFF6A655C)
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i <= minorTickCount; i++) {
      final t = i / minorTickCount;
      final angle = topAngle + (t - normalizedZoom) * arcSpanRad;
      if (angle < -math.pi + 0.14 || angle > -0.14) continue;

      final p1 = Offset(
        center.dx + math.cos(angle) * tickMinorInner,
        center.dy + math.sin(angle) * tickMinorInner,
      );
      final p2 = Offset(
        center.dx + math.cos(angle) * tickOuterRadius,
        center.dy + math.sin(angle) * tickOuterRadius,
      );
      canvas.drawLine(p1, p2, minorPaint);
    }

    // Major engraved focal/zoom stops + crisp numeric labels.
    final majorPaint = Paint()
      ..color = const Color(0xFFE8E2D6)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final activeStopPaint = Paint()
      ..color = const Color(0xFFE09F3E)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final logSpan = math.log(maxZoom / minZoom);
    for (final stop in majorStops) {
      final t = logSpan > 0 ? math.log(stop / minZoom) / logSpan : 0.0;
      final angle = topAngle + (t - normalizedZoom) * arcSpanRad;
      if (angle < -math.pi + 0.18 || angle > -0.18) continue;

      final isNearNeedle = (t - normalizedZoom).abs() < 0.03;
      final p1 = Offset(
        center.dx + math.cos(angle) * tickMajorInner,
        center.dy + math.sin(angle) * tickMajorInner,
      );
      final p2 = Offset(
        center.dx + math.cos(angle) * tickOuterRadius,
        center.dy + math.sin(angle) * tickOuterRadius,
      );
      canvas.drawLine(p1, p2, isNearNeedle ? activeStopPaint : majorPaint);

      final label = (stop == stop.roundToDouble())
          ? '${stop.toInt()}×'
          : '${stop.toStringAsFixed(1)}×';
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            fontFamily: 'Courier',
            color: isNearNeedle
                ? const Color(0xFFE09F3E)
                : const Color(0xFFC7C1B6),
            fontSize: 9.0,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final labelPos = Offset(
        center.dx + math.cos(angle) * labelRadius,
        center.dy + math.sin(angle) * labelRadius,
      );
      canvas.save();
      canvas.translate(labelPos.dx, labelPos.dy);
      canvas.rotate(angle - topAngle);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }

    // Fixed top-center amber index marker (only focal accent on the barrel).
    final needlePath = Path()
      ..moveTo(center.dx, center.dy - outerRadius + 2.0)
      ..lineTo(center.dx - 4.5, center.dy - outerRadius - 6.0)
      ..lineTo(center.dx + 4.5, center.dy - outerRadius - 6.0)
      ..close();
    final needlePaint = Paint()
      ..color = const Color(0xFFE09F3E)
      ..style = PaintingStyle.fill;
    canvas.drawPath(needlePath, needlePaint);

    final indexLinePaint = Paint()
      ..color = const Color(0xFFE09F3E)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(center.dx, center.dy - tickOuterRadius - 2.0),
      Offset(center.dx, center.dy - tickMajorInner + 2.0),
      indexLinePaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ZoomArcPainter oldDelegate) {
    return oldDelegate.normalizedZoom != normalizedZoom ||
        oldDelegate.minZoom != minZoom ||
        oldDelegate.maxZoom != maxZoom ||
        oldDelegate.majorStops.length != majorStops.length;
  }
}
