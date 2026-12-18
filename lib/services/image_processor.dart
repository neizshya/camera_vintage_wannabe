import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../models/filter_config.dart';
import '../models/selective_hsl_config.dart';

/// Physically ordered 6-stage analog film rendering pipeline off the UI isolate:
/// 1. Lens Optical Distortion (Barrel Distortion) & Edge Chromatic Aberration
/// 2. Highlight Halation / Specular Bloom (Screen blend)
/// 3. Film Chemical Grading (ColorMatrix, Selective HSL/Vibrance, Tone Curve, Split Toning)
/// 4. Wide-Feathered Optical Vignetting & Organic Light Leak
/// 5. Monochromatic Organic Film Grain (midtones & shadows weighted)
/// 6. Glowing #FF5A1F LED Quartz Date Stamp (and optional Polaroid border)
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

    // Lens MTF profile: Holga 30% sweet spot + dreamy radial/swirl blur,
    // plastic 1-element (QuickSnap), sharp-center/smeary-corner (Mju-II / Lomo),
    // Sonnar (Contax T2), global softness (Polaroid / EOS), or Nikkor/Zeiss clarity.
    if (filter.holgaSweetSpotOptics) {
      working = _applyHolgaSweetSpotOptics(working);
    } else if (filter.softness > 0.04 && filter.smearyCornerStrength > 0.01) {
      working = _applyPlasticLensOptics(
        working,
        filter.softness,
        filter.smearyCornerStrength,
      );
    } else if (filter.smearyCornerStrength > 0.01) {
      working = _applyMjuSmearyOptics(working, filter.smearyCornerStrength);
    } else if (filter.centerWeightedSharpness) {
      working = _applyCenterWeightedOptics(working);
    } else if (filter.softness > 0.04) {
      working = _applyMicroSoftness(working, filter.softness);
    } else if (filter.clarityBoost > 0.02) {
      working = _applyMicroClarity(working, filter.clarityBoost);
    }

    // Whole-frame soft Orton / diffusion glow (e.g. Polaroid 600 116mm f/11 dreamy spread).
    if (filter.ortonGlowStrength > 0.01) {
      working = _applyOrtonDiffusionGlow(working, filter.ortonGlowStrength);
    }

    // Precompute specular highlight bloom (for halation and/or Nikon SIC ghost flare).
    final _BloomField? bloom =
        (filter.halationStrength > 0.04 || filter.sicFlareStrength > 0.04)
            ? _computeHalationBloom(working, filter)
            : null;

    // Clone source when optical barrel distortion or edge CA needs offset sampling.
    final bool needsOpticalSource =
        filter.chromaticAberration > 0.04 || filter.barrelDistortion > 0.001;
    final img.Image? opticalSource = needsOpticalSource ? working.clone() : null;

    _applyAnalogFilmPass(
      target: working,
      opticalSource: opticalSource,
      bloom: bloom,
      filter: filter,
      capturedAt: capturedAt,
    );

    if (filter.showDateStamp) {
      _drawRetroDateStamp(working, capturedAt, filter.dateStampColorValue);
    }

    if (filter.roughFilmMaskBorder) {
      _applyRoughHolgaFilmBorder(working);
    }

    if (filter.hasPolaroidFrame) {
      working = _applyPolaroidFrame(working);
    }

    return Uint8List.fromList(img.encodeJpg(working, quality: 96));
  }

  /// Gently reduces harsh smartphone digital oversharpening via a 3x3 cross blend.
  static img.Image _applyMicroSoftness(img.Image source, double softness) {
    final mix = (softness * 0.50).clamp(0.0, 0.45);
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

  /// Dreamy whole-frame Orton / diffusion glow (medium radius, 10%–16% opacity)
  /// characteristic of single-element plastic Polaroid 600 optics.
  static img.Image _applyOrtonDiffusionGlow(img.Image source, double strength) {
    final bw = math.min(140, math.max(24, source.width ~/ 10));
    final bh = math.max(24, (bw * source.height / source.width).round());
    final rGrid = Float32List(bw * bh);
    final gGrid = Float32List(bw * bh);
    final bGrid = Float32List(bw * bh);
    final scaleX = source.width / bw;
    final scaleY = source.height / bh;

    for (var y = 0; y < bh; y++) {
      final sy = (y * scaleY).floor().clamp(0, source.height - 1);
      final row = y * bw;
      for (var x = 0; x < bw; x++) {
        final sx = (x * scaleX).floor().clamp(0, source.width - 1);
        final p = source.getPixel(sx, sy);
        rGrid[row + x] = p.r.toDouble();
        gGrid[row + x] = p.g.toDouble();
        bGrid[row + x] = p.b.toDouble();
      }
    }

    // 2-pass separable box blur for soft organic Orton glow
    final tR = Float32List(bw * bh);
    final tG = Float32List(bw * bh);
    final tB = Float32List(bw * bh);
    const radius = 4;
    for (var pass = 0; pass < 2; pass++) {
      for (var y = 0; y < bh; y++) {
        final row = y * bw;
        for (var x = 0; x < bw; x++) {
          var sR = 0.0;
          var sG = 0.0;
          var sB = 0.0;
          var count = 0;
          final x0 = math.max(0, x - radius);
          final x1 = math.min(bw - 1, x + radius);
          for (var k = x0; k <= x1; k++) {
            sR += rGrid[row + k];
            sG += gGrid[row + k];
            sB += bGrid[row + k];
            count++;
          }
          tR[row + x] = sR / count;
          tG[row + x] = sG / count;
          tB[row + x] = sB / count;
        }
      }
      for (var y = 0; y < bh; y++) {
        final y0 = math.max(0, y - radius);
        final y1 = math.min(bh - 1, y + radius);
        for (var x = 0; x < bw; x++) {
          var sR = 0.0;
          var sG = 0.0;
          var sB = 0.0;
          var count = 0;
          for (var k = y0; k <= y1; k++) {
            final idx = k * bw + x;
            sR += tR[idx];
            sG += tG[idx];
            sB += tB[idx];
            count++;
          }
          final idx = y * bw + x;
          rGrid[idx] = sR / count;
          gGrid[idx] = sG / count;
          bGrid[idx] = sB / count;
        }
      }
    }

    final width = source.width;
    final height = source.height;
    final mix = strength.clamp(0.0, 0.30);
    final out = source.clone();

    for (var y = 0; y < height; y++) {
      final fy = (y / height * (bh - 1)).clamp(0.0, (bh - 1).toDouble());
      final y0 = fy.floor();
      final y1 = math.min(y0 + 1, bh - 1);
      final ty = fy - y0;
      for (var x = 0; x < width; x++) {
        final fx = (x / width * (bw - 1)).clamp(0.0, (bw - 1).toDouble());
        final x0 = fx.floor();
        final x1 = math.min(x0 + 1, bw - 1);
        final tx = fx - x0;

        final i00 = y0 * bw + x0;
        final i10 = y0 * bw + x1;
        final i01 = y1 * bw + x0;
        final i11 = y1 * bw + x1;

        final blurR = (rGrid[i00] + (rGrid[i10] - rGrid[i00]) * tx) * (1 - ty) +
            (rGrid[i01] + (rGrid[i11] - rGrid[i01]) * tx) * ty;
        final blurG = (gGrid[i00] + (gGrid[i10] - gGrid[i00]) * tx) * (1 - ty) +
            (gGrid[i01] + (gGrid[i11] - gGrid[i01]) * tx) * ty;
        final blurB = (bGrid[i00] + (bGrid[i10] - bGrid[i00]) * tx) * (1 - ty) +
            (bGrid[i01] + (bGrid[i11] - bGrid[i01]) * tx) * ty;

        final p = source.getPixel(x, y);
        // Subtle Screen-weighted Orton glow blends highlights & sharp lines organically
        final screenR =
            (1.0 - (1.0 - p.r / 255.0) * (1.0 - blurR / 255.0)) * 255.0;
        final screenG =
            (1.0 - (1.0 - p.g / 255.0) * (1.0 - blurG / 255.0)) * 255.0;
        final screenB =
            (1.0 - (1.0 - p.b / 255.0) * (1.0 - blurB / 255.0)) * 255.0;

        final nr = p.r * (1.0 - mix) + (screenR * 0.65 + blurR * 0.35) * mix;
        final ng = p.g * (1.0 - mix) + (screenG * 0.65 + blurG * 0.35) * mix;
        final nb = p.b * (1.0 - mix) + (screenB * 0.65 + blurB * 0.35) * mix;

        out.getPixel(x, y)
          ..r = nr.clamp(0.0, 255.0).round()
          ..g = ng.clamp(0.0, 255.0).round()
          ..b = nb.clamp(0.0, 255.0).round();
      }
    }
    return out;
  }

  /// Adds crisp optical micro-contrast / clarity (+10% local edge definition)
  /// characteristic of all-glass Nikkor AI-S lenses.
  static img.Image _applyMicroClarity(img.Image source, double clarity) {
    final amount = (clarity * 1.45).clamp(0.0, 0.45);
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
          ..r = (c.r + (c.r - avgR) * amount).clamp(0.0, 255.0).round()
          ..g = (c.g + (c.g - avgG) * amount).clamp(0.0, 255.0).round()
          ..b = (c.b + (c.b - avgB) * amount).clamp(0.0, 255.0).round();
      }
    }
    return out;
  }

  /// Holga 120N 60mm f/8 plastic lens MTF profile:
  /// crisp small 30% center sweet spot (0% to +5% local clarity), transitioning
  /// progressively into strong dreamy radial/zoom blur + slight swirl (-30% to -45%)
  /// toward the extreme dark 6x6 corners.
  static img.Image _applyHolgaSweetSpotOptics(img.Image source) {
    final width = source.width;
    final height = source.height;
    final invHalfW = 2.0 / math.max(1, width);
    final invHalfH = 2.0 / math.max(1, height);
    final maxRadialStep = math.max(3.0, math.min(width, height) * 0.0085);
    final out = source.clone();

    for (var y = 1; y < height - 1; y++) {
      final dy = y * invHalfH - 1.0;
      final dy2 = dy * dy;
      for (var x = 1; x < width - 1; x++) {
        final dx = x * invHalfW - 1.0;
        final distSq = dx * dx + dy2;

        final c = source.getPixel(x, y);
        final l = source.getPixel(x - 1, y);
        final r = source.getPixel(x + 1, y);
        final t = source.getPixel(x, y - 1);
        final b = source.getPixel(x, y + 1);

        final avgR = (c.r * 2 + l.r + r.r + t.r + b.r) / 6.0;
        final avgG = (c.g * 2 + l.g + r.g + t.g + b.g) / 6.0;
        final avgB = (c.b * 2 + l.b + r.b + t.b + b.b) / 6.0;

        if (distSq < 0.16) {
          // Small 30% center sweet spot: mild +4% local clarity
          final centerW = 1.0 - (distSq / 0.16);
          final sharp = 0.09 * centerW;
          out.getPixel(x, y)
            ..r = (c.r + (c.r - avgR) * sharp).clamp(0.0, 255.0).round()
            ..g = (c.g + (c.g - avgG) * sharp).clamp(0.0, 255.0).round()
            ..b = (c.b + (c.b - avgB) * sharp).clamp(0.0, 255.0).round();
        } else {
          // Progressive dreamy radial/zoom blur + gentle tangential swirl outside sweet spot
          final edgeW = ((distSq - 0.16) / 1.84).clamp(0.0, 1.0);
          final invLen = 1.0 / math.sqrt(distSq);
          final nx = dx * invLen;
          final ny = dy * invLen;
          final step = maxRadialStep * edgeW;
          // Radial zoom vector + subtle tangential swirl component
          final rx1 = (nx - ny * 0.18) * step;
          final ry1 = (ny + nx * 0.18) * step;
          final rx2 = (nx + ny * 0.18) * step * 1.65;
          final ry2 = (ny - nx * 0.18) * step * 1.65;

          final p1 = source.getPixel(
            (x - rx1).round().clamp(0, width - 1),
            (y - ry1).round().clamp(0, height - 1),
          );
          final p2 = source.getPixel(
            (x + rx1).round().clamp(0, width - 1),
            (y + ry1).round().clamp(0, height - 1),
          );
          final p3 = source.getPixel(
            (x - rx2).round().clamp(0, width - 1),
            (y - ry2).round().clamp(0, height - 1),
          );
          final p4 = source.getPixel(
            (x + rx2).round().clamp(0, width - 1),
            (y + ry2).round().clamp(0, height - 1),
          );

          final blurR = (c.r + avgR + p1.r + p2.r + p3.r + p4.r) / 6.0;
          final blurG = (c.g + avgG + p1.g + p2.g + p3.g + p4.g) / 6.0;
          final blurB = (c.b + avgB + p1.b + p2.b + p3.b + p4.b) / 6.0;

          final mix = (0.78 * edgeW).clamp(0.0, 0.82);
          out.getPixel(x, y)
            ..r = (c.r * (1.0 - mix) + blurR * mix).clamp(0.0, 255.0).round()
            ..g = (c.g * (1.0 - mix) + blurG * mix).clamp(0.0, 255.0).round()
            ..b = (c.b * (1.0 - mix) + blurB * mix).clamp(0.0, 255.0).round();
        }
      }
    }
    return out;
  }

  /// Single-element 32mm f/10 plastic disposable lens MTF profile (Fujifilm QuickSnap):
  /// global softness (-20% to -25%) across the whole frame (no center sharpening)
  /// plus noticeable field-curvature radial smear across the outermost 30% of the frame.
  static img.Image _applyPlasticLensOptics(
    img.Image source,
    double softness,
    double smearStrength,
  ) {
    final width = source.width;
    final height = source.height;
    final invHalfW = 2.0 / math.max(1, width);
    final invHalfH = 2.0 / math.max(1, height);
    final baseSoft = (softness * 0.62).clamp(0.18, 0.42);
    final maxRadialStep = math.max(2.0, math.min(width, height) * 0.0055);
    final out = source.clone();

    for (var y = 1; y < height - 1; y++) {
      final dy = y * invHalfH - 1.0;
      final dy2 = dy * dy;
      for (var x = 1; x < width - 1; x++) {
        final dx = x * invHalfW - 1.0;
        final distSq = dx * dx + dy2;

        final c = source.getPixel(x, y);
        final l = source.getPixel(x - 1, y);
        final r = source.getPixel(x + 1, y);
        final t = source.getPixel(x, y - 1);
        final b = source.getPixel(x, y + 1);

        final avgR = (c.r * 2 + l.r + r.r + t.r + b.r) / 6.0;
        final avgG = (c.g * 2 + l.g + r.g + t.g + b.g) / 6.0;
        final avgB = (c.b * 2 + l.b + r.b + t.b + b.b) / 6.0;

        // Global plastic lens softness (-20% to -25%)
        var nr = c.r * (1.0 - baseSoft) + avgR * baseSoft;
        var ng = c.g * (1.0 - baseSoft) + avgG * baseSoft;
        var nb = c.b * (1.0 - baseSoft) + avgB * baseSoft;

        // Outermost 30% field-curvature radial smear (r > 0.70 -> distSq > 0.49)
        if (distSq > 0.48) {
          final edgeW = ((distSq - 0.48) / 1.52).clamp(0.0, 1.0) * smearStrength;
          final invLen = 1.0 / math.sqrt(distSq);
          final step = maxRadialStep * edgeW;
          final rx = dx * invLen * step;
          final ry = dy * invLen * step;

          final pIn = source.getPixel(
            (x - rx).round().clamp(0, width - 1),
            (y - ry).round().clamp(0, height - 1),
          );
          final pOut = source.getPixel(
            (x + rx).round().clamp(0, width - 1),
            (y + ry).round().clamp(0, height - 1),
          );

          final smearR = (nr + pIn.r + pOut.r) / 3.0;
          final smearG = (ng + pIn.g + pOut.g) / 3.0;
          final smearB = (nb + pIn.b + pOut.b) / 3.0;

          final mix = (0.58 * edgeW).clamp(0.0, 0.65);
          nr = nr * (1.0 - mix) + smearR * mix;
          ng = ng * (1.0 - mix) + smearG * mix;
          nb = nb * (1.0 - mix) + smearB * mix;
        }

        out.getPixel(x, y)
          ..r = nr.clamp(0.0, 255.0).round()
          ..g = ng.clamp(0.0, 255.0).round()
          ..b = nb.clamp(0.0, 255.0).round();
      }
    }
    return out;
  }

  /// Olympus µ[mju:]-II 35mm f/2.8 wide-open clamshell MTF profile:
  /// crisp center sharpness (+12%) paired with field-curvature radial smear
  /// and reduced local contrast strictly in the outermost 20% corners.
  static img.Image _applyMjuSmearyOptics(img.Image source, double strength) {
    final width = source.width;
    final height = source.height;
    final invHalfW = 2.0 / math.max(1, width);
    final invHalfH = 2.0 / math.max(1, height);
    final maxRadialStep = math.max(1.5, math.min(width, height) * 0.0045);
    final out = source.clone();

    final outerStartSq = strength >= 0.95 ? 0.54 : 0.64;
    final outerSpanSq = 2.0 - outerStartSq;

    for (var y = 1; y < height - 1; y++) {
      final dy = y * invHalfH - 1.0;
      final dy2 = dy * dy;
      for (var x = 1; x < width - 1; x++) {
        final dx = x * invHalfW - 1.0;
        final distSq = dx * dx + dy2;

        final c = source.getPixel(x, y);
        final l = source.getPixel(x - 1, y);
        final r = source.getPixel(x + 1, y);
        final t = source.getPixel(x, y - 1);
        final b = source.getPixel(x, y + 1);

        final avgR = (c.r * 2 + l.r + r.r + t.r + b.r) / 6.0;
        final avgG = (c.g * 2 + l.g + r.g + t.g + b.g) / 6.0;
        final avgB = (c.b * 2 + l.b + r.b + t.b + b.b) / 6.0;

        if (distSq < 0.42) {
          // Crisp +10%–12% center sharpness
          final centerW = 1.0 - (distSq / 0.42);
          final sharp = 0.22 * centerW;
          out.getPixel(x, y)
            ..r = (c.r + (c.r - avgR) * sharp).clamp(0.0, 255.0).round()
            ..g = (c.g + (c.g - avgG) * sharp).clamp(0.0, 255.0).round()
            ..b = (c.b + (c.b - avgB) * sharp).clamp(0.0, 255.0).round();
        } else if (distSq > outerStartSq) {
          // Outermost 20%–25% corners: radial smear blur + local contrast drop
          final cornerW =
              ((distSq - outerStartSq) / outerSpanSq).clamp(0.0, 1.0) * strength;
          final invLen = 1.0 / math.sqrt(distSq);
          final step = maxRadialStep * cornerW;
          final rx = dx * invLen * step;
          final ry = dy * invLen * step;

          final pIn = source.getPixel(
            (x - rx).round().clamp(0, width - 1),
            (y - ry).round().clamp(0, height - 1),
          );
          final pOut = source.getPixel(
            (x + rx).round().clamp(0, width - 1),
            (y + ry).round().clamp(0, height - 1),
          );

          final smearR = (c.r + pIn.r + pOut.r + avgR) * 0.25;
          final smearG = (c.g + pIn.g + pOut.g + avgG) * 0.25;
          final smearB = (c.b + pIn.b + pOut.b + avgB) * 0.25;

          final mix = (0.48 * cornerW).clamp(0.0, 0.55);
          final invMix = 1.0 - mix;
          // Mild local contrast compression in outer corners
          final nr = c.r * invMix + smearR * mix;
          final ng = c.g * invMix + smearG * mix;
          final nb = c.b * invMix + smearB * mix;
          final contrastDrop = 1.0 - 0.12 * cornerW;

          out.getPixel(x, y)
            ..r = (128.0 + (nr - 128.0) * contrastDrop).clamp(0.0, 255.0).round()
            ..g = (128.0 + (ng - 128.0) * contrastDrop).clamp(0.0, 255.0).round()
            ..b = (128.0 + (nb - 128.0) * contrastDrop).clamp(0.0, 255.0).round();
        }
      }
    }
    return out;
  }

  /// Compact Carl Zeiss Sonnar 38mm f/2.8 MTF profile:
  /// crisp center sharpness (+8%) with gently softened outer corners (-10%).
  static img.Image _applyCenterWeightedOptics(img.Image source) {
    final width = source.width;
    final height = source.height;
    final invHalfW = 2.0 / math.max(1, width);
    final invHalfH = 2.0 / math.max(1, height);
    final out = source.clone();

    for (var y = 1; y < height - 1; y++) {
      final dy = y * invHalfH - 1.0;
      final dy2 = dy * dy;
      for (var x = 1; x < width - 1; x++) {
        final dx = x * invHalfW - 1.0;
        final distSq = dx * dx + dy2;

        final c = source.getPixel(x, y);
        final l = source.getPixel(x - 1, y);
        final r = source.getPixel(x + 1, y);
        final t = source.getPixel(x, y - 1);
        final b = source.getPixel(x, y + 1);

        final avgR = (c.r * 2 + l.r + r.r + t.r + b.r) / 6.0;
        final avgG = (c.g * 2 + l.g + r.g + t.g + b.g) / 6.0;
        final avgB = (c.b * 2 + l.b + r.b + t.b + b.b) / 6.0;

        if (distSq < 0.45) {
          // Center zone: crisp +8% micro-sharpness
          final centerW = 1.0 - (distSq / 0.45);
          final sharp = 0.14 * centerW;
          out.getPixel(x, y)
            ..r = (c.r + (c.r - avgR) * sharp).clamp(0.0, 255.0).round()
            ..g = (c.g + (c.g - avgG) * sharp).clamp(0.0, 255.0).round()
            ..b = (c.b + (c.b - avgB) * sharp).clamp(0.0, 255.0).round();
        } else if (distSq > 0.55) {
          // Outer corners: subtle -10% radial corner softness
          final cornerW = ((distSq - 0.55) / 1.45).clamp(0.0, 1.0);
          final soft = 0.32 * cornerW;
          final invSoft = 1.0 - soft;
          out.getPixel(x, y)
            ..r = (c.r * invSoft + avgR * soft).round()
            ..g = (c.g * invSoft + avgG * soft).round()
            ..b = (c.b * invSoft + avgB * soft).round();
        }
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
  /// (e.g. 12–18/255 faded film blacks) and input 1.0 -> [highlightCeiling]
  /// (e.g. 240–245/255 soft highlight roll-off).
  static Float64List buildToneLut(FilterConfig filter) {
    final lut = Float64List(256);
    final lift = filter.shadowLift.clamp(0.0, 0.35);
    final ceiling = filter.highlightCeiling.clamp(lift + 0.2, 1.0);
    final contrast = filter.contrastStrength;

    for (var i = 0; i < 256; i++) {
      final x = i / 255.0;
      final sCurve = x * x * (3.0 - 2.0 * x);
      var contrasted = x + (sCurve - x) * (contrast * 1.35);
      // Narrow Polaroid 600 dynamic range: bright upper tones bloom faster toward creamy white.
      if (filter.hasPolaroidFrame && contrasted > 0.65) {
        final hi = (contrasted - 0.65) / 0.35;
        contrasted = 0.65 + (hi + hi * (1.0 - hi) * 0.35) * 0.35;
      }
      final shoulder = contrasted > 0.80
          ? 0.80 + (contrasted - 0.80) * (1.0 - (contrasted - 0.80) * 0.32)
          : contrasted;
      final maxShoulder = 0.80 + 0.20 * (1.0 - 0.20 * 0.32);
      final normalized = (shoulder / maxShoulder).clamp(0.0, 1.0);
      final mapped = lift + normalized * (ceiling - lift);
      lut[i] = mapped.clamp(0.0, 1.0) * 255.0;
    }
    return lut;
  }

  /// Applies smooth per-hue selective HSL & subtle vibrance adjustments.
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

    // Subtle vibrance lifts muted tones without oversaturating already vivid colors.
    if (hsl.vibranceBoost != 0.0) {
      s += hsl.vibranceBoost * (1.0 - s) * s * 1.8;
    }

    final redW = _hueBandWeight(h, center: 6.0, halfWidth: 22.0);
    final orangeW = _hueBandWeight(h, center: 28.0, halfWidth: 26.0);
    final yellowW = _hueBandWeight(h, center: 58.0, halfWidth: 26.0);
    final greenW = _hueBandWeight(h, center: 122.0, halfWidth: 46.0);
    final blueW = _hueBandWeight(h, center: 222.0, halfWidth: 44.0);

    if (redW > 0 && hsl.redToOrangeHueShiftDeg != 0) {
      h += hsl.redToOrangeHueShiftDeg * redW;
    }
    if (greenW > 0) {
      h += hsl.greenHueShiftDeg * greenW;
      s *= 1.0 - (1.0 - hsl.greenSaturationScale) * greenW;
    }
    if (yellowW > 0) {
      h += hsl.yellowHueShiftDeg * yellowW;
    }
    if (orangeW > 0) {
      if (hsl.orangeSaturationScale != 1.0) {
        s *= 1.0 - (1.0 - hsl.orangeSaturationScale) * orangeW;
      }
      if (hsl.orangeLuminanceBoost != 0) {
        l += hsl.orangeLuminanceBoost * orangeW * (1.0 - l * 0.55) * (0.4 + 0.6 * s);
      }
    }
    if (blueW > 0) {
      h += hsl.blueHueShiftDeg * blueW;
      s *= 1.0 - (1.0 - hsl.blueSaturationScale) * blueW;
      if (hsl.blueLuminanceBoost != 0) {
        l += hsl.blueLuminanceBoost * blueW * (0.35 + 0.65 * s);
      }
    }

    h = ((h % 360.0) + 360.0) % 360.0;
    s = s.clamp(0.0, 1.0);
    l = l.clamp(0.0, 1.0);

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
    return t * t * (3.0 - 2.0 * t);
  }

  /// Extracts brightest specular highlight pixels and applies 2-pass blur
  /// for realistic warm red-orange film halation.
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
        if (lum > 0.74) {
          final excess = ((lum - 0.74) / 0.26).clamp(0.0, 1.0);
          grid[rowOffset + x] = excess * excess;
        }
      }
    }

    final temp = Float32List(bw * bh);
    const radius = 5;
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
    required img.Image? opticalSource,
    required _BloomField? bloom,
    required FilterConfig filter,
    required DateTime capturedAt,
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
    final caStrength = filter.chromaticAberration;
    final caMaxShift = caStrength * math.max(1.5, width * 0.0022);
    final barrelK = filter.barrelDistortion;
    final barrelZoom = barrelK > 0 ? 1.0 / (1.0 + barrelK * 0.6) : 1.0;

    final sTint = filter.shadowTintValue;
    final sR = ((sTint >> 16) & 0xFF).toDouble();
    final sG = ((sTint >> 8) & 0xFF).toDouble();
    final sB = (sTint & 0xFF).toDouble();

    final hTint = filter.highlightTintValue;
    final hR = ((hTint >> 16) & 0xFF).toDouble();
    final hG = ((hTint >> 8) & 0xFF).toDouble();
    final hB = (hTint & 0xFF).toDouble();
    final hStrength = filter.highlightTintStrength;

    // Subtle per-shot leak offset so Holga gaffer-tape light leaks vary organically across frames
    final leakPhase = filter.holgaSweetSpotOptics
        ? ((capturedAt.millisecondsSinceEpoch % 1000) / 1000.0) * math.pi * 2.0
        : 0.4;
    final leakShiftX = filter.holgaSweetSpotOptics
        ? (((capturedAt.second % 7) - 3) * 0.012)
        : 0.0;

    var seed = 0x5DEECE66D;

    for (var y = 0; y < height; y++) {
      final dy = y * invHalfH - 1.0;
      final dy2 = dy * dy;
      final normY = y / height;

      for (var x = 0; x < width; x++) {
        final dx = x * invHalfW - 1.0;
        final distSq = dx * dx + dy2;

        final pixel = target.getPixel(x, y);
        double r;
        double g;
        double b;

        // STAGE 1: Optical Barrel Distortion & Edge Chromatic Aberration
        if (opticalSource != null) {
          double srcX = x.toDouble();
          double srcY = y.toDouble();
          if (barrelK > 0.0005) {
            final factor = (1.0 + barrelK * distSq) * barrelZoom;
            srcX = halfW + (dx * factor) * halfW;
            srcY = halfH + (dy * factor) * halfH;
          }

          final baseX = srcX.round().clamp(0, width - 1);
          final baseY = srcY.round().clamp(0, height - 1);
          final centerSample = opticalSource.getPixel(baseX, baseY);
          r = centerSample.r.toDouble();
          g = centerSample.g.toDouble();
          b = centerSample.b.toDouble();

          if (caStrength > 0.04 && distSq > 0.16) {
            final edgeFactor = ((distSq - 0.16) / 1.84).clamp(0.0, 1.0);
            final shiftX = dx * caMaxShift * edgeFactor;
            final shiftY = dy * caMaxShift * edgeFactor;

            final rx = (srcX + shiftX).round().clamp(0, width - 1);
            final ry = (srcY + shiftY).round().clamp(0, height - 1);
            final bx = (srcX - shiftX).round().clamp(0, width - 1);
            final by = (srcY - shiftY).round().clamp(0, height - 1);

            r = opticalSource.getPixel(rx, ry).r.toDouble();
            if (caStrength > 0.70) {
              // Uncorrected single-element plastic lens shifts Green subtly too for 3-channel fringing
              final gx = (srcX + shiftX * 0.35).round().clamp(0, width - 1);
              final gy = (srcY - shiftY * 0.25).round().clamp(0, height - 1);
              g = opticalSource.getPixel(gx, gy).g.toDouble();
            }
            b = opticalSource.getPixel(bx, by).b.toDouble();
          }
        } else {
          r = pixel.r.toDouble();
          g = pixel.g.toDouble();
          b = pixel.b.toDouble();
        }

        // STAGE 2: Specular Highlight Halation & Nikon SIC Emerald-Magenta Ghost Flare
        if (bloom != null) {
          final normX = x / width;
          if (filter.halationStrength > 0.04) {
            final halo = (bloom.sample(normX, normY) * bloom.strength)
                .clamp(0.0, 1.0);
            if (halo > 0.002) {
              final dstR = (r / 255.0).clamp(0.0, 1.0);
              final dstG = (g / 255.0).clamp(0.0, 1.0);
              final dstB = (b / 255.0).clamp(0.0, 1.0);

              final srcR = (bloom.tintR * halo).clamp(0.0, 1.0);
              final srcG = (bloom.tintG * halo).clamp(0.0, 1.0);
              final srcB = (bloom.tintB * halo).clamp(0.0, 1.0);

              r = (1.0 - (1.0 - dstR) * (1.0 - srcR)) * 255.0;
              g = (1.0 - (1.0 - dstG) * (1.0 - srcG)) * 255.0;
              b = (1.0 - (1.0 - dstB) * (1.0 - srcB)) * 255.0;
            }
          }

          // Opposite-axis optical ghost flare in emerald/magenta SIC coating tint
          if (filter.sicFlareStrength > 0.04) {
            final ghostSample = bloom.sample(1.0 - normX, 1.0 - normY);
            if (ghostSample > 0.14) {
              final flare = ((ghostSample - 0.14) * filter.sicFlareStrength * 0.45)
                  .clamp(0.0, 0.45);
              // Emerald center shifting subtly toward magenta near outer edge
              final edgeMix = (distSq * 0.5).clamp(0.0, 1.0);
              final fR = (0.14 + 0.56 * edgeMix) * flare;
              final fG = (0.76 - 0.46 * edgeMix) * flare;
              final fB = (0.54 + 0.34 * edgeMix) * flare;

              final dstR = (r / 255.0).clamp(0.0, 1.0);
              final dstG = (g / 255.0).clamp(0.0, 1.0);
              final dstB = (b / 255.0).clamp(0.0, 1.0);

              r = (1.0 - (1.0 - dstR) * (1.0 - fR)) * 255.0;
              g = (1.0 - (1.0 - dstG) * (1.0 - fG)) * 255.0;
              b = (1.0 - (1.0 - dstB) * (1.0 - fB)) * 255.0;
            }
          }
        }

        // STAGE 3: Film Chemical Color Matrix + Selective HSL + Tone Curve + Split Toning
        var nr = m[0] * r + m[1] * g + m[2] * b + m[4];
        var ng = m[5] * r + m[6] * g + m[7] * b + m[9];
        var nb = m[10] * r + m[11] * g + m[12] * b + m[14];

        if (hasSelectiveHsl) {
          final adjusted = applySelectiveHsl(nr, ng, nb, hsl);
          nr = adjusted.$1;
          ng = adjusted.$2;
          nb = adjusted.$3;
        }

        nr = lut[nr.clamp(0.0, 255.0).round()];
        ng = lut[ng.clamp(0.0, 255.0).round()];
        nb = lut[nb.clamp(0.0, 255.0).round()];

        final lum = (0.299 * nr + 0.587 * ng + 0.114 * nb) / 255.0;
        final shadowWeight = (1.0 - lum) * (1.0 - lum) * 0.36;
        final highlightWeight = lum * lum * hStrength;

        nr = nr * (1.0 - shadowWeight) + sR * shadowWeight;
        ng = ng * (1.0 - shadowWeight) + sG * shadowWeight;
        nb = nb * (1.0 - shadowWeight) + sB * shadowWeight;

        nr = nr * (1.0 - highlightWeight) + hR * highlightWeight;
        ng = ng * (1.0 - highlightWeight) + hG * highlightWeight;
        nb = nb * (1.0 - highlightWeight) + hB * highlightWeight;

        // STAGE 4: Optical Vignette, Direct Flash Fall-off (TLA 200 / T2 / Mju-II / QuickSnap), & Light Leak
        if (filter.directFlashStrength > 0.01) {
          final flashStr = filter.directFlashStrength;
          final isOverpowered = flashStr > 0.85;
          final isDisposableMudFlash = filter.shadowLift >= 0.07;
          // Crisp on-camera center flash sheen + inverse-square background fall-off
          final centerWeight = (1.0 - (distSq / (isOverpowered ? 0.52 : 0.60)))
              .clamp(0.0, 1.0);
          final centerBoost = 1.0 +
              (centerWeight *
                  centerWeight *
                  (isOverpowered || isDisposableMudFlash ? 0.24 : 0.16) *
                  flashStr);
          final edgeFalloff =
              ((distSq - (isOverpowered ? 0.16 : 0.22)) / 1.78).clamp(0.0, 1.0);
          final bgDrop = 1.0 -
              (edgeFalloff *
                  edgeFalloff *
                  (isOverpowered ? 0.78 : 0.56) *
                  flashStr);
          final flashGain = centerBoost * bgDrop;
          nr *= flashGain;
          ng *= flashGain;
          nb *= flashGain;
          // Disposable flash background falls into foggy greenish-black mud instead of pure digital black
          if (isDisposableMudFlash && edgeFalloff > 0.05) {
            final mudMix = (edgeFalloff * edgeFalloff * 0.42 * flashStr)
                .clamp(0.0, 0.45);
            nr = nr * (1.0 - mudMix) + sR * mudMix;
            ng = ng * (1.0 - mudMix) + sG * mudMix;
            nb = nb * (1.0 - mudMix) + sB * mudMix;
          }
          // Crisp specular subject highlight pop / flat disposable hotspot near center
          final specThreshold = isDisposableMudFlash
              ? 0.52
              : (isOverpowered ? 0.62 : 0.68);
          if (centerWeight > 0.22 && lum > specThreshold) {
            final spec = (lum - specThreshold) *
                centerWeight *
                flashStr *
                (isOverpowered ? 48.0 : 36.0);
            nr += spec;
            ng += spec * (isOverpowered ? 0.99 : 0.98);
            nb += spec * (isOverpowered ? 0.97 : 0.94);
          }
        }

        if (vignetteStrength > 0.001) {
          if (filter.tunnelVignette && distSq > 0.04) {
            // Tight circular tunnel vignette (Lomo LC-A 45%–55% / Holga 6x6 mask 40%–50% feather)
            final span = filter.holgaSweetSpotOptics ? 1.36 : 1.48;
            final t = ((distSq - 0.04) / span).clamp(0.0, 1.0);
            final smoothFalloff = t * t * (3.0 - 2.0 * t);
            final mult = filter.holgaSweetSpotOptics ? 1.48 : 1.42;
            final factor = (1.0 - (smoothFalloff * vignetteStrength * mult))
                .clamp(0.03, 1.0);
            nr *= factor;
            ng *= factor;
            nb *= factor;
            // Holga plastic body: outer corners fade saturation slightly & shift cool-purple
            if (filter.holgaSweetSpotOptics && distSq > 0.42) {
              final shiftW = ((distSq - 0.42) / 1.58).clamp(0.0, 1.0) * 0.28;
              final gray = 0.299 * nr + 0.587 * ng + 0.114 * nb;
              nr = nr * (1.0 - shiftW) + (gray + 5.0) * shiftW;
              ng = ng * (1.0 - shiftW) + (gray - 2.0) * shiftW;
              nb = nb * (1.0 - shiftW) + (gray + 8.0) * shiftW;
            }
          } else if (distSq > 0.08) {
            final t = ((distSq - 0.08) / 1.92).clamp(0.0, 1.0);
            final smoothFalloff = t * t * (3.0 - 2.0 * t);
            final factor = 1.0 - (smoothFalloff * vignetteStrength * 0.90);
            nr *= factor;
            ng *= factor;
            nb *= factor;
          }
        }

        if (leakStrength > 0.001) {
          final normX = x / width;
          if (filter.verticalDoorLightLeak) {
            // Lomo LC-A / Holga 120N film-door leak: fiery vertical #FF2A00–#FF9900 streaks on left/right edges
            final rxCenter = (0.91 + leakShiftX).clamp(0.84, 0.96);
            final lxCenter = (0.05 - leakShiftX * 0.6).clamp(0.02, 0.11);
            final rightStreak =
                math.exp(-((normX - rxCenter) * (normX - rxCenter)) / 0.0038) *
                    (0.70 + 0.30 * math.sin(normY * math.pi * 2.2 + leakPhase)) *
                    leakStrength;
            final leftStreak =
                math.exp(-((normX - lxCenter) * (normX - lxCenter)) / 0.0022) *
                    (0.55 + 0.45 * math.cos(normY * math.pi * 1.6 - leakPhase)) *
                    leakStrength *
                    0.72;
            final hotCore = math.exp(
                    -((normX - (rxCenter + 0.015)) * (normX - (rxCenter + 0.015))) /
                        0.0007) *
                leakStrength *
                0.55;
            final totalRed = rightStreak + leftStreak;

            nr += 240.0 * totalRed + 210.0 * hotCore;
            ng += 68.0 * totalRed + 130.0 * hotCore;
            nb += 8.0 * totalRed + 18.0 * hotCore;
          } else if (filter.curvedBarrelLightLeak) {
            // Aging Olympus µ[mju:]-II rubber lens-barrel seal: thin curved orange-white arc on edge
            final ax = normX - 1.16;
            final ay = (normY - 0.50) * 1.15;
            final arcDist = math.sqrt(ax * ax + ay * ay);
            final ringDelta = (arcDist - 0.36).abs();
            final thinArc =
                math.exp(-(ringDelta * ringDelta) / 0.0028) * leakStrength;
            final softHalo =
                math.exp(-(ringDelta * ringDelta) / 0.016) * leakStrength * 0.48;
            final edgeFade = ((normX - 0.52) / 0.48).clamp(0.0, 1.0);
            final core = thinArc * edgeFade;
            final glow = softHalo * edgeFade;

            nr += 210.0 * core + 175.0 * glow;
            ng += 155.0 * core + 72.0 * glow;
            nb += 96.0 * core + 20.0 * glow;
          } else {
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
        }

        // Optional Polaroid 600 horizontal roller pressure marks & top-corner opacification fog
        if (filter.polaroidChemistryArtifacts) {
          final normX = x / width;
          // Faint horizontal roller pressure lines across developer spread
          final rollerBand = math.sin(normY * math.pi * 22.0) * 0.5 + 0.5;
          final rollerTint = (rollerBand * rollerBand * 6.5) - 2.5;
          nr += rollerTint;
          ng += rollerTint;
          nb += rollerTint * 1.1;

          // Milky blue-white opacification failure streaks near top edge/corners
          if (normY < 0.26) {
            final topFade = ((0.26 - normY) / 0.26);
            final streakWave =
                0.55 + 0.45 * math.sin(normX * math.pi * 5.0 + 0.8);
            final cornerWeight =
                0.35 + 0.65 * ((normX - 0.5).abs() * 2.0).clamp(0.0, 1.0);
            final fog = (topFade * topFade * streakWave * cornerWeight * 0.36)
                .clamp(0.0, 0.38);
            nr = nr * (1.0 - fog) + 216.0 * fog;
            ng = ng * (1.0 - fog) + 234.0 * fog;
            nb = nb * (1.0 - fog) + 244.0 * fog;
          }
        }

        // STAGE 5: Monochromatic Organic Film Grain (concentrated in midtones & shadows)
        if (grainBase > 0.01) {
          seed = (seed * 1664525 + 1013904223) & 0x7FFFFFFF;
          final rawNoise = (seed / 0x7FFFFFFF) * 2.0 - 1.0;
          // Peaks in midtones & shadows, tapers gently out in bright highlights.
          final highlightRollOff = (1.0 - lum * lum).clamp(0.08, 1.0);
          final midtoneBoost = 0.45 + 0.55 * (4.0 * lum * (1.0 - lum));
          final monoGrain = rawNoise * grainBase * highlightRollOff * midtoneBoost;
          nr += monoGrain;
          ng += monoGrain;
          nb += monoGrain;
        }

        pixel
          ..r = nr.clamp(0.0, 255.0).round()
          ..g = ng.clamp(0.0, 255.0).round()
          ..b = nb.clamp(0.0, 255.0).round();
      }
    }
  }

  /// STAGE 6: Glowing LED 90s quartz date stamp (#FF5A1F EOS / #FF6B2B Contax T2).
  static void _drawRetroDateStamp(
    img.Image image,
    DateTime capturedAt,
    int colorValue,
  ) {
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

    final mainR = (colorValue >> 16) & 0xFF;
    final mainG = (colorValue >> 8) & 0xFF;
    final mainB = colorValue & 0xFF;

    for (final offset in const [(-2, 0), (2, 0), (0, -2), (0, 2)]) {
      img.drawString(
        image,
        label,
        font: font,
        x: x + offset.$1,
        y: y + offset.$2,
        color: img.ColorRgb8(
          (mainR * 0.72).round(),
          (mainG * 0.36).round(),
          (mainB * 0.25).round(),
        ),
      );
    }
    img.drawString(
      image,
      label,
      font: font,
      x: x,
      y: y,
      color: img.ColorRgb8(mainR, mainG, mainB),
    );
  }

  /// Draws an authentic rough, slightly asymmetric black 6x6 plastic film-gate mask border
  /// mimicking full-frame darkroom prints from a Holga 120N.
  static void _applyRoughHolgaFilmBorder(img.Image image) {
    final width = image.width;
    final height = image.height;
    final baseBorder = math.max(8, (math.min(width, height) * 0.032).round());
    final cornerRad = baseBorder * 1.6;

    for (var y = 0; y < height; y++) {
      final ny = y / math.max(1, height);
      final leftEdge = baseBorder +
          (math.sin(ny * 29.0) * 1.6 + math.cos(ny * 71.0) * 1.1).round();
      final rightEdge = width -
          baseBorder -
          1 +
          (math.cos(ny * 23.0 + 0.9) * 1.8 + math.sin(ny * 67.0) * 1.0).round();

      for (var x = 0; x < width; x++) {
        final nx = x / math.max(1, width);
        final topEdge = baseBorder +
            (math.sin(nx * 31.0 + 0.5) * 1.5 + math.cos(nx * 61.0) * 1.0)
                .round();
        final bottomEdge = height -
            baseBorder -
            1 +
            (math.cos(nx * 27.0 + 1.3) * 1.9 + math.sin(nx * 59.0) * 1.0)
                .round();

        var outside =
            x < leftEdge || x > rightEdge || y < topEdge || y > bottomEdge;

        // Slightly rounded rough corners of the Holga 6x6 plastic film gate
        if (!outside) {
          final dxCorner = math.min(x - leftEdge, rightEdge - x);
          final dyCorner = math.min(y - topEdge, bottomEdge - y);
          if (dxCorner < cornerRad && dyCorner < cornerRad) {
            final cx = cornerRad - dxCorner;
            final cy = cornerRad - dyCorner;
            if (cx * cx + cy * cy > cornerRad * cornerRad) {
              outside = true;
            }
          }
        }

        if (outside) {
          image.getPixel(x, y)
            ..r = 10
            ..g = 9
            ..b = 11;
        }
      }
    }
  }

  /// Authentic physical Polaroid 600 frame proportions:
  /// 7.9×7.9 cm 1:1 image inside 10.7×8.8 cm #F6F5F0 textured white instant paper.
  static img.Image _applyPolaroidFrame(img.Image photo) {
    final sideBorder = math.max(14, (photo.width * 0.057).round());
    final topBorder = sideBorder;
    final bottomBorder = math.max(54, (photo.width * 0.297).round());

    final canvas = img.Image(
      width: photo.width + sideBorder * 2,
      height: photo.height + topBorder + bottomBorder,
    );
    img.fill(canvas, color: img.ColorRgb8(246, 245, 240)); // #F6F5F0

    // Subtle organic matte instant-paper fiber texture on the frame
    var paperSeed = 0x600F6F5;
    for (var y = 0; y < canvas.height; y++) {
      final insideY = y >= topBorder && y < topBorder + photo.height;
      for (var x = 0; x < canvas.width; x++) {
        if (insideY && x >= sideBorder && x < sideBorder + photo.width) {
          continue;
        }
        paperSeed = (paperSeed * 1664525 + 1013904223) & 0x7FFFFFFF;
        final delta = ((paperSeed & 7) - 3);
        canvas.getPixel(x, y)
          ..r = (246 + delta).clamp(238, 252)
          ..g = (245 + delta).clamp(237, 251)
          ..b = (240 + delta).clamp(232, 247);
      }
    }

    img.drawRect(
      canvas,
      x1: sideBorder - 2,
      y1: topBorder - 2,
      x2: sideBorder + photo.width + 1,
      y2: topBorder + photo.height + 1,
      color: img.ColorRgb8(216, 213, 205),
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
