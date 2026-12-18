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
  fps24(value: 24, label: '24'),
  fps30(value: 30, label: '30'),
  fps60(value: 60, label: '60');

  const VideoFps({
    required this.value,
    required this.label,
  });

  final int value;
  final String label;
}
