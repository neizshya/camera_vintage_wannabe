import 'package:equatable/equatable.dart';

import 'camera_lens.dart';

/// Represents a 1990s–2000s vintage camera body and its compatible lenses.
class VintageCamera extends Equatable {
  const VintageCamera({
    required this.id,
    required this.make,
    required this.name,
    required this.era,
    required this.typeLabel,
    required this.description,
    required this.frameRatio,
    required this.availableLenses,
    this.baseVignette = 0.15,
    this.tunnelVignette = false,
    this.lightLeakIntensity = 0.0,
    this.scanlineIntensity = 0.0,
    this.chromaBleedIntensity = 0.0,
    this.useSonyOsd = false,
    this.usePanasonicOsd = false,
    this.ccdVerticalSmear = false,
    this.frameModeMotionBlur = false,
    this.super8FilmEffects = false,
    this.isCamcorder = false,
    this.hasPolaroidFrame = false,
    this.defaultDateStamp = false,
    this.dateStampColorValue = 0xFFFF5A1F,
    this.colorMatrix = CameraLens.identityColorMatrix,
  });

  final String id;
  final String make;
  final String name;
  final String era;
  final String typeLabel;
  final String description;

  /// Standard long-edge-to-short-edge ratio (e.g., 3/2, 4/3, 1/1).
  final double frameRatio;
  final List<CameraLens> availableLenses;
  final double baseVignette;

  /// Tighter vignette feather (45%–55%) starting closer to center for tunnel effect (Lomo LC-A).
  final bool tunnelVignette;
  final double lightLeakIntensity;
  final double scanlineIntensity;

  /// Analog composite red/orange chroma bleeding & low-light color noise (Hi8 / VHS).
  final double chromaBleedIntensity;

  /// Classic white/green pixel Sony Handycam OSD (SP, battery bar, date/time) in video mode.
  final bool useSonyOsd;

  /// Classic yellow/white black-outlined Panasonic Palmcorder OSD (JAN. 15 1998, SP/SLP) + VHS head-switching jitter.
  final bool usePanasonicOsd;

  /// Early 3CCD vertical bright-light smear streak on clipped specular highlights (Sony DCR-VX1000).
  final bool ccdVerticalSmear;

  /// Canon XL1 progressive Frame Mode subtle temporal motion blur trail (24p/30p cinema feel).
  final bool frameModeMotionBlur;

  /// Kodak Super 8mm celluloid effects: gate weave (±1-2px), exposure flicker (±3%),
  /// chunky 8mm grain, red-orange halation, dust/scratches, and 4:3 overscan sprocket mask.
  final bool super8FilmEffects;
  final bool isCamcorder;
  final bool hasPolaroidFrame;
  final bool defaultDateStamp;

  /// LED quartz date stamp color (e.g. #FF5A1F for EOS 300, #FF6B2B for Contax T2 Data Back).
  final int dateStampColorValue;
  final List<double> colorMatrix;

  /// Portrait viewfinder aspect ratio (width / height).
  double get portraitAspectRatio => 1.0 / frameRatio;

  CameraLens get defaultLens => availableLenses.first;

  bool get hasFixedLens => availableLenses.length == 1;

  @override
  List<Object?> get props => [
        id,
        make,
        name,
        era,
        typeLabel,
        description,
        frameRatio,
        availableLenses,
        baseVignette,
        tunnelVignette,
        lightLeakIntensity,
        scanlineIntensity,
        chromaBleedIntensity,
        useSonyOsd,
        usePanasonicOsd,
        ccdVerticalSmear,
        frameModeMotionBlur,
        super8FilmEffects,
        isCamcorder,
        hasPolaroidFrame,
        defaultDateStamp,
        dateStampColorValue,
        colorMatrix,
      ];
}
