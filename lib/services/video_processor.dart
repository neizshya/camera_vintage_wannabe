import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../models/camera_lens.dart';
import '../models/film_stock.dart';
import '../models/filter_config.dart';
import '../models/video_settings.dart';
import '../models/vintage_camera.dart';

/// Invokes the native iOS GPU CoreImage + AVFoundation video renderer to bake
/// vintage camera/camcorder filters, aspect ratio, scanlines, grain, date stamp,
/// resolution/FPS, and GPS/camera metadata directly into recorded videos.
class VideoProcessor {
  const VideoProcessor();

  static const MethodChannel _channel = MethodChannel(
    'com.neizshya.vintagecamera/metadata',
  );

  Future<String> processVideo({
    required String sourcePath,
    required FilterConfig filter,
    required VintageCamera camera,
    required CameraLens lens,
    required FilmStock film,
    required VideoResolution resolution,
    required VideoFps fps,
    required DateTime recordedAt,
    String captureOrientation = 'portraitUp',
  }) async {
    final tempDir = await getTemporaryDirectory();
    final timestamp = recordedAt.millisecondsSinceEpoch;
    final ext = Platform.isIOS ? 'mov' : 'mp4';
    final outputPath = '${tempDir.path}/vintage_video_$timestamp.$ext';

    final yy = (recordedAt.year % 100).toString().padLeft(2, '0');
    final mm = recordedAt.month.toString().padLeft(2, '0');
    final dd = recordedAt.day.toString().padLeft(2, '0');
    final dateStampText = "'$yy $mm $dd";

    const months = <String>[
      'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN',
      'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC',
    ];
    final monthLabel = months[(recordedAt.month - 1).clamp(0, 11)];
    final hour12 = recordedAt.hour % 12 == 0 ? 12 : recordedAt.hour % 12;
    final amPm = recordedAt.hour >= 12 ? 'PM' : 'AM';
    final minStr = recordedAt.minute.toString().padLeft(2, '0');
    final sonyOsdDateTime =
        '$monthLabel $dd ${recordedAt.year}\n${hour12.toString().padLeft(2, '0')}:$minStr $amPm';
    final panasonicOsdDateTime =
        '$monthLabel. $dd ${recordedAt.year}\n${hour12.toString().padLeft(2, '0')}:$minStr $amPm';
    final panasonicTapeMode = film.id == 'tape_vhs_slp' ? 'SLP' : 'SP';

    try {
      final renderedPath = await _channel.invokeMethod<String>(
        'renderVintageVideo',
        <String, Object>{
          'sourcePath': sourcePath,
          'outputPath': outputPath,
          'captureOrientation': captureOrientation,
          'colorMatrix': filter.colorMatrix,
          'shadowLift': filter.shadowLift,
          'shadowTintValue': filter.shadowTintValue,
          'highlightTintValue': filter.highlightTintValue,
          'highlightTintStrength': filter.highlightTintStrength,
          'vignetteIntensity': filter.vignetteIntensity,
          'grainIntensity': filter.grainIntensity,
          'lightLeakIntensity': filter.lightLeakIntensity,
          'scanlineIntensity': filter.scanlineIntensity,
          'softness': filter.softness,
          'clarityBoost': filter.clarityBoost,
          'barrelDistortion': filter.barrelDistortion,
          'chromaticAberration': filter.chromaticAberration,
          'halationStrength': filter.halationStrength,
          'chromaBleedIntensity': filter.chromaBleedIntensity,
          'tapeGlitchIntensity': filter.tapeGlitchIntensity,
          'ccdVerticalSmear': filter.ccdVerticalSmear,
          'frameModeMotionBlur': filter.frameModeMotionBlur,
          'letterbox16x9Matte': filter.letterbox16x9Matte,
          'super8FilmEffects': filter.super8FilmEffects,
          'useSonyOsd': filter.useSonyOsd,
          'usePanasonicOsd': filter.usePanasonicOsd,
          'panasonicTapeMode': panasonicTapeMode,
          'portraitAspectRatio': filter.portraitAspectRatio,
          'targetShortEdge': resolution.shortEdge,
          'targetFps': fps.value,
          'showDateStamp': filter.showDateStamp,
          'dateStampText': dateStampText,
          'sonyOsdDateTime': sonyOsdDateTime,
          'panasonicOsdDateTime': panasonicOsdDateTime,
          'cameraMake': camera.make,
          'cameraModel': camera.name,
          'lensModel': lens.name,
          'filmName': film.name,
        },
      );
      return renderedPath ?? sourcePath;
    } on MissingPluginException {
      return sourcePath;
    }
  }
}
