import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../bloc/camera_state.dart';
import '../../models/filter_config.dart';
import 'pro_control_bar.dart';

/// Recessed optical viewfinder window with real-time analog film/camcorder grading
/// (ColorMatrix + matte lifted shadows + highlight split-tone + light leak
/// + VHS/Hi8 scanlines + vignette + grain), mechanical shutter curtain,
/// live camcorder REC HUD, and retro tap-to-focus.
class ViewfinderOverlay extends StatefulWidget {
  const ViewfinderOverlay({
    super.key,
    required this.controller,
    required this.status,
    required this.filter,
    this.statusMessage,
    this.savedBannerText,
    this.onSavedBannerTap,
    this.exposureOffset = 0.0,
    this.minExposureOffset = -2.0,
    this.maxExposureOffset = 2.0,
    this.isAeLocked = false,
    this.isAfLocked = false,
    this.isManualExposure = false,
    this.manualIso = 200.0,
    this.manualShutterSec = 1.0 / 125.0,
    this.isManualFocus = false,
    this.manualFocusPosition = 0.5,
    this.onFocusTap,
    this.onFocusLockLongPress,
    this.onExposureChanged,
    this.onRetryInit,
    this.recordingStartedAt,
    this.videoFormatLabel,
  });

  final CameraController? controller;
  final CameraStatus status;
  final FilterConfig filter;
  final String? statusMessage;
  final String? savedBannerText;
  final VoidCallback? onSavedBannerTap;
  final double exposureOffset;
  final double minExposureOffset;
  final double maxExposureOffset;
  final bool isAeLocked;
  final bool isAfLocked;
  final bool isManualExposure;
  final double manualIso;
  final double manualShutterSec;
  final bool isManualFocus;
  final double manualFocusPosition;
  final ValueChanged<Offset>? onFocusTap;
  final ValueChanged<Offset>? onFocusLockLongPress;
  final ValueChanged<double>? onExposureChanged;
  final VoidCallback? onRetryInit;
  final DateTime? recordingStartedAt;
  final String? videoFormatLabel;

  @override
  State<ViewfinderOverlay> createState() => _ViewfinderOverlayState();
}

class _ViewfinderOverlayState extends State<ViewfinderOverlay> {
  bool _shutterCurtainClosed = false;
  bool _recDotVisible = true;
  int _grainFrame = 0;
  Offset? _focusNormalized;
  bool _isPointLocked = false;
  bool _isAdjustingEv = false;
  double _localExposureOffset = 0.0;
  double? _pendingEv;
  Timer? _curtainTimer;
  Timer? _focusTimer;
  Timer? _evThrottleTimer;
  Timer? _recTimer;
  Timer? _grainTimer;
  Timer? _osdClockTimer;

  @override
  void initState() {
    super.initState();
    _localExposureOffset = widget.exposureOffset;
    _isPointLocked = widget.isAeLocked && widget.isAfLocked;
    _syncRecTimer();
    _syncOsdClockTimer();
  }

  @override
  void didUpdateWidget(covariant ViewfinderOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status != CameraStatus.capturing &&
        widget.status == CameraStatus.capturing) {
      _triggerShutterCurtain();
    }
    if (oldWidget.status != widget.status) {
      _syncRecTimer();
    }
    if (oldWidget.controller != widget.controller ||
        oldWidget.status != widget.status ||
        oldWidget.filter.grainIntensity != widget.filter.grainIntensity) {
      _syncGrainTimer();
    }
    if (oldWidget.filter.useSonyOsd != widget.filter.useSonyOsd ||
        oldWidget.filter.usePanasonicOsd != widget.filter.usePanasonicOsd) {
      _syncOsdClockTimer();
    }
    if (!_isAdjustingEv &&
        (oldWidget.exposureOffset - widget.exposureOffset).abs() >= 0.01) {
      _localExposureOffset = widget.exposureOffset;
    }
    if ((oldWidget.isAeLocked || oldWidget.isAfLocked) &&
        !widget.isAeLocked &&
        !widget.isAfLocked &&
        _isPointLocked) {
      _isPointLocked = false;
      _scheduleFocusDismiss();
    }
    if (!oldWidget.isManualExposure && widget.isManualExposure) {
      _focusTimer?.cancel();
      _isAdjustingEv = false;
      _isPointLocked = false;
      _focusNormalized = null;
    }
  }

  @override
  void dispose() {
    _curtainTimer?.cancel();
    _focusTimer?.cancel();
    _evThrottleTimer?.cancel();
    _recTimer?.cancel();
    _grainTimer?.cancel();
    _osdClockTimer?.cancel();
    super.dispose();
  }

  void _syncOsdClockTimer() {
    final needsClock =
        widget.filter.useSonyOsd || widget.filter.usePanasonicOsd;
    if (needsClock) {
      _osdClockTimer ??= Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted) {
          setState(() {});
        }
      });
    } else {
      _osdClockTimer?.cancel();
      _osdClockTimer = null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncGrainTimer();
  }

  /// Animates procedural film grain dynamically unless reduced motion is enabled.
  void _syncGrainTimer() {
    final disableAnimations =
        mounted && MediaQuery.disableAnimationsOf(context);
    final isLiveStreaming = !disableAnimations &&
        widget.controller != null &&
        widget.controller!.value.isInitialized &&
        widget.status != CameraStatus.loading &&
        widget.filter.grainIntensity > 0.01;

    if (isLiveStreaming) {
      _grainTimer ??= Timer.periodic(const Duration(milliseconds: 70), (_) {
        if (mounted) {
          setState(() => _grainFrame = (_grainFrame + 1) & 0x7FFF);
        }
      });
    } else {
      _grainTimer?.cancel();
      _grainTimer = null;
    }
  }

  void _syncRecTimer() {
    if (widget.status == CameraStatus.recording) {
      _recTimer?.cancel();
      _recTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (mounted) {
          setState(() => _recDotVisible = !_recDotVisible);
        }
      });
    } else {
      _recTimer?.cancel();
      _recTimer = null;
      _recDotVisible = true;
    }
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

  void _scheduleFocusDismiss() {
    _focusTimer?.cancel();
    if (_isPointLocked || _isAdjustingEv) return;
    _focusTimer = Timer(const Duration(milliseconds: 3200), () {
      if (mounted && !_isPointLocked && !_isAdjustingEv) {
        setState(() => _focusNormalized = null);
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
    final wasLocked = _isPointLocked || widget.isAeLocked || widget.isAfLocked;

    HapticFeedback.lightImpact();
    widget.onFocusTap?.call(normalized);

    setState(() {
      _isPointLocked = false;
      _focusNormalized = normalized;
      if (wasLocked) {
        _localExposureOffset = 0.0;
      } else {
        _localExposureOffset = widget.exposureOffset;
      }
    });
    _scheduleFocusDismiss();
  }

  void _handleLongPressLock(
    LongPressStartDetails details,
    BoxConstraints constraints,
  ) {
    final width = constraints.maxWidth;
    final height = constraints.maxHeight;
    if (width <= 0 || height <= 0) return;

    final local = details.localPosition;
    final normalized = Offset(
      (local.dx / width).clamp(0.0, 1.0),
      (local.dy / height).clamp(0.0, 1.0),
    );

    HapticFeedback.mediumImpact();
    widget.onFocusLockLongPress?.call(normalized);

    _focusTimer?.cancel();
    setState(() {
      _isPointLocked = true;
      _focusNormalized = normalized;
      _localExposureOffset = widget.exposureOffset;
    });
  }

  void _queueExposureUpdate(double ev) {
    _pendingEv = ev;
    if (_evThrottleTimer?.isActive ?? false) return;
    widget.onExposureChanged?.call(ev);
    _pendingEv = null;
    _evThrottleTimer = Timer(const Duration(milliseconds: 30), () {
      final queued = _pendingEv;
      if (queued != null && mounted) {
        _pendingEv = null;
        widget.onExposureChanged?.call(queued);
      }
    });
  }

  void _handleVerticalEvStart(DragStartDetails details) {
    if (_focusNormalized == null || widget.isManualExposure) return;
    _focusTimer?.cancel();
    setState(() => _isAdjustingEv = true);
  }

  void _handleVerticalEvUpdate(DragUpdateDetails details) {
    if (_focusNormalized == null || widget.isManualExposure) return;
    final safeMin = widget.minExposureOffset < widget.maxExposureOffset
        ? widget.minExposureOffset
        : -2.0;
    final safeMax = widget.maxExposureOffset > safeMin
        ? widget.maxExposureOffset
        : 2.0;
    final span = safeMax - safeMin;
    // Dragging up (negative dy) increases brightness (+EV).
    final deltaEv = (-details.delta.dy / 140.0) * span;
    final nextEv = (_localExposureOffset + deltaEv).clamp(safeMin, safeMax);
    final snapped = (nextEv * 10).round() / 10.0;
    final crossedZero =
        (_localExposureOffset < 0 && snapped >= 0) ||
            (_localExposureOffset > 0 && snapped <= 0);
    if (crossedZero) {
      HapticFeedback.selectionClick();
    }
    setState(() => _localExposureOffset = nextEv);
    _queueExposureUpdate(snapped);
  }

  void _handleVerticalEvEnd() {
    if (!_isAdjustingEv) return;
    _evThrottleTimer?.cancel();
    _pendingEv = null;
    final finalEv = (_localExposureOffset * 10).round() / 10.0;
    widget.onExposureChanged?.call(finalEv);
    setState(() => _isAdjustingEv = false);
    _scheduleFocusDismiss();
  }

  @override
  Widget build(BuildContext context) {
    final filter = widget.filter;
    final shadowTint = Color(filter.shadowTintValue);
    final highlightTint = Color(filter.highlightTintValue);
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final activeAspectRatio = isLandscape
        ? (1.0 / filter.portraitAspectRatio)
        : filter.portraitAspectRatio;

    Widget viewport = AspectRatio(
      aspectRatio: activeAspectRatio,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final focusPx = _focusNormalized != null
              ? Offset(
                  _focusNormalized!.dx * constraints.maxWidth,
                  _focusNormalized!.dy * constraints.maxHeight,
                )
              : null;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) => _handleTapFocus(details, constraints),
            onLongPressStart: (details) =>
                _handleLongPressLock(details, constraints),
            onVerticalDragStart:
                focusPx != null && !widget.isManualExposure
                    ? _handleVerticalEvStart
                    : null,
            onVerticalDragUpdate:
                focusPx != null && !widget.isManualExposure
                    ? _handleVerticalEvUpdate
                    : null,
            onVerticalDragEnd:
                focusPx != null && !widget.isManualExposure
                    ? (_) => _handleVerticalEvEnd()
                    : null,
            onVerticalDragCancel:
                focusPx != null && !widget.isManualExposure
                    ? _handleVerticalEvEnd
                    : null,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                filter.hasPolaroidFrame
                    ? 2
                    : (filter.usePanasonicOsd ? 12 : 6),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // 1-3. GPU-accelerated 3-stage analog film stack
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

                  // 4. Radial Optical Vignette + Tunnel Vignette + MK1 Death Lens Fisheye Hood + Direct Flash
                  if (filter.barrelDistortion >= 0.25)
                    const IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            radius: 0.74,
                            colors: [
                              Colors.transparent,
                              Colors.transparent,
                              Color(0xD8000000),
                              Colors.black,
                            ],
                            stops: [0.0, 0.70, 0.88, 1.0],
                          ),
                        ),
                      ),
                    )
                  else if (filter.vignetteIntensity > 0.01 ||
                      filter.directFlashStrength > 0.01)
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            radius: filter.tunnelVignette
                                ? 0.78
                                : (filter.directFlashStrength > 0.01
                                    ? 0.82
                                    : 0.90),
                            colors: [
                              if (filter.directFlashStrength > 0.01)
                                Colors.white.withValues(
                                  alpha: filter.directFlashStrength * 0.12,
                                )
                              else
                                Colors.transparent,
                              Colors.transparent,
                              Colors.black.withValues(
                                alpha: ((filter.vignetteIntensity *
                                            (filter.tunnelVignette
                                                ? 1.35
                                                : 0.85)) +
                                        (filter.directFlashStrength * 0.35))
                                    .clamp(0.0, 0.94),
                              ),
                            ],
                            stops: filter.tunnelVignette
                                ? const [0.0, 0.34, 0.94]
                                : (filter.directFlashStrength > 0.01
                                    ? const [0.0, 0.36, 1.0]
                                    : const [0.0, 0.48, 1.0]),
                          ),
                        ),
                      ),
                    ),

                  // 5. Organic Multi-Band 35mm / Lomo Door / Mju-II Barrel-Seal Light Leak preview
                  if (filter.lightLeakIntensity > 0.01)
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: filter.verticalDoorLightLeak
                              ? LinearGradient(
                                  begin: Alignment.centerLeft,
                                  end: Alignment.centerRight,
                                  colors: [
                                    const Color(0xFFFF2A00).withValues(
                                      alpha: filter.lightLeakIntensity * 0.40,
                                    ),
                                    Colors.transparent,
                                    Colors.transparent,
                                    const Color(0xFFFF2A00).withValues(
                                      alpha: filter.lightLeakIntensity * 0.46,
                                    ),
                                    const Color(0xFFFF9900).withValues(
                                      alpha: filter.lightLeakIntensity * 0.56,
                                    ),
                                    const Color(0xFFFF2A00).withValues(
                                      alpha: filter.lightLeakIntensity * 0.32,
                                    ),
                                  ],
                                  stops: const [0.0, 0.14, 0.78, 0.88, 0.93, 1.0],
                                )
                              : (filter.curvedBarrelLightLeak
                              ? RadialGradient(
                                  center: const Alignment(1.32, 0.0),
                                  radius: 0.72,
                                  colors: [
                                    Colors.transparent,
                                    const Color(0xFFFF6224).withValues(
                                      alpha: filter.lightLeakIntensity * 0.30,
                                    ),
                                    const Color(0xFFFFE7B8).withValues(
                                      alpha: filter.lightLeakIntensity * 0.56,
                                    ),
                                    const Color(0xFFFF6224).withValues(
                                      alpha: filter.lightLeakIntensity * 0.28,
                                    ),
                                    Colors.transparent,
                                  ],
                                  stops: const [0.34, 0.50, 0.58, 0.68, 0.86],
                                )
                              : LinearGradient(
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
                                )),
                        ),
                      ),
                    ),

                  // 6. Polaroid 600 Opacification top-corner chemical haze preview
                  if (filter.polaroidChemistryArtifacts)
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              const Color(0xFFD8ECF6).withValues(alpha: 0.24),
                              Colors.transparent,
                            ],
                            stops: const [0.0, 0.24],
                          ),
                        ),
                      ),
                    ),

                  // 6. VHS / Hi8 Camcorder Scanlines
                  if (filter.scanlineIntensity > 0.01)
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _ScanlineOverlayPainter(
                          intensity: filter.scanlineIntensity,
                        ),
                      ),
                    ),

                  // 7. Dynamic animated analog film grain overlay
                  if (filter.grainIntensity > 0.01)
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _GrainOverlayPainter(
                          intensity: filter.grainIntensity,
                          frameSeed: _grainFrame,
                        ),
                      ),
                    ),

                  // 8. Optical viewfinder corner brackets & split-prism reticle
                  const IgnorePointer(
                    child: CustomPaint(
                      painter: _OpticalReticlePainter(),
                    ),
                  ),

                  // 8B. Rough 6x6 Holga plastic film-gate mask preview
                  if (filter.roughFilmMaskBorder)
                    IgnorePointer(
                      child: Container(
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: const Color(0xFF0A090B),
                            width: 9,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),

                  // 8C. Canon XL1 Indie Cinema 16:9 black letterbox matte bars inside 4:3 frame
                  if (filter.letterbox16x9Matte)
                    IgnorePointer(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            height: constraints.maxHeight * 0.125,
                            color: Colors.black,
                          ),
                          Container(
                            height: constraints.maxHeight * 0.125,
                            color: Colors.black,
                          ),
                        ],
                      ),
                    ),

                  // 8D. Kodak Super 8mm Overscan Film Gate Mask (rounded corners + left sprocket hole)
                  if (filter.super8FilmEffects)
                    const IgnorePointer(
                      child: CustomPaint(
                        painter: _Super8FilmGatePainter(),
                      ),
                    ),

                  // 9. Retro Quartz Date Stamp, Sony Handycam OSD, or Panasonic VHS-C Outlined OSD
                  if (filter.useSonyOsd)
                    _buildSonyOsdOverlay()
                  else if (filter.usePanasonicOsd)
                    _buildPanasonicOsdOverlay()
                  else if (filter.showDateStamp)
                    _buildDateStamp(),

                  // 10. Live 90s Camcorder Recording HUD (non-Sony / non-Panasonic camcorders)
                  if (widget.status == CameraStatus.recording &&
                      !filter.useSonyOsd &&
                      !filter.usePanasonicOsd)
                    _buildRecordingHud(),

                  // 11. Tap/Long-Press Focus Bracket + Vertical Exposure (EV) Bar
                  if (focusPx != null) ...[
                    _buildFocusReticle(focusPx, constraints),
                    if (!widget.isManualExposure)
                      _buildVerticalEvBar(focusPx, constraints),
                  ],

                  // 12. Mechanical SLR Shutter Curtain Blackout Blink
                  AnimatedOpacity(
                    opacity: _shutterCurtainClosed ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 55),
                    child: const IgnorePointer(
                      child: ColoredBox(color: Colors.black),
                    ),
                  ),

                  // 13. Developing / Rendering / Saved status pill at top of viewfinder
                  Positioned(
                    top: 12,
                    left: 10,
                    right: 10,
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: ((widget.status == CameraStatus.capturing &&
                                    !_shutterCurtainClosed) ||
                                widget.status == CameraStatus.processingVideo)
                            ? Container(
                                key: const ValueKey('status_pill_developing'),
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
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const SizedBox(
                                      width: 10,
                                      height: 10,
                                      child: CircularProgressIndicator(
                                        color: Color(0xFFE09F3E),
                                        strokeWidth: 1.6,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      widget.status ==
                                              CameraStatus.processingVideo
                                          ? 'RENDERING VIDEO...'
                                          : 'DEVELOPING FILM...',
                                      style: const TextStyle(
                                        fontFamily: 'Courier',
                                        color: Color(0xFFE09F3E),
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.0,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : (widget.savedBannerText != null &&
                                    widget.status != CameraStatus.recording)
                                ? GestureDetector(
                                    key: ValueKey(
                                      'status_pill_saved_${widget.savedBannerText}',
                                    ),
                                    onTap: widget.onSavedBannerTap,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xE6141311),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: const Color(0xFFE09F3E),
                                          width: 1,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.check_circle,
                                            size: 13,
                                            color: Color(0xFF56D48D),
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              widget.savedBannerText!,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontFamily: 'Courier',
                                                color: Color(0xFFF3EFE6),
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 0.4,
                                              ),
                                            ),
                                          ),
                                          if (widget.onSavedBannerTap !=
                                              null) ...[
                                            const SizedBox(width: 8),
                                            const Text(
                                              'PREVIEW',
                                              style: TextStyle(
                                                fontFamily: 'Courier',
                                                color: Color(0xFFE09F3E),
                                                fontSize: 10,
                                                fontWeight: FontWeight.w900,
                                                letterSpacing: 0.6,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  )
                                : (_isPointLocked &&
                                        widget.status != CameraStatus.recording)
                                    ? Container(
                                        key: const ValueKey(
                                          'status_pill_ae_af_lock',
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xE6E09F3E),
                                          borderRadius:
                                              BorderRadius.circular(5),
                                        ),
                                        child: const Text(
                                          'AE/AF LOCK',
                                          style: TextStyle(
                                            fontFamily: 'Courier',
                                            color: Color(0xFF141311),
                                            fontSize: 10,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 0.8,
                                          ),
                                        ),
                                      )
                                    : const SizedBox.shrink(
                                        key: ValueKey('status_pill_empty'),
                                      ),
                      ),
                    ),
                  ),
                  // 14. Subtle Pro Mode manual readout & AE/AF Lock badge (bottom-left of viewfinder)
                  if (widget.isAeLocked ||
                      widget.isAfLocked ||
                      widget.isManualExposure ||
                      widget.isManualFocus ||
                      widget.exposureOffset.abs() >= 0.05)
                    Positioned(
                      left: filter.super8FilmEffects ? 34 : 10,
                      bottom: ((filter.useSonyOsd || filter.usePanasonicOsd) &&
                              filter.showDateStamp)
                          ? 50
                          : 10,
                      child: IgnorePointer(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xCC141311),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: const Color(0xFFE09F3E),
                              width: 0.9,
                            ),
                          ),
                          child: Text(
                            _buildProHudLabel(),
                            style: const TextStyle(
                              fontFamily: 'Courier',
                              color: Color(0xFFE09F3E),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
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
        padding: const EdgeInsets.fromLTRB(9, 9, 9, 38),
        decoration: BoxDecoration(
          color: const Color(0xFFF6F5F0),
          borderRadius: BorderRadius.circular(3),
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
            color: widget.status == CameraStatus.recording
                ? const Color(0xFFD93829)
                : const Color(0xFF3A3732),
            width: 1.2,
          ),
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

  Widget _buildFocusReticle(Offset focusPx, BoxConstraints constraints) {
    final accent = _isPointLocked
        ? const Color(0xFFE09F3E)
        : const Color(0xFFB5E48C);
    const size = 56.0;
    final left = (focusPx.dx - size / 2)
        .clamp(4.0, math.max(4.0, constraints.maxWidth - size - 4.0))
        .toDouble();
    final top = (focusPx.dy - size / 2)
        .clamp(4.0, math.max(4.0, constraints.maxHeight - size - 4.0))
        .toDouble();

    return Positioned(
      left: left,
      top: top,
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          key: ValueKey<String>(
            '${_focusNormalized!.dx.toStringAsFixed(3)}_${_focusNormalized!.dy.toStringAsFixed(3)}_$_isPointLocked',
          ),
          tween: Tween(begin: 1.28, end: 1.0),
          duration: const Duration(milliseconds: 170),
          curve: Curves.easeOutCubic,
          builder: (context, scale, child) {
            return Transform.scale(scale: scale, child: child);
          },
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              border: Border.all(
                color: accent,
                width: _isPointLocked ? 1.8 : 1.4,
              ),
              borderRadius: BorderRadius.circular(3),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x55000000),
                  blurRadius: 3,
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Container(
              width: _isPointLocked ? 5 : 4,
              height: _isPointLocked ? 5 : 4,
              decoration: BoxDecoration(
                color: accent,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVerticalEvBar(Offset focusPx, BoxConstraints constraints) {
    final safeMin = widget.minExposureOffset < widget.maxExposureOffset
        ? widget.minExposureOffset
        : -2.0;
    final safeMax = widget.maxExposureOffset > safeMin
        ? widget.maxExposureOffset
        : 2.0;
    final clampedEv = _localExposureOffset.clamp(safeMin, safeMax);
    final norm = ((clampedEv - safeMin) / (safeMax - safeMin)).clamp(0.0, 1.0);
    const barHeight = 96.0;
    const barWidth = 26.0;
    final showOnLeft = focusPx.dx > constraints.maxWidth - 78.0;
    final left = (showOnLeft ? focusPx.dx - 62.0 : focusPx.dx + 36.0)
        .clamp(6.0, math.max(6.0, constraints.maxWidth - barWidth - 6.0))
        .toDouble();
    final top = (focusPx.dy - barHeight / 2)
        .clamp(12.0, math.max(12.0, constraints.maxHeight - barHeight - 12.0))
        .toDouble();
    final sunTop = (1.0 - norm) * (barHeight - 20.0);
    final accent = _isPointLocked || _isAdjustingEv
        ? const Color(0xFFE09F3E)
        : const Color(0xFFB5E48C);
    final evSign = clampedEv >= 0.05 ? '+' : '';
    final evDisplay =
        clampedEv.abs() < 0.05 ? '0.0' : clampedEv.toStringAsFixed(1);

    return Positioned(
      left: left,
      top: top,
      child: IgnorePointer(
        child: SizedBox(
          width: barWidth,
          height: barHeight,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              // Subtle vertical exposure track line with dark shadow backing
              Container(
                width: 2.4,
                height: barHeight - 12,
                decoration: BoxDecoration(
                  color: const Color(0x66000000),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Container(
                width: 1.4,
                height: barHeight - 14,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: _isAdjustingEv ? 0.95 : 0.7),
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
              Positioned(
                top: sunTop,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: Color(0x99141311),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.wb_sunny_rounded,
                    size: 16,
                    color: accent,
                  ),
                ),
              ),
              if (_isAdjustingEv)
                Positioned(
                  bottom: -16,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xCC141311),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text(
                      '$evSign$evDisplay',
                      style: const TextStyle(
                        fontFamily: 'Courier',
                        color: Color(0xFFE09F3E),
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _buildProHudLabel() {
    final parts = <String>[];
    if (widget.isManualExposure) {
      parts.add('ISO ${widget.manualIso.round()}');
      parts.add(ProControlBar.formatShutter(widget.manualShutterSec));
    } else if (widget.exposureOffset.abs() >= 0.05) {
      final sign = widget.exposureOffset > 0 ? '+' : '';
      parts.add('EV $sign${widget.exposureOffset.toStringAsFixed(1)}');
    }
    if (widget.isManualFocus) {
      parts.add('MF ${ProControlBar.formatFocus(widget.manualFocusPosition)}');
    }
    if (!widget.isManualExposure && !widget.isManualFocus) {
      if (widget.isAeLocked && widget.isAfLocked) {
        parts.add('AE/AF LOCK');
      } else if (widget.isAeLocked) {
        parts.add('AE LOCK');
      } else if (widget.isAfLocked) {
        parts.add('AF LOCK');
      }
    } else if (widget.isAeLocked && !widget.isManualExposure) {
      parts.add('AE LOCK');
    } else if (widget.isAfLocked && !widget.isManualFocus) {
      parts.add('AF LOCK');
    }
    return parts.join(' • ');
  }

  Widget _buildRecordingHud() {
    final elapsed = widget.recordingStartedAt != null
        ? DateTime.now().difference(widget.recordingStartedAt!)
        : Duration.zero;
    final hours = elapsed.inHours;
    final mins = (elapsed.inMinutes % 60).toString().padLeft(2, '0');
    final secs = (elapsed.inSeconds % 60).toString().padLeft(2, '0');

    return Positioned(
      top: widget.filter.super8FilmEffects ? 18 : 12,
      left: widget.filter.super8FilmEffects ? 34 : 14,
      right: widget.filter.super8FilmEffects ? 18 : 14,
      child: IgnorePointer(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedOpacity(
                    opacity: _recDotVisible ? 1.0 : 0.15,
                    duration: const Duration(milliseconds: 120),
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFF3B30),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    hours > 0 ? 'REC $hours:$mins:$secs' : 'REC $mins:$secs',
                    style: const TextStyle(
                      fontFamily: 'Courier',
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                    ),
                  ),
                ],
              ),
            ),
            if (widget.videoFormatLabel != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  widget.videoFormatLabel!,
                  style: const TextStyle(
                    fontFamily: 'Courier',
                    color: Color(0xFFB5E48C),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCameraFeed() {
    // Check loading/initial FIRST so any previous CameraPreview is unmounted
    // cleanly before CameraService disposes the old CameraController.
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

    final activeController = widget.controller;
    if (activeController != null && activeController.value.isInitialized) {
      final previewSize = activeController.value.previewSize;
      final isLandscape =
          MediaQuery.orientationOf(context) == Orientation.landscape;
      final rawW = (previewSize != null && previewSize.width > 0)
          ? previewSize.width
          : 1920.0;
      final rawH = (previewSize != null && previewSize.height > 0)
          ? previewSize.height
          : 1080.0;
      final previewW = isLandscape ? rawW : rawH;
      final previewH = isLandscape ? rawH : rawW;

      return FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: previewW,
          height: previewH,
          child: CameraPreview(
            activeController,
            key: ValueKey<int>(activeController.cameraId),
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
      padding: const EdgeInsets.all(14),
      alignment: Alignment.center,
      child: FittedBox(
        fit: BoxFit.scaleDown,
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
            if (widget.status == CameraStatus.error &&
                widget.onRetryInit != null) ...[
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: widget.onRetryInit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFE09F3E),
                  foregroundColor: const Color(0xFF141311),
                ),
                child: const Text('Buka Ulang Kamera'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Classic 1990s Sony Handycam Hi8 pixel OSD (white/green SP, STBY/REC, battery bar, date/time).
  Widget _buildSonyOsdOverlay() {
    final now = DateTime.now();
    const months = <String>[
      'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN',
      'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC',
    ];
    final monthStr = months[(now.month - 1).clamp(0, 11)];
    final dayStr = now.day.toString().padLeft(2, '0');
    final hour12 = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final amPm = now.hour >= 12 ? 'PM' : 'AM';
    final minStr = now.minute.toString().padLeft(2, '0');

    final isRec = widget.status == CameraStatus.recording;
    final elapsed = (isRec && widget.recordingStartedAt != null)
        ? DateTime.now().difference(widget.recordingStartedAt!)
        : Duration.zero;
    final hours = elapsed.inHours;
    final mins = (elapsed.inMinutes % 60).toString().padLeft(2, '0');
    final secs = (elapsed.inSeconds % 60).toString().padLeft(2, '0');

    const pixelShadow = <Shadow>[
      Shadow(color: Colors.black, offset: Offset(1.2, 1.2), blurRadius: 1.5),
    ];

    return IgnorePointer(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Align(
                alignment: Alignment.topCenter,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.topLeft,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  isRec ? '● REC' : 'STBY',
                                  style: TextStyle(
                                    fontFamily: 'Courier',
                                    color: isRec
                                        ? (_recDotVisible
                                            ? const Color(0xFFFF453A)
                                            : const Color(0x66FF453A))
                                        : const Color(0xFF6EE7B7),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.0,
                                    shadows: pixelShadow,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Text(
                                  'SP  Hi8',
                                  style: TextStyle(
                                    fontFamily: 'Courier',
                                    color: Color(0xFFF3F6EF),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.8,
                                    shadows: pixelShadow,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$hours:$mins:$secs',
                              style: const TextStyle(
                                fontFamily: 'Courier',
                                color: Color(0xFFF3F6EF),
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.0,
                                shadows: pixelShadow,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.topRight,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(1.5),
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: const Color(0xFFF3F6EF),
                                      width: 1.2,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      for (var i = 0; i < 4; i++)
                                        Container(
                                          width: 4,
                                          height: 7,
                                          margin: EdgeInsets.only(
                                            right: i < 3 ? 1.5 : 0,
                                          ),
                                          color: const Color(0xFF6EE7B7),
                                        ),
                                    ],
                                  ),
                                ),
                                Container(
                                  width: 2,
                                  height: 4,
                                  color: const Color(0xFFF3F6EF),
                                ),
                                const SizedBox(width: 5),
                                const Text(
                                  '90MIN',
                                  style: TextStyle(
                                    fontFamily: 'Courier',
                                    color: Color(0xFFF3F6EF),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    shadows: pixelShadow,
                                  ),
                                ),
                              ],
                            ),
                            if (widget.videoFormatLabel != null) ...[
                              const SizedBox(height: 3),
                              Text(
                                widget.videoFormatLabel!,
                                style: const TextStyle(
                                  fontFamily: 'Courier',
                                  color: Color(0xFF6EE7B7),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  shadows: pixelShadow,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (widget.filter.showDateStamp)
              Flexible(
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.bottomLeft,
                    child: Text(
                      '$monthStr $dayStr ${now.year}\n${hour12.toString().padLeft(2, '0')}:$minStr $amPm',
                      style: const TextStyle(
                        fontFamily: 'Courier',
                        color: Color(0xFFF3F6EF),
                        fontSize: 12.5,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                        shadows: pixelShadow,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Classic 1990s Panasonic Palmcorder VHS-C pixelated OSD:
  /// yellow-white text with thick black pixel outline (e.g., "DEC. 21 2026" & SP/SLP).
  Widget _buildPanasonicOsdOverlay() {
    final now = DateTime.now();
    const months = <String>[
      'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN',
      'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC',
    ];
    final monthStr = months[(now.month - 1).clamp(0, 11)];
    final dayStr = now.day.toString().padLeft(2, '0');
    final hour12 = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final amPm = now.hour >= 12 ? 'PM' : 'AM';
    final minStr = now.minute.toString().padLeft(2, '0');
    final tapeSpeed = widget.filter.tapeGlitchIntensity >= 0.50 ? 'SLP' : 'SP';
    final isRec = widget.status == CameraStatus.recording;

    const outlineShadows = <Shadow>[
      Shadow(color: Colors.black, offset: Offset(-1.2, -1.2), blurRadius: 0.5),
      Shadow(color: Colors.black, offset: Offset(1.2, -1.2), blurRadius: 0.5),
      Shadow(color: Colors.black, offset: Offset(-1.2, 1.2), blurRadius: 0.5),
      Shadow(color: Colors.black, offset: Offset(1.2, 1.2), blurRadius: 0.5),
    ];

    return IgnorePointer(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Align(
                alignment: Alignment.topCenter,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.topLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              isRec ? '● REC' : 'PAUSE',
                              style: TextStyle(
                                fontFamily: 'Courier',
                                color: isRec
                                    ? (_recDotVisible
                                        ? const Color(0xFFFF3B30)
                                        : const Color(0x66FF3B30))
                                    : const Color(0xFFFFF3B0),
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.0,
                                shadows: outlineShadows,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '$tapeSpeed  VHS-C',
                              style: const TextStyle(
                                fontFamily: 'Courier',
                                color: Color(0xFFFFF3B0),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.8,
                                shadows: outlineShadows,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (widget.videoFormatLabel != null) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.topRight,
                          child: Text(
                            widget.videoFormatLabel!,
                            style: const TextStyle(
                              fontFamily: 'Courier',
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              shadows: outlineShadows,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (widget.filter.showDateStamp)
              Flexible(
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.bottomLeft,
                    child: Text(
                      '$monthStr. $dayStr ${now.year}\n${hour12.toString().padLeft(2, '0')}:$minStr $amPm',
                      style: const TextStyle(
                        fontFamily: 'Courier',
                        color: Color(0xFFFFF3B0),
                        fontSize: 13,
                        height: 1.2,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.1,
                        shadows: outlineShadows,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateStamp() {
    final now = DateTime.now();
    final yy = (now.year % 100).toString().padLeft(2, '0');
    final mm = now.month.toString().padLeft(2, '0');
    final dd = now.day.toString().padLeft(2, '0');
    final stampColor = Color(widget.filter.dateStampColorValue);

    return Positioned(
      right: 14,
      bottom: 12,
      child: IgnorePointer(
        child: Text(
          "'$yy $mm $dd",
          style: TextStyle(
            fontFamily: 'Courier',
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
            color: stampColor,
            shadows: [
              Shadow(
                color: stampColor.withValues(alpha: 0.85),
                blurRadius: 8,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScanlineOverlayPainter extends CustomPainter {
  const _ScanlineOverlayPainter({required this.intensity});

  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black.withValues(alpha: (intensity * 0.34).clamp(0.0, 0.24))
      ..strokeWidth = 1.0;

    for (var y = 0.0; y < size.height; y += 3.5) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_ScanlineOverlayPainter oldDelegate) =>
      oldDelegate.intensity != intensity;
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
  const _GrainOverlayPainter({
    required this.intensity,
    required this.frameSeed,
  });

  final double intensity;
  final int frameSeed;

  @override
  void paint(Canvas canvas, Size size) {
    final dotCount = (intensity * 900).round().clamp(70, 500);
    final rng = math.Random(1998 + frameSeed * 7919);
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
      oldDelegate.intensity != intensity || oldDelegate.frameSeed != frameSeed;
}

/// Iconic Kodak Super 8mm overscan film-gate border with rounded corners
/// and the classic rectangular sprocket hole on the left margin.
class _Super8FilmGatePainter extends CustomPainter {
  const _Super8FilmGatePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final leftMargin = size.width * 0.085;
    final rightMargin = size.width * 0.032;
    final topBottomMargin = size.height * 0.036;
    final cornerRadius = size.width * 0.048;

    final gateRect = Rect.fromLTRB(
      leftMargin,
      topBottomMargin,
      size.width - rightMargin,
      size.height - topBottomMargin,
    );

    final maskPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(
        RRect.fromRectAndRadius(gateRect, Radius.circular(cornerRadius)),
      );

    canvas.drawPath(maskPath, Paint()..color = const Color(0xFF070606));

    // Left margin Super 8 rectangular sprocket perforation cutout
    final sprocketW = leftMargin * 0.62;
    final sprocketH = size.height * 0.145;
    final sprocketRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(leftMargin * 0.44, size.height * 0.5),
        width: sprocketW,
        height: sprocketH,
      ),
      Radius.circular(sprocketW * 0.24),
    );

    canvas.drawRRect(
      sprocketRect,
      Paint()..color = const Color(0xCCFFE9C6),
    );
    canvas.drawRRect(
      sprocketRect,
      Paint()
        ..color = const Color(0xFF1A1614)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
