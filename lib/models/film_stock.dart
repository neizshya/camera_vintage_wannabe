import 'package:equatable/equatable.dart';

/// Represents a popular 1990s–2000s analog film stock preset with
/// authentic film chemistry (color matrix, shadow lift, split-toning,
/// contrast S-curve, halation, and organic grain).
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
    this.shadowLift = 0.10,
    this.shadowTintValue = 0xFF1A1714,
    this.highlightTintValue = 0xFFFFF1D6,
    this.highlightTintStrength = 0.16,
    this.contrastStrength = 0.22,
    this.halationStrength = 0.14,
    this.halationColorValue = 0xFFFF682C,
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
        shadowTintValue,
        highlightTintValue,
        highlightTintStrength,
        contrastStrength,
        halationStrength,
        halationColorValue,
      ];
}
