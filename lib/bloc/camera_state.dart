import 'package:camera/camera.dart';
import 'package:equatable/equatable.dart';
import 'package:photo_manager/photo_manager.dart';

import '../data/vintage_presets.dart';
import '../models/camera_lens.dart';
import '../models/captured_photo.dart';
import '../models/film_stock.dart';
import '../models/filter_config.dart';
import '../models/vintage_camera.dart';

enum CameraStatus {
  initial,
  loading,
  ready,
  unavailable,
  capturing,
  saved,
  error,
}

class CameraState extends Equatable {
  const CameraState({
    this.status = CameraStatus.initial,
    required this.selectedCamera,
    required this.selectedLens,
    required this.selectedFilm,
    this.isDateStampEnabled = false,
    this.flashMode = FlashMode.off,
    this.lastCapturedPhoto,
    this.galleryAssets = const <AssetEntity>[],
    this.shotCount = 0,
    this.errorMessage,
  });

  factory CameraState.initial() {
    const defaultCamera = VintagePresets.canonEos300;
    return CameraState(
      status: CameraStatus.initial,
      selectedCamera: defaultCamera,
      selectedLens: defaultCamera.defaultLens,
      selectedFilm: VintagePresets.kodakGold200,
      isDateStampEnabled: defaultCamera.defaultDateStamp,
      flashMode: FlashMode.off,
    );
  }

  final CameraStatus status;
  final VintageCamera selectedCamera;
  final CameraLens selectedLens;
  final FilmStock selectedFilm;
  final bool isDateStampEnabled;
  final FlashMode flashMode;
  final CapturedPhoto? lastCapturedPhoto;
  final List<AssetEntity> galleryAssets;
  final int shotCount;
  final String? errorMessage;

  List<CameraLens> get availableLenses => selectedCamera.availableLenses;

  bool get canCapture =>
      status == CameraStatus.ready || status == CameraStatus.saved;

  bool get hasPreviewablePhotos =>
      galleryAssets.isNotEmpty || lastCapturedPhoto != null;

  FilterConfig get activeFilter => FilterConfig.fromGear(
        camera: selectedCamera,
        lens: selectedLens,
        film: selectedFilm,
        showDateStamp: isDateStampEnabled,
      );

  CameraState copyWith({
    CameraStatus? status,
    VintageCamera? selectedCamera,
    CameraLens? selectedLens,
    FilmStock? selectedFilm,
    bool? isDateStampEnabled,
    FlashMode? flashMode,
    CapturedPhoto? lastCapturedPhoto,
    List<AssetEntity>? galleryAssets,
    int? shotCount,
    String? errorMessage,
    bool clearError = false,
  }) {
    return CameraState(
      status: status ?? this.status,
      selectedCamera: selectedCamera ?? this.selectedCamera,
      selectedLens: selectedLens ?? this.selectedLens,
      selectedFilm: selectedFilm ?? this.selectedFilm,
      isDateStampEnabled: isDateStampEnabled ?? this.isDateStampEnabled,
      flashMode: flashMode ?? this.flashMode,
      lastCapturedPhoto: lastCapturedPhoto ?? this.lastCapturedPhoto,
      galleryAssets: galleryAssets ?? this.galleryAssets,
      shotCount: shotCount ?? this.shotCount,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        status,
        selectedCamera,
        selectedLens,
        selectedFilm,
        isDateStampEnabled,
        flashMode,
        lastCapturedPhoto,
        galleryAssets,
        shotCount,
        errorMessage,
      ];
}
