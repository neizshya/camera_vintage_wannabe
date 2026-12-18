import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:vintage_camera/data/vintage_presets.dart';
import 'package:vintage_camera/models/filter_config.dart';
import 'package:vintage_camera/models/selective_hsl_config.dart';
import 'package:vintage_camera/services/image_processor.dart';

void main() {
  Uint8List createDummyPortraitJpeg({int width = 300, int height = 500}) {
    final source = img.Image(width: width, height: height);
    img.fill(source, color: img.ColorRgb8(120, 140, 160));
    return Uint8List.fromList(img.encodeJpg(source));
  }

  group('ImageProcessor.processBytes', () {
    test('crops 3:2 portrait ratio and applies vintage filter', () {
      final input = createDummyPortraitJpeg(width: 300, height: 500);
      final filter = FilterConfig.fromGear(
        camera: VintagePresets.canonEos300,
        lens: VintagePresets.canonEos300.defaultLens,
        film: VintagePresets.kodakGold200,
        showDateStamp: true,
      );

      final outputBytes = ImageProcessor.processBytes(
        bytes: input,
        filter: filter,
        capturedAt: DateTime(2026, 12, 17),
      );

      final decoded = img.decodeImage(outputBytes);
      expect(decoded, isNotNull);
      expect(decoded!.width / decoded.height, closeTo(2 / 3, 0.02));
    });

    test('applies 1:1 crop and Polaroid border for Polaroid 600', () {
      final input = createDummyPortraitJpeg(width: 300, height: 450);
      final filter = FilterConfig.fromGear(
        camera: VintagePresets.polaroid600,
        lens: VintagePresets.polaroid600.defaultLens,
        film: VintagePresets.kodakPortra400,
        showDateStamp: false,
      );

      final outputBytes = ImageProcessor.processBytes(
        bytes: input,
        filter: filter,
        capturedAt: DateTime(2026, 12, 17),
      );

      final decoded = img.decodeImage(outputBytes);
      expect(decoded, isNotNull);
      // Polaroid frame adds larger bottom chin so height > width.
      expect(decoded!.height, greaterThan(decoded.width));
      // Top-left corner pixel should be near off-white Polaroid border.
      final corner = decoded.getPixel(2, 2);
      expect(corner.r, greaterThan(230));
      expect(corner.g, greaterThan(230));
      expect(corner.b, greaterThan(225));
    });

    test('Leica M6 Classic tone curve maps 0.0 -> 0.04-0.06 and 1.0 -> 0.94-0.96', () {
      final config = FilterConfig.fromGear(
        camera: VintagePresets.leicaM6,
        lens: VintagePresets.leicaM6.defaultLens,
        film: VintagePresets.m6Classic,
        showDateStamp: false,
      );

      final lut = ImageProcessor.buildToneLut(config);
      expect(lut[0] / 255.0, inInclusiveRange(0.04, 0.06));
      expect(lut[255] / 255.0, inInclusiveRange(0.94, 0.96));
      expect(config.vignetteIntensity, inInclusiveRange(0.15, 0.20));
    });

    test('Leica M6 selective HSL shifts green toward emerald/desaturates and calms blue', () {
      // Pure vivid neon green (30, 220, 40) -> should become less saturated & more cyan/blue-green
      final (gr, gg, gb) = ImageProcessor.applySelectiveHsl(
        30,
        220,
        40,
        SelectiveHslConfig.leicaM6Daylight,
      );
      expect(gb, greaterThan(40)); // shifted toward cyan/emerald
      expect(gg - gr, lessThan(220 - 30)); // reduced neon saturation

      // Pure vivid blue (20, 80, 235) -> should drop saturation (-15%)
      final (br, _, bb) = ImageProcessor.applySelectiveHsl(
        20,
        80,
        235,
        SelectiveHslConfig.leicaM6Daylight,
      );
      expect(bb - br, lessThan(235 - 20));

      // Warm orange skin tone (220, 130, 75) -> luminance increases cleanly
      final (orR, orG, orB) = ImageProcessor.applySelectiveHsl(
        220,
        130,
        75,
        SelectiveHslConfig.leicaM6Daylight,
      );
      final origLum = 0.299 * 220 + 0.587 * 130 + 0.114 * 75;
      final nextLum = 0.299 * orR + 0.587 * orG + 0.114 * orB;
      expect(nextLum, greaterThan(origLum));
    });

    test('processes Leica M6 Night and Monochrome cleanly end-to-end', () {
      final input = createDummyPortraitJpeg(width: 240, height: 360);
      for (final film in VintagePresets.leicaM6Films) {
        final filter = FilterConfig.fromGear(
          camera: VintagePresets.leicaM6,
          lens: VintagePresets.leicaM6.availableLenses[1], // 50mm Summilux-M
          film: film,
          showDateStamp: false,
        );
        final out = ImageProcessor.processBytes(
          bytes: input,
          filter: filter,
          capturedAt: DateTime(2026, 12, 18),
        );
        expect(img.decodeImage(out), isNotNull);
      }
    });
  });
}
