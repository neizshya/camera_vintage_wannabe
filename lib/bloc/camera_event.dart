import 'dart:ui';

import 'package:equatable/equatable.dart';

import '../models/camera_lens.dart';
import '../models/captured_photo.dart';
import '../models/film_stock.dart';
import '../models/video_settings.dart';
import '../models/vintage_camera.dart';

sealed class CameraEvent extends Equatable {
  const CameraEvent();

  @override
  List<Object?> get props => [];
}

final class CameraInitialized extends CameraEvent {
  const CameraInitialized();
}

final class CameraResumed extends CameraEvent {
  const CameraResumed();
}

final class CaptureModeChanged extends CameraEvent {
  const CaptureModeChanged(this.mode);

  final CaptureMode mode;

  @override
  List<Object?> get props => [mode];
}

final class VideoResolutionSelected extends CameraEvent {
  const VideoResolutionSelected(this.resolution);

  final VideoResolution resolution;

  @override
  List<Object?> get props => [resolution];
}

final class VideoFpsSelected extends CameraEvent {
  const VideoFpsSelected(this.fps);

  final VideoFps fps;

  @override
  List<Object?> get props => [fps];
}

final class VintageCameraSelected extends CameraEvent {
  const VintageCameraSelected(this.camera);

  final VintageCamera camera;

  @override
  List<Object?> get props => [camera];
}

final class LensSelected extends CameraEvent {
  const LensSelected(this.lens);

  final CameraLens lens;

  @override
  List<Object?> get props => [lens];
}

final class FilmSelected extends CameraEvent {
  const FilmSelected(this.film);

  final FilmStock film;

  @override
  List<Object?> get props => [film];
}

final class DateStampToggled extends CameraEvent {
  const DateStampToggled();
}

final class FlashToggled extends CameraEvent {
  const FlashToggled();
}

final class CameraSwitched extends CameraEvent {
  const CameraSwitched();
}

final class ProModeToggled extends CameraEvent {
  const ProModeToggled();
}

final class ExposureOffsetChanged extends CameraEvent {
  const ExposureOffsetChanged(this.offset);

  final double offset;

  @override
  List<Object?> get props => [offset];
}

final class AeLockToggled extends CameraEvent {
  const AeLockToggled();
}

final class AfLockToggled extends CameraEvent {
  const AfLockToggled();
}

final class ProControlsReset extends CameraEvent {
  const ProControlsReset();
}

final class ManualFocusChanged extends CameraEvent {
  const ManualFocusChanged(this.position);

  final double position;

  @override
  List<Object?> get props => [position];
}

final class ManualFocusReset extends CameraEvent {
  const ManualFocusReset();
}

final class ManualIsoChanged extends CameraEvent {
  const ManualIsoChanged(this.iso);

  final double iso;

  @override
  List<Object?> get props => [iso];
}

final class ManualShutterChanged extends CameraEvent {
  const ManualShutterChanged(this.durationSec);

  final double durationSec;

  @override
  List<Object?> get props => [durationSec];
}

final class ManualExposureReset extends CameraEvent {
  const ManualExposureReset();
}

final class PhotoCaptured extends CameraEvent {
  const PhotoCaptured();
}

final class VideoRecordingToggled extends CameraEvent {
  const VideoRecordingToggled();
}

final class GalleryOpened extends CameraEvent {
  const GalleryOpened();
}

final class GalleryRefreshed extends CameraEvent {
  const GalleryRefreshed();
}

final class GalleryAssetRemoved extends CameraEvent {
  const GalleryAssetRemoved(this.assetId);

  final String assetId;

  @override
  List<Object?> get props => [assetId];
}

final class GalleryAssetsRemoved extends CameraEvent {
  const GalleryAssetsRemoved(this.assetIds);

  final List<String> assetIds;

  @override
  List<Object?> get props => [assetIds];
}

final class LastCapturedPhotoCleared extends CameraEvent {
  const LastCapturedPhotoCleared();
}

final class ViewfinderFocusLocked extends CameraEvent {
  const ViewfinderFocusLocked(this.normalizedPoint);

  final Offset normalizedPoint;

  @override
  List<Object?> get props => [normalizedPoint];
}

final class ViewfinderFocusUnlocked extends CameraEvent {
  const ViewfinderFocusUnlocked({this.refocusPoint});

  final Offset? refocusPoint;

  @override
  List<Object?> get props => [refocusPoint];
}

final class PhotoSavedInBackground extends CameraEvent {
  const PhotoSavedInBackground({
    required this.photo,
    required this.previousFilePath,
  });

  final CapturedPhoto photo;
  final String? previousFilePath;

  @override
  List<Object?> get props => [photo, previousFilePath];
}

final class PhotoProcessingFailedInBackground extends CameraEvent {
  const PhotoProcessingFailedInBackground(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}
