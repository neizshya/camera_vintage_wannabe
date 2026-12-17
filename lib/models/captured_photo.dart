import 'package:equatable/equatable.dart';

/// Metadata for the latest photo captured and saved to iOS Photos.
class CapturedPhoto extends Equatable {
  const CapturedPhoto({
    required this.filePath,
    required this.cameraName,
    required this.lensName,
    required this.filmName,
    required this.capturedAt,
    this.savedToGallery = true,
  });

  final String filePath;
  final String cameraName;
  final String lensName;
  final String filmName;
  final DateTime capturedAt;
  final bool savedToGallery;

  String get gearSummary => '$cameraName • $lensName • $filmName';

  @override
  List<Object?> get props => [
        filePath,
        cameraName,
        lensName,
        filmName,
        capturedAt,
        savedToGallery,
      ];
}
