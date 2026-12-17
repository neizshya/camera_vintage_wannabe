import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../models/filter_config.dart';

/// Applies authentic 1990s–2000s analog film rendering off the main UI isolate:
/// - HD aspect ratio crop & resize (up to 3024px)
/// - Optical edge chromatic aberration
/// - 4x5 color grading matrix
/// - Film S-curve with lifted matte blacks & highlight roll-off
/// - Split-toning (distinct shadow & highlight casts)
/// - Downsampled highlight halation / lens bloom
/// - Organic multi-band light leak & radial vignette
/// - Luminance-weighted analog silver-halide grain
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

    // Precompute highlight bloom map from original bright regions before grading.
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

  /// Builds a 256-entry film S-curve with matte lifted blacks and soft highlight roll-off.
  static Float64List _buildToneLut(FilterConfig filter) {
    final lut = Float64List(256);
    final lift = filter.shadowLift;
    final contrast = filter.contrastStrength;
    final ceiling = 1.0 - (lift * 0.16);

    for (var i = 0; i < 256; i++) {
      final x = i / 255.0;
      // Smoothstep S-curve blended by contrastStrength.
      final sCurve = x * x * (3.0 - 2.0 * x);
      final contrasted = x + (sCurve - x) * (contrast * 1.45);
      // Soft film highlight shoulder compression above 0.80.
      final shoulder = contrasted > 0.80
          ? 0.80 + (contrasted - 0.80) * (1.0 - (contrasted - 0.80) * 0.45)
          : contrasted;
      // Lift pure blacks into matte analog film floor.
      final lifted = lift + shoulder * (ceiling - lift);
      lut[i] = (lifted.clamp(0.0, 1.0)) * 255.0;
    }
    return lut;
  }

  /// Computes a fast downsampled separable-blur highlight bloom/halation field.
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
        // Extract only bright highlights (> 0.68) for halation glow.
        if (lum > 0.68) {
          final excess = ((lum - 0.68) / 0.32).clamp(0.0, 1.0);
          grid[rowOffset + x] = excess * excess;
        }
      }
    }

    // Two separable box blur passes approximate a wide organic Gaussian halation halo.
    final temp = Float32List(bw * bh);
    const radius = 6;
    for (var pass = 0; pass < 2; pass++) {
      // Horizontal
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
      // Vertical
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
      tintR: ((hc >> 16) & 0xFF).toDouble(),
      tintG: ((hc >> 8) & 0xFF).toDouble(),
      tintB: (hc & 0xFF).toDouble(),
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
    final lut = _buildToneLut(filter);
    final width = target.width;
    final height = target.height;
    final halfW = width * 0.5;
    final halfH = height * 0.5;
    final invHalfW = 2.0 / math.max(1, width);
    final invHalfH = 2.0 / math.max(1, height);

    final vignetteStrength = filter.vignetteIntensity;
    final grainBase = filter.grainIntensity * 32.0;
    final leakStrength = filter.lightLeakIntensity;
    final caMaxShift = filter.chromaticAberration * width * 0.0032;

    // Shadow & highlight split-tone RGB components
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

        // 1. Optical Edge Chromatic Aberration (vintage lens radial RGB shift)
        if (caSource != null && distSq > 0.12) {
          final edgeFactor = ((distSq - 0.12) / 1.88).clamp(0.0, 1.0);
          final shiftX = ((x - halfW) / math.max(1.0, halfW)) * caMaxShift * edgeFactor;
          final shiftY = ((y - halfH) / math.max(1.0, halfH)) * caMaxShift * edgeFactor;

          final rx = (x + shiftX).round().clamp(0, width - 1);
          final ry = (y + shiftY).round().clamp(0, height - 1);
          final bx = (x - shiftX).round().clamp(0, width - 1);
          final by = (y - shiftY).round().clamp(0, height - 1);

          r = caSource.getPixel(rx, ry).r.toDouble();
          b = caSource.getPixel(bx, by).b.toDouble();
        }

        // 2. 4x5 Color Grading Matrix
        var nr = m[0] * r + m[1] * g + m[2] * b + m[4];
        var ng = m[5] * r + m[6] * g + m[7] * b + m[9];
        var nb = m[10] * r + m[11] * g + m[12] * b + m[14];

        // 3. Film S-Curve + Lifted Matte Blacks + Soft Highlight Roll-off
        nr = lut[nr.clamp(0.0, 255.0).round()];
        ng = lut[ng.clamp(0.0, 255.0).round()];
        nb = lut[nb.clamp(0.0, 255.0).round()];

        // 4. Split-Toning (shadow tint vs highlight tint)
        final lum = (0.299 * nr + 0.587 * ng + 0.114 * nb) / 255.0;
        final shadowWeight = (1.0 - lum) * (1.0 - lum) * 0.58;
        final highlightWeight = lum * lum * hStrength;

        nr = nr * (1.0 - shadowWeight) + sR * shadowWeight;
        ng = ng * (1.0 - shadowWeight) + sG * shadowWeight;
        nb = nb * (1.0 - shadowWeight) + sB * shadowWeight;

        nr = nr * (1.0 - highlightWeight) + hR * highlightWeight;
        ng = ng * (1.0 - highlightWeight) + hG * highlightWeight;
        nb = nb * (1.0 - highlightWeight) + hB * highlightWeight;

        // 5. Highlight Halation / Vintage Lens Bloom
        if (bloom != null) {
          final halo = bloom.sample(x / width, normY) * bloom.strength * 0.85;
          if (halo > 0.002) {
            nr += bloom.tintR * halo;
            ng += bloom.tintG * halo;
            nb += bloom.tintB * halo;
          }
        }

        // 6. Radial Optical Vignette
        if (vignetteStrength > 0.001 && distSq > 0.28) {
          final t = ((distSq - 0.28) / 1.72).clamp(0.0, 1.0);
          final factor = 1.0 - (t * t * vignetteStrength * 0.92);
          nr *= factor;
          ng *= factor;
          nb *= factor;
        }

        // 7. Organic Multi-Band 35mm Film Light Leak (warm amber-crimson streak)
        if (leakStrength > 0.001) {
          final normX = x / width;
          // Primary diagonal burn near right edge
          final band1 = ((normX - 0.64) / 0.36).clamp(0.0, 1.0);
          final verticalWave =
              0.65 + 0.35 * math.sin(normY * math.pi * 1.4 - 0.4);
          final leak1 = band1 * band1 * verticalWave * leakStrength;
          // Secondary warm corner bleed at bottom-left
          final cornerDist = math.sqrt(normX * normX + (1.0 - normY) * (1.0 - normY));
          final leak2 = ((0.45 - cornerDist) / 0.45).clamp(0.0, 1.0);
          final cornerBurn = leak2 * leak2 * leakStrength * 0.45;

          nr += 165.0 * leak1 + 120.0 * cornerBurn;
          ng += 52.0 * leak1 + 38.0 * cornerBurn;
          nb += 14.0 * leak1 + 26.0 * cornerBurn;
        }

        // 8. Luminance-Weighted Organic Film Grain (peaks in midtones & shadows)
        if (grainBase > 0.01) {
          seed = (seed * 1664525 + 1013904223) & 0x7FFFFFFF;
          final rawNoise = (seed / 0x7FFFFFFF) * 2.0 - 1.0;
          final midtoneWeight = 0.30 + 0.70 * (4.0 * lum * (1.0 - lum));
          final grain = rawNoise * grainBase * midtoneWeight;
          nr += grain * 1.04;
          ng += grain;
          nb += grain * 0.94;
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

    final x = math.max(margin, image.width - (label.length * approxCharWidth) - margin);
    final y = math.max(margin, image.height - approxHeight - margin);

    // Layered phosphor halation glow behind 90s quartz date digits.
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
    // Warm aged instant-film paper stock
    img.fill(canvas, color: img.ColorRgb8(245, 242, 234));

    // Subtle recessed dark hairline around photo window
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
