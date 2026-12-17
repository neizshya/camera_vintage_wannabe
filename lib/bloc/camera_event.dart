import 'package:equatable/equatable.dart';

import '../models/camera_lens.dart';
import '../models/film_stock.dart';
import '../models/vintage_camera.dart';

sealed class CameraEvent extends Equatable {
  const CameraEvent();

  @override
  List<Object?> get props => [];
}

final class CameraInitialized extends CameraEvent {
  const CameraInitialized();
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

final class PhotoCaptured extends CameraEvent {
  const PhotoCaptured();
}

final class GalleryOpened extends CameraEvent {
  const GalleryOpened();
}

final class GalleryRefreshed extends CameraEvent {
  const GalleryRefreshed();
}
