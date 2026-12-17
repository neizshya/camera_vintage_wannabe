import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/captured_photo.dart';
import '../services/camera_service.dart';
import '../services/gallery_service.dart';
import '../services/image_processor.dart';
import '../services/metadata_service.dart';
import 'camera_event.dart';
import 'camera_state.dart';

class CameraBloc extends Bloc<CameraEvent, CameraState> {
  CameraBloc({
    required this._cameraService,
    required this._imageProcessor,
    required this._galleryService,
    MetadataService? metadataService,
    DateTime Function()? clock,
  })  : _metadataService = metadataService ?? const MetadataService(),
        _clock = clock ?? DateTime.now,
        super(CameraState.initial()) {
    on<CameraInitialized>(_onInitialized);
    on<VintageCameraSelected>(_onVintageCameraSelected);
    on<LensSelected>(_onLensSelected);
    on<FilmSelected>(_onFilmSelected);
    on<DateStampToggled>(_onDateStampToggled);
    on<FlashToggled>(_onFlashToggled);
    on<CameraSwitched>(_onCameraSwitched);
    on<PhotoCaptured>(_onPhotoCaptured);
    on<GalleryOpened>(_onGalleryOpened);
    on<GalleryRefreshed>(_onGalleryRefreshed);
  }

  final CameraService _cameraService;
  final ImageProcessor _imageProcessor;
  final GalleryService _galleryService;
  final MetadataService _metadataService;
  final DateTime Function() _clock;

  CameraController? get cameraController => _cameraService.controller;

  Future<void> focusAt(Offset normalizedPoint) =>
      _cameraService.setFocusAndExposurePoint(normalizedPoint);

  Future<void> _onInitialized(
    CameraInitialized event,
    Emitter<CameraState> emit,
  ) async {
    emit(state.copyWith(status: CameraStatus.loading, clearError: true));
    await _metadataService.initializeLocation();
    final recentPhotos = await _safeLoadGallery();
    try {
      await _cameraService.initialize(
        initialZoom: state.selectedLens.zoomLevel,
        initialFlashMode: state.flashMode,
      );
      emit(
        state.copyWith(
          status: CameraStatus.ready,
          galleryAssets: recentPhotos,
          clearError: true,
        ),
      );
    } on CameraUnavailableException catch (e) {
      emit(
        state.copyWith(
          status: CameraStatus.unavailable,
          galleryAssets: recentPhotos,
          errorMessage: e.message,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: CameraStatus.error,
          galleryAssets: recentPhotos,
          errorMessage: 'Gagal membuka kamera: $e',
        ),
      );
    }
  }

  Future<void> _onVintageCameraSelected(
    VintageCameraSelected event,
    Emitter<CameraState> emit,
  ) async {
    final nextCamera = event.camera;
    final nextLens = nextCamera.defaultLens;
    final nextStatus =
        state.status == CameraStatus.saved ? CameraStatus.ready : state.status;

    emit(
      state.copyWith(
        status: nextStatus,
        selectedCamera: nextCamera,
        selectedLens: nextLens,
        isDateStampEnabled: nextCamera.defaultDateStamp,
        clearError: true,
      ),
    );

    if (_cameraService.isInitialized) {
      await _cameraService.setZoomLevel(nextLens.zoomLevel);
    }
  }

  Future<void> _onLensSelected(
    LensSelected event,
    Emitter<CameraState> emit,
  ) async {
    // Only allow lenses that belong to the currently selected camera.
    if (!state.selectedCamera.availableLenses.contains(event.lens)) {
      return;
    }

    final nextStatus =
        state.status == CameraStatus.saved ? CameraStatus.ready : state.status;

    emit(
      state.copyWith(
        status: nextStatus,
        selectedLens: event.lens,
        clearError: true,
      ),
    );

    if (_cameraService.isInitialized) {
      await _cameraService.setZoomLevel(event.lens.zoomLevel);
    }
  }

  void _onFilmSelected(
    FilmSelected event,
    Emitter<CameraState> emit,
  ) {
    final nextStatus =
        state.status == CameraStatus.saved ? CameraStatus.ready : state.status;
    emit(
      state.copyWith(
        status: nextStatus,
        selectedFilm: event.film,
        clearError: true,
      ),
    );
  }

  void _onDateStampToggled(
    DateStampToggled event,
    Emitter<CameraState> emit,
  ) {
    final nextStatus =
        state.status == CameraStatus.saved ? CameraStatus.ready : state.status;
    emit(
      state.copyWith(
        status: nextStatus,
        isDateStampEnabled: !state.isDateStampEnabled,
        clearError: true,
      ),
    );
  }

  Future<void> _onFlashToggled(
    FlashToggled event,
    Emitter<CameraState> emit,
  ) async {
    final nextFlash = switch (state.flashMode) {
      FlashMode.off => FlashMode.auto,
      FlashMode.auto => FlashMode.always,
      _ => FlashMode.off,
    };

    final nextStatus =
        state.status == CameraStatus.saved ? CameraStatus.ready : state.status;

    emit(
      state.copyWith(
        status: nextStatus,
        flashMode: nextFlash,
        clearError: true,
      ),
    );

    if (_cameraService.isInitialized) {
      await _cameraService.setFlashMode(nextFlash);
    }
  }

  Future<void> _onCameraSwitched(
    CameraSwitched event,
    Emitter<CameraState> emit,
  ) async {
    if (!state.canCapture || !_cameraService.isInitialized) return;

    emit(state.copyWith(status: CameraStatus.loading, clearError: true));
    try {
      await _cameraService.switchCamera(
        currentZoom: state.selectedLens.zoomLevel,
        currentFlashMode: state.flashMode,
      );
      emit(state.copyWith(status: CameraStatus.ready, clearError: true));
    } catch (e) {
      emit(
        state.copyWith(
          status: CameraStatus.error,
          errorMessage: 'Gagal mengganti kamera: $e',
        ),
      );
    }
  }

  Future<void> _onPhotoCaptured(
    PhotoCaptured event,
    Emitter<CameraState> emit,
  ) async {
    if (!state.canCapture || !_cameraService.isInitialized) return;

    emit(state.copyWith(status: CameraStatus.capturing, clearError: true));
    try {
      final capturedAt = _clock();
      final rawPath = await _cameraService.takePicture();
      final renderedPath = await _imageProcessor.processFile(
        sourcePath: rawPath,
        filter: state.activeFilter,
        capturedAt: capturedAt,
      );
      await _metadataService.writePhotoMetadata(
        filePath: renderedPath,
        rawSourcePath: rawPath,
        camera: state.selectedCamera,
        lens: state.selectedLens,
        film: state.selectedFilm,
        capturedAt: capturedAt,
      );
      await _galleryService.saveImage(renderedPath);
      final updatedGallery = await _safeLoadGallery();

      final photo = CapturedPhoto(
        filePath: renderedPath,
        cameraName: state.selectedCamera.name,
        lensName: state.selectedLens.name,
        filmName: state.selectedFilm.name,
        capturedAt: capturedAt,
        savedToGallery: true,
      );

      emit(
        state.copyWith(
          status: CameraStatus.saved,
          lastCapturedPhoto: photo,
          galleryAssets: updatedGallery,
          shotCount: state.shotCount + 1,
          clearError: true,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: CameraStatus.error,
          errorMessage: 'Gagal memproses atau menyimpan foto: $e',
        ),
      );
    }
  }

  Future<void> _onGalleryRefreshed(
    GalleryRefreshed event,
    Emitter<CameraState> emit,
  ) async {
    final recentPhotos = await _safeLoadGallery();
    emit(state.copyWith(galleryAssets: recentPhotos));
  }

  Future<void> _onGalleryOpened(
    GalleryOpened event,
    Emitter<CameraState> emit,
  ) async {
    try {
      await _galleryService.openGallery();
    } catch (e) {
      emit(
        state.copyWith(
          errorMessage: 'Tidak dapat membuka Galeri Photos: $e',
        ),
      );
    }
  }

  Future<List<AssetEntity>> _safeLoadGallery() async {
    try {
      return await _galleryService.loadRecentPhotos();
    } catch (_) {
      return state.galleryAssets;
    }
  }

  @override
  Future<void> close() async {
    await _cameraService.dispose();
    return super.close();
  }
}
