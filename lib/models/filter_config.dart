import 'package:equatable/equatable.dart';

import 'camera_lens.dart';
import 'film_stock.dart';
import 'selective_hsl_config.dart';
import 'vintage_camera.dart';

/// Combined visual & optical configuration generated from camera + lens + film.
class FilterConfig extends Equatable {
  const FilterConfig({
    required this.colorMatrix,
    required this.vignetteIntensity,
    this.tunnelVignette = false,
    required this.grainIntensity,
    required this.lightLeakIntensity,
    this.curvedBarrelLightLeak = false,
    this.verticalDoorLightLeak = false,
    this.polaroidChemistryArtifacts = false,
    this.roughFilmMaskBorder = false,
    this.letterbox16x9Matte = false,
    required this.scanlineIntensity,
    this.chromaBleedIntensity = 0.0,
    this.tapeGlitchIntensity = 0.0,
    this.useSonyOsd = false,
    this.usePanasonicOsd = false,
    this.ccdVerticalSmear = false,
    this.frameModeMotionBlur = false,
    this.super8FilmEffects = false,
    required this.softness,
    this.ortonGlowStrength = 0.0,
    required this.clarityBoost,
    required this.centerWeightedSharpness,
    this.smearyCornerStrength = 0.0,
    this.holgaSweetSpotOptics = false,
    required this.chromaticAberration,
    required this.sicFlareStrength,
    required this.barrelDistortion,
    required this.shadowLift,
    required this.highlightCeiling,
    required this.shadowTintValue,
    required this.highlightTintValue,
    required this.highlightTintStrength,
    required this.contrastStrength,
    required this.halationStrength,
    required this.halationColorValue,
    required this.directFlashStrength,
    this.selectiveHsl,
    required this.portraitAspectRatio,
    required this.zoomLevel,
    required this.hasPolaroidFrame,
    required this.showDateStamp,
    this.dateStampColorValue = 0xFFFF5A1F,
    this.apertureFNumber = 2.8,
    this.focalLengthMm = 35.0,
    this.bokehStyle = 'smooth',
  });

  factory FilterConfig.fromGear({
    required VintageCamera camera,
    required CameraLens lens,
    required FilmStock film,
    required bool showDateStamp,
  }) {
    final lensAndCamera = multiplyColorMatrices(
      camera.colorMatrix,
      lens.colorMatrix,
    );
    final combinedMatrix = multiplyColorMatrices(
      film.colorMatrix,
      lensAndCamera,
    );

    final polaroidFadeBoost =
        (camera.hasPolaroidFrame && film.shadowLift < 0.085) ? 0.04 : 0.0;

    return FilterConfig(
      colorMatrix: combinedMatrix,
      vignetteIntensity: (camera.baseVignette + lens.vignetteBoost)
          .clamp(0.0, 0.9)
          .toDouble(),
      tunnelVignette: camera.tunnelVignette,
      grainIntensity: film.grainIntensity.clamp(0.0, 1.0).toDouble(),
      lightLeakIntensity: (camera.lightLeakIntensity + film.lightLeakBoost)
          .clamp(0.0, 1.0)
          .toDouble(),
      curvedBarrelLightLeak: film.curvedBarrelLightLeak,
      verticalDoorLightLeak: film.verticalDoorLightLeak,
      polaroidChemistryArtifacts: film.polaroidChemistryArtifacts,
      roughFilmMaskBorder: film.roughFilmMaskBorder,
      letterbox16x9Matte: film.letterbox16x9Matte,
      scanlineIntensity: camera.scanlineIntensity.clamp(0.0, 1.0).toDouble(),
      chromaBleedIntensity:
          camera.chromaBleedIntensity.clamp(0.0, 1.0).toDouble(),
      tapeGlitchIntensity:
          film.tapeGlitchIntensity.clamp(0.0, 1.0).toDouble(),
      useSonyOsd: camera.useSonyOsd,
      usePanasonicOsd: camera.usePanasonicOsd,
      ccdVerticalSmear: camera.ccdVerticalSmear,
      frameModeMotionBlur: camera.frameModeMotionBlur,
      super8FilmEffects: camera.super8FilmEffects,
      softness: lens.softness.clamp(0.0, 1.0).toDouble(),
      ortonGlowStrength: lens.ortonGlowStrength.clamp(0.0, 0.4).toDouble(),
      clarityBoost: lens.clarityBoost.clamp(0.0, 0.5).toDouble(),
      centerWeightedSharpness: lens.centerWeightedSharpness,
      smearyCornerStrength: lens.smearyCornerStrength.clamp(0.0, 1.0).toDouble(),
      holgaSweetSpotOptics: lens.holgaSweetSpotOptics,
      chromaticAberration: lens.chromaticAberration.clamp(0.0, 1.0).toDouble(),
      sicFlareStrength: lens.sicFlareStrength.clamp(0.0, 1.0).toDouble(),
      barrelDistortion: lens.barrelDistortion.clamp(0.0, 0.50).toDouble(),
      shadowLift:
          (film.shadowLift + polaroidFadeBoost).clamp(0.0, 0.32).toDouble(),
      highlightCeiling: film.highlightCeiling.clamp(0.85, 1.0).toDouble(),
      shadowTintValue: film.shadowTintValue,
      highlightTintValue: film.highlightTintValue,
      highlightTintStrength: film.highlightTintStrength.clamp(0.0, 0.6).toDouble(),
      contrastStrength: film.contrastStrength.clamp(0.0, 0.7).toDouble(),
      halationStrength: (film.halationStrength + lens.halationBoost)
          .clamp(0.0, 1.0)
          .toDouble(),
      halationColorValue: film.halationColorValue,
      directFlashStrength: film.directFlashStrength.clamp(0.0, 1.0).toDouble(),
      selectiveHsl: film.selectiveHsl,
      portraitAspectRatio: camera.portraitAspectRatio,
      zoomLevel: lens.zoomLevel.clamp(1.0, 10.0).toDouble(),
      hasPolaroidFrame: camera.hasPolaroidFrame,
      showDateStamp: showDateStamp,
      dateStampColorValue: camera.dateStampColorValue,
      apertureFNumber: lens.aperture.clamp(1.0, 22.0).toDouble(),
      focalLengthMm: lens.focalLengthMm.clamp(8.0, 500.0).toDouble(),
      bokehStyle: switch (camera.id) {
        'nikon_fm2n' => 'heptagonal',
        'contax_g2' || 'contax_t2' => 'zeiss_disc',
        _ => 'smooth',
      },
    );
  }

  final List<double> colorMatrix;
  final double vignetteIntensity;
  final bool tunnelVignette;
  final double grainIntensity;
  final double lightLeakIntensity;
  final bool curvedBarrelLightLeak;
  final bool verticalDoorLightLeak;
  final bool polaroidChemistryArtifacts;
  final bool roughFilmMaskBorder;
  final bool letterbox16x9Matte;
  final double scanlineIntensity;
  final double chromaBleedIntensity;
  final double tapeGlitchIntensity;
  final bool useSonyOsd;
  final bool usePanasonicOsd;
  final bool ccdVerticalSmear;
  final bool frameModeMotionBlur;
  final bool super8FilmEffects;
  final double softness;
  final double ortonGlowStrength;
  final double clarityBoost;
  final bool centerWeightedSharpness;
  final double smearyCornerStrength;
  final bool holgaSweetSpotOptics;
  final double chromaticAberration;
  final double sicFlareStrength;
  final double barrelDistortion;
  final double shadowLift;
  final double highlightCeiling;
  final int shadowTintValue;
  final int highlightTintValue;
  final double highlightTintStrength;
  final double contrastStrength;
  final double halationStrength;
  final int halationColorValue;
  final double directFlashStrength;
  final SelectiveHslConfig? selectiveHsl;
  final double portraitAspectRatio;
  final double zoomLevel;
  final bool hasPolaroidFrame;
  final bool showDateStamp;
  final int dateStampColorValue;
  final double apertureFNumber;
  final double focalLengthMm;
  final String bokehStyle;

  /// Composes two 4x5 Flutter color matrices (applies [b] first, then [a]).
  static List<double> multiplyColorMatrices(List<double> a, List<double> b) {
    assert(a.length == 20 && b.length == 20, 'Color matrices must have 20 values');
    final result = List<double>.filled(20, 0.0);

    for (var row = 0; row < 4; row++) {
      final rowOffset = row * 5;
      for (var col = 0; col < 4; col++) {
        var sum = 0.0;
        for (var k = 0; k < 4; k++) {
          sum += a[rowOffset + k] * b[k * 5 + col];
        }
        result[rowOffset + col] = sum;
      }

      var bias = a[rowOffset + 4];
      for (var k = 0; k < 4; k++) {
        bias += a[rowOffset + k] * b[k * 5 + 4];
      }
      result[rowOffset + 4] = bias;
    }

    return result;
  }

  @override
  List<Object?> get props => [
        colorMatrix,
        vignetteIntensity,
        tunnelVignette,
        grainIntensity,
        lightLeakIntensity,
        curvedBarrelLightLeak,
        verticalDoorLightLeak,
        polaroidChemistryArtifacts,
        roughFilmMaskBorder,
        letterbox16x9Matte,
        scanlineIntensity,
        chromaBleedIntensity,
        tapeGlitchIntensity,
        useSonyOsd,
        usePanasonicOsd,
        ccdVerticalSmear,
        frameModeMotionBlur,
        super8FilmEffects,
        softness,
        ortonGlowStrength,
        clarityBoost,
        centerWeightedSharpness,
        smearyCornerStrength,
        holgaSweetSpotOptics,
        chromaticAberration,
        sicFlareStrength,
        barrelDistortion,
        shadowLift,
        highlightCeiling,
        shadowTintValue,
        highlightTintValue,
        highlightTintStrength,
        contrastStrength,
        halationStrength,
        halationColorValue,
        directFlashStrength,
        selectiveHsl,
        portraitAspectRatio,
        zoomLevel,
        hasPolaroidFrame,
        showDateStamp,
        dateStampColorValue,
        apertureFNumber,
        focalLengthMm,
        bokehStyle,
      ];
}
