import 'package:camera/camera.dart';
import 'package:equatable/equatable.dart';
import 'package:photo_manager/photo_manager.dart';

import '../data/vintage_presets.dart';
import '../models/camera_lens.dart';
import '../models/captured_photo.dart';
import '../models/film_stock.dart';
import '../models/filter_config.dart';
import '../models/video_settings.dart';
import '../models/vintage_camera.dart';

enum CameraStatus {
  initial,
  loading,
  ready,
  unavailable,
  capturing,
  recording,
  processingVideo,
  saved,
  error,
}

class CameraState extends Equatable {
  const CameraState({
    this.status = CameraStatus.initial,
    this.captureMode = CaptureMode.photo,
    this.videoResolution = VideoResolution.hd1080,
    this.videoFps = VideoFps.fps30,
    required this.selectedCamera,
    required this.selectedLens,
    required this.selectedFilm,
    this.isDateStampEnabled = false,
    this.flashMode = FlashMode.off,
    this.currentZoom = 1.0,
    this.minZoomLevel = 1.0,
    this.maxZoomLevel = 8.0,
    this.isProMode = false,
    this.exposureOffset = 0.0,
    this.minExposureOffset = -2.0,
    this.maxExposureOffset = 2.0,
    this.isAeLocked = false,
    this.isAfLocked = false,
    this.supportsManualFocus = true,
    this.supportsManualExposure = true,
    this.isManualFocus = false,
    this.manualFocusPosition = 0.5,
    this.isManualExposure = false,
    this.manualIso = 200.0,
    this.manualShutterSec = 1.0 / 125.0,
    this.minIso = 50.0,
    this.maxIso = 3200.0,
    this.minShutterSec = 1.0 / 4000.0,
    this.maxShutterSec = 1.0,
    this.lastCapturedPhoto,
    this.galleryAssets = const <AssetEntity>[],
    this.shotCount = 0,
    this.recordingStartedAt,
    this.errorMessage,
  });

  factory CameraState.initial() {
    const defaultCamera = VintagePresets.canonEos300;
    return CameraState(
      status: CameraStatus.initial,
      captureMode: CaptureMode.photo,
      videoResolution: VideoResolution.hd1080,
      videoFps: VideoFps.fps30,
      selectedCamera: defaultCamera,
      selectedLens: defaultCamera.defaultLens,
      selectedFilm: VintagePresets.eos300Gold,
      isDateStampEnabled: defaultCamera.defaultDateStamp,
      flashMode: FlashMode.off,
    );
  }

  final CameraStatus status;
  final CaptureMode captureMode;
  final VideoResolution videoResolution;
  final VideoFps videoFps;
  final VintageCamera selectedCamera;
  final CameraLens selectedLens;
  final FilmStock selectedFilm;
  final bool isDateStampEnabled;
  final FlashMode flashMode;
  final double currentZoom;
  final double minZoomLevel;
  final double maxZoomLevel;
  final bool isProMode;
  final double exposureOffset;
  final double minExposureOffset;
  final double maxExposureOffset;
  final bool isAeLocked;
  final bool isAfLocked;
  final bool supportsManualFocus;
  final bool supportsManualExposure;
  final bool isManualFocus;
  final double manualFocusPosition;
  final bool isManualExposure;
  final double manualIso;
  final double manualShutterSec;
  final double minIso;
  final double maxIso;
  final double minShutterSec;
  final double maxShutterSec;
  final CapturedPhoto? lastCapturedPhoto;
  final List<AssetEntity> galleryAssets;
  final int shotCount;
  final DateTime? recordingStartedAt;
  final String? errorMessage;

  bool get isVideoMode => captureMode == CaptureMode.video;
  bool get isRecording => status == CameraStatus.recording;
  bool get isBusy =>
      status == CameraStatus.capturing ||
      status == CameraStatus.processingVideo ||
      status == CameraStatus.loading;

  List<VintageCamera> get availableCameras =>
      isVideoMode ? VintagePresets.camcorders : VintagePresets.cameras;

  List<FilmStock> get availableFilms {
    if (isVideoMode) {
      if (selectedCamera.id == VintagePresets.sonyHandycamHi8.id) {
        return const <FilmStock>[
          ...VintagePresets.sonyHi8Films,
          VintagePresets.vhsSpTape,
          VintagePresets.miniDv3Ccd,
          ...VintagePresets.films,
        ];
      }
      if (selectedCamera.id == VintagePresets.panasonicVhsC.id) {
        return const <FilmStock>[
          ...VintagePresets.panasonicVhsCFilms,
          VintagePresets.hi8Tape,
          VintagePresets.miniDv3Ccd,
          ...VintagePresets.films,
        ];
      }
      if (selectedCamera.id == VintagePresets.sonyVx1000.id) {
        return const <FilmStock>[
          ...VintagePresets.sonyVx1000Films,
          VintagePresets.hi8Tape,
          VintagePresets.vhsSpTape,
          ...VintagePresets.films,
        ];
      }
      if (selectedCamera.id == VintagePresets.canonXl1.id) {
        return const <FilmStock>[
          ...VintagePresets.canonXl1Films,
          VintagePresets.miniDv3Ccd,
          VintagePresets.hi8Tape,
          ...VintagePresets.films,
        ];
      }
      if (selectedCamera.id == VintagePresets.super8Cine.id) {
        return const <FilmStock>[
          ...VintagePresets.super8CineFilms,
          VintagePresets.hi8Tape,
          ...VintagePresets.films,
        ];
      }
      return VintagePresets.videoFilms;
    }
    if (selectedCamera.id == VintagePresets.canonEos300.id) {
      return const <FilmStock>[
        ...VintagePresets.canonEos300Films,
        ...VintagePresets.films,
      ];
    }
    if (selectedCamera.id == VintagePresets.nikonFm2n.id) {
      return const <FilmStock>[
        ...VintagePresets.nikonFm2nFilms,
        ...VintagePresets.films,
      ];
    }
    if (selectedCamera.id == VintagePresets.contaxG2.id) {
      return const <FilmStock>[
        ...VintagePresets.contaxG2Films,
        ...VintagePresets.films,
      ];
    }
    if (selectedCamera.id == VintagePresets.contaxT2.id) {
      return const <FilmStock>[
        ...VintagePresets.contaxT2Films,
        ...VintagePresets.films,
      ];
    }
    if (selectedCamera.id == VintagePresets.olympusMjuII.id) {
      return const <FilmStock>[
        ...VintagePresets.olympusMjuIIFilms,
        ...VintagePresets.films,
      ];
    }
    if (selectedCamera.id == VintagePresets.lomoLca.id) {
      return const <FilmStock>[
        ...VintagePresets.lomoLcaFilms,
        ...VintagePresets.films,
      ];
    }
    if (selectedCamera.id == VintagePresets.fujiQuickSnap.id) {
      return const <FilmStock>[
        ...VintagePresets.fujiQuickSnapFilms,
        ...VintagePresets.films,
      ];
    }
    if (selectedCamera.id == VintagePresets.polaroid600.id) {
      return const <FilmStock>[
        ...VintagePresets.polaroid600Films,
        ...VintagePresets.films,
      ];
    }
    if (selectedCamera.id == VintagePresets.holga120n.id) {
      return const <FilmStock>[
        ...VintagePresets.holga120nFilms,
        ...VintagePresets.films,
      ];
    }
    if (selectedCamera.id == VintagePresets.leicaM6.id) {
      return const <FilmStock>[
        ...VintagePresets.leicaM6Films,
        ...VintagePresets.films,
      ];
    }
    return VintagePresets.films;
  }

  List<CameraLens> get availableLenses => selectedCamera.availableLenses;

  bool get canCapture =>
      status == CameraStatus.ready || status == CameraStatus.saved;

  bool get hasPreviewablePhotos =>
      galleryAssets.isNotEmpty || lastCapturedPhoto != null;

  /// Dynamic equivalent focal length (mm) reflecting the current zoom ring angle.
  int get effectiveFocalLengthMm {
    final baseZoom = selectedLens.zoomLevel > 0 ? selectedLens.zoomLevel : 1.0;
    return (selectedLens.focalLengthMm * (currentZoom / baseZoom))
        .round()
        .clamp(8, 2000);
  }

  bool get isZoomedFromLensDefault =>
      (currentZoom - selectedLens.zoomLevel).abs() >= 0.05;

  FilterConfig get activeFilter => FilterConfig.fromGear(
        camera: selectedCamera,
        lens: selectedLens,
        film: selectedFilm,
        showDateStamp: isDateStampEnabled,
      );

  CameraState copyWith({
    CameraStatus? status,
    CaptureMode? captureMode,
    VideoResolution? videoResolution,
    VideoFps? videoFps,
    VintageCamera? selectedCamera,
    CameraLens? selectedLens,
    FilmStock? selectedFilm,
    bool? isDateStampEnabled,
    FlashMode? flashMode,
    double? currentZoom,
    double? minZoomLevel,
    double? maxZoomLevel,
    bool? isProMode,
    double? exposureOffset,
    double? minExposureOffset,
    double? maxExposureOffset,
    bool? isAeLocked,
    bool? isAfLocked,
    bool? supportsManualFocus,
    bool? supportsManualExposure,
    bool? isManualFocus,
    double? manualFocusPosition,
    bool? isManualExposure,
    double? manualIso,
    double? manualShutterSec,
    double? minIso,
    double? maxIso,
    double? minShutterSec,
    double? maxShutterSec,
    CapturedPhoto? lastCapturedPhoto,
    bool clearLastCapturedPhoto = false,
    List<AssetEntity>? galleryAssets,
    int? shotCount,
    DateTime? recordingStartedAt,
    bool clearRecordingStart = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return CameraState(
      status: status ?? this.status,
      captureMode: captureMode ?? this.captureMode,
      videoResolution: videoResolution ?? this.videoResolution,
      videoFps: videoFps ?? this.videoFps,
      selectedCamera: selectedCamera ?? this.selectedCamera,
      selectedLens: selectedLens ?? this.selectedLens,
      selectedFilm: selectedFilm ?? this.selectedFilm,
      isDateStampEnabled: isDateStampEnabled ?? this.isDateStampEnabled,
      flashMode: flashMode ?? this.flashMode,
      currentZoom: currentZoom ?? this.currentZoom,
      minZoomLevel: minZoomLevel ?? this.minZoomLevel,
      maxZoomLevel: maxZoomLevel ?? this.maxZoomLevel,
      isProMode: isProMode ?? this.isProMode,
      exposureOffset: exposureOffset ?? this.exposureOffset,
      minExposureOffset: minExposureOffset ?? this.minExposureOffset,
      maxExposureOffset: maxExposureOffset ?? this.maxExposureOffset,
      isAeLocked: isAeLocked ?? this.isAeLocked,
      isAfLocked: isAfLocked ?? this.isAfLocked,
      supportsManualFocus: supportsManualFocus ?? this.supportsManualFocus,
      supportsManualExposure:
          supportsManualExposure ?? this.supportsManualExposure,
      isManualFocus: isManualFocus ?? this.isManualFocus,
      manualFocusPosition: manualFocusPosition ?? this.manualFocusPosition,
      isManualExposure: isManualExposure ?? this.isManualExposure,
      manualIso: manualIso ?? this.manualIso,
      manualShutterSec: manualShutterSec ?? this.manualShutterSec,
      minIso: minIso ?? this.minIso,
      maxIso: maxIso ?? this.maxIso,
      minShutterSec: minShutterSec ?? this.minShutterSec,
      maxShutterSec: maxShutterSec ?? this.maxShutterSec,
      lastCapturedPhoto: clearLastCapturedPhoto
          ? null
          : (lastCapturedPhoto ?? this.lastCapturedPhoto),
      galleryAssets: galleryAssets ?? this.galleryAssets,
      shotCount: shotCount ?? this.shotCount,
      recordingStartedAt: clearRecordingStart
          ? null
          : (recordingStartedAt ?? this.recordingStartedAt),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        status,
        captureMode,
        videoResolution,
        videoFps,
        selectedCamera,
        selectedLens,
        selectedFilm,
        isDateStampEnabled,
        flashMode,
        currentZoom,
        minZoomLevel,
        maxZoomLevel,
        isProMode,
        exposureOffset,
        minExposureOffset,
        maxExposureOffset,
        isAeLocked,
        isAfLocked,
        supportsManualFocus,
        supportsManualExposure,
        isManualFocus,
        manualFocusPosition,
        isManualExposure,
        manualIso,
        manualShutterSec,
        minIso,
        maxIso,
        minShutterSec,
        maxShutterSec,
        lastCapturedPhoto,
        galleryAssets,
        shotCount,
        recordingStartedAt,
        errorMessage,
      ];
}
