import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photo_manager/photo_manager.dart';

import '../../bloc/camera_bloc.dart';
import '../../bloc/camera_event.dart';
import '../../bloc/camera_state.dart';
import '../../data/camera_guide_data.dart';
import '../../models/video_settings.dart';
import '../theme/camera_theme.dart';
import '../widgets/camera_guide_sheet.dart';
import '../widgets/device_orientation_scope.dart';
import '../widgets/gear_selector_bar.dart';
import '../widgets/pro_control_bar.dart';
import '../widgets/viewfinder_overlay.dart';
import 'preview_screen.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  String? _developingPolaroidPath;
  Timer? _polaroidDismissTimer;
  String? _savedBannerText;
  Timer? _savedBannerTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _polaroidDismissTimer?.cancel();
    _savedBannerTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _showSavedBanner(String message) {
    _savedBannerTimer?.cancel();
    setState(() => _savedBannerText = message);
    _savedBannerTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() => _savedBannerText = null);
      }
    });
  }

  void _dismissSavedBanner() {
    _savedBannerTimer?.cancel();
    if (_savedBannerText != null && mounted) {
      setState(() => _savedBannerText = null);
    }
  }

  void _triggerPolaroidDevelop(String filePath) {
    _polaroidDismissTimer?.cancel();
    setState(() => _developingPolaroidPath = filePath);
    _polaroidDismissTimer = Timer(const Duration(milliseconds: 5200), () {
      if (mounted) {
        setState(() => _developingPolaroidPath = null);
      }
    });
  }

  void _dismissPolaroidDevelop() {
    _polaroidDismissTimer?.cancel();
    if (_developingPolaroidPath != null && mounted) {
      setState(() => _developingPolaroidPath = null);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<CameraBloc>().add(const CameraResumed());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CameraThemeTokens.bgDeep,
      body: SafeArea(
        child: BlocConsumer<CameraBloc, CameraState>(
          listenWhen: (previous, current) =>
              (current.status == CameraStatus.capturing &&
                  previous.status != CameraStatus.capturing) ||
              (current.status == CameraStatus.processingVideo &&
                  previous.status != CameraStatus.processingVideo) ||
              (current.status == CameraStatus.saved &&
                  previous.lastCapturedPhoto != current.lastCapturedPhoto) ||
              (current.errorMessage != null &&
                  current.errorMessage != previous.errorMessage),
          listener: (context, state) {
            if (state.status == CameraStatus.capturing ||
                state.status == CameraStatus.processingVideo) {
              _dismissSavedBanner();
              return;
            }

            if (state.status == CameraStatus.saved &&
                state.lastCapturedPhoto != null &&
                state.errorMessage == null) {
              HapticFeedback.mediumImpact();
              final isVideo = state.lastCapturedPhoto!.isVideo;
              if (!isVideo && state.selectedCamera.hasPolaroidFrame) {
                _triggerPolaroidDevelop(state.lastCapturedPhoto!.filePath);
              }
              _showSavedBanner(
                isVideo
                    ? 'VIDEO ${state.videoResolution.label} ${state.videoFps.label}FPS TERSIMPAN'
                    : 'EXP ${state.shotCount.toString().padLeft(2, '0')} • ${state.selectedFilm.name} TERSIMPAN',
              );
            } else if (state.errorMessage != null) {
              final messenger = ScaffoldMessenger.of(context);
              messenger.hideCurrentSnackBar();
              messenger.showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: const Color(0xFF3A1D1D),
                  content: Text(
                    state.errorMessage!,
                    style: const TextStyle(color: Colors.white, fontSize: 12.5),
                  ),
                ),
              );
            }
          },
          builder: (context, state) {
            final bloc = context.read<CameraBloc>();
            final media = MediaQuery.of(context);
            final isCompactLandscape =
                media.orientation == Orientation.landscape &&
                    media.size.height < 520;

            final viewfinderArea = Container(
              width: double.infinity,
              color: const Color(0xFF11100F),
              padding: EdgeInsets.symmetric(
                horizontal: isCompactLandscape ? 8 : 14,
                vertical: isCompactLandscape ? 4 : 6,
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  ViewfinderOverlay(
                    controller: bloc.cameraController,
                    status: state.status,
                    filter: state.activeFilter,
                    statusMessage: state.errorMessage,
                    savedBannerText: _savedBannerText,
                    onSavedBannerTap: () {
                      _dismissSavedBanner();
                      _openPreview(context, state);
                    },
                    exposureOffset: state.exposureOffset,
                    minExposureOffset: state.minExposureOffset,
                    maxExposureOffset: state.maxExposureOffset,
                    isAeLocked: state.isAeLocked,
                    isAfLocked: state.isAfLocked,
                    isManualExposure: state.isManualExposure,
                    manualIso: state.manualIso,
                    manualShutterSec: state.manualShutterSec,
                    isManualFocus: state.isManualFocus,
                    manualFocusPosition: state.manualFocusPosition,
                    onFocusTap: bloc.focusAt,
                    onFocusLockLongPress: (pt) =>
                        bloc.add(ViewfinderFocusLocked(pt)),
                    onExposureChanged: (ev) =>
                        bloc.add(ExposureOffsetChanged(ev)),
                    onRetryInit: () => bloc.add(const CameraInitialized()),
                    recordingStartedAt: state.recordingStartedAt,
                    videoFormatLabel: state.isVideoMode
                        ? '${state.videoResolution.label} ${state.videoFps.label}P'
                        : null,
                  ),
                  if (_developingPolaroidPath != null)
                    Positioned(
                      bottom: 8,
                      child: _PolaroidDevelopingCard(
                        key: ValueKey(_developingPolaroidPath),
                        filePath: _developingPolaroidPath!,
                        onTap: () {
                          _dismissPolaroidDevelop();
                          _openPreview(context, state);
                        },
                        onClose: _dismissPolaroidDevelop,
                      ),
                    ),
                ],
              ),
            );

            if (isCompactLandscape) {
              return Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        _buildRetroTopPlate(
                          context,
                          state,
                          onLcdTap: () => _showGearSheet(context, bloc),
                        ),
                        Expanded(child: viewfinderArea),
                        if (state.isProMode)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: ProControlBar(
                              exposureOffset: state.exposureOffset,
                              minExposureOffset: state.minExposureOffset,
                              maxExposureOffset: state.maxExposureOffset,
                              isAeLocked: state.isAeLocked,
                              isAfLocked: state.isAfLocked,
                              supportsManualFocus: state.supportsManualFocus,
                              supportsManualExposure:
                                  state.supportsManualExposure,
                              isManualFocus: state.isManualFocus,
                              manualFocusPosition: state.manualFocusPosition,
                              isManualExposure: state.isManualExposure,
                              manualIso: state.manualIso,
                              manualShutterSec: state.manualShutterSec,
                              minIso: state.minIso,
                              maxIso: state.maxIso,
                              minShutterSec: state.minShutterSec,
                              maxShutterSec: state.maxShutterSec,
                              onExposureChanged: (ev) =>
                                  bloc.add(ExposureOffsetChanged(ev)),
                              onExposureReset: () =>
                                  bloc.add(const ExposureOffsetChanged(0.0)),
                              onAeLockToggled: () =>
                                  bloc.add(const AeLockToggled()),
                              onAfLockToggled: () =>
                                  bloc.add(const AfLockToggled()),
                              onManualFocusChanged: (pos) =>
                                  bloc.add(ManualFocusChanged(pos)),
                              onManualFocusReset: () =>
                                  bloc.add(const ManualFocusReset()),
                              onManualIsoChanged: (iso) =>
                                  bloc.add(ManualIsoChanged(iso)),
                              onManualShutterChanged: (sec) =>
                                  bloc.add(ManualShutterChanged(sec)),
                              onManualExposureReset: () =>
                                  bloc.add(const ManualExposureReset()),
                            ),
                          ),
                      ],
                    ),
                  ),
                  _buildLandscapeGrip(context, state, bloc),
                ],
              );
            }

            final physicalOrientation =
                DeviceOrientationScope.orientationOf(context);
            final isPortraitDown = physicalOrientation == 'portraitDown';
            final isLandscapeLeft = physicalOrientation == 'landscapeLeft';
            final isLandscapeRight = physicalOrientation == 'landscapeRight';
            final isPhysicalLandscape = isLandscapeLeft || isLandscapeRight;

            // Compute exact safe margins so the permanently mounted viewfinder glides
            // smoothly via AnimatedPadding without ever unmounting CameraPreview.
            // In physical landscape, give the entire left side to the viewfinder
            // and consolidate all controls into a single right-hand grip panel.
            const portraitTopH = 64.0;
            final portraitBottomH = state.isProMode ? 392.0 : 284.0;
            final landToolsW = state.isProMode ? 270.0 : 254.0;

            final EdgeInsets viewfinderInsets;
            if (isLandscapeLeft) {
              viewfinderInsets = EdgeInsets.fromLTRB(0, 0, 0, landToolsW);
            } else if (isLandscapeRight) {
              viewfinderInsets = EdgeInsets.fromLTRB(0, landToolsW, 0, 0);
            } else if (isPortraitDown) {
              viewfinderInsets = EdgeInsets.fromLTRB(
                0,
                portraitBottomH,
                0,
                portraitTopH,
              );
            } else {
              viewfinderInsets = EdgeInsets.fromLTRB(
                0,
                portraitTopH,
                0,
                portraitBottomH,
              );
            }

            final Widget chromeOverlay;
            if (isPhysicalLandscape) {
              chromeOverlay = _buildPhysicalLandscapeChrome(
                context,
                state,
                bloc,
                isLandscapeLeft: isLandscapeLeft,
              );
            } else if (isPortraitDown) {
              chromeOverlay = Stack(
                key: const ValueKey<String>('chrome_portraitDown'),
                fit: StackFit.expand,
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: _buildRotatedChrome(
                      quarterTurns: 2,
                      child: _buildRetroBottomDeck(context, state),
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: _buildRotatedChrome(
                      quarterTurns: 2,
                      child: _buildRetroTopPlate(context, state),
                    ),
                  ),
                ],
              );
            } else {
              chromeOverlay = Stack(
                key: const ValueKey<String>('chrome_portraitUp'),
                fit: StackFit.expand,
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: _buildRetroTopPlate(context, state),
                  ),
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: _buildRetroBottomDeck(context, state),
                  ),
                ],
              );
            }

            return Stack(
              fit: StackFit.expand,
              children: [
                Container(color: const Color(0xFF11100F)),
                AnimatedPadding(
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  padding: viewfinderInsets,
                  child: viewfinderArea,
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  layoutBuilder: (currentChild, previousChildren) => Stack(
                    fit: StackFit.expand,
                    children: [
                      ...previousChildren,
                      ?currentChild,
                    ],
                  ),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.97, end: 1.0)
                          .animate(animation),
                      child: child,
                    ),
                  ),
                  child: chromeOverlay,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildRotatedChrome({
    required int quarterTurns,
    required Widget child,
  }) {
    if (quarterTurns == 0) return child;
    return RotatedBox(
      quarterTurns: quarterTurns,
      child: DeviceOrientationReset(child: child),
    );
  }

  Widget _buildPhysicalLandscapeChrome(
    BuildContext context,
    CameraState state,
    CameraBloc bloc, {
    required bool isLandscapeLeft,
  }) {
    final turns = isLandscapeLeft ? 1 : 3;
    final toolsW = state.isProMode ? 270.0 : 254.0;
    final expCount = (state.shotCount + 1).toString().padLeft(2, '0');

    final lcdCard = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: state.isRecording ? null : () => _showGearSheet(context, bloc),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: CameraThemeTokens.lcdBg,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: const Color(0xFF3B3933),
            width: 1.2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${state.selectedCamera.name} • ${state.selectedLens.focalLength}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: CameraThemeTokens.lcdPrimary,
                fontFamily: 'Courier',
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.2,
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  Text(
                    state.isVideoMode
                        ? '${state.videoResolution.label} ${state.videoFps.label}FPS'
                        : 'EXP $expCount',
                    style: TextStyle(
                      color: state.isVideoMode
                          ? CameraThemeTokens.accent
                          : const Color(0xFF84B86A),
                      fontFamily: 'Courier',
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'ISO ${state.selectedFilm.iso}',
                    style: const TextStyle(
                      color: Color(0xFF84B86A),
                      fontFamily: 'Courier',
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (state.isProMode) ...[
                    const SizedBox(width: 6),
                    Text(
                      'PRO ${state.exposureOffset > 0 ? '+' : ''}${state.exposureOffset.toStringAsFixed(1)}',
                      style: const TextStyle(
                        color: CameraThemeTokens.accent,
                        fontFamily: 'Courier',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ] else if (!state.isVideoMode) ...[
                    const SizedBox(width: 6),
                    const Text(
                      'HD',
                      style: TextStyle(
                        color: CameraThemeTokens.accent,
                        fontFamily: 'Courier',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                  if (state.isDateStampEnabled) ...[
                    const SizedBox(width: 6),
                    const Text(
                      'DATE',
                      style: TextStyle(
                        color: CameraThemeTokens.dateOrange,
                        fontFamily: 'Courier',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );

    final switchRow = Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _MetallicSwitchButton(
          key: const ValueKey('pro_mode_toggle_button'),
          tooltip: 'Pro Mode (EV, ISO, SS, MF)',
          isActive: state.isProMode,
          onPressed: () {
            HapticFeedback.selectionClick();
            bloc.add(const ProModeToggled());
          },
          child: Text(
            'PRO',
            style: TextStyle(
              fontFamily: 'Courier',
              fontSize: 10,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.2,
              color: state.isProMode
                  ? CameraThemeTokens.accent
                  : CameraThemeTokens.textSecondary,
            ),
          ),
        ),
        _MetallicSwitchButton(
          tooltip: 'Quartz Date Stamp',
          isActive: state.isDateStampEnabled,
          onPressed: state.isRecording
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  bloc.add(const DateStampToggled());
                },
          child: Text(
            "'99",
            style: TextStyle(
              fontFamily: 'Courier',
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: state.isDateStampEnabled
                  ? CameraThemeTokens.dateOrange
                  : CameraThemeTokens.textSecondary,
            ),
          ),
        ),
        _MetallicSwitchButton(
          tooltip: state.isVideoMode ? 'Video Torch' : 'Flash Mode',
          isActive: state.flashMode != FlashMode.off,
          onPressed: () {
            HapticFeedback.selectionClick();
            bloc.add(const FlashToggled());
          },
          child: Icon(
            state.isVideoMode
                ? (state.flashMode == FlashMode.torch
                    ? Icons.flashlight_on
                    : Icons.flashlight_off)
                : switch (state.flashMode) {
                    FlashMode.auto => Icons.flash_auto,
                    FlashMode.always => Icons.flash_on,
                    _ => Icons.flash_off,
                  },
            size: 16,
            color: state.flashMode != FlashMode.off
                ? CameraThemeTokens.accent
                : CameraThemeTokens.textSecondary,
          ),
        ),
        _MetallicSwitchButton(
          tooltip: 'Ganti Kamera',
          onPressed: state.canCapture && !state.isRecording
              ? () {
                  HapticFeedback.selectionClick();
                  bloc.add(const CameraSwitched());
                }
              : null,
          child: const Icon(
            Icons.cameraswitch_outlined,
            size: 16,
            color: CameraThemeTokens.textSecondary,
          ),
        ),
      ],
    );

    final modeAndInfoRow = Row(
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: Align(
                alignment: Alignment.center,
                child: Container(
                  width: double.infinity,
                  height: 30,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E0D0C),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF2F2C28)),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ModePill(
                    key: const ValueKey('mode_photo_button'),
                    label: 'PHOTO',
                    isSelected: !state.isVideoMode,
                    onTap: state.isRecording
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            bloc.add(
                              const CaptureModeChanged(CaptureMode.photo),
                            );
                          },
                  ),
                  _ModePill(
                    key: const ValueKey('mode_video_button'),
                    label: 'VIDEO',
                    isSelected: state.isVideoMode,
                    accentColor: const Color(0xFFD93829),
                    onTap: state.isRecording
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            bloc.add(
                              const CaptureModeChanged(CaptureMode.video),
                            );
                          },
                  ),
                ],
              ),
            ),
          ],
        ),
        const Spacer(),
        _buildGuideButton(context, bloc),
      ],
    );

    final videoFormatRow = state.isVideoMode
        ? Opacity(
            opacity: state.isRecording ? 0.45 : 1.0,
            child: Row(
              children: [
                GestureDetector(
                  key: const ValueKey('video_resolution_button'),
                  onTap: state.isRecording
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          final next =
                              state.videoResolution == VideoResolution.hd1080
                                  ? VideoResolution.uhd4k
                                  : VideoResolution.hd1080;
                          bloc.add(VideoResolutionSelected(next));
                        },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF23211D),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: state.videoResolution == VideoResolution.uhd4k
                            ? CameraThemeTokens.accent
                            : const Color(0xFF3E3A34),
                      ),
                    ),
                    child: Text(
                      state.videoResolution.label,
                      style: TextStyle(
                        fontFamily: 'Courier',
                        color: state.videoResolution == VideoResolution.uhd4k
                            ? CameraThemeTokens.accent
                            : CameraThemeTokens.textPrimary,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0E0D0C),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFF2F2C28)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        for (final fps in VideoFps.values)
                          GestureDetector(
                            key: ValueKey('video_fps_${fps.value}'),
                            onTap: state.isRecording
                                ? null
                                : () {
                                    HapticFeedback.selectionClick();
                                    bloc.add(VideoFpsSelected(fps));
                                  },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: state.videoFps == fps
                                    ? const Color(0xFF35312B)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                fps.label,
                                style: TextStyle(
                                  fontFamily: 'Courier',
                                  color: state.videoFps == fps
                                      ? CameraThemeTokens.accent
                                      : const Color(0xFF7D7870),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          )
        : null;

    final gearCard = Semantics(
      button: true,
      enabled: !state.isRecording,
      label: 'Pilih Body, Lens, dan Film',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: state.isRecording ? null : () => _showGearSheet(context, bloc),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFF10100E),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFF2D2B27)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${state.selectedCamera.name} • ${state.selectedLens.focalLength}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Courier',
                        color: CameraThemeTokens.textPrimary,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${state.isVideoMode ? "TAPE" : "FILM"}: ${state.selectedFilm.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Courier',
                        color: CameraThemeTokens.accent,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(
                Icons.tune,
                size: 16,
                color: CameraThemeTokens.accent,
              ),
            ],
          ),
        ),
      ),
    );

    final thumbButton = _GalleryThumbButton(
      key: const ValueKey('preview_thumbnail_button'),
      latestAsset:
          state.galleryAssets.isNotEmpty ? state.galleryAssets.first : null,
      fallbackFilePath: state.lastCapturedPhoto?.filePath,
      latestCapturedAt: state.lastCapturedPhoto?.capturedAt,
      photoCount: state.galleryAssets.length,
      onTap: state.isRecording
          ? () {}
          : () {
              if (state.hasPreviewablePhotos) {
                _openPreview(context, state);
              } else {
                bloc.add(const GalleryOpened());
              }
            },
    );

    final photosButton = Semantics(
      button: true,
      enabled: !state.isRecording,
      label: 'Buka Galeri Photos',
      child: GestureDetector(
        onTap:
            state.isRecording ? null : () => bloc.add(const GalleryOpened()),
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF2E2C28), Color(0xFF191815)],
            ),
            border: Border.all(
              color: const Color(0xFF47433D),
              width: 1.2,
            ),
          ),
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.photo_library_outlined,
                color: CameraThemeTokens.textPrimary,
                size: 18,
              ),
              SizedBox(height: 1),
              Text(
                'PHOTOS',
                style: TextStyle(
                  fontFamily: 'Courier',
                  color: CameraThemeTokens.textSecondary,
                  fontSize: 9.0,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final toolsPanel = _buildRotatedChrome(
      quarterTurns: turns,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1F1E1B), Color(0xFF141311)],
          ),
          border: Border(
            left: BorderSide(color: Color(0xFF34312C), width: 1),
          ),
        ),
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          lcdCard,
                          const SizedBox(height: 6),
                          switchRow,
                          const SizedBox(height: 2),
                          modeAndInfoRow,
                          if (videoFormatRow != null) ...[
                            const SizedBox(height: 2),
                            videoFormatRow,
                            const SizedBox(height: 4),
                          ],
                          if (state.isProMode) gearCard,
                        ],
                      ),
                    ),
                    if (state.isProMode) ...[
                      const SizedBox(height: 6),
                      ProControlBar(
                        compact: true,
                        exposureOffset: state.exposureOffset,
                        minExposureOffset: state.minExposureOffset,
                        maxExposureOffset: state.maxExposureOffset,
                        isAeLocked: state.isAeLocked,
                        isAfLocked: state.isAfLocked,
                        supportsManualFocus: state.supportsManualFocus,
                        supportsManualExposure: state.supportsManualExposure,
                        isManualFocus: state.isManualFocus,
                        manualFocusPosition: state.manualFocusPosition,
                        isManualExposure: state.isManualExposure,
                        manualIso: state.manualIso,
                        manualShutterSec: state.manualShutterSec,
                        minIso: state.minIso,
                        maxIso: state.maxIso,
                        minShutterSec: state.minShutterSec,
                        maxShutterSec: state.maxShutterSec,
                        onExposureChanged: (ev) =>
                            bloc.add(ExposureOffsetChanged(ev)),
                        onExposureReset: () =>
                            bloc.add(const ExposureOffsetChanged(0.0)),
                        onAeLockToggled: () => bloc.add(const AeLockToggled()),
                        onAfLockToggled: () => bloc.add(const AfLockToggled()),
                        onManualFocusChanged: (pos) =>
                            bloc.add(ManualFocusChanged(pos)),
                        onManualFocusReset: () =>
                            bloc.add(const ManualFocusReset()),
                        onManualIsoChanged: (iso) =>
                            bloc.add(ManualIsoChanged(iso)),
                        onManualShutterChanged: (sec) =>
                            bloc.add(ManualShutterChanged(sec)),
                        onManualExposureReset: () =>
                            bloc.add(const ManualExposureReset()),
                      ),
                    ] else ...[
                      const SizedBox(height: 8),
                      GearSelectorBar(
                        availableCameras: state.availableCameras,
                        availableFilms: state.availableFilms,
                        selectedCamera: state.selectedCamera,
                        selectedLens: state.selectedLens,
                        selectedFilm: state.selectedFilm,
                        isVideoMode: state.isVideoMode,
                        isRecording: state.isRecording,
                        onCameraSelected: (camera) {
                          HapticFeedback.selectionClick();
                          bloc.add(VintageCameraSelected(camera));
                        },
                        onLensSelected: (lens) {
                          HapticFeedback.selectionClick();
                          bloc.add(LensSelected(lens));
                        },
                        onFilmSelected: (film) {
                          HapticFeedback.selectionClick();
                          bloc.add(FilmSelected(film));
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  thumbButton,
                  _buildMainShutterOrRecButton(context, state),
                  photosButton,
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return Stack(
      key: ValueKey<String>(
        isLandscapeLeft ? 'chrome_landscapeLeft' : 'chrome_landscapeRight',
      ),
      fit: StackFit.expand,
      children: [
        // Single right-hand tools & shutter panel leaving the entire left side to the viewfinder.
        Positioned(
          left: 0,
          right: 0,
          top: isLandscapeLeft ? null : 0,
          bottom: isLandscapeLeft ? 0 : null,
          height: toolsW,
          child: toolsPanel,
        ),
      ],
    );
  }

  Widget _buildLandscapeGrip(
    BuildContext context,
    CameraState state,
    CameraBloc bloc,
  ) {
    return Container(
      width: 98,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1F1E1B), Color(0xFF141311)],
        ),
        border: Border(
          left: BorderSide(color: Color(0xFF34312C), width: 1),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Quick mode toggle & gear sheet trigger
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: state.isRecording
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        bloc.add(
                          CaptureModeChanged(
                            state.isVideoMode
                                ? CaptureMode.photo
                                : CaptureMode.video,
                          ),
                        );
                      },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E0D0C),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: state.isVideoMode
                          ? const Color(0xFFD93829)
                          : CameraThemeTokens.accent,
                    ),
                  ),
                  child: Text(
                    state.isVideoMode ? 'VIDEO' : 'PHOTO',
                    style: const TextStyle(
                      fontFamily: 'Courier',
                      color: CameraThemeTokens.textPrimary,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              GestureDetector(
                onTap: state.isRecording
                    ? null
                    : () => _showGearSheet(context, bloc),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF23211D),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFF3E3A34)),
                  ),
                  child: const Text(
                    'GEAR',
                    style: TextStyle(
                      fontFamily: 'Courier',
                      color: CameraThemeTokens.textSecondary,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              GestureDetector(
                onTap: () => _showGuideSheet(context, bloc),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF181F19),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFF3E3A34)),
                  ),
                  child: const Text(
                    'INFO',
                    style: TextStyle(
                      fontFamily: 'Courier',
                      color: CameraThemeTokens.lcdPrimary,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
          _buildMainShutterOrRecButton(context, state),
          _GalleryThumbButton(
            latestAsset:
                state.galleryAssets.isNotEmpty ? state.galleryAssets.first : null,
            fallbackFilePath: state.lastCapturedPhoto?.filePath,
            latestCapturedAt: state.lastCapturedPhoto?.capturedAt,
            photoCount: state.galleryAssets.length,
            onTap: state.isRecording
                ? () {}
                : () {
                    if (state.hasPreviewablePhotos) {
                      _openPreview(context, state);
                    } else {
                      bloc.add(const GalleryOpened());
                    }
                  },
          ),
        ],
      ),
    );
  }

  Future<void> _applyGuideRecommendation(
    CameraBloc bloc,
    SceneGuideRecommendation rec,
  ) async {
    if (bloc.state.isRecording || bloc.state.isBusy) return;
    HapticFeedback.selectionClick();
    if (bloc.state.selectedCamera.id != rec.camera.id) {
      bloc.add(VintageCameraSelected(rec.camera));
      try {
        await bloc.stream
            .firstWhere((s) => s.selectedCamera.id == rec.camera.id)
            .timeout(const Duration(milliseconds: 500));
      } on TimeoutException {
        return;
      }
    }
    if (bloc.isClosed) return;
    bloc.add(LensSelected(rec.lens));
    bloc.add(FilmSelected(rec.film));
  }

  void _showGuideSheet(BuildContext context, CameraBloc bloc) {
    final turns = DeviceOrientationScope.quarterTurnsFor(
      DeviceOrientationScope.orientationOf(context),
    );
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF191815),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: BlocBuilder<CameraBloc, CameraState>(
          builder: (_, sheetState) => _buildRotatedChrome(
            quarterTurns: turns,
            child: CameraGuideSheet(
              selectedCamera: sheetState.selectedCamera,
              selectedLens: sheetState.selectedLens,
              isVideoMode: sheetState.isVideoMode,
              isRecording: sheetState.isRecording,
              onApplyRecommendation: (rec) => _applyGuideRecommendation(bloc, rec),
              onSelectLens: (lens) {
                HapticFeedback.selectionClick();
                bloc.add(LensSelected(lens));
              },
            ),
          ),
        ),
      ),
    );
  }

  void _showGearSheet(BuildContext context, CameraBloc bloc) {
    final turns = DeviceOrientationScope.quarterTurnsFor(
      DeviceOrientationScope.orientationOf(context),
    );
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF191815),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: BlocBuilder<CameraBloc, CameraState>(
          builder: (ctx, sheetState) => SafeArea(
            child: _buildRotatedChrome(
              quarterTurns: turns,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: GearSelectorBar(
                  availableCameras: sheetState.availableCameras,
                  availableFilms: sheetState.availableFilms,
                  selectedCamera: sheetState.selectedCamera,
                  selectedLens: sheetState.selectedLens,
                  selectedFilm: sheetState.selectedFilm,
                  isVideoMode: sheetState.isVideoMode,
                  isRecording: sheetState.isRecording,
                  onCameraSelected: (camera) {
                    HapticFeedback.selectionClick();
                    bloc.add(VintageCameraSelected(camera));
                  },
                  onLensSelected: (lens) {
                    HapticFeedback.selectionClick();
                    bloc.add(LensSelected(lens));
                  },
                  onFilmSelected: (film) {
                    HapticFeedback.selectionClick();
                    bloc.add(FilmSelected(film));
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Classic 90s camera metal top-plate with monochrome backlit LCD + switches.
  Widget _buildRetroTopPlate(
    BuildContext context,
    CameraState state, {
    VoidCallback? onLcdTap,
  }) {
    final bloc = context.read<CameraBloc>();
    final expCount = (state.shotCount + 1).toString().padLeft(2, '0');

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF262420), Color(0xFF1A1916)],
        ),
        border: Border(
          bottom: BorderSide(color: Color(0xFF34312C), width: 1),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onLcdTap,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF181F19),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: const Color(0xFF3B3933),
                  width: 1.2,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${state.selectedCamera.name} • ${state.selectedLens.focalLength} • ${state.selectedFilm.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFB5E48C),
                      fontFamily: 'Courier',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      children: [
                        Text(
                          state.isVideoMode
                              ? '${state.videoResolution.label} ${state.videoFps.label}FPS'
                              : 'EXP $expCount',
                          style: TextStyle(
                            color: state.isVideoMode
                                ? const Color(0xFFE09F3E)
                                : const Color(0xFF84B86A),
                            fontFamily: 'Courier',
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          'ISO ${state.selectedFilm.iso}',
                          style: const TextStyle(
                            color: Color(0xFF84B86A),
                            fontFamily: 'Courier',
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (state.isProMode) ...[
                          const SizedBox(width: 7),
                          Text(
                            'PRO ${state.exposureOffset > 0 ? '+' : ''}${state.exposureOffset.toStringAsFixed(1)}',
                            style: const TextStyle(
                              color: Color(0xFFE09F3E),
                              fontFamily: 'Courier',
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ] else if (!state.isVideoMode) ...[
                          const SizedBox(width: 7),
                          const Text(
                            'HD',
                            style: TextStyle(
                              color: Color(0xFFE09F3E),
                              fontFamily: 'Courier',
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                        if (state.isDateStampEnabled) ...[
                          const SizedBox(width: 7),
                          const Text(
                            'DATE',
                            style: TextStyle(
                              color: Color(0xFFFF8833),
                              fontFamily: 'Courier',
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            ),
          ),
          const SizedBox(width: 2),
          _MetallicSwitchButton(
            key: const ValueKey('pro_mode_toggle_button'),
            tooltip: 'Pro Mode (EV, ISO, SS, MF)',
            isActive: state.isProMode,
            onPressed: () {
              HapticFeedback.selectionClick();
              bloc.add(const ProModeToggled());
            },
            child: Text(
              'PRO',
              style: TextStyle(
                fontFamily: 'Courier',
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.2,
                color: state.isProMode
                    ? CameraThemeTokens.accent
                    : CameraThemeTokens.textSecondary,
              ),
            ),
          ),
          _MetallicSwitchButton(
            tooltip: 'Quartz Date Stamp',
            isActive: state.isDateStampEnabled,
            onPressed: state.isRecording
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    bloc.add(const DateStampToggled());
                  },
            child: Text(
              "'99",
              style: TextStyle(
                fontFamily: 'Courier',
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: state.isDateStampEnabled
                    ? CameraThemeTokens.dateOrange
                    : CameraThemeTokens.textSecondary,
              ),
            ),
          ),
          _MetallicSwitchButton(
            tooltip: state.isVideoMode ? 'Video Torch' : 'Flash Mode',
            isActive: state.flashMode != FlashMode.off,
            onPressed: () {
              HapticFeedback.selectionClick();
              bloc.add(const FlashToggled());
            },
            child: Icon(
              state.isVideoMode
                  ? (state.flashMode == FlashMode.torch
                      ? Icons.flashlight_on
                      : Icons.flashlight_off)
                  : switch (state.flashMode) {
                      FlashMode.auto => Icons.flash_auto,
                      FlashMode.always => Icons.flash_on,
                      _ => Icons.flash_off,
                    },
              size: 16,
              color: state.flashMode != FlashMode.off
                  ? CameraThemeTokens.accent
                  : CameraThemeTokens.textSecondary,
            ),
          ),
          _MetallicSwitchButton(
            tooltip: 'Ganti Kamera',
            onPressed: state.canCapture && !state.isRecording
                ? () {
                    HapticFeedback.selectionClick();
                    bloc.add(const CameraSwitched());
                  }
                : null,
            child: const Icon(
              Icons.cameraswitch_outlined,
              size: 16,
              color: CameraThemeTokens.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  /// Bottom brushed-metal chassis holding Mode/Resolution/FPS bar,
  /// Body/Camcorder + Lens + Film/Tape selector deck, and shutter/REC release.
  Widget _buildRetroBottomDeck(BuildContext context, CameraState state) {
    final bloc = context.read<CameraBloc>();

    return Container(
      padding: const EdgeInsets.only(top: 3, bottom: 12),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1F1E1B), Color(0xFF141311)],
        ),
        border: Border(
          top: BorderSide(color: Color(0xFF34312C), width: 1),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildModeAndVideoFormatStrip(context, state),
          const SizedBox(height: 2),
          GearSelectorBar(
            availableCameras: state.availableCameras,
            availableFilms: state.availableFilms,
            selectedCamera: state.selectedCamera,
            selectedLens: state.selectedLens,
            selectedFilm: state.selectedFilm,
            isVideoMode: state.isVideoMode,
            isRecording: state.isRecording,
            onCameraSelected: (camera) {
              HapticFeedback.selectionClick();
              bloc.add(VintageCameraSelected(camera));
            },
            onLensSelected: (lens) {
              HapticFeedback.selectionClick();
              bloc.add(LensSelected(lens));
            },
            onFilmSelected: (film) {
              HapticFeedback.selectionClick();
              bloc.add(FilmSelected(film));
            },
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            child: state.isProMode
                ? Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: ProControlBar(
                      exposureOffset: state.exposureOffset,
                      minExposureOffset: state.minExposureOffset,
                      maxExposureOffset: state.maxExposureOffset,
                      isAeLocked: state.isAeLocked,
                      isAfLocked: state.isAfLocked,
                      supportsManualFocus: state.supportsManualFocus,
                      supportsManualExposure: state.supportsManualExposure,
                      isManualFocus: state.isManualFocus,
                      manualFocusPosition: state.manualFocusPosition,
                      isManualExposure: state.isManualExposure,
                      manualIso: state.manualIso,
                      manualShutterSec: state.manualShutterSec,
                      minIso: state.minIso,
                      maxIso: state.maxIso,
                      minShutterSec: state.minShutterSec,
                      maxShutterSec: state.maxShutterSec,
                      onExposureChanged: (ev) =>
                          bloc.add(ExposureOffsetChanged(ev)),
                      onExposureReset: () =>
                          bloc.add(const ExposureOffsetChanged(0.0)),
                      onAeLockToggled: () => bloc.add(const AeLockToggled()),
                      onAfLockToggled: () => bloc.add(const AfLockToggled()),
                      onManualFocusChanged: (pos) =>
                          bloc.add(ManualFocusChanged(pos)),
                      onManualFocusReset: () =>
                          bloc.add(const ManualFocusReset()),
                      onManualIsoChanged: (iso) =>
                          bloc.add(ManualIsoChanged(iso)),
                      onManualShutterChanged: (sec) =>
                          bloc.add(ManualShutterChanged(sec)),
                      onManualExposureReset: () =>
                          bloc.add(const ManualExposureReset()),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 26),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _GalleryThumbButton(
                  key: const ValueKey('preview_thumbnail_button'),
                  latestAsset: state.galleryAssets.isNotEmpty
                      ? state.galleryAssets.first
                      : null,
                  fallbackFilePath: state.lastCapturedPhoto?.filePath,
                  latestCapturedAt: state.lastCapturedPhoto?.capturedAt,
                  photoCount: state.galleryAssets.length,
                  onTap: state.isRecording
                      ? () {}
                      : () {
                          if (state.hasPreviewablePhotos) {
                            _openPreview(context, state);
                          } else {
                            bloc.add(const GalleryOpened());
                          }
                        },
                ),
                _buildMainShutterOrRecButton(context, state),
                Semantics(
                  button: true,
                  enabled: !state.isRecording,
                  label: 'Buka Galeri Photos',
                  child: GestureDetector(
                    key: const ValueKey('open_gallery_button'),
                    onTap: state.isRecording
                        ? null
                        : () => bloc.add(const GalleryOpened()),
                    child: Opacity(
                      opacity: state.isRecording ? 0.35 : 1.0,
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF2E2C28), Color(0xFF191815)],
                          ),
                          border: Border.all(
                            color: const Color(0xFF47433D),
                            width: 1.2,
                          ),
                        ),
                        child: const RotateWithDevice(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.photo_library_outlined,
                                color: CameraThemeTokens.textPrimary,
                                size: 19,
                              ),
                              SizedBox(height: 1),
                              Text(
                                'PHOTOS',
                                style: TextStyle(
                                  fontFamily: 'Courier',
                                  color: CameraThemeTokens.textSecondary,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModeAndVideoFormatStrip(BuildContext context, CameraState state) {
    final bloc = context.read<CameraBloc>();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          // Compact PHOTO | VIDEO visual track (~28px) with full 44px vertical hit targets.
          Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: Align(
                  alignment: Alignment.center,
                  child: Container(
                    width: double.infinity,
                    height: 30,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0E0D0C),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF2F2C28)),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ModePill(
                      key: const ValueKey('mode_photo_button'),
                      label: 'PHOTO',
                      isSelected: !state.isVideoMode,
                      onTap: state.isRecording
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              bloc.add(
                                const CaptureModeChanged(CaptureMode.photo),
                              );
                            },
                    ),
                    _ModePill(
                      key: const ValueKey('mode_video_button'),
                      label: 'VIDEO',
                      isSelected: state.isVideoMode,
                      accentColor: const Color(0xFFD93829),
                      onTap: state.isRecording
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              bloc.add(
                                const CaptureModeChanged(CaptureMode.video),
                              );
                            },
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
          // Resolution (1080p / 4K) & FPS (24 / 30 / 60) controls in Video mode
          if (state.isVideoMode)
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Opacity(
                    opacity: state.isRecording ? 0.45 : 1.0,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Resolution pill (tap to switch 1080p <-> 4K)
                        GestureDetector(
                          key: const ValueKey('video_resolution_button'),
                          onTap: state.isRecording
                              ? null
                              : () {
                                  HapticFeedback.selectionClick();
                                  final next =
                                      state.videoResolution == VideoResolution.hd1080
                                          ? VideoResolution.uhd4k
                                          : VideoResolution.hd1080;
                                  bloc.add(VideoResolutionSelected(next));
                                },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF23211D),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: state.videoResolution == VideoResolution.uhd4k
                                    ? const Color(0xFFE09F3E)
                                    : const Color(0xFF3E3A34),
                              ),
                            ),
                            child: Text(
                              state.videoResolution.label,
                              style: TextStyle(
                                fontFamily: 'Courier',
                                color: state.videoResolution == VideoResolution.uhd4k
                                    ? const Color(0xFFE09F3E)
                                    : const Color(0xFFEAE4D8),
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        // FPS segmented selector (24 | 30 | 60)
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0E0D0C),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFF2F2C28)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final fps in VideoFps.values)
                                GestureDetector(
                                  key: ValueKey('video_fps_${fps.value}'),
                                  onTap: state.isRecording
                                      ? null
                                      : () {
                                          HapticFeedback.selectionClick();
                                          bloc.add(VideoFpsSelected(fps));
                                        },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: state.videoFps == fps
                                          ? const Color(0xFF35312B)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      fps.label,
                                      style: TextStyle(
                                        fontFamily: 'Courier',
                                        color: state.videoFps == fps
                                            ? const Color(0xFFE09F3E)
                                            : const Color(0xFF7D7870),
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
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
              ),
            ),
          if (!state.isVideoMode) const Spacer(),
          const SizedBox(width: 6),
          _buildGuideButton(context, bloc),
        ],
      ),
    );
  }

  Widget _buildGuideButton(BuildContext context, CameraBloc bloc) {
    return Semantics(
      button: true,
      label: 'Info penggunaan kamera dan lensa',
      child: GestureDetector(
        key: const ValueKey('camera_guide_button'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _showGuideSheet(context, bloc),
        child: SizedBox(
          height: 44,
          child: Center(
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: CameraThemeTokens.lcdBg,
                borderRadius: BorderRadius.circular(CameraThemeTokens.rControl),
                border: Border.all(color: const Color(0xFF3E3A34)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RotateWithDevice(
                    child: Icon(
                      Icons.info_outline,
                      size: 13,
                      color: CameraThemeTokens.lcdPrimary,
                    ),
                  ),
                  SizedBox(width: 4),
                  Text(
                    'INFO',
                    style: TextStyle(
                      fontFamily: 'Courier',
                      color: CameraThemeTokens.lcdPrimary,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMainShutterOrRecButton(BuildContext context, CameraState state) {
    final bloc = context.read<CameraBloc>();
    final isVideo = state.isVideoMode;
    final isRecording = state.isRecording;
    final enabled = isVideo ? (state.canCapture || isRecording) : state.canCapture;

    return Semantics(
      button: true,
      enabled: enabled,
      label: isVideo
          ? (isRecording ? 'Hentikan rekaman video' : 'Mulai rekam video')
          : 'Ambil foto',
      child: GestureDetector(
        key: const ValueKey('shutter_button'),
        onTap: enabled
            ? () {
                HapticFeedback.heavyImpact();
                SystemSound.play(SystemSoundType.click);
                if (isVideo) {
                  bloc.add(const VideoRecordingToggled());
                } else {
                  bloc.add(const PhotoCaptured());
                }
              }
            : null,
        child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: enabled ? 1.0 : 0.45,
        child: Container(
          width: 76,
          height: 76,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF7B766E), Color(0xFF2B2925)],
            ),
            border: Border.all(
              color: isRecording
                  ? const Color(0xFFFF3B30)
                  : const Color(0xFF9C968B),
              width: 1.6,
            ),
            boxShadow: [
              BoxShadow(
                color: isRecording
                    ? const Color(0x66FF3B30)
                    : Colors.black.withValues(alpha: 0.6),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Container(
            padding: const EdgeInsets.all(5),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFF1A1916),
            ),
            alignment: Alignment.center,
            child: isVideo
                ? AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: isRecording ? 24 : 52,
                    height: isRecording ? 24 : 52,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD93829),
                      borderRadius: BorderRadius.circular(isRecording ? 6 : 26),
                    ),
                  )
                : Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: state.status == CameraStatus.capturing
                          ? const RadialGradient(
                              colors: [
                                Color(0xFFE09F3E),
                                Color(0xFF9C661A),
                              ],
                            )
                          : const RadialGradient(
                              center: Alignment(-0.25, -0.25),
                              colors: [
                                Color(0xFFF3EFE6),
                                Color(0xFFB5AFA4),
                              ],
                            ),
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFFC93B2B),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    ),
    );
  }

  Future<void> _openPreview(BuildContext context, CameraState state) async {
    final bloc = context.read<CameraBloc>();
    final freshAssets = await bloc.fetchLatestGallery();
    if (!context.mounted) return;
    final current = bloc.state;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PreviewScreen(
          galleryAssets:
              freshAssets.isNotEmpty ? freshAssets : current.galleryAssets,
          latestCapturedPhoto: current.lastCapturedPhoto,
          onOpenGallery: () => bloc.add(const GalleryOpened()),
          onDeleteAsset: bloc.deleteGalleryAsset,
          onDeleteAssets: bloc.deleteGalleryAssets,
          onClearLastCaptured: () =>
              bloc.add(const LastCapturedPhotoCleared()),
        ),
      ),
    );
    bloc.add(const GalleryRefreshed());
  }
}

class _ModePill extends StatelessWidget {
  const _ModePill({
    super.key,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.accentColor = const Color(0xFFE09F3E),
  });

  final String label;
  final bool isSelected;
  final VoidCallback? onTap;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isSelected,
      enabled: onTap != null,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 44,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 26,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 11),
              decoration: BoxDecoration(
                color: isSelected
                    ? accentColor.withValues(alpha: 0.22)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: isSelected ? accentColor : Colors.transparent,
                  width: 1,
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: 'Courier',
                  color: isSelected
                      ? CameraThemeTokens.textPrimary
                      : CameraThemeTokens.textMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MetallicSwitchButton extends StatelessWidget {
  const _MetallicSwitchButton({
    super.key,
    required this.tooltip,
    required this.child,
    this.onPressed,
    this.isActive = false,
  });

  final String tooltip;
  final Widget child;
  final VoidCallback? onPressed;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onPressed != null,
      toggled: isActive,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Opacity(
                opacity: onPressed == null ? 0.45 : 1.0,
                child: Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF33302B), Color(0xFF1A1916)],
                    ),
                    border: Border.all(
                      color: isActive
                          ? CameraThemeTokens.accent
                          : const Color(0xFF433F39),
                      width: 1.1,
                    ),
                  ),
                  child: RotateWithDevice(child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GalleryThumbButton extends StatefulWidget {
  const _GalleryThumbButton({
    super.key,
    required this.latestAsset,
    required this.fallbackFilePath,
    required this.latestCapturedAt,
    required this.photoCount,
    required this.onTap,
  });

  final AssetEntity? latestAsset;
  final String? fallbackFilePath;
  final DateTime? latestCapturedAt;
  final int photoCount;
  final VoidCallback onTap;

  @override
  State<_GalleryThumbButton> createState() => _GalleryThumbButtonState();
}

class _GalleryThumbButtonState extends State<_GalleryThumbButton> {
  Future<Uint8List?>? _thumbFuture;
  String? _loadedAssetId;
  bool _fallbackExists = false;

  @override
  void initState() {
    super.initState();
    _syncFallbackExists();
    _syncThumbFuture();
  }

  @override
  void didUpdateWidget(covariant _GalleryThumbButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fallbackFilePath != widget.fallbackFilePath) {
      _syncFallbackExists();
    }
    if (oldWidget.latestAsset?.id != widget.latestAsset?.id) {
      _syncThumbFuture();
    }
  }

  void _syncFallbackExists() {
    final path = widget.fallbackFilePath;
    _fallbackExists = path != null &&
        !path.endsWith('.mov') &&
        !path.endsWith('.mp4') &&
        File(path).existsSync();
  }

  void _syncThumbFuture() {
    final asset = widget.latestAsset;
    if (asset != null && asset.id != _loadedAssetId) {
      _loadedAssetId = asset.id;
      _thumbFuture = asset.thumbnailDataWithSize(
        const ThumbnailSize.square(180),
        quality: 85,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isVideoThumb = widget.latestAsset?.type == AssetType.video;

    return Semantics(
      button: true,
      label: widget.photoCount > 0
          ? 'Preview galeri (${widget.photoCount} item)'
          : 'Preview galeri',
      child: GestureDetector(
        onTap: widget.onTap,
        child: RotateWithDevice(
          child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 54,
            height: 54,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFF2B2824),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: const Color(0xFF6B655C),
                width: 1.2,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildPreviewContent(),
                  if (isVideoThumb)
                    const Center(
                      child: Icon(
                        Icons.play_circle_filled,
                        color: Colors.white70,
                        size: 20,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (widget.photoCount > 0)
            Positioned(
              right: -5,
              top: -5,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: CameraThemeTokens.accent,
                  borderRadius: BorderRadius.circular(CameraThemeTokens.rControl),
                ),
                child: Text(
                  '${widget.photoCount}',
                  style: const TextStyle(
                    fontFamily: 'Courier',
                    color: CameraThemeTokens.panel,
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

  bool get _preferCapturedFallback {
    if (!_fallbackExists) return false;
    final asset = widget.latestAsset;
    if (asset == null) return true;
    final capturedAt = widget.latestCapturedAt;
    if (capturedAt == null) return false;
    return capturedAt.isAfter(
      asset.createDateTime.add(const Duration(seconds: 2)),
    );
  }

  Widget _buildPreviewContent() {
    if (_preferCapturedFallback) {
      return _buildFallbackContent();
    }
    if (widget.latestAsset != null && _thumbFuture != null) {
      return FutureBuilder<Uint8List?>(
        future: _thumbFuture,
        builder: (context, snapshot) {
          final bytes = snapshot.data;
          if (bytes != null) {
            return Image.memory(
              bytes,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            );
          }
          return _buildFallbackContent();
        },
      );
    }
    return _buildFallbackContent();
  }

  Widget _buildFallbackContent() {
    final path = widget.fallbackFilePath;
    if (_fallbackExists && path != null) {
      return Image.file(File(path), fit: BoxFit.cover);
    }
    return const ColoredBox(
      color: Color(0xFF1A1916),
      child: Icon(
        Icons.photo_outlined,
        color: Color(0xFF7B766E),
        size: 22,
      ),
    );
  }
}

/// Ejected Polaroid 600 instant print animation:
/// fades smoothly from opacifier blue-grey (#5E717A) into the full developed image.
class _PolaroidDevelopingCard extends StatefulWidget {
  const _PolaroidDevelopingCard({
    super.key,
    required this.filePath,
    required this.onTap,
    required this.onClose,
  });

  final String filePath;
  final VoidCallback onTap;
  final VoidCallback onClose;

  @override
  State<_PolaroidDevelopingCard> createState() =>
      _PolaroidDevelopingCardState();
}

class _PolaroidDevelopingCardState extends State<_PolaroidDevelopingCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _ejectSlide;
  late final Animation<double> _opacifierFade;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3400),
    );

    _ejectSlide = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.14, curve: Curves.easeOutCubic),
    );
    _opacifierFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.14, 1.0, curve: Curves.easeInOutCubic),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1.0;
    } else if (_controller.status == AnimationStatus.dismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final opacifierAlpha = (1.0 - _opacifierFade.value).clamp(0.0, 1.0);
        final isReady = _opacifierFade.value > 0.92;

        return Transform.translate(
          offset: Offset(0, (1.0 - _ejectSlide.value) * 32),
          child: Opacity(
            opacity: _ejectSlide.value,
            child: GestureDetector(
              onTap: widget.onTap,
              child: Container(
                width: 146,
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF6F5F0),
                  borderRadius: BorderRadius.circular(3),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.65),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AspectRatio(
                      aspectRatio: 1,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(1),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (File(widget.filePath).existsSync())
                              Image.file(
                                File(widget.filePath),
                                fit: BoxFit.cover,
                                alignment: Alignment.topCenter,
                              )
                            else
                              const ColoredBox(color: Color(0xFF242E2B)),
                            // Opacifier blue-grey chemical layer slowly clearing
                            ColoredBox(
                              color: const Color(0xFF5E717A)
                                  .withValues(alpha: opacifierAlpha * 0.96),
                            ),
                            Positioned(
                              top: -6,
                              right: -6,
                              child: Semantics(
                                button: true,
                                label: 'Tutup kartu Polaroid',
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: widget.onClose,
                                  child: SizedBox(
                                    width: 44,
                                    height: 44,
                                    child: Center(
                                      child: Container(
                                        width: 22,
                                        height: 22,
                                        decoration: BoxDecoration(
                                          color: Colors.black
                                              .withValues(alpha: 0.65),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.close,
                                          size: 13,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      isReady ? 'POLAROID 600 • TAP' : 'DEVELOPING 600...',
                      style: const TextStyle(
                        fontFamily: 'Courier',
                        color: Color(0xFF4A4842),
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
