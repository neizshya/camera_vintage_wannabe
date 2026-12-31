import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Result from native iOS `AVCapturePhotoOutput` hardware depth photo capture.
class DepthPhotoResult {
  const DepthPhotoResult({
    required this.sourcePath,
    this.depthPath,
  });

  final String sourcePath;
  final String? depthPath;
}

/// Hardware ranges and current live readings for manual Focus & Exposure.
class ManualCameraCapabilities {
  const ManualCameraCapabilities({
    this.supportsManualFocus = false,
    this.supportsManualExposure = false,
    this.minIso = 50.0,
    this.maxIso = 3200.0,
    this.minShutterSec = 1.0 / 4000.0,
    this.maxShutterSec = 1.0,
    this.currentIso = 200.0,
    this.currentShutterSec = 1.0 / 125.0,
    this.currentLensPosition = 0.5,
  });

  final bool supportsManualFocus;
  final bool supportsManualExposure;
  final double minIso;
  final double maxIso;
  final double minShutterSec;
  final double maxShutterSec;
  final double currentIso;
  final double currentShutterSec;
  final double currentLensPosition;
}

/// Thrown when no hardware camera is available (e.g., iOS Simulator).
class CameraUnavailableException implements Exception {
  const CameraUnavailableException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Manages the iOS camera lifecycle, lens switching, zoom, flash, photo capture,
/// and 1080p/4K video recording with selectable FPS.
class CameraService {
  static const MethodChannel _manualChannel = MethodChannel(
    'com.neizshya.vintagecamera/metadata',
  );

  CameraController? _controller;
  List<CameraDescription> _cameras = const <CameraDescription>[];
  CameraLensDirection _currentDirection = CameraLensDirection.back;
  String _activeCameraId = '';
  double _minZoom = 1.0;
  double _maxZoom = 1.0;
  double _minExposureOffset = -2.0;
  double _maxExposureOffset = 2.0;
  double _exposureOffsetStepSize = 0.1;

  CameraController? get controller => _controller;
  CameraLensDirection get currentDirection => _currentDirection;
  String get activeCameraId => _activeCameraId;
  bool get isInitialized => _controller?.value.isInitialized ?? false;
  bool get isRecordingVideo => _controller?.value.isRecordingVideo ?? false;
  double get minExposureOffset => _minExposureOffset;
  double get maxExposureOffset => _maxExposureOffset;
  double get exposureOffsetStepSize => _exposureOffsetStepSize;
  double get minZoomLevel => _minZoom;
  double get maxZoomLevel => _maxZoom;

  Future<void> initialize({
    CameraLensDirection? direction,
    double initialZoom = 1.0,
    FlashMode initialFlashMode = FlashMode.off,
    bool enableAudio = false,
    ResolutionPreset resolutionPreset = ResolutionPreset.max,
    int? fps,
  }) async {
    _cameras = await availableCameras();
    if (_cameras.isEmpty) {
      throw const CameraUnavailableException(
        'Kamera tidak ditemukan pada perangkat ini (mis. iOS Simulator).',
      );
    }

    final targetDirection = direction ?? _currentDirection;
    final selected = _cameras.firstWhere(
      (camera) => camera.lensDirection == targetDirection,
      orElse: () => _cameras.first,
    );
    _currentDirection = selected.lensDirection;
    _activeCameraId = selected.name;

    final previous = _controller;
    _controller = null;
    if (previous != null) {
      try {
        await previous.dispose();
      } catch (_) {
        // Ignore disposal errors from an interrupted session.
      }
    }

    Future<CameraController> createAndInit({
      required ResolutionPreset preset,
      required int? targetFps,
    }) async {
      final candidate = CameraController(
        selected,
        preset,
        enableAudio: enableAudio,
        fps: targetFps,
        imageFormatGroup: Platform.isIOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.yuv420,
      );
      try {
        await candidate.initialize();
        return candidate;
      } catch (_) {
        await candidate.dispose();
        rethrow;
      }
    }

    CameraController nextController;
    try {
      nextController = await createAndInit(
        preset: resolutionPreset,
        targetFps: fps,
      );
    } on CameraException {
      // Fallback cleanly if a specific camera (e.g. front lens) doesn't support 4K 60fps.
      nextController = await createAndInit(
        preset: ResolutionPreset.veryHigh,
        targetFps: null,
      );
    }

    _controller = nextController;
    _minZoom = await nextController.getMinZoomLevel();
    final hwMaxZoom = await nextController.getMaxZoomLevel();
    _maxZoom = hwMaxZoom > _minZoom ? hwMaxZoom.clamp(_minZoom, 10.0) : _minZoom;

    try {
      final hwMin = await nextController.getMinExposureOffset();
      final hwMax = await nextController.getMaxExposureOffset();
      final hwStep = await nextController.getExposureOffsetStepSize();
      if (hwMax > hwMin) {
        _minExposureOffset = hwMin.clamp(-3.0, -0.5);
        _maxExposureOffset = hwMax.clamp(0.5, 3.0);
      } else {
        _minExposureOffset = -2.0;
        _maxExposureOffset = 2.0;
      }
      _exposureOffsetStepSize = hwStep > 0 ? hwStep : 0.1;
    } catch (_) {
      _minExposureOffset = -2.0;
      _maxExposureOffset = 2.0;
      _exposureOffsetStepSize = 0.1;
    }

    await setFlashMode(initialFlashMode);
    await setZoomLevel(initialZoom);
    if (Platform.isIOS || Platform.isAndroid) {
      try {
        await nextController.lockCaptureOrientation(DeviceOrientation.portraitUp);
      } on CameraException {
        // Ignore if device refuses capture orientation lock.
      }
    }
    // Enable hardware Zero Shutter Lag (iOS + Android) in photo mode so capture
    // reads from the live frame ring buffer while keeping full ResolutionPreset.max.
    if (!enableAudio) {
      try {
        if (await nextController.isZeroShutterLagSupported()) {
          await nextController.setZeroShutterLagEnabled(true);
        }
      } on CameraException {
        // Best-effort: skip silently on devices/lenses without ZSL support.
      } on MissingPluginException {
        // Ignore in tests or unsupported platforms.
      }
    }
  }

  Future<void> switchCamera({
    required double currentZoom,
    required FlashMode currentFlashMode,
    bool enableAudio = false,
    ResolutionPreset resolutionPreset = ResolutionPreset.max,
    int? fps,
  }) async {
    final targetDirection = _currentDirection == CameraLensDirection.back
        ? CameraLensDirection.front
        : CameraLensDirection.back;
    await initialize(
      direction: targetDirection,
      initialZoom: currentZoom,
      initialFlashMode: currentFlashMode,
      enableAudio: enableAudio,
      resolutionPreset: resolutionPreset,
      fps: fps,
    );
  }

  Future<void> setFlashMode(FlashMode mode) async {
    final active = _controller;
    if (active == null || !active.value.isInitialized) return;
    try {
      await active.setFlashMode(mode);
    } on CameraException {
      // Front camera on iOS may not support all flash modes.
    }
  }

  Future<void> setZoomLevel(double zoom) async {
    final active = _controller;
    if (active == null || !active.value.isInitialized) return;
    final clamped = zoom.clamp(_minZoom, _maxZoom).toDouble();
    try {
      await active.setZoomLevel(clamped);
    } on CameraException {
      // Ignore transient zoom errors during transitions.
    }
  }

  Future<double> setExposureOffset(double offset) async {
    final active = _controller;
    final clamped =
        offset.clamp(_minExposureOffset, _maxExposureOffset).toDouble();
    if (active == null || !active.value.isInitialized) return clamped;
    try {
      return await active.setExposureOffset(clamped);
    } on CameraException {
      return clamped;
    }
  }

  Future<void> setExposureLocked(bool locked) async {
    final active = _controller;
    if (active == null || !active.value.isInitialized) return;
    try {
      await active.setExposureMode(
        locked ? ExposureMode.locked : ExposureMode.auto,
      );
    } on CameraException {
      // Ignore on lenses that do not support exposure lock.
    }
  }

  Future<void> setFocusLocked(bool locked) async {
    final active = _controller;
    if (active == null || !active.value.isInitialized) return;
    try {
      await active.setFocusMode(
        locked ? FocusMode.locked : FocusMode.auto,
      );
    } on CameraException {
      // Ignore on fixed-focus lenses.
    }
  }

  Future<ManualCameraCapabilities> getManualCapabilities() async {
    if (_activeCameraId.isEmpty) return const ManualCameraCapabilities();
    try {
      final result = await _manualChannel.invokeMapMethod<String, dynamic>(
        'getManualCapabilities',
        <String, Object>{'cameraId': _activeCameraId},
      );
      if (result == null) return const ManualCameraCapabilities();
      final minIso = (result['minIso'] as num?)?.toDouble() ?? 50.0;
      final maxIso = (result['maxIso'] as num?)?.toDouble() ?? 3200.0;
      final minDur =
          (result['minExposureDurationSec'] as num?)?.toDouble() ?? (1.0 / 4000.0);
      final maxDur =
          (result['maxExposureDurationSec'] as num?)?.toDouble() ?? 1.0;
      return ManualCameraCapabilities(
        supportsManualFocus: (result['supportsManualFocus'] as bool?) ?? false,
        supportsManualExposure:
            (result['supportsManualExposure'] as bool?) ?? false,
        minIso: minIso,
        maxIso: maxIso > minIso ? maxIso : minIso + 100.0,
        minShutterSec: minDur,
        maxShutterSec: maxDur > minDur ? maxDur : 1.0,
        currentIso: ((result['currentIso'] as num?)?.toDouble() ?? 200.0)
            .clamp(minIso, maxIso > minIso ? maxIso : minIso + 100.0),
        currentShutterSec:
            ((result['currentExposureDurationSec'] as num?)?.toDouble() ??
                    (1.0 / 125.0))
                .clamp(minDur, maxDur > minDur ? maxDur : 1.0),
        currentLensPosition:
            ((result['currentLensPosition'] as num?)?.toDouble() ?? 0.5)
                .clamp(0.0, 1.0),
      );
    } on MissingPluginException {
      return const ManualCameraCapabilities();
    } on PlatformException {
      return const ManualCameraCapabilities();
    }
  }

  Future<bool> setManualFocus(double position) async {
    if (_activeCameraId.isEmpty) return false;
    try {
      final ok = await _manualChannel.invokeMethod<bool>(
        'setManualFocus',
        <String, Object>{
          'cameraId': _activeCameraId,
          'position': position.clamp(0.0, 1.0),
        },
      );
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> resetAutoFocus() async {
    if (_activeCameraId.isEmpty) return;
    try {
      await _manualChannel.invokeMethod<bool>(
        'resetAutoFocus',
        <String, Object>{'cameraId': _activeCameraId},
      );
    } on MissingPluginException {
      // No-op in tests.
    } on PlatformException {
      // Ignore native reset failure.
    }
  }

  Future<bool> setManualExposure({
    required double iso,
    required double durationSec,
  }) async {
    if (_activeCameraId.isEmpty) return false;
    try {
      final ok = await _manualChannel.invokeMethod<bool>(
        'setManualExposure',
        <String, Object>{
          'cameraId': _activeCameraId,
          'iso': iso,
          'durationSec': durationSec,
        },
      );
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> resetAutoExposure() async {
    if (_activeCameraId.isEmpty) return;
    try {
      await _manualChannel.invokeMethod<bool>(
        'resetAutoExposure',
        <String, Object>{'cameraId': _activeCameraId},
      );
    } on MissingPluginException {
      // No-op in tests.
    } on PlatformException {
      // Ignore native reset failure.
    }
  }

  Future<void> setFocusAndExposurePoint(
    Offset normalizedPoint, {
    bool focusLocked = false,
    bool exposureLocked = false,
  }) async {
    final active = _controller;
    if (active == null || !active.value.isInitialized) return;
    final clamped = Offset(
      normalizedPoint.dx.clamp(0.0, 1.0),
      normalizedPoint.dy.clamp(0.0, 1.0),
    );
    try {
      if (!focusLocked) {
        await active.setFocusPoint(clamped);
      }
      if (!exposureLocked) {
        await active.setExposurePoint(clamped);
      }
    } on CameraException {
      // Some lenses do not support tap focus.
    }
  }

  /// Returns current physical device orientation from iOS/Android sensors
  /// (`portraitUp`, `portraitDown`, `landscapeLeft`, `landscapeRight`).
  Future<String> getDeviceOrientation() async {
    if (!Platform.isIOS && !Platform.isAndroid) return 'portraitUp';
    try {
      return (await _manualChannel.invokeMethod<String>('getDeviceOrientation')) ??
          'portraitUp';
    } on MissingPluginException {
      return 'portraitUp';
    } on PlatformException {
      return 'portraitUp';
    }
  }

  Future<String> takePicture() async {
    final active = _controller;
    if (active == null || !active.value.isInitialized) {
      throw const CameraUnavailableException('Kamera belum siap untuk memotret.');
    }
    final file = await active.takePicture();
    return file.path;
  }

  /// Checks whether the active lens facing supports native iOS hardware depth maps
  /// (LiDAR / Dual / Triple / TrueDepth via `AVCapturePhotoOutput`).
  Future<bool> hasDepthCamera() async {
    if (!Platform.isIOS) return false;
    try {
      final ok = await _manualChannel.invokeMethod<bool>(
        'hasDepthCamera',
        <String, Object>{
          'isFront': _currentDirection == CameraLensDirection.front,
        },
      );
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Captures a high-resolution photo plus aligned `DisparityFloat32` sidecar depth map
  /// using native `AVCapturePhotoOutput`. Caller must dispose the active preview controller
  /// first so AVFoundation can acquire the virtual depth camera cleanly.
  Future<DepthPhotoResult?> captureDepthPhoto({
    required double zoom,
    required FlashMode flashMode,
    required double exposureOffset,
    Offset? focusPoint,
  }) async {
    if (!Platform.isIOS) return null;
    try {
      final tempDir = await getTemporaryDirectory();
      final ts = DateTime.now().millisecondsSinceEpoch;
      final outPhoto = '${tempDir.path}/depth_raw_$ts.heic';
      final outDepth = '${tempDir.path}/depth_raw_$ts.depth';
      final flashRaw = switch (flashMode) {
        FlashMode.always => 'always',
        FlashMode.auto => 'auto',
        _ => 'off',
      };
      final map = await _manualChannel.invokeMapMethod<String, dynamic>(
        'captureDepthPhoto',
        <String, Object>{
          'outputPath': outPhoto,
          'depthOutputPath': outDepth,
          'isFront': _currentDirection == CameraLensDirection.front,
          'zoom': zoom,
          'flashMode': flashRaw,
          'exposureOffset': exposureOffset,
          if (focusPoint != null) 'focusX': focusPoint.dx.clamp(0.0, 1.0),
          if (focusPoint != null) 'focusY': focusPoint.dy.clamp(0.0, 1.0),
        },
      );
      final src = map?['sourcePath'] as String?;
      if (src == null || src.isEmpty) return null;
      final hasDepth = (map?['hasDepth'] as bool?) ?? false;
      final dPath = map?['depthPath'] as String?;
      return DepthPhotoResult(
        sourcePath: src,
        depthPath: (hasDepth && dPath != null && dPath.isNotEmpty) ? dPath : null,
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<void> startVideoRecording() async {
    final active = _controller;
    if (active == null || !active.value.isInitialized) {
      throw const CameraUnavailableException('Kamera belum siap untuk merekam.');
    }
    if (active.value.isRecordingVideo) return;
    if (Platform.isIOS) {
      await active.prepareForVideoRecording();
    }
    await active.startVideoRecording();
  }

  Future<String> stopVideoRecording() async {
    final active = _controller;
    if (active == null || !active.value.isRecordingVideo) {
      throw const CameraUnavailableException('Tidak ada rekaman video aktif.');
    }
    final file = await active.stopVideoRecording();
    return file.path;
  }

  Future<void> resumePreview() async {
    final active = _controller;
    if (active == null || !active.value.isInitialized) return;
    try {
      await active.resumePreview();
    } on CameraException {
      // Ignore if already active.
    }
  }

  Future<void> dispose() async {
    await _controller?.dispose();
    _controller = null;
  }
}
