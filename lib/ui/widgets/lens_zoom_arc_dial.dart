import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Semicircular rotatable zoom ring modeled on a manual lens barrel.
/// Uses true polar-angle drag tracking around the barrel pivot, smooth release
/// inertia, animated tap-to-stop, and throttled hardware zoom updates so the
/// dial stays glued to the user's thumb without platform-channel jitter.
class LensZoomArcDial extends StatefulWidget {
  const LensZoomArcDial({
    super.key,
    required this.currentZoom,
    required this.minZoom,
    required this.maxZoom,
    required this.defaultLensZoom,
    required this.effectiveFocalLengthMm,
    this.baseLensFocalLengthMm,
    required this.onZoomChanged,
  });

  final double currentZoom;
  final double minZoom;
  final double maxZoom;
  final double defaultLensZoom;
  final int effectiveFocalLengthMm;
  final double? baseLensFocalLengthMm;
  final ValueChanged<double> onZoomChanged;

  @override
  State<LensZoomArcDial> createState() => _LensZoomArcDialState();
}

class _LensZoomArcDialState extends State<LensZoomArcDial>
    with SingleTickerProviderStateMixin {
  static const List<double> _candidateStops = <double>[
    0.5,
    1.0,
    2.0,
    3.0,
    5.0,
    10.0,
  ];

  static const double _dialWidth = 212.0;
  static const double _dialHeight = 96.0;
  static const double _pivotY = _dialHeight + 16.0;
  static const double _arcSpanRad = 2.25;
  static const Duration _hwThrottleInterval = Duration(milliseconds: 28);

  late final AnimationController _motionController;
  double _displayNorm = 0.0;
  double? _lastThumbAngle;
  Offset? _lastLocalPos;
  double? _lastDetentStop;
  bool _isDragging = false;
  double _lastEmittedZoom = 1.0;
  double? _pendingZoom;
  Timer? _hwThrottleTimer;

  double get _safeMin => math.max(0.5, widget.minZoom);
  double get _safeMax => math.max(_safeMin + 0.01, widget.maxZoom);
  bool get _canZoom => widget.maxZoom - widget.minZoom > 0.05;
  Offset get _pivot => const Offset(_dialWidth / 2, _pivotY);

  double _normFromZoom(double zoom) {
    final clamped = zoom.clamp(_safeMin, _safeMax).toDouble();
    return (math.log(clamped / _safeMin) / math.log(_safeMax / _safeMin))
        .clamp(0.0, 1.0);
  }

  double _zoomFromNorm(double t) {
    final raw = _safeMin * math.pow(_safeMax / _safeMin, t.clamp(0.0, 1.0));
    return ((raw * 100).round() / 100.0).clamp(_safeMin, _safeMax).toDouble();
  }

  int _effectiveMmForZoom(double zoom) {
    final baseZoom = widget.defaultLensZoom > 0 ? widget.defaultLensZoom : 1.0;
    final baseMm = widget.baseLensFocalLengthMm ??
        (widget.currentZoom > 0
            ? widget.effectiveFocalLengthMm * (baseZoom / widget.currentZoom)
            : widget.effectiveFocalLengthMm.toDouble());
    return (baseMm * (zoom / baseZoom)).round().clamp(8, 2000);
  }

  List<double> get _majorStops {
    final stops = <double>{
      _safeMin,
      ..._candidateStops
          .where((s) => s > _safeMin + 0.08 && s < _safeMax - 0.08),
      _safeMax,
    }.toList()
      ..sort();
    return stops;
  }

  @override
  void initState() {
    super.initState();
    _displayNorm = _normFromZoom(widget.currentZoom);
    _lastEmittedZoom = widget.currentZoom;
    _motionController = AnimationController.unbounded(vsync: this)
      ..addListener(_onMotionTick);
  }

  @override
  void didUpdateWidget(covariant LensZoomArcDial oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Sync from external changes (e.g. selecting a different lens or camera),
    // but never fight the thumb during active drag or inertia glide.
    if (!_isDragging && !_motionController.isAnimating) {
      final externalChanged =
          (widget.currentZoom - oldWidget.currentZoom).abs() >= 0.01 ||
              oldWidget.minZoom != widget.minZoom ||
              oldWidget.maxZoom != widget.maxZoom;
      if (externalChanged) {
        _displayNorm = _normFromZoom(widget.currentZoom);
        _lastEmittedZoom = widget.currentZoom;
      }
    }
  }

  @override
  void dispose() {
    _hwThrottleTimer?.cancel();
    _motionController.dispose();
    super.dispose();
  }

  void _onMotionTick() {
    final clamped = _motionController.value.clamp(0.0, 1.0);
    if ((clamped - _displayNorm).abs() >= 0.0005) {
      setState(() => _displayNorm = clamped);
      final z = _zoomFromNorm(clamped);
      _checkDetent(z);
      _queueHardwareZoom(z);
    }
    if ((_motionController.value <= 0.0 || _motionController.value >= 1.0) &&
        _motionController.isAnimating) {
      _motionController.stop();
      _flushHardwareZoom(_zoomFromNorm(clamped));
    }
  }

  void _checkDetent(double zoom) {
    for (final stop in _majorStops) {
      if ((zoom - stop).abs() <= stop * 0.03) {
        if (_lastDetentStop != stop) {
          _lastDetentStop = stop;
          HapticFeedback.selectionClick();
        }
        return;
      }
    }
    // Clear latch once user leaves the stop zone so returning clicks again.
    if (_lastDetentStop != null &&
        (zoom - _lastDetentStop!).abs() > _lastDetentStop! * 0.06) {
      _lastDetentStop = null;
    }
  }

  void _queueHardwareZoom(double zoom) {
    _pendingZoom = zoom;
    if (_hwThrottleTimer?.isActive ?? false) return;
    _emitIfChanged(zoom);
    _pendingZoom = null;
    _hwThrottleTimer = Timer(_hwThrottleInterval, () {
      final queued = _pendingZoom;
      if (queued != null && mounted) {
        _pendingZoom = null;
        _emitIfChanged(queued);
      }
    });
  }

  void _flushHardwareZoom(double zoom) {
    _hwThrottleTimer?.cancel();
    _pendingZoom = null;
    _emitIfChanged(zoom, force: true);
  }

  void _emitIfChanged(double zoom, {bool force = false}) {
    final clamped = zoom.clamp(_safeMin, _safeMax).toDouble();
    final threshold = force ? 0.001 : 0.01;
    if ((clamped - _lastEmittedZoom).abs() >= threshold) {
      _lastEmittedZoom = clamped;
      widget.onZoomChanged(clamped);
    }
  }

  double _normalizeAngleDelta(double delta) {
    while (delta > math.pi) {
      delta -= math.pi * 2;
    }
    while (delta < -math.pi) {
      delta += math.pi * 2;
    }
    return delta;
  }

  double _angleForLocal(Offset local) {
    final v = local - _pivot;
    // Clamp slightly above the pivot so dragging near the bottom edge never flips atan2.
    final safeDy = math.min(v.dy, -12.0);
    return math.atan2(safeDy, v.dx);
  }

  void _handlePanStart(DragStartDetails details) {
    if (!_canZoom) return;
    _motionController.stop();
    _isDragging = true;
    _lastLocalPos = details.localPosition;
    _lastThumbAngle = _angleForLocal(details.localPosition);
    _lastDetentStop = null;
  }

  void _handlePanUpdate(DragUpdateDetails details) {
    if (!_canZoom || _lastThumbAngle == null) return;
    final nextPos = details.localPosition;
    final nextAngle = _angleForLocal(nextPos);
    final angleDelta = _normalizeAngleDelta(nextAngle - _lastThumbAngle!);
    _lastThumbAngle = nextAngle;
    _lastLocalPos = nextPos;

    // 1:1 polar tracking: rotating left (CCW, negative angle) brings higher stops under the pointer.
    final nextNorm = (_displayNorm - angleDelta / _arcSpanRad).clamp(0.0, 1.0);
    if ((nextNorm - _displayNorm).abs() >= 0.0004) {
      setState(() => _displayNorm = nextNorm);
      final nextZoom = _zoomFromNorm(nextNorm);
      _checkDetent(nextZoom);
      _queueHardwareZoom(nextZoom);
    }
  }

  void _handlePanEnd(DragEndDetails details) {
    if (!_canZoom) return;
    _isDragging = false;
    final pos = _lastLocalPos;
    _lastThumbAngle = null;
    _lastLocalPos = null;

    // Project linear release velocity onto the circle's tangent for natural dial inertia.
    if (pos != null && !MediaQuery.disableAnimationsOf(context)) {
      final r = pos - _pivot;
      final rSq = r.dx * r.dx + r.dy * r.dy;
      if (rSq > 400.0) {
        final v = details.velocity.pixelsPerSecond;
        // 2D cross product gives angular velocity (rad/s) around pivot.
        final omega = (r.dx * v.dy - r.dy * v.dx) / rSq;
        final normVelocity = (-omega / _arcSpanRad).clamp(-2.8, 2.8);
        if (normVelocity.abs() > 0.14) {
          final sim = FrictionSimulation(0.08, _displayNorm, normVelocity);
          _motionController.animateWith(sim).whenComplete(() {
            if (mounted) {
              _flushHardwareZoom(_zoomFromNorm(_displayNorm));
            }
          });
          return;
        }
      }
    }
    _flushHardwareZoom(_zoomFromNorm(_displayNorm));
  }

  void _handlePanCancel() {
    _isDragging = false;
    _lastThumbAngle = null;
    _lastLocalPos = null;
    _flushHardwareZoom(_zoomFromNorm(_displayNorm));
  }

  void _animateToNorm(double targetNorm) {
    final target = targetNorm.clamp(0.0, 1.0);
    if ((target - _displayNorm).abs() < 0.005) return;
    _motionController.stop();
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => _displayNorm = target);
      _flushHardwareZoom(_zoomFromNorm(target));
      return;
    }
    _motionController
        .animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    )
        .whenComplete(() {
      if (mounted) {
        _flushHardwareZoom(_zoomFromNorm(_displayNorm));
      }
    });
  }

  void _handleTapUp(TapUpDetails details) {
    if (!_canZoom) return;
    final v = details.localPosition - _pivot;
    if (v.distance < 56.0) return;

    final tapAngle = _angleForLocal(details.localPosition);
    final angleDelta = tapAngle - (-math.pi / 2);
    final nextT = (_displayNorm + angleDelta / _arcSpanRad).clamp(0.0, 1.0);
    HapticFeedback.selectionClick();
    _animateToNorm(nextT);
  }

  void _handleStep(int direction) {
    if (!_canZoom) return;
    HapticFeedback.selectionClick();
    _animateToNorm(_displayNorm + direction * 0.08);
  }

  void _handleResetZoom() {
    if (!_canZoom) return;
    final target = widget.defaultLensZoom.clamp(_safeMin, _safeMax).toDouble();
    final currentZoom = _zoomFromNorm(_displayNorm);
    if ((target - currentZoom).abs() < 0.01) return;
    HapticFeedback.lightImpact();
    _lastDetentStop = null;
    _animateToNorm(_normFromZoom(target));
  }

  String _formatZoom(double zoom) {
    final rounded = (zoom * 10).round() / 10.0;
    return rounded == rounded.roundToDouble()
        ? '${rounded.toInt()}×'
        : '${rounded.toStringAsFixed(1)}×';
  }

  @override
  Widget build(BuildContext context) {
    final liveZoom = _zoomFromNorm(_displayNorm);
    final liveMm = _effectiveMmForZoom(liveZoom);
    final zoomLabel = _formatZoom(liveZoom);
    final isZoomedAway = (liveZoom - widget.defaultLensZoom).abs() >= 0.05;

    final increasedZoom = _zoomFromNorm(_displayNorm + 0.08);
    final decreasedZoom = _zoomFromNorm(_displayNorm - 0.08);
    final incLabel = '${_effectiveMmForZoom(increasedZoom)}mm, ${_formatZoom(increasedZoom)}';
    final decLabel = '${_effectiveMmForZoom(decreasedZoom)}mm, ${_formatZoom(decreasedZoom)}';

    return Semantics(
      label: 'Zoom lensa manual',
      value: '${liveMm}mm, $zoomLabel',
      increasedValue: incLabel,
      decreasedValue: decLabel,
      onIncrease: () => _handleStep(1),
      onDecrease: () => _handleStep(-1),
      child: GestureDetector(
        key: const ValueKey('lens_zoom_arc_dial'),
        behavior: HitTestBehavior.opaque,
        onPanStart: _handlePanStart,
        onPanUpdate: _handlePanUpdate,
        onPanEnd: _handlePanEnd,
        onPanCancel: _handlePanCancel,
        onTapUp: _handleTapUp,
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
                  normalizedZoom: _displayNorm,
                  minZoom: _safeMin,
                  maxZoom: _safeMax,
                  majorStops: _majorStops,
                  arcSpanRad: _arcSpanRad,
                ),
              ),
              Positioned(
                bottom: 8,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${liveMm}mm',
                      style: const TextStyle(
                        fontFamily: 'Courier',
                        color: Color(0xFFF6F2EA),
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                        height: 1.05,
                      ),
                    ),
                    const SizedBox(height: 1),
                    GestureDetector(
                      key: const ValueKey('lens_zoom_reset_button'),
                      behavior: HitTestBehavior.opaque,
                      onTap: isZoomedAway ? _handleResetZoom : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Text(
                          isZoomedAway ? '$zoomLabel · RESET' : zoomLabel,
                          style: TextStyle(
                            fontFamily: 'Courier',
                            color: isZoomedAway
                                ? const Color(0xFFE09F3E)
                                : const Color(0xFFB5B0A6),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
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
    const outerRadius = 104.0;
    const tickOuterRadius = 96.0;
    const tickMajorInner = 83.0;
    const tickMinorInner = 89.0;
    const labelRadius = 70.0;
    const innerGuideRadius = 56.0;
    const topAngle = -math.pi / 2;
    const minLabelGapRad = 0.34;

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, size.height));

    // Matte anodized lens barrel semicircle.
    final barrelFill = Paint()
      ..color = const Color(0xF0161513)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, outerRadius, barrelFill);

    // Subtle machined rim defining the top edge of the barrel.
    final rimPaint = Paint()
      ..color = const Color(0xFF423E37)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    canvas.drawCircle(center, outerRadius - 0.7, rimPaint);

    // Inner engraved guide line separating ticks from the focal readout.
    final innerGuidePaint = Paint()
      ..color = const Color(0xFF2B2823)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawCircle(center, innerGuideRadius, innerGuidePaint);

    // Fine knurled minor ticks rotated smoothly beneath the fixed amber index.
    const minorTickCount = 36;
    final minorPaint = Paint()
      ..color = const Color(0xFF6A655C)
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i <= minorTickCount; i++) {
      final t = i / minorTickCount;
      final angle = topAngle + (t - normalizedZoom) * arcSpanRad;
      if (angle < -math.pi + 0.16 || angle > -0.16) continue;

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

    // Major engraved focal/zoom stops + collision-guarded labels.
    final majorPaint = Paint()
      ..color = const Color(0xFFE8E2D6)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final activeStopPaint = Paint()
      ..color = const Color(0xFFE09F3E)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final logSpan = math.log(maxZoom / minZoom);
    double? lastDrawnLabelAngle;
    for (final stop in majorStops) {
      final t = logSpan > 0 ? math.log(stop / minZoom) / logSpan : 0.0;
      final angle = topAngle + (t - normalizedZoom) * arcSpanRad;
      if (angle < -math.pi + 0.22 || angle > -0.22) continue;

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

      // Skip a label if it would sit too close to the previously drawn label.
      if (lastDrawnLabelAngle != null &&
          (angle - lastDrawnLabelAngle).abs() < minLabelGapRad) {
        continue;
      }
      lastDrawnLabelAngle = angle;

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
            fontSize: 9.5,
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

    // Fixed top-center amber index marker seated inside the rim.
    final needlePath = Path()
      ..moveTo(center.dx, center.dy - tickOuterRadius + 3.0)
      ..lineTo(center.dx - 4.0, center.dy - outerRadius + 1.0)
      ..lineTo(center.dx + 4.0, center.dy - outerRadius + 1.0)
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
      Offset(center.dx, center.dy - tickOuterRadius),
      Offset(center.dx, center.dy - tickMajorInner + 2.0),
      indexLinePaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ZoomArcPainter oldDelegate) {
    if (oldDelegate.normalizedZoom != normalizedZoom ||
        oldDelegate.minZoom != minZoom ||
        oldDelegate.maxZoom != maxZoom ||
        oldDelegate.arcSpanRad != arcSpanRad ||
        oldDelegate.majorStops.length != majorStops.length) {
      return true;
    }
    for (var i = 0; i < majorStops.length; i++) {
      if (oldDelegate.majorStops[i] != majorStops[i]) return true;
    }
    return false;
  }
}
