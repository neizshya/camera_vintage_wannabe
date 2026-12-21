import 'package:flutter_test/flutter_test.dart';
import 'package:vintage_camera/data/vintage_presets.dart';
import 'package:vintage_camera/models/camera_lens.dart';
import 'package:vintage_camera/models/filter_config.dart';
import 'package:vintage_camera/models/video_settings.dart';

void main() {
  group('VintagePresets & FilterConfig', () {
    test('every 90s-00s camera and camcorder has valid lenses and matrices', () {
      expect(VintagePresets.cameras.length, 10);
      expect(VintagePresets.camcorders.length, 5);
      expect(VintagePresets.films.length, 12);
      expect(VintagePresets.videoFilms.length, 15);

      for (final camera in [
        ...VintagePresets.cameras,
        ...VintagePresets.camcorders,
      ]) {
        expect(camera.availableLenses, isNotEmpty);
        expect(camera.colorMatrix.length, 20);
        expect(camera.portraitAspectRatio, greaterThan(0));
        expect(camera.scanlineIntensity, inInclusiveRange(0.0, 1.0));

        for (final lens in camera.availableLenses) {
          expect(lens.colorMatrix.length, 20);
          expect(lens.zoomLevel, greaterThanOrEqualTo(1.0));
        }
      }

      for (final film in VintagePresets.videoFilms) {
        expect(film.colorMatrix.length, 20);
        expect(film.grainIntensity, inInclusiveRange(0.0, 1.0));
      }
    });

    test('fixed-lens cameras report hasFixedLens accurately', () {
      expect(VintagePresets.olympusMjuII.hasFixedLens, isTrue);
      expect(VintagePresets.contaxT2.hasFixedLens, isTrue);
      expect(VintagePresets.lomoLca.hasFixedLens, isTrue);
      expect(VintagePresets.fujiQuickSnap.hasFixedLens, isTrue);
      expect(VintagePresets.canonEos300.hasFixedLens, isFalse);
      expect(VintagePresets.nikonFm2n.hasFixedLens, isFalse);
      expect(VintagePresets.contaxG2.hasFixedLens, isFalse);
      expect(VintagePresets.leicaM6.hasFixedLens, isFalse);
      expect(VintagePresets.polaroid600.hasFixedLens, isFalse);
      expect(VintagePresets.holga120n.hasFixedLens, isFalse);
    });

    test('multiplyColorMatrices preserves identity and composes offsets', () {
      final identity = CameraLens.identityColorMatrix;
      final composed = FilterConfig.multiplyColorMatrices(
        VintagePresets.kodakGold200.colorMatrix,
        identity,
      );
      expect(composed, VintagePresets.kodakGold200.colorMatrix);

      const scaleByTwo = <double>[
        2, 0, 0, 0, 5,
        0, 2, 0, 0, 5,
        0, 0, 2, 0, 5,
        0, 0, 0, 1, 0,
      ];
      const addTen = <double>[
        1, 0, 0, 0, 10,
        0, 1, 0, 0, 10,
        0, 0, 1, 0, 10,
        0, 0, 0, 1, 0,
      ];
      // Applies addTen first (x + 10), then scaleByTwo (2*(x+10) + 5 = 2x + 25).
      final result = FilterConfig.multiplyColorMatrices(scaleByTwo, addTen);
      expect(result[0], 2.0);
      expect(result[4], 25.0);
      expect(result[9], 25.0);
      expect(result[14], 25.0);
    });

    test('FilterConfig.fromGear clamps values safely and combines gear', () {
      final config = FilterConfig.fromGear(
        camera: VintagePresets.fujiQuickSnap,
        lens: VintagePresets.fujiQuickSnap.defaultLens,
        film: VintagePresets.ilfordHp5Plus,
        showDateStamp: true,
      );

      expect(config.colorMatrix.length, 20);
      expect(config.vignetteIntensity, inInclusiveRange(0.0, 0.9));
      expect(config.grainIntensity, inInclusiveRange(0.0, 1.0));
      expect(config.lightLeakIntensity, greaterThan(0));
      expect(config.portraitAspectRatio, closeTo(3 / 4, 0.001));
      expect(config.showDateStamp, isTrue);
    });

    test('Sony Handycam Hi8 config matches 4:3, 400 TVL softness, chroma bleed, bloom, OSD, and 20x zoom', () {
      final hi8Config = FilterConfig.fromGear(
        camera: VintagePresets.sonyHandycamHi8,
        lens: VintagePresets.sonyHandycamHi8.defaultLens,
        film: VintagePresets.hi8Tape,
        showDateStamp: true,
      );
      final lpConfig = FilterConfig.fromGear(
        camera: VintagePresets.sonyHandycamHi8,
        lens: VintagePresets.sonyHandycamHi8.availableLenses.last, // 20x Optical
        film: VintagePresets.hi8TrackingLp,
        showDateStamp: true,
      );

      expect(hi8Config.portraitAspectRatio, closeTo(3 / 4, 0.001));
      expect(hi8Config.useSonyOsd, isTrue);
      expect(hi8Config.chromaBleedIntensity, greaterThanOrEqualTo(0.40));
      expect(hi8Config.scanlineIntensity, greaterThanOrEqualTo(0.25));
      expect(hi8Config.softness, greaterThanOrEqualTo(0.30));
      expect(hi8Config.halationStrength, greaterThanOrEqualTo(0.45));
      expect(hi8Config.contrastStrength, lessThanOrEqualTo(0.10));
      expect(hi8Config.shadowLift, greaterThanOrEqualTo(0.14));
      expect(hi8Config.tapeGlitchIntensity, greaterThan(0.20));
      expect(lpConfig.tapeGlitchIntensity, greaterThan(hi8Config.tapeGlitchIntensity));
      expect(lpConfig.zoomLevel, greaterThanOrEqualTo(5.0));
    });

    test('Panasonic VHS-C config matches 240 TVL softness, 10-15% black lift, chroma bleed, CA, and Panasonic OSD', () {
      final spConfig = FilterConfig.fromGear(
        camera: VintagePresets.panasonicVhsC,
        lens: VintagePresets.panasonicVhsC.defaultLens, // Palmcorder 32mm
        film: VintagePresets.vhsSpTape,
        showDateStamp: true,
      );
      final slpZoomConfig = FilterConfig.fromGear(
        camera: VintagePresets.panasonicVhsC,
        lens: VintagePresets.panasonicVhsC.availableLenses.last, // Palmcorder 12x
        film: VintagePresets.vhsSlpTape,
        showDateStamp: true,
      );

      expect(spConfig.portraitAspectRatio, closeTo(3 / 4, 0.001));
      expect(spConfig.usePanasonicOsd, isTrue);
      expect(spConfig.useSonyOsd, isFalse);
      expect(spConfig.shadowLift, inInclusiveRange(0.10, 0.15));
      expect(spConfig.softness, greaterThanOrEqualTo(0.60));
      expect(spConfig.chromaBleedIntensity, greaterThanOrEqualTo(0.70));
      expect(spConfig.scanlineIntensity, greaterThanOrEqualTo(0.40));
      expect(spConfig.chromaticAberration, greaterThanOrEqualTo(0.45));
      expect(spConfig.halationStrength, greaterThanOrEqualTo(0.60));
      expect(slpZoomConfig.vignetteIntensity, greaterThan(spConfig.vignetteIntensity));
      expect(slpZoomConfig.grainIntensity, greaterThan(spConfig.grainIntensity));
      expect(slpZoomConfig.tapeGlitchIntensity, greaterThan(spConfig.tapeGlitchIntensity));
    });

    test('Sony DCR-VX1000 config matches 3CCD deep blacks, Unsharp Mask, CCD smear, and MK1 +40% fisheye', () {
      final mk1Config = FilterConfig.fromGear(
        camera: VintagePresets.sonyVx1000,
        lens: VintagePresets.sonyVx1000.defaultLens, // Century MK1 Fisheye
        film: VintagePresets.miniDv3Ccd,
        showDateStamp: VintagePresets.sonyVx1000.defaultDateStamp,
      );
      final stdConfig = FilterConfig.fromGear(
        camera: VintagePresets.sonyVx1000,
        lens: VintagePresets.sonyVx1000.availableLenses[1], // 3CCD Standard 42mm
        film: VintagePresets.vx1000Night60i,
        showDateStamp: false,
      );

      expect(mk1Config.portraitAspectRatio, closeTo(3 / 4, 0.001));
      expect(mk1Config.ccdVerticalSmear, isTrue);
      expect(mk1Config.chromaBleedIntensity, 0.0);
      expect(mk1Config.tapeGlitchIntensity, 0.0);
      expect(mk1Config.barrelDistortion, closeTo(0.40, 0.001));
      expect(mk1Config.vignetteIntensity, greaterThanOrEqualTo(0.70));
      expect(mk1Config.clarityBoost, greaterThanOrEqualTo(0.30));
      expect(mk1Config.shadowLift, lessThanOrEqualTo(0.03));
      expect(mk1Config.highlightCeiling, greaterThanOrEqualTo(0.99));
      expect(mk1Config.contrastStrength, greaterThanOrEqualTo(0.35));
      expect(mk1Config.grainIntensity, lessThanOrEqualTo(0.08));
      expect(mk1Config.showDateStamp, isFalse);
      expect(stdConfig.barrelDistortion, 0.0);
      expect(stdConfig.vignetteIntensity, lessThan(0.25));
    });

    test('Canon XL1 config matches 4:3 Frame Mode motion blur, Pixel Shift roll-off, warm bloom, and 16:9 matte', () {
      final frameConfig = FilterConfig.fromGear(
        camera: VintagePresets.canonXl1,
        lens: VintagePresets.canonXl1.defaultLens, // XL 16x IS Wide
        film: VintagePresets.xl1FrameMode,
        showDateStamp: VintagePresets.canonXl1.defaultDateStamp,
      );
      final matteTeleConfig = FilterConfig.fromGear(
        camera: VintagePresets.canonXl1,
        lens: VintagePresets.canonXl1.availableLenses.last, // XL 16x IS Tele
        film: VintagePresets.xl1IndieLetterbox,
        showDateStamp: false,
      );

      expect(frameConfig.portraitAspectRatio, closeTo(3 / 4, 0.001));
      expect(frameConfig.frameModeMotionBlur, isTrue);
      expect(frameConfig.scanlineIntensity, 0.0);
      expect(frameConfig.clarityBoost, 0.0);
      expect(frameConfig.chromaBleedIntensity, 0.0);
      expect(frameConfig.softness, inInclusiveRange(0.15, 0.25));
      expect(frameConfig.shadowLift, inInclusiveRange(0.06, 0.12));
      expect(frameConfig.highlightCeiling, lessThanOrEqualTo(0.95));
      expect(frameConfig.halationStrength, greaterThanOrEqualTo(0.15));
      expect(frameConfig.letterbox16x9Matte, isFalse);
      expect(matteTeleConfig.letterbox16x9Matte, isTrue);
      expect(matteTeleConfig.zoomLevel, greaterThanOrEqualTo(4.0));
    });

    test('Super 8mm Cine config matches 4:3 sprocket gate, 18fps, red halation, chunky 8mm grain, and Kodachrome', () {
      final k40Config = FilterConfig.fromGear(
        camera: VintagePresets.super8Cine,
        lens: VintagePresets.super8Cine.defaultLens, // 13mm f/1.8 Cine
        film: VintagePresets.super8Kodachrome40,
        showDateStamp: VintagePresets.super8Cine.defaultDateStamp,
      );

      expect(k40Config.portraitAspectRatio, closeTo(3 / 4, 0.001));
      expect(k40Config.super8FilmEffects, isTrue);
      expect(k40Config.scanlineIntensity, 0.0);
      expect(k40Config.softness, greaterThanOrEqualTo(0.24));
      expect(k40Config.grainIntensity, inInclusiveRange(0.30, 0.40));
      expect(k40Config.shadowLift, inInclusiveRange(0.06, 0.12));
      expect(k40Config.highlightCeiling, lessThanOrEqualTo(0.94));
      expect(k40Config.halationStrength, greaterThanOrEqualTo(0.35));
      expect(k40Config.halationColorValue, 0xFFFF3B12);
      expect(VideoFps.fps18.value, 18);
      expect(VideoFps.fps18.hardwareCaptureFps, 24);
    });
  });
}
