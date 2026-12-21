import 'package:equatable/equatable.dart';

/// Per-hue selective HSL color adjustments (e.g. Leica M6 film negative look).
class SelectiveHslConfig extends Equatable {
  const SelectiveHslConfig({
    this.greenHueShiftDeg = 0.0,
    this.greenSaturationScale = 1.0,
    this.yellowHueShiftDeg = 0.0,
    this.redToOrangeHueShiftDeg = 0.0,
    this.orangeSaturationScale = 1.0,
    this.orangeLuminanceBoost = 0.0,
    this.blueHueShiftDeg = 0.0,
    this.blueSaturationScale = 1.0,
    this.blueLuminanceBoost = 0.0,
    this.vibranceBoost = 0.0,
  });

  /// Authentic Leica M6 moody/gloomy film negative HSL profile:
  /// - Green: +18° toward deep emerald/cyan, -38% saturation (moody earthy foliage)
  /// - Yellow: -12° toward muted warm ochre
  /// - Orange: +6% luminance (clean skin tones without looking sunny)
  /// - Blue: -22% saturation (overcast slate-blue skies)
  static const SelectiveHslConfig leicaM6Daylight = SelectiveHslConfig(
    greenHueShiftDeg: 18.0,
    greenSaturationScale: 0.62,
    yellowHueShiftDeg: -12.0,
    orangeLuminanceBoost: 0.06,
    blueSaturationScale: 0.78,
  );

  /// Leica M6 Night (CineStill 800T tungsten look):
  /// - Green: +15° cyan shift, -22% saturation
  /// - Yellow: -10° warm streetlight amber
  /// - Orange: +8% luminance
  /// - Blue: -8% saturation (keeps cinematic tungsten night blues rich)
  static const SelectiveHslConfig leicaM6Night = SelectiveHslConfig(
    greenHueShiftDeg: 15.0,
    greenSaturationScale: 0.78,
    yellowHueShiftDeg: -10.0,
    orangeLuminanceBoost: 0.08,
    blueSaturationScale: 0.92,
  );

  /// Canon EOS 300 2000s consumer lab film HSL profile:
  /// - Subtle Vibrance (+10%) while calming digital blues (-18%) and foliage greens (-22%)
  /// - Skin tones (Red/Orange): +3° toward warm orange, +5% luminance
  static const SelectiveHslConfig canonEos300 = SelectiveHslConfig(
    greenHueShiftDeg: 8.0,
    greenSaturationScale: 0.78,
    yellowHueShiftDeg: -6.0,
    redToOrangeHueShiftDeg: 3.0,
    orangeLuminanceBoost: 0.05,
    blueSaturationScale: 0.82,
    vibranceBoost: 0.10,
  );

  /// Nikon FM2n + Nikkor AI-S SIC coating HSL profile:
  /// - Greens & Blues shifted slightly toward classic Japanese film cyan/teal
  /// - Rich solid primary saturation (+4%)
  static const SelectiveHslConfig nikonFm2n = SelectiveHslConfig(
    greenHueShiftDeg: 8.0,
    greenSaturationScale: 1.03,
    blueHueShiftDeg: -6.0,
    blueSaturationScale: 1.04,
    vibranceBoost: 0.04,
  );

  /// Contax G2 + Carl Zeiss T* HSL profile:
  /// - Rich, authoritative primary saturation (especially deep Reds & Blues)
  /// - Protected luminous skin tones (Hue +2°, Sat -5%, Lum +8%)
  static const SelectiveHslConfig contaxG2 = SelectiveHslConfig(
    redToOrangeHueShiftDeg: 2.0,
    orangeSaturationScale: 0.95,
    orangeLuminanceBoost: 0.08,
    blueSaturationScale: 1.14,
    greenSaturationScale: 1.06,
    vibranceBoost: 0.08,
  );

  /// Contax T2 + Carl Zeiss Sonnar 38mm f/2.8 HSL profile:
  /// - Rich Zeiss T* color (+5%–10%) without G2's aggressiveness
  /// - Luminous flattering skin tones (Hue +3°, Sat -3%, Lum +10%)
  static const SelectiveHslConfig contaxT2 = SelectiveHslConfig(
    redToOrangeHueShiftDeg: 3.0,
    orangeSaturationScale: 0.97,
    orangeLuminanceBoost: 0.10,
    blueSaturationScale: 1.06,
    greenSaturationScale: 1.04,
    vibranceBoost: 0.06,
  );

  /// Olympus µ[mju:]-II 35mm f/2.8 90s Japanese street film HSL profile:
  /// - Punchy vivid primaries (+8%–12%: red, yellow, blue) with Fuji Superia cyan-green feel
  /// - Raw, candid skin tones (Hue +1°, Luminance +6%)
  static const SelectiveHslConfig olympusMjuII = SelectiveHslConfig(
    greenHueShiftDeg: 6.0,
    greenSaturationScale: 1.08,
    redToOrangeHueShiftDeg: 1.0,
    orangeLuminanceBoost: 0.06,
    blueHueShiftDeg: -3.0,
    blueSaturationScale: 1.12,
    vibranceBoost: 0.10,
  );

  /// Lomo LC-A + Minitar-1 32mm f/2.8 Lomography / Cross-Process HSL profile:
  /// - Hyper-vivid primaries (+20%–30% global saturation)
  /// - Polarizer-like dramatic dark blue/cyan skies (Luminance -15%, Saturation +20%)
  static const SelectiveHslConfig lomoLca = SelectiveHslConfig(
    greenHueShiftDeg: 10.0,
    greenSaturationScale: 1.22,
    redToOrangeHueShiftDeg: -2.0,
    orangeSaturationScale: 1.16,
    blueHueShiftDeg: -6.0,
    blueSaturationScale: 1.20,
    blueLuminanceBoost: -0.15,
    vibranceBoost: 0.22,
  );

  /// Fujifilm QuickSnap 32mm f/10 disposable minilab HSL profile:
  /// - Muted pastel saturation (-10%–15%) while Fuji greens & reds stay recognizable
  /// - Washed-out disposable flash skin tones (Hue -2°, Sat -10%, Lum +12%)
  static const SelectiveHslConfig fujiQuickSnap = SelectiveHslConfig(
    greenHueShiftDeg: 8.0,
    greenSaturationScale: 0.96,
    redToOrangeHueShiftDeg: -2.0,
    orangeSaturationScale: 0.90,
    orangeLuminanceBoost: 0.12,
    blueSaturationScale: 0.84,
    vibranceBoost: -0.10,
  );

  /// Polaroid 600 Instant Chemistry HSL profile:
  /// - Muted pastel saturation (-15%–22%) while keeping retro Orange, Yellow, & Turquoise Blue character
  /// - Blue shifted strongly toward Cyan/Teal (turquoise Polaroid skies)
  static const SelectiveHslConfig polaroid600 = SelectiveHslConfig(
    greenHueShiftDeg: 10.0,
    greenSaturationScale: 0.80,
    yellowHueShiftDeg: -4.0,
    orangeSaturationScale: 0.94,
    orangeLuminanceBoost: 0.08,
    blueHueShiftDeg: -14.0,
    blueSaturationScale: 0.92,
    vibranceBoost: -0.14,
  );

  /// Holga 120N 6x6 Medium Format Lo-Fi HSL profile:
  /// - Rich nostalgic saturation in center (+8%), soft glowing skin tones (Hue +2°, Lum +8%)
  static const SelectiveHslConfig holga120n = SelectiveHslConfig(
    greenHueShiftDeg: 6.0,
    greenSaturationScale: 1.04,
    redToOrangeHueShiftDeg: 2.0,
    orangeLuminanceBoost: 0.08,
    blueSaturationScale: 1.08,
    vibranceBoost: 0.08,
  );

  /// Panasonic VHS-C Palmcorder analog composite HSL profile:
  /// - Medium muted saturation with outdoor skies shifting slightly toward greenish-cyan
  static const SelectiveHslConfig panasonicVhsC = SelectiveHslConfig(
    greenHueShiftDeg: 8.0,
    greenSaturationScale: 0.90,
    blueHueShiftDeg: -12.0,
    blueSaturationScale: 0.88,
    vibranceBoost: -0.08,
  );

  final double greenHueShiftDeg;
  final double greenSaturationScale;
  final double yellowHueShiftDeg;
  final double redToOrangeHueShiftDeg;
  final double orangeSaturationScale;
  final double orangeLuminanceBoost;
  final double blueHueShiftDeg;
  final double blueSaturationScale;
  final double blueLuminanceBoost;
  final double vibranceBoost;

  bool get isIdentity =>
      greenHueShiftDeg == 0.0 &&
      greenSaturationScale == 1.0 &&
      yellowHueShiftDeg == 0.0 &&
      redToOrangeHueShiftDeg == 0.0 &&
      orangeSaturationScale == 1.0 &&
      orangeLuminanceBoost == 0.0 &&
      blueHueShiftDeg == 0.0 &&
      blueSaturationScale == 1.0 &&
      blueLuminanceBoost == 0.0 &&
      vibranceBoost == 0.0;

  @override
  List<Object?> get props => [
        greenHueShiftDeg,
        greenSaturationScale,
        yellowHueShiftDeg,
        redToOrangeHueShiftDeg,
        orangeSaturationScale,
        orangeLuminanceBoost,
        blueHueShiftDeg,
        blueSaturationScale,
        blueLuminanceBoost,
        vibranceBoost,
      ];
}
