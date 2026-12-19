import 'package:flutter_test/flutter_test.dart';
import 'package:vintage_camera/data/vintage_presets.dart';
import 'package:vintage_camera/models/camera_lens.dart';
import 'package:vintage_camera/models/filter_config.dart';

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
  });
}
