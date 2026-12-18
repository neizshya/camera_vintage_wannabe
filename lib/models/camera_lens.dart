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
    this.clarityBoost = 0.0,
    this.centerWeightedSharpness = false,
    this.smearyCornerStrength = 0.0,
    this.holgaSweetSpotOptics = false,
    this.chromaticAberration = 0.0,
    this.halationBoost = 0.0,
    this.ortonGlowStrength = 0.0,
    this.sicFlareStrength = 0.0,
    this.barrelDistortion = 0.0,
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

  /// Local micro-contrast / clarity boost (e.g. +10% for Nikkor AI-S glass optics).
  final double clarityBoost;

  /// Sharp center (+8%) with gently softened outer corners (-10%), e.g. Contax T2 Sonnar 38mm.
  final bool centerWeightedSharpness;

  /// Sharp center (+12%) with field-curvature smeary corners & contrast drop in outermost 20%
  /// (e.g. Olympus µ[mju:]-II 35mm f/2.8 wide-open).
  final double smearyCornerStrength;

  /// Holga 120N 60mm f/8 plastic optics: crisp 30% center sweet spot with heavy
  /// radial/zoom blur (-30% to -45%) & color shift toward extreme dark corners.
  final bool holgaSweetSpotOptics;

  /// Subtle radial RGB fringing near frame corners (0.0–1.0).
  final double chromaticAberration;

  /// Extra optical highlight bloom/glow from vintage glass coatings (0.0–1.0).
  final double halationBoost;

  /// Whole-frame soft Orton / diffusion glow (e.g. 0.10–0.15 for Polaroid 600 plastic lens).
  final double ortonGlowStrength;

  /// Subtle emerald/magenta coating ghost flare when facing strong light sources.
  final double sicFlareStrength;

  /// Subtle wide-angle convex barrel distortion (e.g. 0.015 = +1.5% on 28mm kit lens).
  final double barrelDistortion;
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
        clarityBoost,
        centerWeightedSharpness,
        smearyCornerStrength,
        holgaSweetSpotOptics,
        chromaticAberration,
        halationBoost,
        ortonGlowStrength,
        sicFlareStrength,
        barrelDistortion,
        colorMatrix,
      ];
}
