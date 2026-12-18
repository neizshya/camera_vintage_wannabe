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
    test('Canon EOS 300 tone curve, vignette, barrel distortion, and presets match spec', () {
      final config = FilterConfig.fromGear(
        camera: VintagePresets.canonEos300,
        lens: VintagePresets.canonEos300.defaultLens, // EF 28-90mm (28mm)
        film: VintagePresets.eos300Gold,
        showDateStamp: true,
      );

      final lut = ImageProcessor.buildToneLut(config);
      // Black point lifted 12–18 (0–255), Highlight roll-off 240–245 (0–255)
      expect(lut[0], inInclusiveRange(12.0, 18.0));
      expect(lut[255], inInclusiveRange(240.0, 245.0));
      // Vignette 15%–25%, Barrel distortion +1%–2%
      expect(config.vignetteIntensity, inInclusiveRange(0.15, 0.25));
      expect(config.barrelDistortion, inInclusiveRange(0.01, 0.02));
      expect(config.shadowTintValue, 0xFF1A2E2B);
      expect(config.highlightTintValue, 0xFFFFF3D6);

      // Process both EOS 300 Gold & Fuji C200 cleanly end-to-end
      final input = createDummyPortraitJpeg(width: 240, height: 360);
      for (final film in VintagePresets.canonEos300Films) {
        final f = FilterConfig.fromGear(
          camera: VintagePresets.canonEos300,
          lens: VintagePresets.canonEos300.defaultLens,
          film: film,
          showDateStamp: true,
        );
        final out = ImageProcessor.processBytes(
          bytes: input,
          filter: f,
          capturedAt: DateTime(2026, 12, 18),
        );
        final decoded = img.decodeImage(out);
        expect(decoded, isNotNull);
        expect(decoded!.width / decoded.height, closeTo(2 / 3, 0.02));
      }
    });

    test('Nikon FM2n tone curve, clarity, vignette, Y48 B&W mixer, and presets match spec', () {
      final colorConfig = FilterConfig.fromGear(
        camera: VintagePresets.nikonFm2n,
        lens: VintagePresets.nikonFm2n.defaultLens, // Nikkor 50mm f/1.4 AI-S
        film: VintagePresets.fm2nColor,
        showDateStamp: VintagePresets.nikonFm2n.defaultDateStamp,
      );

      final lut = ImageProcessor.buildToneLut(colorConfig);
      // Black point deep 4–8 (0–255), Highlight crisp 248–252 (0–255)
      expect(lut[0], inInclusiveRange(4.0, 8.0));
      expect(lut[255], inInclusiveRange(248.0, 252.0));
      // Vignette -20% to -30%, clarity > 0, minimal CA, no date stamp
      expect(colorConfig.vignetteIntensity, inInclusiveRange(0.20, 0.30));
      expect(colorConfig.clarityBoost, greaterThan(0.0));
      expect(colorConfig.softness, 0.0);
      expect(colorConfig.chromaticAberration, lessThan(0.05));
      expect(colorConfig.showDateStamp, isFalse);
      expect(colorConfig.shadowTintValue, 0xFF16202A);
      expect(colorConfig.highlightTintValue, 0xFFFAF8F2);

      // Verify FM2n B&W Y48 exact channel mixer: 45% R, 40% G, 15% B
      final bwMatrix = VintagePresets.fm2nBwY48.colorMatrix;
      expect(bwMatrix[0], 0.45);
      expect(bwMatrix[1], 0.40);
      expect(bwMatrix[2], 0.15);

      // Process both FM2n Color & FM2n B&W Y48 cleanly end-to-end
      final input = createDummyPortraitJpeg(width: 240, height: 360);
      for (final film in VintagePresets.nikonFm2nFilms) {
        final f = FilterConfig.fromGear(
          camera: VintagePresets.nikonFm2n,
          lens: VintagePresets.nikonFm2n.defaultLens,
          film: film,
          showDateStamp: false,
        );
        final out = ImageProcessor.processBytes(
          bytes: input,
          filter: f,
          capturedAt: DateTime(2026, 12, 18),
        );
        expect(img.decodeImage(out), isNotNull);
      }
    });

    test('Contax G2 Zeiss 3D Pop, zero CA, Biogon vignette, and TLA 200 Flash match spec', () {
      final planarConfig = FilterConfig.fromGear(
        camera: VintagePresets.contaxG2,
        lens: VintagePresets.contaxG2.defaultLens, // 45mm Planar
        film: VintagePresets.g2ZeissPop,
        showDateStamp: VintagePresets.contaxG2.defaultDateStamp,
      );
      final biogon28Config = FilterConfig.fromGear(
        camera: VintagePresets.contaxG2,
        lens: VintagePresets.contaxG2.availableLenses[1], // 28mm Biogon
        film: VintagePresets.g2DirectFlash,
        showDateStamp: false,
      );

      final lut = ImageProcessor.buildToneLut(planarConfig);
      // Black point clean deep 2–5 (0–255), Highlight luminous 250–254 (0–255)
      expect(lut[0], inInclusiveRange(2.0, 5.0));
      expect(lut[255], inInclusiveRange(250.0, 254.0));
      // Vignette -25% to -35%, high 3D Pop clarity, zero CA, no date stamp
      expect(planarConfig.vignetteIntensity, inInclusiveRange(0.25, 0.35));
      expect(biogon28Config.vignetteIntensity, inInclusiveRange(0.25, 0.35));
      expect(planarConfig.chromaticAberration, 0.0);
      expect(biogon28Config.chromaticAberration, 0.0);
      expect(planarConfig.clarityBoost, greaterThanOrEqualTo(0.20));
      expect(planarConfig.showDateStamp, isFalse);
      expect(planarConfig.shadowTintValue, 0xFF1E1A18);
      expect(planarConfig.highlightTintValue, 0xFFFFF7E8);
      expect(biogon28Config.directFlashStrength, greaterThan(0.5));

      // Process both G2 Zeiss T* and G2 TLA 200 Flash cleanly end-to-end
      final input = createDummyPortraitJpeg(width: 240, height: 360);
      for (final film in VintagePresets.contaxG2Films) {
        final f = FilterConfig.fromGear(
          camera: VintagePresets.contaxG2,
          lens: VintagePresets.contaxG2.defaultLens,
          film: film,
          showDateStamp: false,
        );
        final out = ImageProcessor.processBytes(
          bytes: input,
          filter: f,
          capturedAt: DateTime(2026, 12, 18),
        );
        expect(img.decodeImage(out), isNotNull);
      }
    });

    test('Contax T2 Sonnar tone curve, center-weighted optics, quartz stamp, and Direct Flash match spec', () {
      final sonnarConfig = FilterConfig.fromGear(
        camera: VintagePresets.contaxT2,
        lens: VintagePresets.contaxT2.defaultLens, // 38mm f/2.8 Sonnar
        film: VintagePresets.t2Sonnar400,
        showDateStamp: VintagePresets.contaxT2.defaultDateStamp,
      );
      final flashConfig = FilterConfig.fromGear(
        camera: VintagePresets.contaxT2,
        lens: VintagePresets.contaxT2.defaultLens,
        film: VintagePresets.t2DirectFlash,
        showDateStamp: VintagePresets.contaxT2.defaultDateStamp,
      );

      final lut = ImageProcessor.buildToneLut(sonnarConfig);
      // Black point 6–10 (0–255), Highlight roll-off 244–248 (0–255)
      expect(lut[0], inInclusiveRange(6.0, 10.0));
      expect(lut[255], inInclusiveRange(244.0, 248.0));
      // Vignette -25% to -35%, center-weighted sharpness, sleek #FF6B2B Data Back Quartz
      expect(sonnarConfig.vignetteIntensity, inInclusiveRange(0.25, 0.35));
      expect(sonnarConfig.centerWeightedSharpness, isTrue);
      expect(sonnarConfig.showDateStamp, isTrue);
      expect(sonnarConfig.dateStampColorValue, 0xFFFF6B2B);
      expect(sonnarConfig.shadowTintValue, 0xFF1B2220);
      expect(sonnarConfig.highlightTintValue, 0xFFFFF4DC);
      expect(flashConfig.directFlashStrength, greaterThan(0.5));

      // Process both T2 Sonnar 400 and T2 Direct Flash cleanly end-to-end
      final input = createDummyPortraitJpeg(width: 240, height: 360);
      for (final film in VintagePresets.contaxT2Films) {
        final f = FilterConfig.fromGear(
          camera: VintagePresets.contaxT2,
          lens: VintagePresets.contaxT2.defaultLens,
          film: film,
          showDateStamp: true,
        );
        final out = ImageProcessor.processBytes(
          bytes: input,
          filter: f,
          capturedAt: DateTime(2026, 12, 18),
        );
        expect(img.decodeImage(out), isNotNull);
      }
    });

    test('Olympus mju-II smeary corners, low CA, overpowered flash, barrel seal leak, and Quartz #FF6224 match spec', () {
      final superiaConfig = FilterConfig.fromGear(
        camera: VintagePresets.olympusMjuII,
        lens: VintagePresets.olympusMjuII.defaultLens, // 35mm f/2.8 Olympus
        film: VintagePresets.mjuSuperia400,
        showDateStamp: VintagePresets.olympusMjuII.defaultDateStamp,
      );
      final flashConfig = FilterConfig.fromGear(
        camera: VintagePresets.olympusMjuII,
        lens: VintagePresets.olympusMjuII.defaultLens,
        film: VintagePresets.mjuDirectFlash,
        showDateStamp: true,
      );
      final leakConfig = FilterConfig.fromGear(
        camera: VintagePresets.olympusMjuII,
        lens: VintagePresets.olympusMjuII.defaultLens,
        film: VintagePresets.mjuSealLeak,
        showDateStamp: true,
      );

      final lut = ImageProcessor.buildToneLut(superiaConfig);
      // Black point 4–8 (0–255), Highlight roll-off 246–250 (0–255)
      expect(lut[0], inInclusiveRange(4.0, 8.0));
      expect(lut[255], inInclusiveRange(246.0, 250.0));
      // Light vignette -10% to -18%, very low CA (<0.3px), smeary outer corners, #FF6224 Quartz
      expect(superiaConfig.vignetteIntensity, inInclusiveRange(0.10, 0.18));
      expect(superiaConfig.chromaticAberration, lessThan(0.05));
      expect(superiaConfig.smearyCornerStrength, greaterThan(0.5));
      expect(superiaConfig.showDateStamp, isTrue);
      expect(superiaConfig.dateStampColorValue, 0xFFFF6224);
      expect(superiaConfig.shadowTintValue, 0xFF162420);
      expect(superiaConfig.highlightTintValue, 0xFFFFF9EB);
      expect(flashConfig.directFlashStrength, greaterThan(0.85));
      expect(leakConfig.lightLeakIntensity, greaterThan(0.4));
      expect(leakConfig.curvedBarrelLightLeak, isTrue);

      // Process all 3 Olympus mju-II presets cleanly end-to-end
      final input = createDummyPortraitJpeg(width: 240, height: 360);
      for (final film in VintagePresets.olympusMjuIIFilms) {
        final f = FilterConfig.fromGear(
          camera: VintagePresets.olympusMjuII,
          lens: VintagePresets.olympusMjuII.defaultLens,
          film: film,
          showDateStamp: true,
        );
        final out = ImageProcessor.processBytes(
          bytes: input,
          filter: f,
          capturedAt: DateTime(2026, 12, 18),
        );
        expect(img.decodeImage(out), isNotNull);
      }
    });

    test('Lomo LC-A crushed blacks, tunnel vignette, barrel distortion, dark sky blue, and door leak match spec', () {
      final xproConfig = FilterConfig.fromGear(
        camera: VintagePresets.lomoLca,
        lens: VintagePresets.lomoLca.defaultLens, // Minitar-1 32mm
        film: VintagePresets.lomoXPro400,
        showDateStamp: VintagePresets.lomoLca.defaultDateStamp,
      );
      final leakConfig = FilterConfig.fromGear(
        camera: VintagePresets.lomoLca,
        lens: VintagePresets.lomoLca.defaultLens,
        film: VintagePresets.lomoDoorLeak,
        showDateStamp: false,
      );

      final lut = ImageProcessor.buildToneLut(xproConfig);
      // Crushed blacks 0–3 (0–255), Punchy whites 252–255 (0–255)
      expect(lut[0], inInclusiveRange(0.0, 3.0));
      expect(lut[255], inInclusiveRange(252.0, 255.0));
      // Heavy tunnel vignette -45% to -60%, barrel +2.5% to +3.5%, strong edge CA, no date stamp
      expect(xproConfig.vignetteIntensity, inInclusiveRange(0.45, 0.60));
      expect(xproConfig.tunnelVignette, isTrue);
      expect(xproConfig.barrelDistortion, inInclusiveRange(0.025, 0.035));
      expect(xproConfig.chromaticAberration, greaterThanOrEqualTo(0.50));
      expect(xproConfig.smearyCornerStrength, greaterThanOrEqualTo(0.95));
      expect(xproConfig.showDateStamp, isFalse);
      expect(xproConfig.shadowTintValue, 0xFF0D2420);
      expect(xproConfig.highlightTintValue, 0xFFFFE89E);
      expect(leakConfig.lightLeakIntensity, greaterThan(0.5));
      expect(leakConfig.verticalDoorLightLeak, isTrue);

      // Verify Blue & Cyan polarizer darkening (Luminance -15%, Sat +20%)
      final (br, bg, bb) = ImageProcessor.applySelectiveHsl(
        70,
        145,
        225,
        SelectiveHslConfig.lomoLca,
      );
      final origLum = 0.299 * 70 + 0.587 * 145 + 0.114 * 225;
      final nextLum = 0.299 * br + 0.587 * bg + 0.114 * bb;
      expect(nextLum, lessThan(origLum));

      // Process all 3 Lomo LC-A presets cleanly end-to-end
      final input = createDummyPortraitJpeg(width: 240, height: 360);
      for (final film in VintagePresets.lomoLcaFilms) {
        final f = FilterConfig.fromGear(
          camera: VintagePresets.lomoLca,
          lens: VintagePresets.lomoLca.defaultLens,
          film: film,
          showDateStamp: false,
        );
        final out = ImageProcessor.processBytes(
          bytes: input,
          filter: f,
          capturedAt: DateTime(2026, 12, 18),
        );
        expect(img.decodeImage(out), isNotNull);
      }
    });

    test('Fujifilm QuickSnap milky green shadows, f/10 plastic optics, heavy CA, and Disposable Flash match spec', () {
      final qsConfig = FilterConfig.fromGear(
        camera: VintagePresets.fujiQuickSnap,
        lens: VintagePresets.fujiQuickSnap.defaultLens, // 32mm f/10 Plastic
        film: VintagePresets.quickSnap400,
        showDateStamp: VintagePresets.fujiQuickSnap.defaultDateStamp,
      );
      final flashConfig = FilterConfig.fromGear(
        camera: VintagePresets.fujiQuickSnap,
        lens: VintagePresets.fujiQuickSnap.defaultLens,
        film: VintagePresets.quickSnapFlash,
        showDateStamp: false,
      );

      final lut = ImageProcessor.buildToneLut(qsConfig);
      // Heavy milky shadow lift 18–25 (0–255), soft muted highlight ceiling 238–242 (0–255)
      expect(lut[0], inInclusiveRange(18.0, 25.0));
      expect(lut[255], inInclusiveRange(238.0, 242.0));
      // Low contrast, vignette -25% to -35%, barrel +3% to +4%, heavy CA, global soft + 30% smear, no date stamp
      expect(qsConfig.contrastStrength, lessThanOrEqualTo(0.06));
      expect(qsConfig.vignetteIntensity, inInclusiveRange(0.25, 0.35));
      expect(qsConfig.barrelDistortion, inInclusiveRange(0.03, 0.04));
      expect(qsConfig.chromaticAberration, greaterThanOrEqualTo(0.80));
      expect(qsConfig.softness, greaterThanOrEqualTo(0.45));
      expect(qsConfig.smearyCornerStrength, greaterThanOrEqualTo(0.85));
      expect(qsConfig.showDateStamp, isFalse);
      expect(qsConfig.shadowTintValue, 0xFF1D332A);
      expect(qsConfig.highlightTintValue, 0xFFF4F7E8);
      expect(flashConfig.directFlashStrength, greaterThanOrEqualTo(0.75));

      // Process both QuickSnap 400 and QuickSnap Flash cleanly end-to-end
      final input = createDummyPortraitJpeg(width: 240, height: 320);
      for (final film in VintagePresets.fujiQuickSnapFilms) {
        final f = FilterConfig.fromGear(
          camera: VintagePresets.fujiQuickSnap,
          lens: VintagePresets.fujiQuickSnap.defaultLens,
          film: film,
          showDateStamp: false,
        );
        final out = ImageProcessor.processBytes(
          bytes: input,
          filter: f,
          capturedAt: DateTime(2026, 12, 18),
        );
        expect(img.decodeImage(out), isNotNull);
      }
    });

    test('Polaroid 600 milky curve, Orton glow, turquoise sky, roller marks, and 10.7x8.8cm frame match spec', () {
      final warmConfig = FilterConfig.fromGear(
        camera: VintagePresets.polaroid600,
        lens: VintagePresets.polaroid600.defaultLens, // 116mm f/11 Plastic
        film: VintagePresets.polaroid600Warm,
        showDateStamp: VintagePresets.polaroid600.defaultDateStamp,
      );
      final opacifierConfig = FilterConfig.fromGear(
        camera: VintagePresets.polaroid600,
        lens: VintagePresets.polaroid600.availableLenses[1], // Close-Up Slider
        film: VintagePresets.polaroid600Opacifier,
        showDateStamp: false,
      );

      final lut = ImageProcessor.buildToneLut(warmConfig);
      // Milky shadow lift 22–30 (0–255), Creamy highlight bloom 245–250 (0–255)
      expect(lut[0], inInclusiveRange(22.0, 30.0));
      expect(lut[255], inInclusiveRange(245.0, 250.0));
      // Vignette -20% to -30%, soft focus, Orton glow 10%–16%, built-in flash, #242E2B / #FFF5D6
      expect(warmConfig.vignetteIntensity, inInclusiveRange(0.20, 0.30));
      expect(warmConfig.softness, greaterThanOrEqualTo(0.65));
      expect(warmConfig.ortonGlowStrength, inInclusiveRange(0.10, 0.16));
      expect(warmConfig.directFlashStrength, greaterThanOrEqualTo(0.65));
      expect(warmConfig.hasPolaroidFrame, isTrue);
      expect(warmConfig.shadowTintValue, 0xFF242E2B);
      expect(warmConfig.highlightTintValue, 0xFFFFF5D6);
      expect(opacifierConfig.polaroidChemistryArtifacts, isTrue);

      // Verify Blue -> Cyan/Teal turquoise sky shift
      final (_, bg, bb) = ImageProcessor.applySelectiveHsl(
        40,
        100,
        220,
        SelectiveHslConfig.polaroid600,
      );
      expect(bg / bb, greaterThan(100 / 220));

      // Process all 3 Polaroid 600 presets and verify physical 10.7x8.8cm frame proportion
      final input = createDummyPortraitJpeg(width: 300, height: 300);
      for (final film in VintagePresets.polaroid600Films) {
        final f = FilterConfig.fromGear(
          camera: VintagePresets.polaroid600,
          lens: VintagePresets.polaroid600.defaultLens,
          film: film,
          showDateStamp: false,
        );
        final out = ImageProcessor.processBytes(
          bytes: input,
          filter: f,
          capturedAt: DateTime(2026, 12, 18),
        );
        final decoded = img.decodeImage(out);
        expect(decoded, isNotNull);
        // Physical Polaroid 600 ratio: 10.7cm height / 8.8cm width ≈ 1.216
        expect(decoded!.height / decoded.width, closeTo(10.7 / 8.8, 0.04));
      }
    });

    test('Holga 120N sweet-spot optics, extreme 6x6 circular vignette, fine 120 grain, and rough mask match spec', () {
      final colorConfig = FilterConfig.fromGear(
        camera: VintagePresets.holga120n,
        lens: VintagePresets.holga120n.defaultLens, // 60mm f/8 Plastic
        film: VintagePresets.holga120Color,
        showDateStamp: VintagePresets.holga120n.defaultDateStamp,
      );
      final maskConfig = FilterConfig.fromGear(
        camera: VintagePresets.holga120n,
        lens: VintagePresets.holga120n.availableLenses[1], // 60mm Vignette+
        film: VintagePresets.holga6x6Mask,
        showDateStamp: false,
      );

      final lut = ImageProcessor.buildToneLut(colorConfig);
      // Black point 10–16 (0–255), Highlight roll-off 242–246 (0–255)
      expect(lut[0], inInclusiveRange(10.0, 16.0));
      expect(lut[255], inInclusiveRange(242.0, 246.0));
      // Extreme circular vignette -55% to -70%, barrel +3% to +4.5%, heavy CA, mandatory leak, fine 120 grain
      expect(colorConfig.vignetteIntensity, inInclusiveRange(0.55, 0.70));
      expect(maskConfig.vignetteIntensity, inInclusiveRange(0.55, 0.70));
      expect(colorConfig.tunnelVignette, isTrue);
      expect(colorConfig.holgaSweetSpotOptics, isTrue);
      expect(colorConfig.barrelDistortion, inInclusiveRange(0.030, 0.045));
      expect(colorConfig.chromaticAberration, greaterThanOrEqualTo(0.90));
      expect(colorConfig.lightLeakIntensity, greaterThanOrEqualTo(0.50));
      expect(colorConfig.grainIntensity, lessThan(VintagePresets.lomoXPro400.grainIntensity));
      expect(colorConfig.shadowTintValue, 0xFF211B29);
      expect(colorConfig.highlightTintValue, 0xFFFFF2D2);
      expect(maskConfig.roughFilmMaskBorder, isTrue);

      // Process all 3 Holga 120N presets end-to-end and verify rough 6x6 mask border
      final input = createDummyPortraitJpeg(width: 260, height: 320);
      for (final film in VintagePresets.holga120nFilms) {
        final f = FilterConfig.fromGear(
          camera: VintagePresets.holga120n,
          lens: VintagePresets.holga120n.defaultLens,
          film: film,
          showDateStamp: false,
        );
        final out = ImageProcessor.processBytes(
          bytes: input,
          filter: f,
          capturedAt: DateTime(2026, 12, 18, 19, 45),
        );
        final decoded = img.decodeImage(out);
        expect(decoded, isNotNull);
        expect(decoded!.width / decoded.height, closeTo(1.0, 0.02));
        if (film.roughFilmMaskBorder) {
          final corner = decoded.getPixel(1, 1);
          expect(corner.r, lessThan(20));
          expect(corner.g, lessThan(20));
          expect(corner.b, lessThan(20));
        }
      }
    });
  });
}
