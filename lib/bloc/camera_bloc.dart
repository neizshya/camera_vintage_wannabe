import 'dart:io';
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:photo_manager/photo_manager.dart';

import '../data/vintage_presets.dart';
import '../models/camera_lens.dart';
import '../models/captured_photo.dart';
import '../models/film_stock.dart';
import '../models/video_settings.dart';
import '../models/vintage_camera.dart';
import '../services/camera_service.dart';
import '../services/gallery_service.dart';
import '../services/image_processor.dart';
import '../services/metadata_service.dart';
import '../services/video_processor.dart';
import 'camera_event.dart';
import 'camera_state.dart';

class CameraBloc extends Bloc<CameraEvent, CameraState> {
  CameraBloc({
    required this._cameraService,
    required this._imageProcessor,
    required this._galleryService,
    MetadataService? metadataService,
    VideoProcessor? videoProcessor,
    DateTime Function()? clock,
  })  : _metadataService = metadataService ?? const MetadataService(),
        _videoProcessor = videoProcessor ?? const VideoProcessor(),
        _clock = clock ?? DateTime.now,
        super(CameraState.initial()) {
    on<CameraInitialized>(_onInitialized);
    on<CameraResumed>(_onResumed);
    on<CaptureModeChanged>(_onCaptureModeChanged);
    on<VideoResolutionSelected>(_onVideoResolutionSelected);
    on<VideoFpsSelected>(_onVideoFpsSelected);
    on<VintageCameraSelected>(_onVintageCameraSelected);
    on<LensSelected>(_onLensSelected);
    on<FilmSelected>(_onFilmSelected);
    on<DateStampToggled>(_onDateStampToggled);
    on<FlashToggled>(_onFlashToggled);
    on<CameraSwitched>(_onCameraSwitched);
    on<ProModeToggled>(_onProModeToggled);
    on<ExposureOffsetChanged>(_onExposureOffsetChanged);
    on<AeLockToggled>(_onAeLockToggled);
    on<AfLockToggled>(_onAfLockToggled);
    on<ProControlsReset>(_onProControlsReset);
    on<ManualFocusChanged>(_onManualFocusChanged);
    on<ManualFocusReset>(_onManualFocusReset);
    on<ManualIsoChanged>(_onManualIsoChanged);
    on<ManualShutterChanged>(_onManualShutterChanged);
    on<ManualExposureReset>(_onManualExposureReset);
    on<PhotoCaptured>(_onPhotoCaptured);
    on<VideoRecordingToggled>(_onVideoRecordingToggled);
    on<GalleryOpened>(_onGalleryOpened);
    on<GalleryRefreshed>(_onGalleryRefreshed);
    on<GalleryAssetRemoved>(_onGalleryAssetRemoved);
    on<GalleryAssetsRemoved>(_onGalleryAssetsRemoved);
    on<LastCapturedPhotoCleared>(_onLastCapturedPhotoCleared);
    on<ViewfinderFocusLocked>(_onViewfinderFocusLocked);
    on<ViewfinderFocusUnlocked>(_onViewfinderFocusUnlocked);
  }

  final CameraService _cameraService;
  final ImageProcessor _imageProcessor;
  final GalleryService _galleryService;
  final MetadataService _metadataService;
  final VideoProcessor _videoProcessor;
  final DateTime Function() _clock;

  // Remember user's last gear choices per mode when toggling Photo <-> Video.
  VintageCamera _lastPhotoCamera = VintagePresets.canonEos300;
  CameraLens _lastPhotoLens = VintagePresets.canonEos300.defaultLens;
  FilmStock _lastPhotoFilm = VintagePresets.eos300Gold;

  VintageCamera _lastVideoCamcorder = VintagePresets.sonyHandycamHi8;
  CameraLens _lastVideoLens = VintagePresets.sonyHandycamHi8.defaultLens;
  FilmStock _lastVideoFilm = VintagePresets.hi8Tape;
  int _focusRequestId = 0;
  Offset? _lastFocusPoint;
  String _videoStartOrientation = 'portraitUp';

  CameraController? get cameraController => _cameraService.controller;

  Future<void> focusAt(Offset normalizedPoint) {
    _lastFocusPoint = normalizedPoint;
    if (state.isAfLocked || state.isAeLocked || state.isManualFocus) {
      add(ViewfinderFocusUnlocked(refocusPoint: normalizedPoint));
      return Future<void>.value();
    }
    _focusRequestId++;
    return _cameraService.setFocusAndExposurePoint(
      normalizedPoint,
      focusLocked: false,
      exposureLocked: state.isManualExposure,
    );
  }

  /// Deletes a photo or video from Photos/MediaStore and updates BLoC gallery state.
  Future<bool> deleteGalleryAsset(String assetId) async {
    final deleted = await _galleryService.deleteAsset(assetId);
    if (deleted) {
      add(GalleryAssetRemoved(assetId));
    }
    return deleted;
  }

  /// Fetches the latest newest-first gallery assets right before opening Preview
  /// so newly captured photos/videos always appear at index 0.
  Future<List<AssetEntity>> fetchLatestGallery() async {
    final recent = await _safeLoadGallery();
    if (!isClosed) {
      add(const GalleryRefreshed());
    }
    return recent;
  }

  /// Batch-deletes multiple photos/videos from iOS Photos with a single OS prompt.
  Future<List<String>> deleteGalleryAssets(List<String> assetIds) async {
    final deletedIds = await _galleryService.deleteAssets(assetIds);
    if (deletedIds.isNotEmpty) {
      add(GalleryAssetsRemoved(deletedIds));
    }
    return deletedIds;
  }

  ResolutionPreset _resolutionForState(CameraState target) {
    if (!target.isVideoMode) return ResolutionPreset.max;
    return switch (target.videoResolution) {
      VideoResolution.hd1080 => ResolutionPreset.veryHigh,
      VideoResolution.uhd4k => ResolutionPreset.ultraHigh,
    };
  }

  Future<void> _initializeHardwareForState(
    CameraState target,
    Emitter<CameraState> emit, {
    List<AssetEntity>? galleryAssets,
  }) async {
    try {
      await _cameraService.initialize(
        initialZoom: target.selectedLens.zoomLevel,
        initialFlashMode: target.flashMode,
        enableAudio: target.isVideoMode,
        resolutionPreset: _resolutionForState(target),
        fps: target.isVideoMode ? target.videoFps.hardwareCaptureFps : null,
      );
      if (isClosed) return;
      final minEv = _cameraService.minExposureOffset;
      final maxEv = _cameraService.maxExposureOffset;
      final clampedEv = target.exposureOffset.clamp(minEv, maxEv).toDouble();
      final caps = await _cameraService.getManualCapabilities();
      if (isClosed) return;
      if (target.isProMode) {
        if (target.isManualExposure && caps.supportsManualExposure) {
          await _cameraService.setManualExposure(
            iso: target.manualIso.clamp(caps.minIso, caps.maxIso),
            durationSec: target.manualShutterSec
                .clamp(caps.minShutterSec, caps.maxShutterSec),
          );
        } else {
          if (clampedEv.abs() >= 0.01) {
            await _cameraService.setExposureOffset(clampedEv);
          }
          if (target.isAeLocked) {
            await _cameraService.setExposureLocked(true);
          }
        }
        if (target.isManualFocus && caps.supportsManualFocus) {
          await _cameraService.setManualFocus(target.manualFocusPosition);
        } else if (target.isAfLocked) {
          await _cameraService.setFocusLocked(true);
        }
      } else if (clampedEv.abs() >= 0.01) {
        await _cameraService.setExposureOffset(clampedEv);
      }
      if (isClosed) return;
      emit(
        target.copyWith(
          status: CameraStatus.ready,
          minExposureOffset: minEv,
          maxExposureOffset: maxEv,
          exposureOffset: clampedEv,
          isAeLocked: target.isProMode ? target.isAeLocked : false,
          isAfLocked: target.isProMode ? target.isAfLocked : false,
          supportsManualFocus: caps.supportsManualFocus,
          supportsManualExposure: caps.supportsManualExposure,
          minIso: caps.minIso,
          maxIso: caps.maxIso,
          minShutterSec: caps.minShutterSec,
          maxShutterSec: caps.maxShutterSec,
          manualIso: target.isManualExposure
              ? target.manualIso.clamp(caps.minIso, caps.maxIso)
              : caps.currentIso,
          manualShutterSec: target.isManualExposure
              ? target.manualShutterSec
                  .clamp(caps.minShutterSec, caps.maxShutterSec)
              : caps.currentShutterSec,
          manualFocusPosition: target.isManualFocus
              ? target.manualFocusPosition
              : caps.currentLensPosition,
          galleryAssets: galleryAssets,
          clearError: true,
        ),
      );
    } on CameraUnavailableException catch (e) {
      if (isClosed) return;
      emit(
        target.copyWith(
          status: CameraStatus.unavailable,
          galleryAssets: galleryAssets,
          errorMessage: e.message,
        ),
      );
    } catch (e) {
      if (isClosed) return;
      emit(
        target.copyWith(
          status: CameraStatus.error,
          galleryAssets: galleryAssets,
          errorMessage: 'Gagal membuka kamera: $e',
        ),
      );
    }
  }

  Future<void> _onInitialized(
    CameraInitialized event,
    Emitter<CameraState> emit,
  ) async {
    emit(state.copyWith(status: CameraStatus.loading, clearError: true));
    // Open the hardware camera immediately so gallery/location permission sheets
    // never block or interrupt AVCaptureSession startup on iOS.
    await _initializeHardwareForState(state, emit);
    if (isClosed) return;
    await _metadataService.initializeLocation();
    if (isClosed) return;
    final recentPhotos = await _safeLoadGallery();
    if (isClosed) return;
    if (recentPhotos.isNotEmpty) {
      emit(state.copyWith(galleryAssets: recentPhotos));
    }
  }

  Future<void> _onResumed(
    CameraResumed event,
    Emitter<CameraState> emit,
  ) async {
    if (state.isRecording || state.isBusy) return;
    if (_cameraService.isInitialized) {
      await _cameraService.resumePreview();
    } else {
      emit(state.copyWith(status: CameraStatus.loading, clearError: true));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      if (isClosed) return;
      await _initializeHardwareForState(state, emit);
    }
    if (isClosed) return;
    final recentPhotos = await _safeLoadGallery();
    if (isClosed) return;
    if (recentPhotos.isNotEmpty) {
      emit(state.copyWith(galleryAssets: recentPhotos));
    }
  }

  Future<void> _onCaptureModeChanged(
    CaptureModeChanged event,
    Emitter<CameraState> emit,
  ) async {
    if (event.mode == state.captureMode || state.isRecording || state.isBusy) {
      return;
    }

    // Save current mode's gear before switching.
    _lastFocusPoint = null;
    if (state.isVideoMode) {
      _lastVideoCamcorder = state.selectedCamera;
      _lastVideoLens = state.selectedLens;
      _lastVideoFilm = state.selectedFilm;
    } else {
      _lastPhotoCamera = state.selectedCamera;
      _lastPhotoLens = state.selectedLens;
      _lastPhotoFilm = state.selectedFilm;
    }

    final switchingToVideo = event.mode == CaptureMode.video;
    final nextCamera = switchingToVideo ? _lastVideoCamcorder : _lastPhotoCamera;
    final nextLens = switchingToVideo ? _lastVideoLens : _lastPhotoLens;
    final nextFilm = switchingToVideo ? _lastVideoFilm : _lastPhotoFilm;

    final nextState = state.copyWith(
      status: _cameraService.isInitialized ? CameraStatus.loading : state.status,
      captureMode: event.mode,
      selectedCamera: nextCamera,
      selectedLens: nextLens,
      selectedFilm: nextFilm,
      isDateStampEnabled: nextCamera.defaultDateStamp,
      clearRecordingStart: true,
      clearError: true,
    );
    emit(nextState);

    if (_cameraService.isInitialized) {
      // Allow Flutter one frame to unmount the old CameraPreview before disposing it.
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await _initializeHardwareForState(nextState, emit);
    }
  }

  Future<void> _onVideoResolutionSelected(
    VideoResolutionSelected event,
    Emitter<CameraState> emit,
  ) async {
    if (event.resolution == state.videoResolution ||
        state.isRecording ||
        state.isBusy) {
      return;
    }

    final nextState = state.copyWith(
      status: (state.isVideoMode && _cameraService.isInitialized)
          ? CameraStatus.loading
          : (state.status == CameraStatus.saved
              ? CameraStatus.ready
              : state.status),
      videoResolution: event.resolution,
      clearError: true,
    );
    emit(nextState);

    if (state.isVideoMode && _cameraService.isInitialized) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      if (isClosed) return;
      await _initializeHardwareForState(
        nextState,
        emit,
      );
    }
  }

  Future<void> _onVideoFpsSelected(
    VideoFpsSelected event,
    Emitter<CameraState> emit,
  ) async {
    if (event.fps == state.videoFps || state.isRecording || state.isBusy) {
      return;
    }

    final nextState = state.copyWith(
      status: (state.isVideoMode && _cameraService.isInitialized)
          ? CameraStatus.loading
          : (state.status == CameraStatus.saved
              ? CameraStatus.ready
              : state.status),
      videoFps: event.fps,
      clearError: true,
    );
    emit(nextState);

    if (state.isVideoMode && _cameraService.isInitialized) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      if (isClosed) return;
      await _initializeHardwareForState(
        nextState,
        emit,
      );
    }
  }

  Future<void> _onVintageCameraSelected(
    VintageCameraSelected event,
    Emitter<CameraState> emit,
  ) async {
    if (state.isRecording) return;

    final nextCamera = event.camera;
    final nextLens = nextCamera.defaultLens;
    final nextStatus =
        state.status == CameraStatus.saved ? CameraStatus.ready : state.status;

    FilmStock nextFilm = state.selectedFilm;
    if (state.isVideoMode) {
      if (nextCamera.id == VintagePresets.sonyHandycamHi8.id &&
          !VintagePresets.sonyHi8Films.contains(state.selectedFilm)) {
        nextFilm = VintagePresets.hi8Tape;
      } else if (nextCamera.id == VintagePresets.panasonicVhsC.id &&
          !VintagePresets.panasonicVhsCFilms.contains(state.selectedFilm)) {
        nextFilm = VintagePresets.vhsSpTape;
      } else if (nextCamera.id == VintagePresets.sonyVx1000.id &&
          !VintagePresets.sonyVx1000Films.contains(state.selectedFilm)) {
        nextFilm = VintagePresets.miniDv3Ccd;
      } else if (nextCamera.id == VintagePresets.canonXl1.id &&
          !VintagePresets.canonXl1Films.contains(state.selectedFilm)) {
        nextFilm = VintagePresets.xl1FrameMode;
      } else if (nextCamera.id == VintagePresets.super8Cine.id &&
          !VintagePresets.super8CineFilms.contains(state.selectedFilm)) {
        nextFilm = VintagePresets.super8Kodachrome40;
      }
    } else {
      final isBodySpecificFilm =
          VintagePresets.canonEos300Films.contains(state.selectedFilm) ||
              VintagePresets.nikonFm2nFilms.contains(state.selectedFilm) ||
              VintagePresets.contaxG2Films.contains(state.selectedFilm) ||
              VintagePresets.contaxT2Films.contains(state.selectedFilm) ||
              VintagePresets.olympusMjuIIFilms.contains(state.selectedFilm) ||
              VintagePresets.lomoLcaFilms.contains(state.selectedFilm) ||
              VintagePresets.fujiQuickSnapFilms.contains(state.selectedFilm) ||
              VintagePresets.polaroid600Films.contains(state.selectedFilm) ||
              VintagePresets.holga120nFilms.contains(state.selectedFilm) ||
              VintagePresets.leicaM6Films.contains(state.selectedFilm);

      if (nextCamera.id == VintagePresets.canonEos300.id &&
          !VintagePresets.canonEos300Films.contains(state.selectedFilm)) {
        nextFilm = VintagePresets.eos300Gold;
      } else if (nextCamera.id == VintagePresets.nikonFm2n.id &&
          !VintagePresets.nikonFm2nFilms.contains(state.selectedFilm)) {
        nextFilm = VintagePresets.fm2nColor;
      } else if (nextCamera.id == VintagePresets.contaxG2.id &&
          !VintagePresets.contaxG2Films.contains(state.selectedFilm)) {
        nextFilm = VintagePresets.g2ZeissPop;
      } else if (nextCamera.id == VintagePresets.contaxT2.id &&
          !VintagePresets.contaxT2Films.contains(state.selectedFilm)) {
        nextFilm = VintagePresets.t2Sonnar400;
      } else if (nextCamera.id == VintagePresets.olympusMjuII.id &&
          !VintagePresets.olympusMjuIIFilms.contains(state.selectedFilm)) {
        nextFilm = VintagePresets.mjuSuperia400;
      } else if (nextCamera.id == VintagePresets.lomoLca.id &&
          !VintagePresets.lomoLcaFilms.contains(state.selectedFilm)) {
        nextFilm = VintagePresets.lomoXPro400;
      } else if (nextCamera.id == VintagePresets.fujiQuickSnap.id &&
          !VintagePresets.fujiQuickSnapFilms.contains(state.selectedFilm)) {
        nextFilm = VintagePresets.quickSnap400;
      } else if (nextCamera.id == VintagePresets.polaroid600.id &&
          !VintagePresets.polaroid600Films.contains(state.selectedFilm)) {
        nextFilm = VintagePresets.polaroid600Warm;
      } else if (nextCamera.id == VintagePresets.holga120n.id &&
          !VintagePresets.holga120nFilms.contains(state.selectedFilm)) {
        nextFilm = VintagePresets.holga120Color;
      } else if (nextCamera.id == VintagePresets.leicaM6.id &&
          !VintagePresets.leicaM6Films.contains(state.selectedFilm)) {
        nextFilm = VintagePresets.m6Classic;
      } else if (nextCamera.id != VintagePresets.canonEos300.id &&
          nextCamera.id != VintagePresets.nikonFm2n.id &&
          nextCamera.id != VintagePresets.contaxG2.id &&
          nextCamera.id != VintagePresets.contaxT2.id &&
          nextCamera.id != VintagePresets.olympusMjuII.id &&
          nextCamera.id != VintagePresets.lomoLca.id &&
          nextCamera.id != VintagePresets.fujiQuickSnap.id &&
          nextCamera.id != VintagePresets.polaroid600.id &&
          nextCamera.id != VintagePresets.holga120n.id &&
          nextCamera.id != VintagePresets.leicaM6.id &&
          isBodySpecificFilm) {
        nextFilm = VintagePresets.kodakGold200;
      }
    }

    emit(
      state.copyWith(
        status: nextStatus,
        selectedCamera: nextCamera,
        selectedLens: nextLens,
        selectedFilm: nextFilm,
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
    if (state.isRecording) return;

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
    if (state.isRecording) return;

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
    final nextFlash = state.isVideoMode
        ? (state.flashMode == FlashMode.torch ? FlashMode.off : FlashMode.torch)
        : switch (state.flashMode) {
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
    _lastFocusPoint = null;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    try {
      await _cameraService.switchCamera(
        currentZoom: state.selectedLens.zoomLevel,
        currentFlashMode: state.flashMode,
        enableAudio: state.isVideoMode,
        resolutionPreset: _resolutionForState(state),
        fps: state.isVideoMode ? state.videoFps.hardwareCaptureFps : null,
      );
      if (isClosed) return;
      await _cameraService.resetAutoFocus();
      await _cameraService.resetAutoExposure();
      final caps = await _cameraService.getManualCapabilities();
      if (isClosed) return;
      emit(
        state.copyWith(
          status: CameraStatus.ready,
          exposureOffset: 0.0,
          minExposureOffset: _cameraService.minExposureOffset,
          maxExposureOffset: _cameraService.maxExposureOffset,
          isAeLocked: false,
          isAfLocked: false,
          isManualFocus: false,
          isManualExposure: false,
          supportsManualFocus: caps.supportsManualFocus,
          supportsManualExposure: caps.supportsManualExposure,
          minIso: caps.minIso,
          maxIso: caps.maxIso,
          minShutterSec: caps.minShutterSec,
          maxShutterSec: caps.maxShutterSec,
          manualIso: caps.currentIso,
          manualShutterSec: caps.currentShutterSec,
          manualFocusPosition: caps.currentLensPosition,
          clearError: true,
        ),
      );
    } catch (e) {
      if (isClosed) return;
      emit(
        state.copyWith(
          status: CameraStatus.error,
          errorMessage: 'Gagal mengganti kamera: $e',
        ),
      );
    }
  }

  Future<void> _onProModeToggled(
    ProModeToggled event,
    Emitter<CameraState> emit,
  ) async {
    final nextPro = !state.isProMode;
    final nextStatus =
        state.status == CameraStatus.saved ? CameraStatus.ready : state.status;

    if (!nextPro) {
      // Returning to clean Auto mode resets EV, unlocks AE/AF, and restores auto MF/ISO/SS.
      emit(
        state.copyWith(
          status: nextStatus,
          isProMode: false,
          exposureOffset: 0.0,
          isAeLocked: false,
          isAfLocked: false,
          isManualFocus: false,
          isManualExposure: false,
          clearError: true,
        ),
      );
      if (_cameraService.isInitialized) {
        await _cameraService.resetAutoFocus();
        await _cameraService.resetAutoExposure();
        await _cameraService.setExposureLocked(false);
        await _cameraService.setFocusLocked(false);
        await _cameraService.setExposureOffset(0.0);
      }
      return;
    }

    final caps = _cameraService.isInitialized
        ? await _cameraService.getManualCapabilities()
        : null;
    if (isClosed) return;
    emit(
      state.copyWith(
        status: nextStatus,
        isProMode: true,
        minExposureOffset: _cameraService.minExposureOffset,
        maxExposureOffset: _cameraService.maxExposureOffset,
        supportsManualFocus: caps?.supportsManualFocus ?? state.supportsManualFocus,
        supportsManualExposure:
            caps?.supportsManualExposure ?? state.supportsManualExposure,
        minIso: caps?.minIso ?? state.minIso,
        maxIso: caps?.maxIso ?? state.maxIso,
        minShutterSec: caps?.minShutterSec ?? state.minShutterSec,
        maxShutterSec: caps?.maxShutterSec ?? state.maxShutterSec,
        manualIso: caps?.currentIso ?? state.manualIso,
        manualShutterSec: caps?.currentShutterSec ?? state.manualShutterSec,
        manualFocusPosition:
            caps?.currentLensPosition ?? state.manualFocusPosition,
        clearError: true,
      ),
    );
  }

  Future<void> _onExposureOffsetChanged(
    ExposureOffsetChanged event,
    Emitter<CameraState> emit,
  ) async {
    final clamped = event.offset
        .clamp(state.minExposureOffset, state.maxExposureOffset)
        .toDouble();
    final snapped = (clamped * 10).round() / 10.0;
    final nextStatus =
        state.status == CameraStatus.saved ? CameraStatus.ready : state.status;
    final wasManualExposure = state.isManualExposure;

    emit(
      state.copyWith(
        status: nextStatus,
        isManualExposure: false,
        exposureOffset: snapped,
        clearError: true,
      ),
    );

    if (_cameraService.isInitialized) {
      if (wasManualExposure) {
        await _cameraService.resetAutoExposure();
      }
      await _cameraService.setExposureOffset(snapped);
    }
  }

  Future<void> _onAeLockToggled(
    AeLockToggled event,
    Emitter<CameraState> emit,
  ) async {
    final nextLocked = !state.isAeLocked;
    final nextStatus =
        state.status == CameraStatus.saved ? CameraStatus.ready : state.status;
    final wasManualExposure = state.isManualExposure;

    emit(
      state.copyWith(
        status: nextStatus,
        isAeLocked: nextLocked,
        isManualExposure: false,
        clearError: true,
      ),
    );

    if (_cameraService.isInitialized) {
      if (wasManualExposure) {
        await _cameraService.resetAutoExposure();
      }
      await _cameraService.setExposureLocked(nextLocked);
    }
  }

  Future<void> _onAfLockToggled(
    AfLockToggled event,
    Emitter<CameraState> emit,
  ) async {
    final nextLocked = !state.isAfLocked;
    final nextStatus =
        state.status == CameraStatus.saved ? CameraStatus.ready : state.status;
    final wasManualFocus = state.isManualFocus;

    emit(
      state.copyWith(
        status: nextStatus,
        isAfLocked: nextLocked,
        isManualFocus: false,
        clearError: true,
      ),
    );

    if (_cameraService.isInitialized) {
      if (wasManualFocus) {
        await _cameraService.resetAutoFocus();
      }
      await _cameraService.setFocusLocked(nextLocked);
    }
  }

  Future<void> _onProControlsReset(
    ProControlsReset event,
    Emitter<CameraState> emit,
  ) async {
    final nextStatus =
        state.status == CameraStatus.saved ? CameraStatus.ready : state.status;

    emit(
      state.copyWith(
        status: nextStatus,
        exposureOffset: 0.0,
        isAeLocked: false,
        isAfLocked: false,
        isManualFocus: false,
        isManualExposure: false,
        clearError: true,
      ),
    );

    if (_cameraService.isInitialized) {
      await _cameraService.resetAutoFocus();
      await _cameraService.resetAutoExposure();
      await _cameraService.setExposureLocked(false);
      await _cameraService.setFocusLocked(false);
      await _cameraService.setExposureOffset(0.0);
    }
  }

  Future<void> _onManualFocusChanged(
    ManualFocusChanged event,
    Emitter<CameraState> emit,
  ) async {
    final clamped = event.position.clamp(0.0, 1.0).toDouble();
    final nextStatus =
        state.status == CameraStatus.saved ? CameraStatus.ready : state.status;

    emit(
      state.copyWith(
        status: nextStatus,
        isManualFocus: true,
        isAfLocked: true,
        manualFocusPosition: clamped,
        clearError: true,
      ),
    );

    if (_cameraService.isInitialized) {
      await _cameraService.setManualFocus(clamped);
    }
  }

  Future<void> _onManualFocusReset(
    ManualFocusReset event,
    Emitter<CameraState> emit,
  ) async {
    final nextStatus =
        state.status == CameraStatus.saved ? CameraStatus.ready : state.status;

    emit(
      state.copyWith(
        status: nextStatus,
        isManualFocus: false,
        isAfLocked: false,
        clearError: true,
      ),
    );

    if (_cameraService.isInitialized) {
      await _cameraService.resetAutoFocus();
      await _cameraService.setFocusLocked(false);
    }
  }

  Future<void> _onManualIsoChanged(
    ManualIsoChanged event,
    Emitter<CameraState> emit,
  ) async {
    final clampedIso = event.iso.clamp(state.minIso, state.maxIso).toDouble();
    final nextStatus =
        state.status == CameraStatus.saved ? CameraStatus.ready : state.status;

    emit(
      state.copyWith(
        status: nextStatus,
        isManualExposure: true,
        isAeLocked: true,
        manualIso: clampedIso,
        clearError: true,
      ),
    );

    if (_cameraService.isInitialized) {
      await _cameraService.setManualExposure(
        iso: clampedIso,
        durationSec: state.manualShutterSec,
      );
    }
  }

  Future<void> _onManualShutterChanged(
    ManualShutterChanged event,
    Emitter<CameraState> emit,
  ) async {
    final clampedDur = event.durationSec
        .clamp(state.minShutterSec, state.maxShutterSec)
        .toDouble();
    final nextStatus =
        state.status == CameraStatus.saved ? CameraStatus.ready : state.status;

    emit(
      state.copyWith(
        status: nextStatus,
        isManualExposure: true,
        isAeLocked: true,
        manualShutterSec: clampedDur,
        clearError: true,
      ),
    );

    if (_cameraService.isInitialized) {
      await _cameraService.setManualExposure(
        iso: state.manualIso,
        durationSec: clampedDur,
      );
    }
  }

  Future<void> _onManualExposureReset(
    ManualExposureReset event,
    Emitter<CameraState> emit,
  ) async {
    final nextStatus =
        state.status == CameraStatus.saved ? CameraStatus.ready : state.status;

    emit(
      state.copyWith(
        status: nextStatus,
        isManualExposure: false,
        isAeLocked: false,
        exposureOffset: 0.0,
        clearError: true,
      ),
    );

    if (_cameraService.isInitialized) {
      await _cameraService.resetAutoExposure();
      await _cameraService.setExposureLocked(false);
      await _cameraService.setExposureOffset(0.0);
    }
  }

  Future<void> _onPhotoCaptured(
    PhotoCaptured event,
    Emitter<CameraState> emit,
  ) async {
    if (!state.canCapture || !_cameraService.isInitialized) return;

    emit(state.copyWith(status: CameraStatus.capturing, clearError: true));
    String? rawPath;
    String? depthPath;
    bool usedDepthCapturer = false;
    Future<void>? restorePreviewFuture;
    final previousPath = state.lastCapturedPhoto?.filePath;
    try {
      final capturedAt = _clock();
      final savedZoom = state.selectedLens.zoomLevel;
      final savedFlash = state.flashMode;
      final savedEv = state.isManualExposure ? 0.0 : state.exposureOffset;
      final savedFocus = _lastFocusPoint;
      final savedResolution = _resolutionForState(state);
      final savedAeLocked = state.isAeLocked;
      final savedAfLocked = state.isAfLocked;
      final savedManualExp = state.isManualExposure;
      final savedManualIso = state.manualIso;
      final savedManualShutter = state.manualShutterSec;

      Future<void> restoreCameraControls() async {
        if (savedManualExp && state.supportsManualExposure) {
          await _cameraService.setManualExposure(
            iso: savedManualIso.clamp(state.minIso, state.maxIso),
            durationSec: savedManualShutter
                .clamp(state.minShutterSec, state.maxShutterSec),
          );
        } else if (savedEv.abs() >= 0.01) {
          await _cameraService.setExposureOffset(savedEv);
        }
        if (savedAeLocked) {
          await _cameraService.setExposureLocked(true);
        }
        if (savedAfLocked) {
          await _cameraService.setFocusLocked(true);
        }
      }

      // Skip hardware depth capture when Manual Focus (MF) or Manual Exposure (ISO/SS)
      // is active so real sensor optics & manual exposure stay 100% faithful to EXIF.
      final shouldUseHardwareDepth = Platform.isIOS &&
          !state.isVideoMode &&
          !state.isManualFocus &&
          !state.isManualExposure &&
          state.activeFilter.apertureFNumber < 7.5 &&
          await _cameraService.hasDepthCamera();

      if (shouldUseHardwareDepth) {
        await _cameraService.dispose();
        final depthResult = await _cameraService.captureDepthPhoto(
          zoom: savedZoom,
          flashMode: savedFlash,
          exposureOffset: savedEv,
          focusPoint: savedFocus,
        );

        // Immediately restore live preview in parallel with GPU bokeh rendering.
        restorePreviewFuture = _cameraService.initialize(
          initialZoom: savedZoom,
          initialFlashMode: savedFlash,
          enableAudio: false,
          resolutionPreset: savedResolution,
        );

        if (depthResult != null) {
          rawPath = depthResult.sourcePath;
          depthPath = depthResult.depthPath;
          usedDepthCapturer = true;
        } else {
          await restorePreviewFuture;
          restorePreviewFuture = null;
          if (isClosed) return;
          await restoreCameraControls();
          rawPath = await _cameraService.takePicture();
        }
      } else {
        rawPath = await _cameraService.takePicture();
      }

      final renderedPath = await _imageProcessor.processFile(
        sourcePath: rawPath,
        filter: state.activeFilter,
        capturedAt: capturedAt,
        disableApertureBokeh: state.isManualFocus,
        depthPath: depthPath,
        focusPointX: _lastFocusPoint?.dx,
        focusPointY: _lastFocusPoint?.dy,
        applyPhysicalOrientation:
            (Platform.isIOS || Platform.isAndroid) && !usedDepthCapturer,
      );
      await _metadataService.writePhotoMetadata(
        filePath: renderedPath,
        rawSourcePath: rawPath,
        camera: state.selectedCamera,
        lens: state.selectedLens,
        film: state.selectedFilm,
        capturedAt: capturedAt,
        exposureBias: savedEv,
        manualIso: savedManualExp ? savedManualIso.round() : null,
        manualShutterSec: savedManualExp ? savedManualShutter : null,
      );
      await _galleryService.saveImage(renderedPath);
      _tryDeleteFile(rawPath);
      if (depthPath != null) _tryDeleteFile(depthPath);
      if (previousPath != null && previousPath != renderedPath) {
        _tryDeleteFile(previousPath);
      }

      if (restorePreviewFuture != null) {
        await restorePreviewFuture;
        if (isClosed) return;
        await restoreCameraControls();
      }

      if (isClosed) return;
      final photo = CapturedPhoto(
        filePath: renderedPath,
        cameraName: state.selectedCamera.name,
        lensName: state.selectedLens.name,
        filmName: state.selectedFilm.name,
        capturedAt: capturedAt,
        savedToGallery: true,
        isVideo: false,
      );

      emit(
        state.copyWith(
          status: CameraStatus.saved,
          lastCapturedPhoto: photo,
          shotCount: state.shotCount + 1,
          clearError: true,
        ),
      );
      // Refresh the 60-item system gallery strip asynchronously so the shutter
      // unlocks immediately after saving.
      add(const GalleryRefreshed());
    } catch (e) {
      if (restorePreviewFuture != null) {
        try {
          await restorePreviewFuture;
          if (!isClosed) {
            if (state.isManualExposure && state.supportsManualExposure) {
              await _cameraService.setManualExposure(
                iso: state.manualIso.clamp(state.minIso, state.maxIso),
                durationSec: state.manualShutterSec
                    .clamp(state.minShutterSec, state.maxShutterSec),
              );
            } else if (!state.isManualExposure &&
                state.exposureOffset.abs() >= 0.01) {
              await _cameraService.setExposureOffset(state.exposureOffset);
            }
            if (state.isAeLocked) {
              await _cameraService.setExposureLocked(true);
            }
            if (state.isAfLocked) {
              await _cameraService.setFocusLocked(true);
            }
          }
        } catch (_) {}
      }
      if (rawPath != null) _tryDeleteFile(rawPath);
      if (depthPath != null) _tryDeleteFile(depthPath);
      if (isClosed) return;
      emit(
        state.copyWith(
          status: _cameraService.isInitialized
              ? CameraStatus.ready
              : CameraStatus.error,
          errorMessage: 'Gagal memproses atau menyimpan foto: $e',
        ),
      );
    }
  }

  Future<void> _onVideoRecordingToggled(
    VideoRecordingToggled event,
    Emitter<CameraState> emit,
  ) async {
    if (!_cameraService.isInitialized) return;

    if (!state.isRecording) {
      if (!state.canCapture) return;
      try {
        _videoStartOrientation = (Platform.isIOS || Platform.isAndroid)
            ? await _cameraService.getDeviceOrientation()
            : 'portraitUp';
        await _cameraService.startVideoRecording();
        if (isClosed) return;
        emit(
          state.copyWith(
            status: CameraStatus.recording,
            recordingStartedAt: _clock(),
            clearError: true,
          ),
        );
      } catch (e) {
        if (isClosed) return;
        emit(
          state.copyWith(
            status: _cameraService.isInitialized
                ? CameraStatus.ready
                : CameraStatus.error,
            errorMessage: 'Gagal mulai merekam video: $e',
          ),
        );
      }
      return;
    }

    // Stop recording, apply native GPU vintage video filter, and auto-save!
    emit(
      state.copyWith(
        status: CameraStatus.processingVideo,
        clearRecordingStart: true,
        clearError: true,
      ),
    );
    String? rawVideoPath;
    final previousPath = state.lastCapturedPhoto?.filePath;
    try {
      final recordedAt = _clock();
      rawVideoPath = await _cameraService.stopVideoRecording();
      final renderedPath = await _videoProcessor.processVideo(
        sourcePath: rawVideoPath,
        filter: state.activeFilter,
        camera: state.selectedCamera,
        lens: state.selectedLens,
        film: state.selectedFilm,
        resolution: state.videoResolution,
        fps: state.videoFps,
        recordedAt: recordedAt,
        captureOrientation: _videoStartOrientation,
      );
      await _galleryService.saveVideo(renderedPath);
      if (renderedPath != rawVideoPath) {
        _tryDeleteFile(rawVideoPath);
      }
      if (previousPath != null && previousPath != renderedPath) {
        _tryDeleteFile(previousPath);
      }

      if (isClosed) return;
      final clip = CapturedPhoto(
        filePath: renderedPath,
        cameraName: state.selectedCamera.name,
        lensName: state.selectedLens.name,
        filmName: state.selectedFilm.name,
        capturedAt: recordedAt,
        savedToGallery: true,
        isVideo: true,
      );

      emit(
        state.copyWith(
          status: CameraStatus.saved,
          lastCapturedPhoto: clip,
          shotCount: state.shotCount + 1,
          clearRecordingStart: true,
          clearError: true,
        ),
      );
      add(const GalleryRefreshed());
    } catch (e) {
      if (rawVideoPath != null) _tryDeleteFile(rawVideoPath);
      if (isClosed) return;
      emit(
        state.copyWith(
          status: _cameraService.isInitialized
              ? CameraStatus.ready
              : CameraStatus.error,
          clearRecordingStart: true,
          errorMessage: 'Gagal memproses atau menyimpan video: $e',
        ),
      );
    }
  }

  Future<void> _onGalleryRefreshed(
    GalleryRefreshed event,
    Emitter<CameraState> emit,
  ) async {
    final recentPhotos = await _safeLoadGallery();
    if (isClosed) return;
    emit(state.copyWith(galleryAssets: recentPhotos));
  }

  void _onGalleryAssetRemoved(
    GalleryAssetRemoved event,
    Emitter<CameraState> emit,
  ) {
    final updated = state.galleryAssets
        .where((asset) => asset.id != event.assetId)
        .toList(growable: false);
    emit(state.copyWith(galleryAssets: updated));
  }

  void _onGalleryAssetsRemoved(
    GalleryAssetsRemoved event,
    Emitter<CameraState> emit,
  ) {
    final removedSet = event.assetIds.toSet();
    final updated = state.galleryAssets
        .where((asset) => !removedSet.contains(asset.id))
        .toList(growable: false);
    emit(state.copyWith(galleryAssets: updated));
  }

  void _onLastCapturedPhotoCleared(
    LastCapturedPhotoCleared event,
    Emitter<CameraState> emit,
  ) {
    emit(state.copyWith(clearLastCapturedPhoto: true));
  }

  Future<void> _onViewfinderFocusLocked(
    ViewfinderFocusLocked event,
    Emitter<CameraState> emit,
  ) async {
    if (!_cameraService.isInitialized) return;
    _lastFocusPoint = event.normalizedPoint;
    final requestId = ++_focusRequestId;
    final nextStatus =
        state.status == CameraStatus.saved ? CameraStatus.ready : state.status;
    final wasManualFocus = state.isManualFocus;
    final wasManualExposure = state.isManualExposure;

    if (wasManualFocus) {
      await _cameraService.resetAutoFocus();
    }
    if (wasManualExposure) {
      await _cameraService.resetAutoExposure();
    }
    if (isClosed || requestId != _focusRequestId) return;

    await _cameraService.setFocusAndExposurePoint(
      event.normalizedPoint,
      focusLocked: false,
      exposureLocked: false,
    );
    // Allow AF/AE hardware a brief moment to settle before locking the point.
    await Future<void>.delayed(const Duration(milliseconds: 280));
    if (isClosed || requestId != _focusRequestId) return;

    await _cameraService.setFocusLocked(true);
    await _cameraService.setExposureLocked(true);
    if (isClosed || requestId != _focusRequestId) return;

    emit(
      state.copyWith(
        status: nextStatus,
        isAfLocked: true,
        isAeLocked: true,
        isManualFocus: false,
        isManualExposure: false,
        clearError: true,
      ),
    );
  }

  Future<void> _onViewfinderFocusUnlocked(
    ViewfinderFocusUnlocked event,
    Emitter<CameraState> emit,
  ) async {
    _focusRequestId++;
    final nextStatus =
        state.status == CameraStatus.saved ? CameraStatus.ready : state.status;
    final wasManualFocus = state.isManualFocus;
    final wasManualExposure = state.isManualExposure;

    emit(
      state.copyWith(
        status: nextStatus,
        isAfLocked: false,
        isAeLocked: false,
        isManualFocus: false,
        isManualExposure: false,
        exposureOffset: 0.0,
        clearError: true,
      ),
    );

    if (!_cameraService.isInitialized) return;
    if (wasManualFocus) {
      await _cameraService.resetAutoFocus();
    }
    if (wasManualExposure) {
      await _cameraService.resetAutoExposure();
    }
    await _cameraService.setFocusLocked(false);
    await _cameraService.setExposureLocked(false);
    await _cameraService.setExposureOffset(0.0);
    if (event.refocusPoint != null) {
      await _cameraService.setFocusAndExposurePoint(
        event.refocusPoint!,
        focusLocked: false,
        exposureLocked: false,
      );
    }
  }

  Future<void> _onGalleryOpened(
    GalleryOpened event,
    Emitter<CameraState> emit,
  ) async {
    try {
      await _galleryService.openGallery();
    } catch (e) {
      if (isClosed) return;
      emit(
        state.copyWith(
          errorMessage: 'Tidak dapat membuka Galeri Photos: $e',
        ),
      );
    }
  }

  static void _tryDeleteFile(String path) {
    try {
      final file = File(path);
      if (file.existsSync()) {
        file.deleteSync();
      }
    } catch (_) {
      // Best-effort temp cleanup.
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
