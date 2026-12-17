import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:vintage_camera/data/vintage_presets.dart';
import 'package:vintage_camera/models/filter_config.dart';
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
  });
}
