class CameraConfig {
  final String cameraId;
  final CameraPosition position;
  final VideoResolution resolution;
  final int frameRate;

  const CameraConfig({
    required this.cameraId,
    required this.position,
    required this.resolution,
    this.frameRate = 30,
  });

  Map<String, dynamic> toMap() {
    return {
      'cameraId': cameraId,
      'position': position.toString(),
      'width': resolution.width,
      'height': resolution.height,
      'frameRate': frameRate,
    };
  }

  CameraConfig copyWith({
    String? cameraId,
    CameraPosition? position,
    VideoResolution? resolution,
    int? frameRate,
  }) {
    return CameraConfig(
      cameraId: cameraId ?? this.cameraId,
      position: position ?? this.position,
      resolution: resolution ?? this.resolution,
      frameRate: frameRate ?? this.frameRate,
    );
  }
}

enum CameraPosition {
  front,
  back,
}

class VideoResolution {
  final int width;
  final int height;

  const VideoResolution(this.width, this.height);

  // Common resolutions
  static const VideoResolution sd = VideoResolution(640, 480);
  static const VideoResolution hd = VideoResolution(1280, 720);
  static const VideoResolution fullHd = VideoResolution(1920, 1080);
  static const VideoResolution uhd = VideoResolution(3840, 2160);

  double get aspectRatio => width / height;

  @override
  String toString() => '${width}x${height}';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is VideoResolution &&
        other.width == width &&
        other.height == height;
  }

  @override
  int get hashCode => width.hashCode ^ height.hashCode;
}

class DualCameraConfig {
  final CameraConfig frontCamera;
  final CameraConfig backCamera;
  final bool enableAudio;
  final int maxDurationSeconds;

  const DualCameraConfig({
    required this.frontCamera,
    required this.backCamera,
    this.enableAudio = true,
    this.maxDurationSeconds = 300, // 5 minutes default
  });

  factory DualCameraConfig.standard() {
    return DualCameraConfig(
      frontCamera: CameraConfig(
        cameraId: 'front',
        position: CameraPosition.front,
        resolution: VideoResolution.sd,
        frameRate: 30,
      ),
      backCamera: CameraConfig(
        cameraId: 'back',
        position: CameraPosition.back,
        resolution: VideoResolution.fullHd,
        frameRate: 30,
      ),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'frontCamera': frontCamera.toMap(),
      'backCamera': backCamera.toMap(),
      'enableAudio': enableAudio,
      'maxDurationSeconds': maxDurationSeconds,
    };
  }
}
