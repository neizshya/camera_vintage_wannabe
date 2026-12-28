import 'package:flutter/services.dart';

import '../models/camera_lens.dart';
import '../models/film_stock.dart';
import '../models/vintage_camera.dart';

/// Bridges Dart with native iOS ImageIO + CoreLocation to embed vintage
/// camera info, lens specs, film ISO/caption, and GPS coordinates into JPEGs.
class MetadataService {
  const MetadataService();

  static const MethodChannel _channel = MethodChannel(
    'com.neizshya.vintagecamera/metadata',
  );

  /// Requests iOS When-In-Use location permission so GPS coordinates are ready
  /// when capturing photos. Fails silently on platforms without the channel.
  Future<void> initializeLocation() async {
    try {
      await _channel.invokeMethod<bool>('requestLocationPermission');
    } on MissingPluginException {
      // No-op in unit tests or non-iOS environments.
    } on PlatformException {
      // Ignore permission errors; photo capture still works without GPS.
    }
  }

  /// Losslessly embeds EXIF camera, lens, ISO, caption, and GPS metadata into
  /// the rendered JPEG at [filePath].
  Future<void> writePhotoMetadata({
    required String filePath,
    required String rawSourcePath,
    required VintageCamera camera,
    required CameraLens lens,
    required FilmStock film,
    required DateTime capturedAt,
    int? effectiveFocalLengthMm,
    double exposureBias = 0.0,
    int? manualIso,
    double? manualShutterSec,
  }) async {
    try {
      await _channel.invokeMethod<bool>('embedExifMetadata', <String, Object>{
        'filePath': filePath,
        'rawSourcePath': rawSourcePath,
        'cameraMake': camera.make,
        'cameraModel': camera.name,
        'lensMake': lens.make ?? camera.make,
        'lensModel': lens.name,
        'focalLengthMm': (effectiveFocalLengthMm ?? lens.focalLengthMm).toDouble(),
        'apertureFNumber': lens.aperture,
        'iso': manualIso ?? film.iso,
        'filmName': film.name,
        'capturedAtMillis': capturedAt.millisecondsSinceEpoch,
        'exposureBias': exposureBias,
        'manualShutterSec': ?manualShutterSec,
      });
    } on MissingPluginException {
      // No-op in unit tests or non-iOS environments.
    } on PlatformException {
      // Never block saving the photo if EXIF injection fails.
    }
  }
}
