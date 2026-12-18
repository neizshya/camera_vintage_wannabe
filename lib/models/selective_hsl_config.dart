import 'package:equatable/equatable.dart';

/// Per-hue selective HSL color adjustments (e.g. Leica M6 film negative look).
class SelectiveHslConfig extends Equatable {
  const SelectiveHslConfig({
    this.greenHueShiftDeg = 0.0,
    this.greenSaturationScale = 1.0,
    this.yellowHueShiftDeg = 0.0,
    this.orangeLuminanceBoost = 0.0,
    this.blueSaturationScale = 1.0,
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

  final double greenHueShiftDeg;
  final double greenSaturationScale;
  final double yellowHueShiftDeg;
  final double orangeLuminanceBoost;
  final double blueSaturationScale;

  bool get isIdentity =>
      greenHueShiftDeg == 0.0 &&
      greenSaturationScale == 1.0 &&
      yellowHueShiftDeg == 0.0 &&
      orangeLuminanceBoost == 0.0 &&
      blueSaturationScale == 1.0;

  @override
  List<Object?> get props => [
        greenHueShiftDeg,
        greenSaturationScale,
        yellowHueShiftDeg,
        orangeLuminanceBoost,
        blueSaturationScale,
      ];
}
