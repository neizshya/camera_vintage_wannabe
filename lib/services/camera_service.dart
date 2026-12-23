import 'dart:io';
import 'dart:ui';

import 'package:camera/camera.dart';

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
  CameraController? _controller;
  List<CameraDescription> _cameras = const <CameraDescription>[];
  CameraLensDirection _currentDirection = CameraLensDirection.back;
  double _minZoom = 1.0;
  double _maxZoom = 1.0;

  CameraController? get controller => _controller;
  CameraLensDirection get currentDirection => _currentDirection;
  bool get isInitialized => _controller?.value.isInitialized ?? false;
  bool get isRecordingVideo => _controller?.value.isRecordingVideo ?? false;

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
    _maxZoom = await nextController.getMaxZoomLevel();

    await setFlashMode(initialFlashMode);
    await setZoomLevel(initialZoom);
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

  Future<void> setFocusAndExposurePoint(Offset normalizedPoint) async {
    final active = _controller;
    if (active == null || !active.value.isInitialized) return;
    final clamped = Offset(
      normalizedPoint.dx.clamp(0.0, 1.0),
      normalizedPoint.dy.clamp(0.0, 1.0),
    );
    try {
      await active.setFocusPoint(clamped);
      await active.setExposurePoint(clamped);
    } on CameraException {
      // Some lenses do not support tap focus.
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
