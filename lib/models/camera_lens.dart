import 'package:equatable/equatable.dart';

/// Represents a lens compatible with a specific vintage camera.
class CameraLens extends Equatable {
  const CameraLens({
    required this.id,
    required this.name,
    required this.focalLength,
    required this.description,
    required this.zoomLevel,
    this.make,
    this.focalLengthMm = 35.0,
    this.aperture = 2.8,
    this.vignetteBoost = 0.0,
    this.softness = 0.0,
    this.chromaticAberration = 0.0,
    this.halationBoost = 0.0,
    this.colorMatrix = identityColorMatrix,
  });

  static const List<double> identityColorMatrix = <double>[
    1, 0, 0, 0, 0,
    0, 1, 0, 0, 0,
    0, 0, 1, 0, 0,
    0, 0, 0, 1, 0,
  ];

  final String id;
  final String name;
  final String focalLength;
  final String description;
  final double zoomLevel;
  final String? make;
  final double focalLengthMm;
  final double aperture;
  final double vignetteBoost;
  final double softness;

  /// Subtle radial RGB fringing near frame corners (0.0–1.0).
  final double chromaticAberration;

  /// Extra optical highlight bloom/glow from vintage glass coatings (0.0–1.0).
  final double halationBoost;
  final List<double> colorMatrix;

  @override
  List<Object?> get props => [
        id,
        name,
        focalLength,
        description,
        zoomLevel,
        make,
        focalLengthMm,
        aperture,
        vignetteBoost,
        softness,
        chromaticAberration,
        halationBoost,
        colorMatrix,
      ];
}
