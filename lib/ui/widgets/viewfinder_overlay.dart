import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../bloc/camera_state.dart';
import '../../models/filter_config.dart';

/// Recessed optical viewfinder window with real-time analog film grading
/// (ColorMatrix + lifted matte shadows + highlight split-tone + organic light leak
/// + vignette + grain), mechanical shutter curtain blackout, and retro tap-to-focus.
class ViewfinderOverlay extends StatefulWidget {
  const ViewfinderOverlay({
    super.key,
    required this.controller,
    required this.status,
    required this.filter,
    this.statusMessage,
    this.onFocusTap,
  });

  final CameraController? controller;
  final CameraStatus status;
  final FilterConfig filter;
  final String? statusMessage;
  final ValueChanged<Offset>? onFocusTap;

  @override
  State<ViewfinderOverlay> createState() => _ViewfinderOverlayState();
}

class _ViewfinderOverlayState extends State<ViewfinderOverlay> {
  bool _shutterCurtainClosed = false;
  Offset? _focusUiPoint;
  Timer? _curtainTimer;
  Timer? _focusTimer;

  @override
  void didUpdateWidget(covariant ViewfinderOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status != CameraStatus.capturing &&
        widget.status == CameraStatus.capturing) {
      _triggerShutterCurtain();
    }
  }

  @override
  void dispose() {
    _curtainTimer?.cancel();
    _focusTimer?.cancel();
    super.dispose();
  }

  void _triggerShutterCurtain() {
    _curtainTimer?.cancel();
    setState(() => _shutterCurtainClosed = true);
    _curtainTimer = Timer(const Duration(milliseconds: 145), () {
      if (mounted) {
        setState(() => _shutterCurtainClosed = false);
      }
    });
  }

  void _handleTapFocus(TapUpDetails details, BoxConstraints constraints) {
    final width = constraints.maxWidth;
    final height = constraints.maxHeight;
    if (width <= 0 || height <= 0) return;

    final local = details.localPosition;
    final normalized = Offset(
      (local.dx / width).clamp(0.0, 1.0),
      (local.dy / height).clamp(0.0, 1.0),
    );

    HapticFeedback.lightImpact();
    widget.onFocusTap?.call(normalized);

    _focusTimer?.cancel();
    setState(() => _focusUiPoint = local);
    _focusTimer = Timer(const Duration(milliseconds: 950), () {
      if (mounted) {
        setState(() => _focusUiPoint = null);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final filter = widget.filter;
    final shadowTint = Color(filter.shadowTintValue);
    final highlightTint = Color(filter.highlightTintValue);

    Widget viewport = AspectRatio(
      aspectRatio: filter.portraitAspectRatio,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) => _handleTapFocus(details, constraints),
            child: ClipRRect(
              borderRadius:
                  BorderRadius.circular(filter.hasPolaroidFrame ? 2 : 6),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // 1-3. GPU-accelerated 3-stage analog film stack:
                  // ColorMatrix -> Lifted Matte Shadow Floor (lighten) -> Highlight Warmth (softLight)
                  ColorFiltered(
                    colorFilter: ColorFilter.mode(
                      highlightTint.withValues(
                        alpha: (filter.highlightTintStrength * 0.65)
                            .clamp(0.0, 0.30),
                      ),
                      BlendMode.softLight,
                    ),
                    child: ColorFiltered(
                      colorFilter: ColorFilter.mode(
                        shadowTint.withValues(
                          alpha: (0.65 + filter.shadowLift).clamp(0.0, 1.0),
                        ),
                        BlendMode.lighten,
                      ),
                      child: ColorFiltered(
                        colorFilter: ColorFilter.matrix(filter.colorMatrix),
                        child: _buildCameraFeed(),
                      ),
                    ),
                  ),

                  // 4. Radial Optical Vignette
                  if (filter.vignetteIntensity > 0.01)
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            radius: 0.90,
                            colors: [
                              Colors.transparent,
                              Colors.black.withValues(
                                alpha: filter.vignetteIntensity * 0.85,
                              ),
                            ],
                            stops: const [0.48, 1.0],
                          ),
                        ),
                      ),
                    ),

                  // 5. Organic Multi-Band 35mm Light Leak preview
                  if (filter.lightLeakIntensity > 0.01)
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [
                              Colors.transparent,
                              const Color(0xFFFF5A1F).withValues(
                                alpha: filter.lightLeakIntensity * 0.36,
                              ),
                              const Color(0xFFFFA834).withValues(
                                alpha: filter.lightLeakIntensity * 0.48,
                              ),
                            ],
                            stops: const [0.64, 0.88, 1.0],
                          ),
                        ),
                      ),
                    ),

                  // 6. Subtle analog film grain overlay
                  if (filter.grainIntensity > 0.01)
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _GrainOverlayPainter(
                          intensity: filter.grainIntensity,
                        ),
                      ),
                    ),

                  // 7. Optical 35mm viewfinder corner brackets & split-prism reticle
                  const IgnorePointer(
                    child: CustomPaint(
                      painter: _OpticalReticlePainter(),
                    ),
                  ),

                  // 8. Retro Quartz Date Stamp preview
                  if (filter.showDateStamp) _buildDateStamp(),

                  // 9. Retro Tap-to-Focus AF Bracket
                  if (_focusUiPoint != null)
                    Positioned(
                      left: _focusUiPoint!.dx - 26,
                      top: _focusUiPoint!.dy - 26,
                      child: IgnorePointer(
                        child: TweenAnimationBuilder<double>(
                          key: ValueKey(_focusUiPoint),
                          tween: Tween(begin: 1.35, end: 1.0),
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          builder: (context, scale, child) {
                            return Transform.scale(scale: scale, child: child);
                          },
                          child: Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: const Color(0xFFB5E48C),
                                width: 1.4,
                              ),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            alignment: Alignment.center,
                            child: Container(
                              width: 4,
                              height: 4,
                              decoration: const BoxDecoration(
                                color: Color(0xFFB5E48C),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                  // 10. Mechanical SLR Shutter Curtain Blackout Blink
                  AnimatedOpacity(
                    opacity: _shutterCurtainClosed ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 55),
                    child: const IgnorePointer(
                      child: ColoredBox(color: Colors.black),
                    ),
                  ),

                  // 11. Subtle Film Developing Pill while background isolate renders HD
                  if (widget.status == CameraStatus.capturing &&
                      !_shutterCurtainClosed)
                    Positioned(
                      top: 12,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xDD141311),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: const Color(0xFFE09F3E),
                              width: 1,
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 10,
                                height: 10,
                                child: CircularProgressIndicator(
                                  color: Color(0xFFE09F3E),
                                  strokeWidth: 1.6,
                                ),
                              ),
                              SizedBox(width: 8),
                              Text(
                                'DEVELOPING FILM...',
                                style: TextStyle(
                                  fontFamily: 'Courier',
                                  color: Color(0xFFE09F3E),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.0,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (filter.hasPolaroidFrame) {
      viewport = Container(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 34),
        decoration: BoxDecoration(
          color: const Color(0xFFF5F2EA),
          borderRadius: BorderRadius.circular(4),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.55),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: viewport,
      );
    } else {
      viewport = Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: const Color(0xFF0A0A09),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: const Color(0xFF3A3732),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.65),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: viewport,
      );
    }

    return Center(
      child: AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        child: viewport,
      ),
    );
  }

  Widget _buildCameraFeed() {
    final activeController = widget.controller;
    if (activeController != null && activeController.value.isInitialized) {
      return FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: activeController.value.previewSize?.height ?? 1080,
          height: activeController.value.previewSize?.width ?? 1920,
          child: CameraPreview(activeController),
        ),
      );
    }

    if (widget.status == CameraStatus.loading ||
        widget.status == CameraStatus.initial) {
      return const ColoredBox(
        color: Color(0xFF121210),
        child: Center(
          child: CircularProgressIndicator(
            color: Color(0xFFE09F3E),
            strokeWidth: 2,
          ),
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF3E5C76),
            Color(0xFFB5835A),
            Color(0xFF2B2D42),
          ],
        ),
      ),
      padding: const EdgeInsets.all(20),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.camera_outlined,
            color: Colors.white70,
            size: 36,
          ),
          const SizedBox(height: 8),
          Text(
            widget.statusMessage ?? 'OPTICAL VIEWFINDER PREVIEW',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Courier',
              color: Colors.white70,
              fontSize: 11,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateStamp() {
    final now = DateTime.now();
    final yy = (now.year % 100).toString().padLeft(2, '0');
    final mm = now.month.toString().padLeft(2, '0');
    final dd = now.day.toString().padLeft(2, '0');

    return Positioned(
      right: 14,
      bottom: 12,
      child: IgnorePointer(
        child: Text(
          "'$yy $mm $dd",
          style: const TextStyle(
            fontFamily: 'Courier',
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.6,
            color: Color(0xFFFF822E),
            shadows: [
              Shadow(
                color: Color(0xEEFF3D00),
                blurRadius: 8,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OpticalReticlePainter extends CustomPainter {
  const _OpticalReticlePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final bracketPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.34)
      ..strokeWidth = 1.1
      ..style = PaintingStyle.stroke;

    const pad = 14.0;
    const len = 14.0;

    // Corner framelines
    canvas.drawLine(const Offset(pad, pad), const Offset(pad + len, pad), bracketPaint);
    canvas.drawLine(const Offset(pad, pad), const Offset(pad, pad + len), bracketPaint);
    canvas.drawLine(Offset(size.width - pad, pad), Offset(size.width - pad - len, pad), bracketPaint);
    canvas.drawLine(Offset(size.width - pad, pad), Offset(size.width - pad, pad + len), bracketPaint);
    canvas.drawLine(Offset(pad, size.height - pad), Offset(pad + len, size.height - pad), bracketPaint);
    canvas.drawLine(Offset(pad, size.height - pad), Offset(pad, size.height - pad - len), bracketPaint);
    canvas.drawLine(
      Offset(size.width - pad, size.height - pad),
      Offset(size.width - pad - len, size.height - pad),
      bracketPaint,
    );
    canvas.drawLine(
      Offset(size.width - pad, size.height - pad),
      Offset(size.width - pad, size.height - pad - len),
      bracketPaint,
    );

    // Classic split-prism center rangefinder circle
    final center = Offset(size.width / 2, size.height / 2);
    final reticlePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.24)
      ..strokeWidth = 0.9
      ..style = PaintingStyle.stroke;

    canvas.drawCircle(center, 15, reticlePaint);
    canvas.drawLine(
      Offset(center.dx - 5, center.dy),
      Offset(center.dx + 5, center.dy),
      reticlePaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - 5),
      Offset(center.dx, center.dy + 5),
      reticlePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GrainOverlayPainter extends CustomPainter {
  const _GrainOverlayPainter({required this.intensity});

  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    final dotCount = (intensity * 850).round().clamp(60, 460);
    final rng = math.Random(1998);
    final lightPaint = Paint()
      ..color = Colors.white.withValues(alpha: intensity * 0.13);
    final darkPaint = Paint()
      ..color = Colors.black.withValues(alpha: intensity * 0.13);

    for (var i = 0; i < dotCount; i++) {
      final dx = rng.nextDouble() * size.width;
      final dy = rng.nextDouble() * size.height;
      canvas.drawRect(
        Rect.fromLTWH(dx, dy, 1.2, 1.2),
        i.isEven ? lightPaint : darkPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_GrainOverlayPainter oldDelegate) =>
      oldDelegate.intensity != intensity;
}
