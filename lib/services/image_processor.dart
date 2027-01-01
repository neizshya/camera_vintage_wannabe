import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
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

  static const MethodChannel _nativeChannel = MethodChannel(
    'com.neizshya.vintagecamera/metadata',
  );

  // Android CPU fallback cap (~12MP full-res without OOM on 50MP+ sensors).
  // On iOS, native Metal GPU CoreImage renders at FULL native sensor resolution (including 48MP!).
  static const int _maxLongEdge = 4096;
  static const int _jpegQuality = 95;
  static const int _lutSize = 17;

  static FilterConfig? _cachedLutFilter;
  static Uint8List? _cachedLutBytes;

  static Uint8List _getOrBuildColorCubeBytes(FilterConfig filter) {
    final cached = _cachedLutBytes;
    if (cached != null && _cachedLutFilter == filter) {
      return cached;
    }
    final built = buildColorCubeRgba(filter).buffer.asUint8List();
    _cachedLutFilter = filter;
    _cachedLutBytes = built;
    return built;
  }

  Future<String> processFile({
    required String sourcePath,
    required FilterConfig filter,
    required DateTime capturedAt,
    bool disableApertureBokeh = false,
    String? depthPath,
    double? focusPointX,
    double? focusPointY,
    bool applyPhysicalOrientation = false,
    String? captureOrientation,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final timestamp = capturedAt.millisecondsSinceEpoch;
    final outputPath = '${tempDir.path}/vintage_$timestamp.jpg';

    // Fast path on iOS: full-resolution (12MP / 24MP / 48MP) Metal GPU CoreImage pipeline
    // with zero raw RGBA disk round-trip and exact 17x17x17 3D LUT parity.
    if (Platform.isIOS) {
      try {
        final year = (capturedAt.year % 100).toString().padLeft(2, '0');
        final month = capturedAt.month.toString().padLeft(2, '0');
        final day = capturedAt.day.toString().padLeft(2, '0');
        final cubeBytes = _getOrBuildColorCubeBytes(filter);
        final rendered = await _nativeChannel.invokeMapMethod<String, dynamic>(
          'renderVintagePhoto',
          <String, Object>{
            'sourcePath': sourcePath,
            'outputPath': outputPath,
            'lutData': cubeBytes,
            'lutSize': _lutSize,
            'quality': _jpegQuality / 100.0,
            'portraitAspectRatio': filter.portraitAspectRatio,
            'softness': filter.softness,
            'ortonGlowStrength': filter.ortonGlowStrength,
            'clarityBoost': filter.clarityBoost,
            'centerWeightedSharpness': filter.centerWeightedSharpness,
            'smearyCornerStrength': filter.smearyCornerStrength,
            'holgaSweetSpotOptics': filter.holgaSweetSpotOptics,
            'chromaticAberration': filter.chromaticAberration,
            'barrelDistortion': filter.barrelDistortion,
            'halationStrength': filter.halationStrength,
            'halationColorValue': filter.halationColorValue,
            'sicFlareStrength': filter.sicFlareStrength,
            'directFlashStrength': filter.directFlashStrength,
            'vignetteIntensity': filter.vignetteIntensity,
            'tunnelVignette': filter.tunnelVignette,
            'lightLeakIntensity': filter.lightLeakIntensity,
            'verticalDoorLightLeak': filter.verticalDoorLightLeak,
            'curvedBarrelLightLeak': filter.curvedBarrelLightLeak,
            'polaroidChemistryArtifacts': filter.polaroidChemistryArtifacts,
            'grainIntensity': filter.grainIntensity,
            'shadowTintValue': filter.shadowTintValue,
            'shadowLift': filter.shadowLift,
            'showDateStamp': filter.showDateStamp,
            'dateStampText': "'$year $month $day",
            'dateStampColorValue': filter.dateStampColorValue,
            'roughFilmMaskBorder': filter.roughFilmMaskBorder,
            'hasPolaroidFrame': filter.hasPolaroidFrame,
            'apertureFNumber': filter.apertureFNumber,
            'focalLengthMm': filter.focalLengthMm,
            'bokehStyle': filter.bokehStyle,
            'disableApertureBokeh': disableApertureBokeh,
            if (depthPath != null && depthPath.isNotEmpty)
              'depthPath': depthPath,
            'focusPointX': ?focusPointX,
            'focusPointY': ?focusPointY,
            'applyPhysicalOrientation': applyPhysicalOrientation,
            'captureOrientation': ?captureOrientation,
            'capturedAtMillis': capturedAt.millisecondsSinceEpoch,
          },
        );
        final renderedPath = rendered?['outputPath'] as String?;
        if (renderedPath != null && renderedPath.isNotEmpty) {
          return renderedPath;
        }
      } on MissingPluginException {
        // Fall through to native decode/encode or pure-Dart fallback in tests.
      } on PlatformException {
        // Fall through to fallback pipeline if CoreImage encounters an edge case.
      }
    }

    final rawInPath = '${tempDir.path}/vintage_in_$timestamp.rgba';
    final rawOutPath = '${tempDir.path}/vintage_out_$timestamp.rgba';

    try {
      final decoded = await _nativeChannel.invokeMapMethod<String, dynamic>(
        'decodePhotoToRgba',
        <String, Object>{
          'sourcePath': sourcePath,
          'outputRawPath': rawInPath,
          'maxLongEdge': _maxLongEdge,
          'apertureFNumber': filter.apertureFNumber,
          'focalLengthMm': filter.focalLengthMm,
          'bokehStyle': filter.bokehStyle,
          'disableApertureBokeh': disableApertureBokeh,
          'applyPhysicalOrientation': applyPhysicalOrientation,
          'captureOrientation': ?captureOrientation,
        },
      );

      final width = (decoded?['width'] as num?)?.toInt() ?? 0;
      final height = (decoded?['height'] as num?)?.toInt() ?? 0;
      if (width > 0 && height > 0) {
        final (outW, outH) = await Isolate.run(() {
          final inBytes = File(rawInPath).readAsBytesSync();
          final source = img.Image.fromBytes(
            width: width,
            height: height,
            bytes: inBytes.buffer,
            bytesOffset: inBytes.offsetInBytes,
            numChannels: 4,
            format: img.Format.uint8,
            order: img.ChannelOrder.rgba,
          );
          final processed = _processWorkingImage(
            working: source,
            filter: filter,
            capturedAt: capturedAt,
          );
          File(rawOutPath).writeAsBytesSync(_rgbaBytes(processed), flush: true);
          return (processed.width, processed.height);
        });

        await _nativeChannel.invokeMethod<bool>(
          'encodeRgbaToJpeg',
          <String, Object>{
            'rawPath': rawOutPath,
            'width': outW,
            'height': outH,
            'outputPath': outputPath,
            'quality': _jpegQuality / 100.0,
          },
        );
        return outputPath;
      }
    } on MissingPluginException {
      // Fall back to pure-Dart JPEG decode/encode in tests or unsupported targets.
    } on PlatformException {
      // Fall back to pure-Dart pipeline if native codec encounters an edge case.
    } finally {
      _tryDeleteFile(rawInPath);
      _tryDeleteFile(rawOutPath);
    }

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

  static void _tryDeleteFile(String path) {
    try {
      final f = File(path);
      if (f.existsSync()) f.deleteSync();
    } catch (_) {
      // Ignore temp file cleanup errors.
    }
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
    working = _processWorkingImage(
      working: working,
      filter: filter,
      capturedAt: capturedAt,
    );

    return Uint8List.fromList(img.encodeJpg(working, quality: _jpegQuality));
  }

  static img.Image _processWorkingImage({
    required img.Image working,
    required FilterConfig filter,
    required DateTime capturedAt,
  }) {
    var current = _cropToAspectRatio(working, filter.portraitAspectRatio);
    current = _resizeIfNeeded(current, _maxLongEdge);
    current = _ensureRgba8(current);

    // Lens MTF profile: Holga 30% sweet spot + dreamy radial/swirl blur,
    // plastic 1-element (QuickSnap), sharp-center/smeary-corner (Mju-II / Lomo),
    // Sonnar (Contax T2), plastic soft-focus (Polaroid), or crisp 35mm glass
    // acutance (EOS 300 / Leica M6 / Nikkor FM2n / Zeiss G2).
    if (filter.holgaSweetSpotOptics) {
      current = _applyHolgaSweetSpotOptics(current);
    } else if (filter.softness > 0.04 && filter.smearyCornerStrength > 0.01) {
      current = _applyPlasticLensOptics(
        current,
        filter.softness,
        filter.smearyCornerStrength,
      );
    } else if (filter.smearyCornerStrength > 0.01) {
      current = _applyMjuSmearyOptics(current, filter.smearyCornerStrength);
    } else if (filter.centerWeightedSharpness) {
      current = _applyCenterWeightedOptics(current);
    } else if (filter.clarityBoost > 0.02) {
      current = _applyMicroClarity(current, filter.clarityBoost);
    } else if (filter.softness >= 0.26) {
      current = _applyMicroSoftness(current, filter.softness);
    } else if (filter.softness >= 0.12) {
      current = _applyMicroSoftness(current, filter.softness * 0.65);
    } else {
      // Crisp 35mm glass detail preservation
      current = _applyMicroClarity(current, 0.10);
    }

    // Whole-frame soft Orton / diffusion glow (e.g. Polaroid 600 116mm f/11 dreamy spread).
    if (filter.ortonGlowStrength > 0.01) {
      current = _applyOrtonDiffusionGlow(current, filter.ortonGlowStrength);
    }

    // Precompute specular highlight bloom (for halation and/or Nikon SIC ghost flare).
    final _BloomField? bloom =
        (filter.halationStrength > 0.04 || filter.sicFlareStrength > 0.04)
            ? _computeHalationBloom(current, filter)
            : null;

    // Copy flat RGBA bytes when optical barrel distortion or edge CA needs offset sampling.
    final bool needsOpticalSource =
        filter.chromaticAberration > 0.04 || filter.barrelDistortion > 0.001;
    final Uint8List? opticalBytes =
        needsOpticalSource ? Uint8List.fromList(_rgbaBytes(current)) : null;

    _applyAnalogFilmPass(
      target: current,
      opticalBytes: opticalBytes,
      bloom: bloom,
      filter: filter,
      capturedAt: capturedAt,
    );

    if (filter.showDateStamp) {
      _drawRetroDateStamp(current, capturedAt, filter.dateStampColorValue);
    }

    if (filter.roughFilmMaskBorder) {
      _applyRoughHolgaFilmBorder(current);
    }

    if (filter.hasPolaroidFrame) {
      current = _applyPolaroidFrame(current);
    }

    return current;
  }

  static img.Image _ensureRgba8(img.Image source) {
    final expectedLen = source.width * source.height * 4;
    if (source.numChannels == 4 &&
        source.format == img.Format.uint8 &&
        source.data != null &&
        source.data!.toUint8List().length == expectedLen) {
      return source;
    }
    return source.convert(
      format: img.Format.uint8,
      numChannels: 4,
      alpha: 255,
    );
  }

  static Uint8List _rgbaBytes(img.Image image) => image.data!.toUint8List();

  static int _clampByte(int v) => v < 0 ? 0 : (v > 255 ? 255 : v);

  /// Gently reduces harsh smartphone digital oversharpening via a 3x3 cross blend.
  static img.Image _applyMicroSoftness(img.Image source, double softness) {
    final mix = (softness * 0.50).clamp(0.0, 0.45);
    final invMix = 1.0 - mix;
    final mixOver6 = mix / 6.0;
    final width = source.width;
    final height = source.height;
    final src = _rgbaBytes(source);
    final out = source.clone();
    final dst = _rgbaBytes(out);
    final rowStride = width << 2;

    for (var y = 1; y < height - 1; y++) {
      final row = y * rowStride;
      final rowUp = row - rowStride;
      final rowDn = row + rowStride;
      for (var x = 1; x < width - 1; x++) {
        final i = row + (x << 2);
        final iL = i - 4;
        final iR = i + 4;
        final iT = rowUp + (x << 2);
        final iB = rowDn + (x << 2);

        final cR = src[i];
        final cG = src[i + 1];
        final cB = src[i + 2];

        final sumR = (cR << 1) + src[iL] + src[iR] + src[iT] + src[iB];
        final sumG =
            (cG << 1) + src[iL + 1] + src[iR + 1] + src[iT + 1] + src[iB + 1];
        final sumB =
            (cB << 1) + src[iL + 2] + src[iR + 2] + src[iT + 2] + src[iB + 2];

        dst[i] = (cR * invMix + sumR * mixOver6 + 0.5).toInt();
        dst[i + 1] = (cG * invMix + sumG * mixOver6 + 0.5).toInt();
        dst[i + 2] = (cB * invMix + sumB * mixOver6 + 0.5).toInt();
      }
    }
    return out;
  }

  /// Dreamy whole-frame Orton / diffusion glow (medium radius, 10%–16% opacity)
  /// characteristic of single-element plastic Polaroid 600 optics.
  static img.Image _applyOrtonDiffusionGlow(img.Image source, double strength) {
    final width = source.width;
    final height = source.height;
    final src = _rgbaBytes(source);
    final bw = math.min(140, math.max(24, width ~/ 10));
    final bh = math.max(24, (bw * height / width).round());
    final rGrid = Float32List(bw * bh);
    final gGrid = Float32List(bw * bh);
    final bGrid = Float32List(bw * bh);
    final scaleX = width / bw;
    final scaleY = height / bh;

    for (var y = 0; y < bh; y++) {
      final sy = (y * scaleY).floor().clamp(0, height - 1);
      final srcRow = sy * (width << 2);
      final row = y * bw;
      for (var x = 0; x < bw; x++) {
        final sx = (x * scaleX).floor().clamp(0, width - 1);
        final si = srcRow + (sx << 2);
        rGrid[row + x] = src[si].toDouble();
        gGrid[row + x] = src[si + 1].toDouble();
        bGrid[row + x] = src[si + 2].toDouble();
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
          final invCount = 1.0 / count;
          tR[row + x] = sR * invCount;
          tG[row + x] = sG * invCount;
          tB[row + x] = sB * invCount;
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
          final invCount = 1.0 / count;
          rGrid[idx] = sR * invCount;
          gGrid[idx] = sG * invCount;
          bGrid[idx] = sB * invCount;
        }
      }
    }

    final mix = strength.clamp(0.0, 0.30);
    final invMix = 1.0 - mix;
    final xMap = Int32List(width);
    final xMap1 = Int32List(width);
    final txMap = Float32List(width);
    final xScale = (bw - 1) / math.max(1, width);
    for (var x = 0; x < width; x++) {
      final fx = (x * xScale).clamp(0.0, (bw - 1).toDouble());
      final x0 = fx.floor();
      xMap[x] = x0;
      xMap1[x] = x0 + 1 < bw ? x0 + 1 : bw - 1;
      txMap[x] = fx - x0;
    }

    final yScale = (bh - 1) / math.max(1, height);
    const inv255 = 1.0 / 255.0;

    for (var y = 0; y < height; y++) {
      final fy = (y * yScale).clamp(0.0, (bh - 1).toDouble());
      final y0 = fy.floor();
      final y1 = y0 + 1 < bh ? y0 + 1 : bh - 1;
      final ty = fy - y0;
      final invTy = 1.0 - ty;
      final row0 = y0 * bw;
      final row1 = y1 * bw;
      var i = y * (width << 2);

      for (var x = 0; x < width; x++, i += 4) {
        final x0 = xMap[x];
        final x1 = xMap1[x];
        final tx = txMap[x];
        final i00 = row0 + x0;
        final i10 = row0 + x1;
        final i01 = row1 + x0;
        final i11 = row1 + x1;

        final blurR =
            (rGrid[i00] + (rGrid[i10] - rGrid[i00]) * tx) * invTy +
                (rGrid[i01] + (rGrid[i11] - rGrid[i01]) * tx) * ty;
        final blurG =
            (gGrid[i00] + (gGrid[i10] - gGrid[i00]) * tx) * invTy +
                (gGrid[i01] + (gGrid[i11] - gGrid[i01]) * tx) * ty;
        final blurB =
            (bGrid[i00] + (bGrid[i10] - bGrid[i00]) * tx) * invTy +
                (bGrid[i01] + (bGrid[i11] - bGrid[i01]) * tx) * ty;

        final pR = src[i];
        final pG = src[i + 1];
        final pB = src[i + 2];

        final screenR =
            (1.0 - (1.0 - pR * inv255) * (1.0 - blurR * inv255)) * 255.0;
        final screenG =
            (1.0 - (1.0 - pG * inv255) * (1.0 - blurG * inv255)) * 255.0;
        final screenB =
            (1.0 - (1.0 - pB * inv255) * (1.0 - blurB * inv255)) * 255.0;

        src[i] = _clampByte(
          (pR * invMix + (screenR * 0.65 + blurR * 0.35) * mix + 0.5).toInt(),
        );
        src[i + 1] = _clampByte(
          (pG * invMix + (screenG * 0.65 + blurG * 0.35) * mix + 0.5).toInt(),
        );
        src[i + 2] = _clampByte(
          (pB * invMix + (screenB * 0.65 + blurB * 0.35) * mix + 0.5).toInt(),
        );
      }
    }
    return source;
  }

  /// Adds crisp optical micro-contrast / acutance for sharp 35mm glass lenses.
  static img.Image _applyMicroClarity(img.Image source, double clarity) {
    final amount = (clarity * 1.95).clamp(0.22, 0.72);
    const inv6 = 1.0 / 6.0;
    final width = source.width;
    final height = source.height;
    final src = _rgbaBytes(source);
    final out = source.clone();
    final dst = _rgbaBytes(out);
    final rowStride = width << 2;

    for (var y = 1; y < height - 1; y++) {
      final row = y * rowStride;
      final rowUp = row - rowStride;
      final rowDn = row + rowStride;
      for (var x = 1; x < width - 1; x++) {
        final i = row + (x << 2);
        final iL = i - 4;
        final iR = i + 4;
        final iT = rowUp + (x << 2);
        final iB = rowDn + (x << 2);

        final cR = src[i];
        final cG = src[i + 1];
        final cB = src[i + 2];

        final avgR = ((cR << 1) + src[iL] + src[iR] + src[iT] + src[iB]) * inv6;
        final avgG = ((cG << 1) +
                src[iL + 1] +
                src[iR + 1] +
                src[iT + 1] +
                src[iB + 1]) *
            inv6;
        final avgB = ((cB << 1) +
                src[iL + 2] +
                src[iR + 2] +
                src[iT + 2] +
                src[iB + 2]) *
            inv6;

        dst[i] = _clampByte((cR + (cR - avgR) * amount + 0.5).toInt());
        dst[i + 1] = _clampByte((cG + (cG - avgG) * amount + 0.5).toInt());
        dst[i + 2] = _clampByte((cB + (cB - avgB) * amount + 0.5).toInt());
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
    final maxX = width - 1;
    final maxY = height - 1;
    final invHalfW = 2.0 / math.max(1, width);
    final invHalfH = 2.0 / math.max(1, height);
    final maxRadialStep = math.max(3.0, math.min(width, height) * 0.0085);
    const inv6 = 1.0 / 6.0;
    final src = _rgbaBytes(source);
    final out = source.clone();
    final dst = _rgbaBytes(out);
    final rowStride = width << 2;

    for (var y = 1; y < height - 1; y++) {
      final dy = y * invHalfH - 1.0;
      final dy2 = dy * dy;
      final row = y * rowStride;
      final rowUp = row - rowStride;
      final rowDn = row + rowStride;

      for (var x = 1; x < width - 1; x++) {
        final dx = x * invHalfW - 1.0;
        final distSq = dx * dx + dy2;
        final i = row + (x << 2);
        final iL = i - 4;
        final iR = i + 4;
        final iT = rowUp + (x << 2);
        final iB = rowDn + (x << 2);

        final cR = src[i];
        final cG = src[i + 1];
        final cB = src[i + 2];

        final avgR = ((cR << 1) + src[iL] + src[iR] + src[iT] + src[iB]) * inv6;
        final avgG = ((cG << 1) +
                src[iL + 1] +
                src[iR + 1] +
                src[iT + 1] +
                src[iB + 1]) *
            inv6;
        final avgB = ((cB << 1) +
                src[iL + 2] +
                src[iR + 2] +
                src[iT + 2] +
                src[iB + 2]) *
            inv6;

        if (distSq < 0.09) {
          final centerW = 1.0 - (distSq / 0.09);
          final sharp = 0.24 * centerW;
          dst[i] = _clampByte((cR + (cR - avgR) * sharp + 0.5).toInt());
          dst[i + 1] = _clampByte((cG + (cG - avgG) * sharp + 0.5).toInt());
          dst[i + 2] = _clampByte((cB + (cB - avgB) * sharp + 0.5).toInt());
        } else {
          final edgeW = ((distSq - 0.09) / 1.91).clamp(0.0, 1.0);
          final invLen = 1.0 / math.sqrt(distSq);
          final nx = dx * invLen;
          final ny = dy * invLen;
          final step = maxRadialStep * edgeW;
          final rx1 = (nx - ny * 0.18) * step;
          final ry1 = (ny + nx * 0.18) * step;
          final rx2 = (nx + ny * 0.18) * step * 1.65;
          final ry2 = (ny - nx * 0.18) * step * 1.65;

          final p1x = (x - rx1).round().clamp(0, maxX);
          final p1y = (y - ry1).round().clamp(0, maxY);
          final p2x = (x + rx1).round().clamp(0, maxX);
          final p2y = (y + ry1).round().clamp(0, maxY);
          final p3x = (x - rx2).round().clamp(0, maxX);
          final p3y = (y - ry2).round().clamp(0, maxY);
          final p4x = (x + rx2).round().clamp(0, maxX);
          final p4y = (y + ry2).round().clamp(0, maxY);

          final i1 = p1y * rowStride + (p1x << 2);
          final i2 = p2y * rowStride + (p2x << 2);
          final i3 = p3y * rowStride + (p3x << 2);
          final i4 = p4y * rowStride + (p4x << 2);

          final blurR =
              (cR + avgR + src[i1] + src[i2] + src[i3] + src[i4]) * inv6;
          final blurG = (cG +
                  avgG +
                  src[i1 + 1] +
                  src[i2 + 1] +
                  src[i3 + 1] +
                  src[i4 + 1]) *
              inv6;
          final blurB = (cB +
                  avgB +
                  src[i1 + 2] +
                  src[i2 + 2] +
                  src[i3 + 2] +
                  src[i4 + 2]) *
              inv6;

          final mix = (0.78 * edgeW).clamp(0.0, 0.82);
          final invMix = 1.0 - mix;
          dst[i] = _clampByte((cR * invMix + blurR * mix + 0.5).toInt());
          dst[i + 1] = _clampByte((cG * invMix + blurG * mix + 0.5).toInt());
          dst[i + 2] = _clampByte((cB * invMix + blurB * mix + 0.5).toInt());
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
    final maxX = width - 1;
    final maxY = height - 1;
    final invHalfW = 2.0 / math.max(1, width);
    final invHalfH = 2.0 / math.max(1, height);
    final baseSoft = (softness * 0.62).clamp(0.18, 0.42);
    final invBaseSoft = 1.0 - baseSoft;
    final maxRadialStep = math.max(2.0, math.min(width, height) * 0.0055);
    const inv6 = 1.0 / 6.0;
    const inv3 = 1.0 / 3.0;
    final src = _rgbaBytes(source);
    final out = source.clone();
    final dst = _rgbaBytes(out);
    final rowStride = width << 2;

    for (var y = 1; y < height - 1; y++) {
      final dy = y * invHalfH - 1.0;
      final dy2 = dy * dy;
      final row = y * rowStride;
      final rowUp = row - rowStride;
      final rowDn = row + rowStride;

      for (var x = 1; x < width - 1; x++) {
        final dx = x * invHalfW - 1.0;
        final distSq = dx * dx + dy2;
        final i = row + (x << 2);
        final iL = i - 4;
        final iR = i + 4;
        final iT = rowUp + (x << 2);
        final iB = rowDn + (x << 2);

        final cR = src[i];
        final cG = src[i + 1];
        final cB = src[i + 2];

        final avgR = ((cR << 1) + src[iL] + src[iR] + src[iT] + src[iB]) * inv6;
        final avgG = ((cG << 1) +
                src[iL + 1] +
                src[iR + 1] +
                src[iT + 1] +
                src[iB + 1]) *
            inv6;
        final avgB = ((cB << 1) +
                src[iL + 2] +
                src[iR + 2] +
                src[iT + 2] +
                src[iB + 2]) *
            inv6;

        var nr = cR * invBaseSoft + avgR * baseSoft;
        var ng = cG * invBaseSoft + avgG * baseSoft;
        var nb = cB * invBaseSoft + avgB * baseSoft;

        if (distSq > 0.48) {
          final edgeW =
              ((distSq - 0.48) / 1.52).clamp(0.0, 1.0) * smearStrength;
          final invLen = 1.0 / math.sqrt(distSq);
          final step = maxRadialStep * edgeW;
          final rx = dx * invLen * step;
          final ry = dy * invLen * step;

          final ix1 = (x - rx).round().clamp(0, maxX);
          final iy1 = (y - ry).round().clamp(0, maxY);
          final ix2 = (x + rx).round().clamp(0, maxX);
          final iy2 = (y + ry).round().clamp(0, maxY);

          final iIn = iy1 * rowStride + (ix1 << 2);
          final iOut = iy2 * rowStride + (ix2 << 2);

          final smearR = (nr + src[iIn] + src[iOut]) * inv3;
          final smearG = (ng + src[iIn + 1] + src[iOut + 1]) * inv3;
          final smearB = (nb + src[iIn + 2] + src[iOut + 2]) * inv3;

          final mix = (0.58 * edgeW).clamp(0.0, 0.65);
          final invMix = 1.0 - mix;
          nr = nr * invMix + smearR * mix;
          ng = ng * invMix + smearG * mix;
          nb = nb * invMix + smearB * mix;
        }

        dst[i] = _clampByte((nr + 0.5).toInt());
        dst[i + 1] = _clampByte((ng + 0.5).toInt());
        dst[i + 2] = _clampByte((nb + 0.5).toInt());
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
    final maxX = width - 1;
    final maxY = height - 1;
    final invHalfW = 2.0 / math.max(1, width);
    final invHalfH = 2.0 / math.max(1, height);
    final maxRadialStep = math.max(1.5, math.min(width, height) * 0.0045);
    const inv6 = 1.0 / 6.0;
    final src = _rgbaBytes(source);
    final out = source.clone();
    final dst = _rgbaBytes(out);
    final rowStride = width << 2;

    final outerStartSq = strength >= 0.95 ? 0.54 : 0.64;
    final invOuterSpanSq = 1.0 / (2.0 - outerStartSq);

    for (var y = 1; y < height - 1; y++) {
      final dy = y * invHalfH - 1.0;
      final dy2 = dy * dy;
      final row = y * rowStride;
      final rowUp = row - rowStride;
      final rowDn = row + rowStride;

      for (var x = 1; x < width - 1; x++) {
        final dx = x * invHalfW - 1.0;
        final distSq = dx * dx + dy2;

        if (distSq >= 0.42 && distSq <= outerStartSq) continue;

        final i = row + (x << 2);
        final iL = i - 4;
        final iR = i + 4;
        final iT = rowUp + (x << 2);
        final iB = rowDn + (x << 2);

        final cR = src[i];
        final cG = src[i + 1];
        final cB = src[i + 2];

        final avgR = ((cR << 1) + src[iL] + src[iR] + src[iT] + src[iB]) * inv6;
        final avgG = ((cG << 1) +
                src[iL + 1] +
                src[iR + 1] +
                src[iT + 1] +
                src[iB + 1]) *
            inv6;
        final avgB = ((cB << 1) +
                src[iL + 2] +
                src[iR + 2] +
                src[iT + 2] +
                src[iB + 2]) *
            inv6;

        if (distSq < 0.42) {
          final centerW = 1.0 - (distSq / 0.42);
          final sharp = 0.38 * centerW;
          dst[i] = _clampByte((cR + (cR - avgR) * sharp + 0.5).toInt());
          dst[i + 1] = _clampByte((cG + (cG - avgG) * sharp + 0.5).toInt());
          dst[i + 2] = _clampByte((cB + (cB - avgB) * sharp + 0.5).toInt());
        } else {
          final cornerW =
              ((distSq - outerStartSq) * invOuterSpanSq).clamp(0.0, 1.0) *
                  strength;
          final invLen = 1.0 / math.sqrt(distSq);
          final step = maxRadialStep * cornerW;
          final rx = dx * invLen * step;
          final ry = dy * invLen * step;

          final ix1 = (x - rx).round().clamp(0, maxX);
          final iy1 = (y - ry).round().clamp(0, maxY);
          final ix2 = (x + rx).round().clamp(0, maxX);
          final iy2 = (y + ry).round().clamp(0, maxY);

          final iIn = iy1 * rowStride + (ix1 << 2);
          final iOut = iy2 * rowStride + (ix2 << 2);

          final smearR = (cR + src[iIn] + src[iOut] + avgR) * 0.25;
          final smearG = (cG + src[iIn + 1] + src[iOut + 1] + avgG) * 0.25;
          final smearB = (cB + src[iIn + 2] + src[iOut + 2] + avgB) * 0.25;

          final mix = (0.48 * cornerW).clamp(0.0, 0.55);
          final invMix = 1.0 - mix;
          final nr = cR * invMix + smearR * mix;
          final ng = cG * invMix + smearG * mix;
          final nb = cB * invMix + smearB * mix;
          final contrastDrop = 1.0 - 0.12 * cornerW;

          dst[i] = _clampByte((128.0 + (nr - 128.0) * contrastDrop + 0.5).toInt());
          dst[i + 1] =
              _clampByte((128.0 + (ng - 128.0) * contrastDrop + 0.5).toInt());
          dst[i + 2] =
              _clampByte((128.0 + (nb - 128.0) * contrastDrop + 0.5).toInt());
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
    const inv6 = 1.0 / 6.0;
    final src = _rgbaBytes(source);
    final out = source.clone();
    final dst = _rgbaBytes(out);
    final rowStride = width << 2;

    for (var y = 1; y < height - 1; y++) {
      final dy = y * invHalfH - 1.0;
      final dy2 = dy * dy;
      final row = y * rowStride;
      final rowUp = row - rowStride;
      final rowDn = row + rowStride;

      for (var x = 1; x < width - 1; x++) {
        final dx = x * invHalfW - 1.0;
        final distSq = dx * dx + dy2;
        if (distSq >= 0.45 && distSq <= 0.55) continue;

        final i = row + (x << 2);
        final iL = i - 4;
        final iR = i + 4;
        final iT = rowUp + (x << 2);
        final iB = rowDn + (x << 2);

        final cR = src[i];
        final cG = src[i + 1];
        final cB = src[i + 2];

        final avgR = ((cR << 1) + src[iL] + src[iR] + src[iT] + src[iB]) * inv6;
        final avgG = ((cG << 1) +
                src[iL + 1] +
                src[iR + 1] +
                src[iT + 1] +
                src[iB + 1]) *
            inv6;
        final avgB = ((cB << 1) +
                src[iL + 2] +
                src[iR + 2] +
                src[iT + 2] +
                src[iB + 2]) *
            inv6;

        if (distSq < 0.45) {
          final centerW = 1.0 - (distSq / 0.45);
          final sharp = 0.30 * centerW;
          dst[i] = _clampByte((cR + (cR - avgR) * sharp + 0.5).toInt());
          dst[i + 1] = _clampByte((cG + (cG - avgG) * sharp + 0.5).toInt());
          dst[i + 2] = _clampByte((cB + (cB - avgB) * sharp + 0.5).toInt());
        } else {
          final cornerW = ((distSq - 0.55) / 1.45).clamp(0.0, 1.0);
          final soft = 0.32 * cornerW;
          final invSoft = 1.0 - soft;
          dst[i] = (cR * invSoft + avgR * soft + 0.5).toInt();
          dst[i + 1] = (cG * invSoft + avgG * soft + 0.5).toInt();
          dst[i + 2] = (cB * invSoft + avgB * soft + 0.5).toInt();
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

  /// Builds a 17x17x17 RGBA float32 3D Color Cube ordered for Apple CoreImage
  /// `CIColorCubeWithColorSpace` (R fastest, then G, then B, normalized 0.0–1.0).
  static Float32List buildColorCubeRgba(FilterConfig filter) {
    const n = _lutSize;
    final rgbCube = _buildColorGradingCube(filter);
    final rgba = Float32List(n * n * n * 4);
    const inv255 = 1.0 / 255.0;
    const strideR = n * n * 3;
    const strideG = n * 3;

    var dst = 0;
    for (var ib = 0; ib < n; ib++) {
      for (var ig = 0; ig < n; ig++) {
        for (var ir = 0; ir < n; ir++) {
          final src = ir * strideR + ig * strideG + ib * 3;
          rgba[dst++] = (rgbCube[src] * inv255).clamp(0.0, 1.0);
          rgba[dst++] = (rgbCube[src + 1] * inv255).clamp(0.0, 1.0);
          rgba[dst++] = (rgbCube[src + 2] * inv255).clamp(0.0, 1.0);
          rgba[dst++] = 1.0;
        }
      }
    }
    return rgba;
  }

  /// Precomputes a compact 17x17x17 3D Color Grading LUT (~59 KB, L1-cache friendly)
  /// fusing Stage 3: Color Matrix -> Selective HSL/Vibrance -> Film Tone Curve ->
  /// Shadow/Highlight Split Toning, eliminating per-pixel HSL conversions.
  static Float32List _buildColorGradingCube(FilterConfig filter) {
    const n = _lutSize;
    const step = 255.0 / (n - 1);
    final cube = Float32List(n * n * n * 3);

    final m = filter.colorMatrix;
    final lut = buildToneLut(filter);
    final hsl = filter.selectiveHsl;
    final hasSelectiveHsl = hsl != null && !hsl.isIdentity;

    final sTint = filter.shadowTintValue;
    final sR = ((sTint >> 16) & 0xFF).toDouble();
    final sG = ((sTint >> 8) & 0xFF).toDouble();
    final sB = (sTint & 0xFF).toDouble();

    final hTint = filter.highlightTintValue;
    final hR = ((hTint >> 16) & 0xFF).toDouble();
    final hG = ((hTint >> 8) & 0xFF).toDouble();
    final hB = (hTint & 0xFF).toDouble();
    final hStrength = filter.highlightTintStrength;

    var offset = 0;
    for (var ir = 0; ir < n; ir++) {
      final r = ir * step;
      for (var ig = 0; ig < n; ig++) {
        final g = ig * step;
        for (var ib = 0; ib < n; ib++) {
          final b = ib * step;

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

          cube[offset++] = nr;
          cube[offset++] = ng;
          cube[offset++] = nb;
        }
      }
    }
    return cube;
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
        l += hsl.orangeLuminanceBoost *
            orangeW *
            (1.0 - l * 0.55) *
            (0.4 + 0.6 * s);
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
    final width = source.width;
    final height = source.height;
    final src = _rgbaBytes(source);
    final bw = math.min(180, math.max(24, width ~/ 10));
    final bh = math.max(24, (bw * height / width).round());
    final grid = Float32List(bw * bh);

    final scaleX = width / bw;
    final scaleY = height / bh;
    const inv255 = 1.0 / 255.0;

    for (var y = 0; y < bh; y++) {
      final sy = (y * scaleY).floor().clamp(0, height - 1);
      final srcRow = sy * (width << 2);
      final rowOffset = y * bw;
      for (var x = 0; x < bw; x++) {
        final sx = (x * scaleX).floor().clamp(0, width - 1);
        final si = srcRow + (sx << 2);
        final lum =
            (0.299 * src[si] + 0.587 * src[si + 1] + 0.114 * src[si + 2]) *
                inv255;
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
    required Uint8List? opticalBytes,
    required _BloomField? bloom,
    required FilterConfig filter,
    required DateTime capturedAt,
  }) {
    final cube = _buildColorGradingCube(filter);
    const lutMax = _lutSize - 1;
    const lutScale = lutMax / 255.0;
    const strideR = _lutSize * _lutSize * 3;
    const strideG = _lutSize * 3;
    const inv255 = 1.0 / 255.0;

    final data = _rgbaBytes(target);
    final width = target.width;
    final height = target.height;
    final maxX = width - 1;
    final maxY = height - 1;
    final rowStride = width << 2;
    final halfW = width * 0.5;
    final halfH = height * 0.5;
    final invW = 1.0 / math.max(1, width);
    final invH = 1.0 / math.max(1, height);
    final invHalfW = 2.0 * invW;
    final invHalfH = 2.0 * invH;

    final vignetteStrength = filter.vignetteIntensity;
    final grainBase = filter.grainIntensity * 30.0;
    final leakStrength = filter.lightLeakIntensity;
    final caStrength = filter.chromaticAberration;
    final caMaxShift = caStrength * math.max(1.5, width * 0.0022);
    final barrelK = filter.barrelDistortion;
    final hasBarrel = barrelK > 0.0005;
    final hasCa = caStrength > 0.04;
    final hasGreenCa = caStrength > 0.70;
    final barrelZoom = barrelK > 0 ? 1.0 / (1.0 + barrelK * 0.6) : 1.0;

    final hasHalation = bloom != null && filter.halationStrength > 0.04;
    final hasSicFlare = bloom != null && filter.sicFlareStrength > 0.04;
    final hasDirectFlash = filter.directFlashStrength > 0.01;
    final flashStr = filter.directFlashStrength;
    final isOverpoweredFlash = flashStr > 0.85;
    final isDisposableMudFlash = filter.shadowLift >= 0.07;
    final hasVignette = vignetteStrength > 0.001;
    final tunnelVignette = filter.tunnelVignette;
    final isHolga = filter.holgaSweetSpotOptics;
    final hasLeak = leakStrength > 0.001;
    final hasPolaroidArtifacts = filter.polaroidChemistryArtifacts;
    final hasGrain = grainBase > 0.01;

    final sTint = filter.shadowTintValue;
    final sR = ((sTint >> 16) & 0xFF).toDouble();
    final sG = ((sTint >> 8) & 0xFF).toDouble();
    final sB = (sTint & 0xFF).toDouble();

    final leakPhase = isHolga
        ? ((capturedAt.millisecondsSinceEpoch % 1000) / 1000.0) * math.pi * 2.0
        : 0.4;
    final leakShiftX = isHolga ? (((capturedAt.second % 7) - 3) * 0.012) : 0.0;
    final rxCenter = (0.91 + leakShiftX).clamp(0.84, 0.96);
    final lxCenter = (0.05 - leakShiftX * 0.6).clamp(0.02, 0.11);

    // Precompute horizontal Gaussian curves for vertical door leaks (avoids exp() per pixel)
    Float32List? doorRightX;
    Float32List? doorLeftX;
    Float32List? doorHotX;
    if (hasLeak && filter.verticalDoorLightLeak) {
      doorRightX = Float32List(width);
      doorLeftX = Float32List(width);
      doorHotX = Float32List(width);
      for (var x = 0; x < width; x++) {
        final nx = x * invW;
        final dr = nx - rxCenter;
        final dl = nx - lxCenter;
        final dh = nx - (rxCenter + 0.015);
        doorRightX[x] = math.exp(-(dr * dr) / 0.0038) * leakStrength;
        doorLeftX[x] = math.exp(-(dl * dl) / 0.0022) * leakStrength * 0.72;
        doorHotX[x] = math.exp(-(dh * dh) / 0.0007) * leakStrength * 0.55;
      }
    }

    // Precompute horizontal Polaroid opacifier wave
    Float32List? polaroidFogX;
    if (hasPolaroidArtifacts) {
      polaroidFogX = Float32List(width);
      for (var x = 0; x < width; x++) {
        final nx = x * invW;
        final streakWave = 0.55 + 0.45 * math.sin(nx * math.pi * 5.0 + 0.8);
        final cornerWeight =
            0.35 + 0.65 * ((nx - 0.5).abs() * 2.0).clamp(0.0, 1.0);
        polaroidFogX[x] = streakWave * cornerWeight * 0.36;
      }
    }

    var seed = 0x5DEECE66D;

    for (var y = 0; y < height; y++) {
      final dy = y * invHalfH - 1.0;
      final dy2 = dy * dy;
      final normY = y * invH;
      final rowOffset = y * rowStride;

      final doorRightY = (hasLeak && filter.verticalDoorLightLeak)
          ? (0.70 + 0.30 * math.sin(normY * math.pi * 2.2 + leakPhase))
          : 0.0;
      final doorLeftY = (hasLeak && filter.verticalDoorLightLeak)
          ? (0.55 + 0.45 * math.cos(normY * math.pi * 1.6 - leakPhase))
          : 0.0;
      final genericLeakY =
          (hasLeak && !filter.verticalDoorLightLeak && !filter.curvedBarrelLightLeak)
              ? (0.65 + 0.35 * math.sin(normY * math.pi * 1.4 - 0.4))
              : 0.0;
      final oneMinusNormYSq = (1.0 - normY) * (1.0 - normY);

      final rollerTint = hasPolaroidArtifacts
          ? (() {
              final b = math.sin(normY * math.pi * 22.0) * 0.5 + 0.5;
              return (b * b * 6.5) - 2.5;
            })()
          : 0.0;
      final topFadeSq = (hasPolaroidArtifacts && normY < 0.26)
          ? (() {
              final tf = (0.26 - normY) / 0.26;
              return tf * tf;
            })()
          : 0.0;

      for (var x = 0; x < width; x++) {
        final dx = x * invHalfW - 1.0;
        final distSq = dx * dx + dy2;
        final idx = rowOffset + (x << 2);

        double r;
        double g;
        double b;

        // STAGE 1: Optical Barrel Distortion & Edge Chromatic Aberration
        if (opticalBytes != null) {
          double srcX = x.toDouble();
          double srcY = y.toDouble();
          if (hasBarrel) {
            final factor = (1.0 + barrelK * distSq) * barrelZoom;
            srcX = halfW + (dx * factor) * halfW;
            srcY = halfH + (dy * factor) * halfH;
          }

          final baseX = srcX.round().clamp(0, maxX);
          final baseY = srcY.round().clamp(0, maxY);
          final baseIdx = baseY * rowStride + (baseX << 2);
          r = opticalBytes[baseIdx].toDouble();
          g = opticalBytes[baseIdx + 1].toDouble();
          b = opticalBytes[baseIdx + 2].toDouble();

          if (hasCa && distSq > 0.16) {
            final edgeFactor = ((distSq - 0.16) / 1.84).clamp(0.0, 1.0);
            final shiftX = dx * caMaxShift * edgeFactor;
            final shiftY = dy * caMaxShift * edgeFactor;

            final rx = (srcX + shiftX).round().clamp(0, maxX);
            final ry = (srcY + shiftY).round().clamp(0, maxY);
            final bx = (srcX - shiftX).round().clamp(0, maxX);
            final by = (srcY - shiftY).round().clamp(0, maxY);

            r = opticalBytes[ry * rowStride + (rx << 2)].toDouble();
            if (hasGreenCa) {
              final gx = (srcX + shiftX * 0.35).round().clamp(0, maxX);
              final gy = (srcY - shiftY * 0.25).round().clamp(0, maxY);
              g = opticalBytes[gy * rowStride + (gx << 2) + 1].toDouble();
            }
            b = opticalBytes[by * rowStride + (bx << 2) + 2].toDouble();
          }
        } else {
          r = data[idx].toDouble();
          g = data[idx + 1].toDouble();
          b = data[idx + 2].toDouble();
        }

        // STAGE 2: Specular Highlight Halation & Nikon SIC Emerald-Magenta Ghost Flare
        if (hasHalation || hasSicFlare) {
          final normX = x * invW;
          if (hasHalation) {
            final halo =
                (bloom.sample(normX, normY) * bloom.strength).clamp(0.0, 1.0);
            if (halo > 0.002) {
              final dstR = (r * inv255).clamp(0.0, 1.0);
              final dstG = (g * inv255).clamp(0.0, 1.0);
              final dstB = (b * inv255).clamp(0.0, 1.0);

              final srcR = (bloom.tintR * halo).clamp(0.0, 1.0);
              final srcG = (bloom.tintG * halo).clamp(0.0, 1.0);
              final srcB = (bloom.tintB * halo).clamp(0.0, 1.0);

              r = (1.0 - (1.0 - dstR) * (1.0 - srcR)) * 255.0;
              g = (1.0 - (1.0 - dstG) * (1.0 - srcG)) * 255.0;
              b = (1.0 - (1.0 - dstB) * (1.0 - srcB)) * 255.0;
            }
          }

          if (hasSicFlare) {
            final ghostSample = bloom.sample(1.0 - normX, 1.0 - normY);
            if (ghostSample > 0.14) {
              final flare =
                  ((ghostSample - 0.14) * filter.sicFlareStrength * 0.45)
                      .clamp(0.0, 0.45);
              final edgeMix = (distSq * 0.5).clamp(0.0, 1.0);
              final fR = (0.14 + 0.56 * edgeMix) * flare;
              final fG = (0.76 - 0.46 * edgeMix) * flare;
              final fB = (0.54 + 0.34 * edgeMix) * flare;

              final dstR = (r * inv255).clamp(0.0, 1.0);
              final dstG = (g * inv255).clamp(0.0, 1.0);
              final dstB = (b * inv255).clamp(0.0, 1.0);

              r = (1.0 - (1.0 - dstR) * (1.0 - fR)) * 255.0;
              g = (1.0 - (1.0 - dstG) * (1.0 - fG)) * 255.0;
              b = (1.0 - (1.0 - dstB) * (1.0 - fB)) * 255.0;
            }
          }
        }

        // STAGE 3: Fused 17x17x17 3D LUT trilinear lookup
        // (ColorMatrix + Selective HSL + Film Tone Curve + Split Toning)
        final fr = (r < 0.0 ? 0.0 : (r > 255.0 ? 255.0 : r)) * lutScale;
        final fg = (g < 0.0 ? 0.0 : (g > 255.0 ? 255.0 : g)) * lutScale;
        final fb = (b < 0.0 ? 0.0 : (b > 255.0 ? 255.0 : b)) * lutScale;

        final r0 = fr.toInt();
        final g0 = fg.toInt();
        final b0 = fb.toInt();
        final r1 = r0 < lutMax ? r0 + 1 : lutMax;
        final g1 = g0 < lutMax ? g0 + 1 : lutMax;
        final b1 = b0 < lutMax ? b0 + 1 : lutMax;
        final dr = fr - r0;
        final dg = fg - g0;
        final db = fb - b0;
        final idr = 1.0 - dr;
        final idg = 1.0 - dg;
        final idb = 1.0 - db;

        final oR0 = r0 * strideR;
        final oR1 = r1 * strideR;
        final oG0 = g0 * strideG;
        final oG1 = g1 * strideG;
        final oB0 = b0 * 3;
        final oB1 = b1 * 3;

        final c000 = oR0 + oG0 + oB0;
        final c001 = oR0 + oG0 + oB1;
        final c010 = oR0 + oG1 + oB0;
        final c011 = oR0 + oG1 + oB1;
        final c100 = oR1 + oG0 + oB0;
        final c101 = oR1 + oG0 + oB1;
        final c110 = oR1 + oG1 + oB0;
        final c111 = oR1 + oG1 + oB1;

        final w000 = idr * idg * idb;
        final w001 = idr * idg * db;
        final w010 = idr * dg * idb;
        final w011 = idr * dg * db;
        final w100 = dr * idg * idb;
        final w101 = dr * idg * db;
        final w110 = dr * dg * idb;
        final w111 = dr * dg * db;

        var nr = cube[c000] * w000 +
            cube[c001] * w001 +
            cube[c010] * w010 +
            cube[c011] * w011 +
            cube[c100] * w100 +
            cube[c101] * w101 +
            cube[c110] * w110 +
            cube[c111] * w111;
        var ng = cube[c000 + 1] * w000 +
            cube[c001 + 1] * w001 +
            cube[c010 + 1] * w010 +
            cube[c011 + 1] * w011 +
            cube[c100 + 1] * w100 +
            cube[c101 + 1] * w101 +
            cube[c110 + 1] * w110 +
            cube[c111 + 1] * w111;
        var nb = cube[c000 + 2] * w000 +
            cube[c001 + 2] * w001 +
            cube[c010 + 2] * w010 +
            cube[c011 + 2] * w011 +
            cube[c100 + 2] * w100 +
            cube[c101 + 2] * w101 +
            cube[c110 + 2] * w110 +
            cube[c111 + 2] * w111;

        final lum = (0.299 * nr + 0.587 * ng + 0.114 * nb) * inv255;

        // STAGE 4: Optical Vignette, Direct Flash Fall-off, & Light Leak
        if (hasDirectFlash) {
          final centerWeight =
              (1.0 - (distSq / (isOverpoweredFlash ? 0.52 : 0.60)))
                  .clamp(0.0, 1.0);
          final centerBoost = 1.0 +
              (centerWeight *
                  centerWeight *
                  (isOverpoweredFlash || isDisposableMudFlash ? 0.24 : 0.16) *
                  flashStr);
          final edgeFalloff =
              ((distSq - (isOverpoweredFlash ? 0.16 : 0.22)) / 1.78)
                  .clamp(0.0, 1.0);
          final bgDrop = 1.0 -
              (edgeFalloff *
                  edgeFalloff *
                  (isOverpoweredFlash ? 0.78 : 0.56) *
                  flashStr);
          final flashGain = centerBoost * bgDrop;
          nr *= flashGain;
          ng *= flashGain;
          nb *= flashGain;

          if (isDisposableMudFlash && edgeFalloff > 0.05) {
            final mudMix = (edgeFalloff * edgeFalloff * 0.42 * flashStr)
                .clamp(0.0, 0.45);
            final invMud = 1.0 - mudMix;
            nr = nr * invMud + sR * mudMix;
            ng = ng * invMud + sG * mudMix;
            nb = nb * invMud + sB * mudMix;
          }

          final specThreshold = isDisposableMudFlash
              ? 0.52
              : (isOverpoweredFlash ? 0.62 : 0.68);
          if (centerWeight > 0.22 && lum > specThreshold) {
            final spec = (lum - specThreshold) *
                centerWeight *
                flashStr *
                (isOverpoweredFlash ? 48.0 : 36.0);
            nr += spec;
            ng += spec * (isOverpoweredFlash ? 0.99 : 0.98);
            nb += spec * (isOverpoweredFlash ? 0.97 : 0.94);
          }
        }

        if (hasVignette) {
          if (tunnelVignette && distSq > 0.04) {
            final span = isHolga ? 1.36 : 1.48;
            final t = ((distSq - 0.04) / span).clamp(0.0, 1.0);
            final smoothFalloff = t * t * (3.0 - 2.0 * t);
            final mult = isHolga ? 1.48 : 1.42;
            final factor =
                (1.0 - (smoothFalloff * vignetteStrength * mult)).clamp(0.03, 1.0);
            nr *= factor;
            ng *= factor;
            nb *= factor;
            if (isHolga && distSq > 0.42) {
              final shiftW = ((distSq - 0.42) / 1.58).clamp(0.0, 1.0) * 0.28;
              final invShift = 1.0 - shiftW;
              final gray = 0.299 * nr + 0.587 * ng + 0.114 * nb;
              nr = nr * invShift + (gray + 5.0) * shiftW;
              ng = ng * invShift + (gray - 2.0) * shiftW;
              nb = nb * invShift + (gray + 8.0) * shiftW;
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

        if (hasLeak) {
          if (doorRightX != null) {
            final rightStreak = doorRightX[x] * doorRightY;
            final leftStreak = doorLeftX![x] * doorLeftY;
            final hotCore = doorHotX![x];
            final totalRed = rightStreak + leftStreak;

            nr += 240.0 * totalRed + 210.0 * hotCore;
            ng += 68.0 * totalRed + 130.0 * hotCore;
            nb += 8.0 * totalRed + 18.0 * hotCore;
          } else if (filter.curvedBarrelLightLeak) {
            final normX = x * invW;
            if (normX > 0.52) {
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
            }
          } else {
            final normX = x * invW;
            final band1 = ((normX - 0.64) / 0.36).clamp(0.0, 1.0);
            final leak1 = band1 * band1 * genericLeakY * leakStrength;
            final cornerDistSq = normX * normX + oneMinusNormYSq;
            var cornerBurn = 0.0;
            if (cornerDistSq < 0.2025) {
              final leak2 = (0.45 - math.sqrt(cornerDistSq)) / 0.45;
              cornerBurn = leak2 * leak2 * leakStrength * 0.45;
            }
            nr += 165.0 * leak1 + 120.0 * cornerBurn;
            ng += 52.0 * leak1 + 38.0 * cornerBurn;
            nb += 14.0 * leak1 + 26.0 * cornerBurn;
          }
        }

        if (hasPolaroidArtifacts) {
          nr += rollerTint;
          ng += rollerTint;
          nb += rollerTint * 1.1;

          if (topFadeSq > 0.0) {
            final fog = (topFadeSq * polaroidFogX![x]).clamp(0.0, 0.38);
            final invFog = 1.0 - fog;
            nr = nr * invFog + 216.0 * fog;
            ng = ng * invFog + 234.0 * fog;
            nb = nb * invFog + 244.0 * fog;
          }
        }

        // STAGE 5: Monochromatic Organic Film Grain (concentrated in midtones & shadows)
        if (hasGrain) {
          seed = (seed * 1664525 + 1013904223) & 0x7FFFFFFF;
          final rawNoise = (seed * (2.0 / 0x7FFFFFFF)) - 1.0;
          final highlightRollOff = (1.0 - lum * lum).clamp(0.08, 1.0);
          final midtoneBoost = 0.45 + 0.55 * (4.0 * lum * (1.0 - lum));
          final monoGrain = rawNoise * grainBase * highlightRollOff * midtoneBoost;
          nr += monoGrain;
          ng += monoGrain;
          nb += monoGrain;
        }

        data[idx] = _clampByte((nr + 0.5).toInt());
        data[idx + 1] = _clampByte((ng + 0.5).toInt());
        data[idx + 2] = _clampByte((nb + 0.5).toInt());
        data[idx + 3] = 255;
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
      margin,
      image.width - (label.length * approxCharWidth) - margin,
    );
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
        color: img.ColorRgba8(
          (mainR * 0.72).round(),
          (mainG * 0.36).round(),
          (mainB * 0.25).round(),
          255,
        ),
      );
    }
    img.drawString(
      image,
      label,
      font: font,
      x: x,
      y: y,
      color: img.ColorRgba8(mainR, mainG, mainB, 255),
    );
  }

  /// Draws an authentic rough, slightly asymmetric black 6x6 plastic film-gate mask border
  /// mimicking full-frame darkroom prints from a Holga 120N.
  static void _applyRoughHolgaFilmBorder(img.Image image) {
    final width = image.width;
    final height = image.height;
    final data = _rgbaBytes(image);
    final rowStride = width << 2;
    final baseBorder = math.max(8, (math.min(width, height) * 0.032).round());
    final cornerRad = baseBorder * 1.6;
    final cornerRadSq = cornerRad * cornerRad;
    final invW = 1.0 / math.max(1, width);
    final invH = 1.0 / math.max(1, height);

    final topEdges = Int32List(width);
    final bottomEdges = Int32List(width);
    for (var x = 0; x < width; x++) {
      final nx = x * invW;
      topEdges[x] = baseBorder +
          (math.sin(nx * 31.0 + 0.5) * 1.5 + math.cos(nx * 61.0) * 1.0).round();
      bottomEdges[x] = height -
          baseBorder -
          1 +
          (math.cos(nx * 27.0 + 1.3) * 1.9 + math.sin(nx * 59.0) * 1.0).round();
    }

    for (var y = 0; y < height; y++) {
      final ny = y * invH;
      final leftEdge = baseBorder +
          (math.sin(ny * 29.0) * 1.6 + math.cos(ny * 71.0) * 1.1).round();
      final rightEdge = width -
          baseBorder -
          1 +
          (math.cos(ny * 23.0 + 0.9) * 1.8 + math.sin(ny * 67.0) * 1.0).round();
      final row = y * rowStride;

      for (var x = 0; x < width; x++) {
        final topEdge = topEdges[x];
        final bottomEdge = bottomEdges[x];

        var outside =
            x < leftEdge || x > rightEdge || y < topEdge || y > bottomEdge;

        if (!outside) {
          final dxCorner = math.min(x - leftEdge, rightEdge - x);
          final dyCorner = math.min(y - topEdge, bottomEdge - y);
          if (dxCorner < cornerRad && dyCorner < cornerRad) {
            final cx = cornerRad - dxCorner;
            final cy = cornerRad - dyCorner;
            if (cx * cx + cy * cy > cornerRadSq) {
              outside = true;
            }
          }
        }

        if (outside) {
          final idx = row + (x << 2);
          data[idx] = 10;
          data[idx + 1] = 9;
          data[idx + 2] = 11;
          data[idx + 3] = 255;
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

    final canvasW = photo.width + sideBorder * 2;
    final canvasH = photo.height + topBorder + bottomBorder;
    final canvas = img.Image(
      width: canvasW,
      height: canvasH,
      numChannels: 4,
      format: img.Format.uint8,
    );
    final dst = _rgbaBytes(canvas);
    final src = _rgbaBytes(photo);
    final dstStride = canvasW << 2;
    final srcStride = photo.width << 2;

    // Subtle organic matte instant-paper fiber texture on the border
    var paperSeed = 0x600F6F5;
    final photoBottom = topBorder + photo.height;
    final photoRight = sideBorder + photo.width;
    for (var y = 0; y < canvasH; y++) {
      final insideY = y >= topBorder && y < photoBottom;
      final row = y * dstStride;
      for (var x = 0; x < canvasW; x++) {
        if (insideY && x >= sideBorder && x < photoRight) {
          continue;
        }
        paperSeed = (paperSeed * 1664525 + 1013904223) & 0x7FFFFFFF;
        final delta = (paperSeed & 7) - 3;
        final idx = row + (x << 2);
        dst[idx] = (246 + delta).clamp(238, 252);
        dst[idx + 1] = (245 + delta).clamp(237, 251);
        dst[idx + 2] = (240 + delta).clamp(232, 247);
        dst[idx + 3] = 255;
      }
    }

    // 2px crisp inner frame shadow edge around photo window
    final bLeft = sideBorder - 2;
    final bRight = photoRight + 1;
    final bTop = topBorder - 2;
    final bBottom = photoBottom + 1;
    for (var y = bTop; y <= bBottom; y++) {
      final row = y * dstStride;
      final isEdgeRow = y < topBorder || y >= photoBottom;
      for (var x = bLeft; x <= bRight; x++) {
        if (!isEdgeRow && x >= sideBorder && x < photoRight) continue;
        final idx = row + (x << 2);
        dst[idx] = 216;
        dst[idx + 1] = 213;
        dst[idx + 2] = 205;
        dst[idx + 3] = 255;
      }
    }

    // Fast row-by-row copy of photo RGBA bytes into the frame window
    for (var y = 0; y < photo.height; y++) {
      final srcStart = y * srcStride;
      final dstStart = (topBorder + y) * dstStride + (sideBorder << 2);
      dst.setRange(dstStart, dstStart + srcStride, src, srcStart);
    }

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
    final x1 = x0 + 1 < width ? x0 + 1 : width - 1;
    final y1 = y0 + 1 < height ? y0 + 1 : height - 1;
    final tx = fx - x0;
    final ty = fy - y0;

    final row0 = y0 * width;
    final row1 = y1 * width;
    final v00 = values[row0 + x0];
    final v10 = values[row0 + x1];
    final v01 = values[row1 + x0];
    final v11 = values[row1 + x1];

    final top = v00 + (v10 - v00) * tx;
    final bottom = v01 + (v11 - v01) * tx;
    return top + (bottom - top) * ty;
  }
}
