enum CaptureMode {
  photo,
  video,
}

enum VideoResolution {
  hd1080(label: '1080p', shortEdge: 1080, longEdge: 1920),
  uhd4k(label: '4K', shortEdge: 2160, longEdge: 3840);

  const VideoResolution({
    required this.label,
    required this.shortEdge,
    required this.longEdge,
  });

  final String label;
  final int shortEdge;
  final int longEdge;
}

enum VideoFps {
  fps18(value: 18, hardwareCaptureFps: 24, label: '18'),
  fps24(value: 24, hardwareCaptureFps: 24, label: '24'),
  fps30(value: 30, hardwareCaptureFps: 30, label: '30'),
  fps60(value: 60, hardwareCaptureFps: 60, label: '60');

  const VideoFps({
    required this.value,
    required this.hardwareCaptureFps,
    required this.label,
  });

  final int value;
  final int hardwareCaptureFps;
  final String label;
}
