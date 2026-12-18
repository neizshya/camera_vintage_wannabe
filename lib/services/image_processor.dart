import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../models/filter_config.dart';
import '../models/selective_hsl_config.dart';

/// Applies authentic 1990s–2000s analog film rendering off the main UI isolate:
/// - HD aspect ratio crop & resize (up to 3024px)
/// - Optical edge chromatic aberration
/// - 4x5 color grading & white balance matrix
/// - Selective HSL per-hue adjustments (earthy greens, warm skin, calm blues)
/// - Film S-curve with faded black floor & highlight ceiling compression
/// - Split-toning (distinct shadow & highlight casts)
/// - Micro-contrast digital anti-oversharpening softness
/// - Red-channel highlight halation blended via Screen mode
/// - Organic multi-band light leak & optical vignette
/// - Midtone-weighted analog silver-halide grain
/// - Glowing 90s quartz date stamp & Polaroid 600 frame
class ImageProcessor {
  const ImageProcessor();

  static const int _maxLongEdge = 3024;

  Future<String> processFile({
    required String sourcePath,
    required FilterConfig filter,
    required DateTime capturedAt,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final timestamp = capturedAt.millisecondsSinceEpoch;
    final outputPath = '${tempDir.path}/vintage_$timestamp.jpg';

    await Isolate.run(() {
      final rawBytes = File(sourcePath).readAsBytesSync();
      final processed = processBytes(
        bytes: rawBytes,
        filter: filter,
        capturedAt: capturedAt,
      );
      File(outputPath).writeAsBytesSync(processed, flush: true);
    });

    return outputPath;
  }

  /// Pure synchronous analog pipeline suitable for isolates and unit tests.
  static Uint8List processBytes({
    required Uint8List bytes,
    required FilterConfig filter,
    required DateTime capturedAt,
  }) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw const FormatException('Gagal membaca data gambar yang diambil.');
    }

    var working = img.bakeOrientation(decoded);
    working = _cropToAspectRatio(working, filter.portraitAspectRatio);
    working = _resizeIfNeeded(working, _maxLongEdge);

    // Subtle anti-digital-oversharpening softness pass before film grain.
    if (filter.softness > 0.04) {
      working = _applyMicroSoftness(working, filter.softness);
    }

    // Precompute highlight halation bloom from brightest regions before grading.
    final _BloomField? bloom = filter.halationStrength > 0.04
        ? _computeHalationBloom(working, filter)
        : null;

    // Clone source only when radial chromatic aberration needs shifted sampling.
    final img.Image? caSource =
        filter.chromaticAberration > 0.04 ? working.clone() : null;

    _applyAnalogFilmPass(
      target: working,
      caSource: caSource,
      bloom: bloom,
      filter: filter,
    );

    if (filter.showDateStamp) {
      _drawRetroDateStamp(working, capturedAt);
    }

    if (filter.hasPolaroidFrame) {
      working = _applyPolaroidFrame(working);
    }

    return Uint8List.fromList(img.encodeJpg(working, quality: 96));
  }

  /// Gently reduces harsh smartphone digital oversharpening via a 3x3 cross blend.
  static img.Image _applyMicroSoftness(img.Image source, double softness) {
    final mix = (softness * 0.42).clamp(0.0, 0.35);
    final invMix = 1.0 - mix;
    final width = source.width;
    final height = source.height;
    final out = source.clone();

    for (var y = 1; y < height - 1; y++) {
      for (var x = 1; x < width - 1; x++) {
        final c = source.getPixel(x, y);
        final l = source.getPixel(x - 1, y);
        final r = source.getPixel(x + 1, y);
        final t = source.getPixel(x, y - 1);
        final b = source.getPixel(x, y + 1);

        final avgR = (c.r * 2 + l.r + r.r + t.r + b.r) / 6.0;
        final avgG = (c.g * 2 + l.g + r.g + t.g + b.g) / 6.0;
        final avgB = (c.b * 2 + l.b + r.b + t.b + b.b) / 6.0;

        out.getPixel(x, y)
          ..r = (c.r * invMix + avgR * mix).round()
          ..g = (c.g * invMix + avgG * mix).round()
          ..b = (c.b * invMix + avgB * mix).round();
      }
    }
    return out;
  }

  static img.Image _cropToAspectRatio(img.Image source, double portraitRatio) {
    final isPortrait = source.height >= source.width;
    final targetRatio = isPortrait ? portraitRatio : (1.0 / portraitRatio);
    final currentRatio = source.width / source.height;

    if ((currentRatio - targetRatio).abs() < 0.01) {
      return source;
    }

    int cropWidth = source.width;
    int cropHeight = source.height;
    int offsetX = 0;
    int offsetY = 0;

    if (currentRatio > targetRatio) {
      cropWidth = (source.height * targetRatio).round().clamp(1, source.width);
      offsetX = ((source.width - cropWidth) / 2).round();
    } else {
      cropHeight = (source.width / targetRatio).round().clamp(1, source.height);
      offsetY = ((source.height - cropHeight) / 2).round();
    }

    return img.copyCrop(
      source,
      x: offsetX,
      y: offsetY,
      width: cropWidth,
      height: cropHeight,
    );
  }

  static img.Image _resizeIfNeeded(img.Image source, int maxEdge) {
    final longest = math.max(source.width, source.height);
    if (longest <= maxEdge) return source;

    if (source.width >= source.height) {
      return img.copyResize(source, width: maxEdge);
    }
    return img.copyResize(source, height: maxEdge);
  }

  /// Builds a 256-entry film S-curve mapping input 0.0 -> [shadowLift]
  /// (e.g. 0.04–0.06 faded blacks) and input 1.0 -> [highlightCeiling]
  /// (e.g. 0.94–0.96 compressed film print highlights).
  static Float64List buildToneLut(FilterConfig filter) {
    final lut = Float64List(256);
    final lift = filter.shadowLift.clamp(0.0, 0.35);
    final ceiling = filter.highlightCeiling.clamp(lift + 0.2, 1.0);
    final contrast = filter.contrastStrength;

    for (var i = 0; i < 256; i++) {
      final x = i / 255.0;
      // Gentle S-curve contrast
      final sCurve = x * x * (3.0 - 2.0 * x);
      final contrasted = x + (sCurve - x) * (contrast * 1.35);
      // Soft film shoulder roll-off near highlights
      final shoulder = contrasted > 0.80
          ? 0.80 + (contrasted - 0.80) * (1.0 - (contrasted - 0.80) * 0.32)
          : contrasted;
      // Normalize so 0.0 -> lift and 1.0 -> ceiling exactly
      final maxShoulder = 0.80 + 0.20 * (1.0 - 0.20 * 0.32);
      final normalized = (shoulder / maxShoulder).clamp(0.0, 1.0);
      final mapped = lift + normalized * (ceiling - lift);
      lut[i] = mapped.clamp(0.0, 1.0) * 255.0;
    }
    return lut;
  }

  /// Applies smooth per-hue selective HSL adjustments (Leica M6 color science).
  static (double, double, double) applySelectiveHsl(
    double r255,
    double g255,
    double b255,
    SelectiveHslConfig hsl,
  ) {
    final r = (r255 / 255.0).clamp(0.0, 1.0);
    final g = (g255 / 255.0).clamp(0.0, 1.0);
    final b = (b255 / 255.0).clamp(0.0, 1.0);

    final maxC = math.max(r, math.max(g, b));
    final minC = math.min(r, math.min(g, b));
    final delta = maxC - minC;

    if (delta < 0.002) {
      return (r255, g255, b255);
    }

    var l = (maxC + minC) * 0.5;
    var s = delta / (1.0 - (2.0 * l - 1.0).abs()).clamp(0.0001, 1.0);

    double h;
    if (maxC == r) {
      h = 60.0 * (((g - b) / delta) % 6.0);
    } else if (maxC == g) {
      h = 60.0 * (((b - r) / delta) + 2.0);
    } else {
      h = 60.0 * (((r - g) / delta) + 4.0);
    }
    if (h < 0) h += 360.0;

    // Smooth triangular hue band weights (no abrupt color stepping)
    final greenW = _hueBandWeight(h, center: 122.0, halfWidth: 46.0);
    final yellowW = _hueBandWeight(h, center: 58.0, halfWidth: 26.0);
    final orangeW = _hueBandWeight(h, center: 28.0, halfWidth: 26.0);
    final blueW = _hueBandWeight(h, center: 222.0, halfWidth: 44.0);

    if (greenW > 0) {
      h += hsl.greenHueShiftDeg * greenW;
      s *= 1.0 - (1.0 - hsl.greenSaturationScale) * greenW;
    }
    if (yellowW > 0) {
      h += hsl.yellowHueShiftDeg * yellowW;
    }
    if (orangeW > 0 && hsl.orangeLuminanceBoost != 0) {
      // Gently brighten skin-tone / orange luminance without blowing highlights
      l += hsl.orangeLuminanceBoost * orangeW * (1.0 - l * 0.55) * (0.4 + 0.6 * s);
    }
    if (blueW > 0) {
      s *= 1.0 - (1.0 - hsl.blueSaturationScale) * blueW;
    }

    h = ((h % 360.0) + 360.0) % 360.0;
    s = s.clamp(0.0, 1.0);
    l = l.clamp(0.0, 1.0);

    // HSL -> RGB
    final c = (1.0 - (2.0 * l - 1.0).abs()) * s;
    final x = c * (1.0 - (((h / 60.0) % 2.0) - 1.0).abs());
    final m = l - c * 0.5;

    double rr;
    double gg;
    double bb;
    if (h < 60) {
      rr = c;
      gg = x;
      bb = 0;
    } else if (h < 120) {
      rr = x;
      gg = c;
      bb = 0;
    } else if (h < 180) {
      rr = 0;
      gg = c;
      bb = x;
    } else if (h < 240) {
      rr = 0;
      gg = x;
      bb = c;
    } else if (h < 300) {
      rr = x;
      gg = 0;
      bb = c;
    } else {
      rr = c;
      gg = 0;
      bb = x;
    }

    return (
      ((rr + m) * 255.0).clamp(0.0, 255.0),
      ((gg + m) * 255.0).clamp(0.0, 255.0),
      ((bb + m) * 255.0).clamp(0.0, 255.0),
    );
  }

  static double _hueBandWeight(
    double hue, {
    required double center,
    required double halfWidth,
  }) {
    var diff = (hue - center).abs();
    if (diff > 180.0) diff = 360.0 - diff;
    if (diff >= halfWidth) return 0.0;
    final t = 1.0 - (diff / halfWidth);
    // Smoothstep bell curve
    return t * t * (3.0 - 2.0 * t);
  }

  /// Extracts brightest highlight threshold pixels and applies 2-pass blur
  /// for realistic red-channel film halation.
  static _BloomField _computeHalationBloom(
    img.Image source,
    FilterConfig filter,
  ) {
    final bw = math.min(180, math.max(24, source.width ~/ 10));
    final bh = math.max(24, (bw * source.height / source.width).round());
    final grid = Float32List(bw * bh);

    final scaleX = source.width / bw;
    final scaleY = source.height / bh;

    for (var y = 0; y < bh; y++) {
      final sy = (y * scaleY).floor().clamp(0, source.height - 1);
      final rowOffset = y * bw;
      for (var x = 0; x < bw; x++) {
        final sx = (x * scaleX).floor().clamp(0, source.width - 1);
        final p = source.getPixel(sx, sy);
        final lum = (0.299 * p.r + 0.587 * p.g + 0.114 * p.b) / 255.0;
        if (lum > 0.72) {
          final excess = ((lum - 0.72) / 0.28).clamp(0.0, 1.0);
          grid[rowOffset + x] = excess * excess;
        }
      }
    }

    final temp = Float32List(bw * bh);
    const radius = 6;
    for (var pass = 0; pass < 2; pass++) {
      for (var y = 0; y < bh; y++) {
        final row = y * bw;
        for (var x = 0; x < bw; x++) {
          var sum = 0.0;
          var count = 0;
          final x0 = math.max(0, x - radius);
          final x1 = math.min(bw - 1, x + radius);
          for (var k = x0; k <= x1; k++) {
            sum += grid[row + k];
            count++;
          }
          temp[row + x] = sum / count;
        }
      }
      for (var y = 0; y < bh; y++) {
        final y0 = math.max(0, y - radius);
        final y1 = math.min(bh - 1, y + radius);
        for (var x = 0; x < bw; x++) {
          var sum = 0.0;
          var count = 0;
          for (var k = y0; k <= y1; k++) {
            sum += temp[k * bw + x];
            count++;
          }
          grid[y * bw + x] = sum / count;
        }
      }
    }

    final hc = filter.halationColorValue;
    return _BloomField(
      width: bw,
      height: bh,
      values: grid,
      tintR: ((hc >> 16) & 0xFF) / 255.0,
      tintG: ((hc >> 8) & 0xFF) / 255.0,
      tintB: (hc & 0xFF) / 255.0,
      strength: filter.halationStrength,
    );
  }

  static void _applyAnalogFilmPass({
    required img.Image target,
    required img.Image? caSource,
    required _BloomField? bloom,
    required FilterConfig filter,
  }) {
    final m = filter.colorMatrix;
    final lut = buildToneLut(filter);
    final hsl = filter.selectiveHsl;
    final hasSelectiveHsl = hsl != null && !hsl.isIdentity;

    final width = target.width;
    final height = target.height;
    final halfW = width * 0.5;
    final halfH = height * 0.5;
    final invHalfW = 2.0 / math.max(1, width);
    final invHalfH = 2.0 / math.max(1, height);

    final vignetteStrength = filter.vignetteIntensity;
    final grainBase = filter.grainIntensity * 30.0;
    final leakStrength = filter.lightLeakIntensity;
    final caMaxShift = filter.chromaticAberration * width * 0.0032;

    final sTint = filter.shadowTintValue;
    final sR = ((sTint >> 16) & 0xFF).toDouble();
    final sG = ((sTint >> 8) & 0xFF).toDouble();
    final sB = (sTint & 0xFF).toDouble();

    final hTint = filter.highlightTintValue;
    final hR = ((hTint >> 16) & 0xFF).toDouble();
    final hG = ((hTint >> 8) & 0xFF).toDouble();
    final hB = (hTint & 0xFF).toDouble();
    final hStrength = filter.highlightTintStrength;

    var seed = 0x5DEECE66D;

    for (var y = 0; y < height; y++) {
      final dy = y * invHalfH - 1.0;
      final dy2 = dy * dy;
      final normY = y / height;

      for (var x = 0; x < width; x++) {
        final dx = x * invHalfW - 1.0;
        final distSq = dx * dx + dy2;

        final pixel = target.getPixel(x, y);
        double r = pixel.r.toDouble();
        double g = pixel.g.toDouble();
        double b = pixel.b.toDouble();

        // 1. Optical Edge Chromatic Aberration
        if (caSource != null && distSq > 0.12) {
          final edgeFactor = ((distSq - 0.12) / 1.88).clamp(0.0, 1.0);
          final shiftX =
              ((x - halfW) / math.max(1.0, halfW)) * caMaxShift * edgeFactor;
          final shiftY =
              ((y - halfH) / math.max(1.0, halfH)) * caMaxShift * edgeFactor;

          final rx = (x + shiftX).round().clamp(0, width - 1);
          final ry = (y + shiftY).round().clamp(0, height - 1);
          final bx = (x - shiftX).round().clamp(0, width - 1);
          final by = (y - shiftY).round().clamp(0, height - 1);

          r = caSource.getPixel(rx, ry).r.toDouble();
          b = caSource.getPixel(bx, by).b.toDouble();
        }

        // 2. 4x5 Color Grading & White Balance Matrix
        var nr = m[0] * r + m[1] * g + m[2] * b + m[4];
        var ng = m[5] * r + m[6] * g + m[7] * b + m[9];
        var nb = m[10] * r + m[11] * g + m[12] * b + m[14];

        // 3. Selective HSL Adjustment (Green->Emerald, Yellow->Orange, Skin Lum, Calm Blue)
        if (hasSelectiveHsl) {
          final adjusted = applySelectiveHsl(nr, ng, nb, hsl);
          nr = adjusted.$1;
          ng = adjusted.$2;
          nb = adjusted.$3;
        }

        // 4. Film S-Curve + Faded Black Point + Highlight Compression
        nr = lut[nr.clamp(0.0, 255.0).round()];
        ng = lut[ng.clamp(0.0, 255.0).round()];
        nb = lut[nb.clamp(0.0, 255.0).round()];

        // 5. Split-Toning (shadow tint vs highlight tint)
        final lum = (0.299 * nr + 0.587 * ng + 0.114 * nb) / 255.0;
        final shadowWeight = (1.0 - lum) * (1.0 - lum) * 0.45;
        final highlightWeight = lum * lum * hStrength;

        nr = nr * (1.0 - shadowWeight) + sR * shadowWeight;
        ng = ng * (1.0 - shadowWeight) + sG * shadowWeight;
        nb = nb * (1.0 - shadowWeight) + sB * shadowWeight;

        nr = nr * (1.0 - highlightWeight) + hR * highlightWeight;
        ng = ng * (1.0 - highlightWeight) + hG * highlightWeight;
        nb = nb * (1.0 - highlightWeight) + hB * highlightWeight;

        // 6. Red-Channel Highlight Halation via Screen Blend Mode
        if (bloom != null) {
          final halo = (bloom.sample(x / width, normY) * bloom.strength)
              .clamp(0.0, 1.0);
          if (halo > 0.002) {
            final dstR = (nr / 255.0).clamp(0.0, 1.0);
            final dstG = (ng / 255.0).clamp(0.0, 1.0);
            final dstB = (nb / 255.0).clamp(0.0, 1.0);

            final srcR = (bloom.tintR * halo).clamp(0.0, 1.0);
            final srcG = (bloom.tintG * halo).clamp(0.0, 1.0);
            final srcB = (bloom.tintB * halo).clamp(0.0, 1.0);

            nr = (1.0 - (1.0 - dstR) * (1.0 - srcR)) * 255.0;
            ng = (1.0 - (1.0 - dstG) * (1.0 - srcG)) * 255.0;
            nb = (1.0 - (1.0 - dstB) * (1.0 - srcB)) * 255.0;
          }
        }

        // 7. Radial Optical Vignette
        if (vignetteStrength > 0.001 && distSq > 0.28) {
          final t = ((distSq - 0.28) / 1.72).clamp(0.0, 1.0);
          final factor = 1.0 - (t * t * vignetteStrength * 0.92);
          nr *= factor;
          ng *= factor;
          nb *= factor;
        }

        // 8. Organic Multi-Band 35mm Film Light Leak
        if (leakStrength > 0.001) {
          final normX = x / width;
          final band1 = ((normX - 0.64) / 0.36).clamp(0.0, 1.0);
          final verticalWave =
              0.65 + 0.35 * math.sin(normY * math.pi * 1.4 - 0.4);
          final leak1 = band1 * band1 * verticalWave * leakStrength;
          final cornerDist =
              math.sqrt(normX * normX + (1.0 - normY) * (1.0 - normY));
          final leak2 = ((0.45 - cornerDist) / 0.45).clamp(0.0, 1.0);
          final cornerBurn = leak2 * leak2 * leakStrength * 0.45;

          nr += 165.0 * leak1 + 120.0 * cornerBurn;
          ng += 52.0 * leak1 + 38.0 * cornerBurn;
          nb += 14.0 * leak1 + 26.0 * cornerBurn;
        }

        // 9. Midtone-Weighted Organic Film Grain
        if (grainBase > 0.01) {
          seed = (seed * 1664525 + 1013904223) & 0x7FFFFFFF;
          final rawNoise = (seed / 0x7FFFFFFF) * 2.0 - 1.0;
          final midtoneWeight = 0.22 + 0.78 * (4.0 * lum * (1.0 - lum));
          final grain = rawNoise * grainBase * midtoneWeight;
          nr += grain * 1.03;
          ng += grain;
          nb += grain * 0.95;
        }

        pixel
          ..r = nr.clamp(0.0, 255.0).round()
          ..g = ng.clamp(0.0, 255.0).round()
          ..b = nb.clamp(0.0, 255.0).round();
      }
    }
  }

  static void _drawRetroDateStamp(img.Image image, DateTime capturedAt) {
    final year = (capturedAt.year % 100).toString().padLeft(2, '0');
    final month = capturedAt.month.toString().padLeft(2, '0');
    final day = capturedAt.day.toString().padLeft(2, '0');
    final label = "'$year $month $day";

    final font = image.width >= 900 ? img.arial48 : img.arial24;
    final approxCharWidth = image.width >= 900 ? 25 : 13;
    final approxHeight = image.width >= 900 ? 48 : 24;
    final margin = math.max(18, (image.width * 0.05).round());

    final x = math.max(
        margin, image.width - (label.length * approxCharWidth) - margin);
    final y = math.max(margin, image.height - approxHeight - margin);

    for (final offset in const [(-2, 0), (2, 0), (0, -2), (0, 2)]) {
      img.drawString(
        image,
        label,
        font: font,
        x: x + offset.$1,
        y: y + offset.$2,
        color: img.ColorRgb8(185, 38, 6),
      );
    }
    img.drawString(
      image,
      label,
      font: font,
      x: x,
      y: y,
      color: img.ColorRgb8(255, 138, 42),
    );
  }

  static img.Image _applyPolaroidFrame(img.Image photo) {
    final sideBorder = math.max(16, (photo.width * 0.068).round());
    final topBorder = sideBorder;
    final bottomBorder = math.max(48, (photo.width * 0.25).round());

    final canvas = img.Image(
      width: photo.width + sideBorder * 2,
      height: photo.height + topBorder + bottomBorder,
    );
    img.fill(canvas, color: img.ColorRgb8(245, 242, 234));

    img.drawRect(
      canvas,
      x1: sideBorder - 2,
      y1: topBorder - 2,
      x2: sideBorder + photo.width + 1,
      y2: topBorder + photo.height + 1,
      color: img.ColorRgb8(214, 210, 200),
      thickness: 2,
    );

    img.compositeImage(canvas, photo, dstX: sideBorder, dstY: topBorder);
    return canvas;
  }
}

class _BloomField {
  const _BloomField({
    required this.width,
    required this.height,
    required this.values,
    required this.tintR,
    required this.tintG,
    required this.tintB,
    required this.strength,
  });

  final int width;
  final int height;
  final Float32List values;
  final double tintR;
  final double tintG;
  final double tintB;
  final double strength;

  double sample(double u, double v) {
    final fx = (u * (width - 1)).clamp(0.0, (width - 1).toDouble());
    final fy = (v * (height - 1)).clamp(0.0, (height - 1).toDouble());
    final x0 = fx.floor();
    final y0 = fy.floor();
    final x1 = math.min(x0 + 1, width - 1);
    final y1 = math.min(y0 + 1, height - 1);
    final tx = fx - x0;
    final ty = fy - y0;

    final v00 = values[y0 * width + x0];
    final v10 = values[y0 * width + x1];
    final v01 = values[y1 * width + x0];
    final v11 = values[y1 * width + x1];

    final top = v00 + (v10 - v00) * tx;
    final bottom = v01 + (v11 - v01) * tx;
    return top + (bottom - top) * ty;
  }
}
