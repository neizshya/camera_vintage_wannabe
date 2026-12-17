import 'dart:ui';

import 'package:camera/camera.dart';

/// Thrown when no hardware camera is available (e.g., iOS Simulator).
class CameraUnavailableException implements Exception {
  const CameraUnavailableException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Manages the iOS camera lifecycle, lens switching, zoom, flash, and capture.
class CameraService {
  CameraController? _controller;
  List<CameraDescription> _cameras = const <CameraDescription>[];
  CameraLensDirection _currentDirection = CameraLensDirection.back;
  double _minZoom = 1.0;
  double _maxZoom = 1.0;

  CameraController? get controller => _controller;
  CameraLensDirection get currentDirection => _currentDirection;
  bool get isInitialized => _controller?.value.isInitialized ?? false;

  Future<void> initialize({
    CameraLensDirection direction = CameraLensDirection.back,
    double initialZoom = 1.0,
    FlashMode initialFlashMode = FlashMode.off,
  }) async {
    _cameras = await availableCameras();
    if (_cameras.isEmpty) {
      throw const CameraUnavailableException(
        'Kamera tidak ditemukan pada perangkat ini (mis. iOS Simulator).',
      );
    }

    final selected = _cameras.firstWhere(
      (camera) => camera.lensDirection == direction,
      orElse: () => _cameras.first,
    );
    _currentDirection = selected.lensDirection;

    await _controller?.dispose();
    final nextController = CameraController(
      selected,
      ResolutionPreset.max,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    await nextController.initialize();
    _controller = nextController;

    _minZoom = await nextController.getMinZoomLevel();
    _maxZoom = await nextController.getMaxZoomLevel();

    await setFlashMode(initialFlashMode);
    await setZoomLevel(initialZoom);
  }

  Future<void> switchCamera({
    required double currentZoom,
    required FlashMode currentFlashMode,
  }) async {
    final targetDirection = _currentDirection == CameraLensDirection.back
        ? CameraLensDirection.front
        : CameraLensDirection.back;
    await initialize(
      direction: targetDirection,
      initialZoom: currentZoom,
      initialFlashMode: currentFlashMode,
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
      // Some lenses (e.g., fixed-focus front camera) do not support tap focus.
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

  Future<void> dispose() async {
    await _controller?.dispose();
    _controller = null;
  }
}
