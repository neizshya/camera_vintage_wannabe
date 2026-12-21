import 'package:equatable/equatable.dart';

import 'selective_hsl_config.dart';

/// Represents a popular 1990s–2000s analog film stock preset with
/// authentic film chemistry (color matrix, tone curve black/white points,
/// split-toning, selective HSL, halation, and organic grain).
class FilmStock extends Equatable {
  const FilmStock({
    required this.id,
    required this.name,
    required this.iso,
    required this.era,
    required this.description,
    required this.accentColorValue,
    required this.grainIntensity,
    required this.colorMatrix,
    this.shadowLift = 0.08,
    this.highlightCeiling = 0.96,
    this.shadowTintValue = 0xFF1A1714,
    this.highlightTintValue = 0xFFFFF1D6,
    this.highlightTintStrength = 0.16,
    this.contrastStrength = 0.22,
    this.halationStrength = 0.14,
    this.halationColorValue = 0xFFFF682C,
    this.directFlashStrength = 0.0,
    this.lightLeakBoost = 0.0,
    this.curvedBarrelLightLeak = false,
    this.verticalDoorLightLeak = false,
    this.polaroidChemistryArtifacts = false,
    this.roughFilmMaskBorder = false,
    this.letterbox16x9Matte = false,
    this.tapeGlitchIntensity = 0.0,
    this.selectiveHsl,
  });

  final String id;
  final String name;
  final int iso;
  final String era;
  final String description;
  final int accentColorValue;
  final double grainIntensity;
  final List<double> colorMatrix;

  /// Lifts pure digital blacks into matte analog film shadows (0.0–0.30).
  final double shadowLift;

  /// Compresses digital highlight clipping (e.g. 0.94–0.96 for film print ceiling).
  final double highlightCeiling;

  /// Split-tone shadow cast (ARGB) applied to darker luminance values.
  final int shadowTintValue;

  /// Split-tone highlight cast (ARGB) applied to brighter luminance values.
  final int highlightTintValue;
  final double highlightTintStrength;

  /// S-curve tonal contrast (0.0 = flat, 0.5 = punchy slide/B&W).
  final double contrastStrength;

  /// Soft film halation / highlight bloom (0.0–1.0).
  final double halationStrength;

  /// Warm glow color for halation (red-orange for CineStill/color film, white for B&W).
  final int halationColorValue;

  /// On-camera direct flash look (e.g. Contax TLA 200 / T2 / Mju-II overpowered flash).
  final double directFlashStrength;

  /// Optional per-preset aging light leak intensity (e.g. brittle Mju-II barrel seal).
  final double lightLeakBoost;

  /// Renders a thin curved orange/white lens-barrel seal arc instead of broad side burn.
  final bool curvedBarrelLightLeak;

  /// Renders fiery red-orange (#FF2A00–#FF9900) vertical film-door light leaks on frame edges (Lomo LC-A).
  final bool verticalDoorLightLeak;

  /// Adds subtle horizontal roller pressure marks and top-corner blue-white opacification fog (Polaroid 600).
  final bool polaroidChemistryArtifacts;

  /// Adds an authentic rough, slightly asymmetric black 6x6 plastic film-gate mask border (Holga 120N).
  final bool roughFilmMaskBorder;

  /// Adds indie-cinema 16:9 black letterbox bars top & bottom inside a 4:3 frame (Canon XL1).
  final bool letterbox16x9Matte;

  /// Occasional 8mm/VHS magnetic tape tracking static glitch intensity (0.0–1.0).
  final double tapeGlitchIntensity;

  /// Optional per-hue selective HSL grading (e.g., Leica M6 / EOS 300 / Contax G2 profiles).
  final SelectiveHslConfig? selectiveHsl;

  @override
  List<Object?> get props => [
        id,
        name,
        iso,
        era,
        description,
        accentColorValue,
        grainIntensity,
        colorMatrix,
        shadowLift,
        highlightCeiling,
        shadowTintValue,
        highlightTintValue,
        highlightTintStrength,
        contrastStrength,
        halationStrength,
        halationColorValue,
        directFlashStrength,
        lightLeakBoost,
        curvedBarrelLightLeak,
        verticalDoorLightLeak,
        polaroidChemistryArtifacts,
        roughFilmMaskBorder,
        letterbox16x9Matte,
        tapeGlitchIntensity,
        selectiveHsl,
      ];
}
