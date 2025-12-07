import 'dart:io';
import 'package:path_provider/path_provider.dart';

class VideoStorageService {
  static const String _videosFolder = 'BeRealVideos';

  /// Get the directory where videos will be saved
  Future<Directory> getVideoDirectory() async {
    Directory baseDir;

    if (Platform.isAndroid) {
      // For Android, use external storage
      final List<Directory>? dirs = await getExternalStorageDirectories(
        type: StorageDirectory.movies,
      );
      baseDir = dirs?.first ?? await getApplicationDocumentsDirectory();
    } else if (Platform.isIOS) {
      // For iOS, use application documents directory
      baseDir = await getApplicationDocumentsDirectory();
    } else {
      baseDir = await getApplicationDocumentsDirectory();
    }

    final Directory videoDir = Directory('${baseDir.path}/$_videosFolder');

    if (!await videoDir.exists()) {
      await videoDir.create(recursive: true);
    }

    return videoDir;
  }

  /// Generate a unique file path for a video
  Future<String> generateVideoPath(String prefix) async {
    final directory = await getVideoDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final fileName = '${prefix}_$timestamp.mp4';
    return '${directory.path}/$fileName';
  }

  /// Generate paths for both front and back camera videos
  Future<Map<String, String>> generateDualVideoPaths() async {
    final frontPath = await generateVideoPath('front');
    final backPath = await generateVideoPath('back');

    return {
      'front': frontPath,
      'back': backPath,
    };
  }

  /// Check if a video file exists
  Future<bool> videoExists(String path) async {
    final file = File(path);
    return await file.exists();
  }

  /// Get the size of a video file in bytes
  Future<int> getVideoSize(String path) async {
    final file = File(path);
    if (await file.exists()) {
      return await file.length();
    }
    return 0;
  }

  /// Delete a video file
  Future<bool> deleteVideo(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
        return true;
      }
      return false;
    } catch (e) {
      print('Error deleting video: $e');
      return false;
    }
  }

  /// Get all saved videos
  Future<List<VideoFile>> getAllVideos() async {
    try {
      final directory = await getVideoDirectory();
      final List<FileSystemEntity> files = directory.listSync();

      final List<VideoFile> videos = [];

      for (var file in files) {
        if (file is File && file.path.endsWith('.mp4')) {
          final stat = await file.stat();
          videos.add(VideoFile(
            path: file.path,
            name: file.path.split('/').last,
            size: stat.size,
            createdAt: stat.modified,
          ));
        }
      }

      // Sort by creation date (newest first)
      videos.sort((a, b) => b.createdAt.compareTo(a.createdAt));

      return videos;
    } catch (e) {
      print('Error getting videos: $e');
      return [];
    }
  }

  /// Get paired videos (front and back from same recording session)
  Future<List<VideoPair>> getPairedVideos() async {
    final allVideos = await getAllVideos();
    final Map<String, VideoPair> pairs = {};

    for (var video in allVideos) {
      // Extract timestamp from filename
      final parts = video.name.split('_');
      if (parts.length >= 2) {
        final timestamp = parts[1].replaceAll('.mp4', '');

        if (!pairs.containsKey(timestamp)) {
          pairs[timestamp] = VideoPair(timestamp: timestamp);
        }

        if (video.name.startsWith('front_')) {
          pairs[timestamp] = pairs[timestamp]!.copyWith(frontVideo: video);
        } else if (video.name.startsWith('back_')) {
          pairs[timestamp] = pairs[timestamp]!.copyWith(backVideo: video);
        }
      }
    }

    // Filter out incomplete pairs and sort
    final completePairs = pairs.values
        .where((pair) => pair.frontVideo != null && pair.backVideo != null)
        .toList();

    completePairs.sort((a, b) =>
        b.frontVideo!.createdAt.compareTo(a.frontVideo!.createdAt));

    return completePairs;
  }

  /// Clear all videos
  Future<void> clearAllVideos() async {
    try {
      final directory = await getVideoDirectory();
      if (await directory.exists()) {
        await directory.delete(recursive: true);
        await directory.create(recursive: true);
      }
    } catch (e) {
      print('Error clearing videos: $e');
    }
  }

  /// Get total storage used by videos
  Future<int> getTotalStorageUsed() async {
    final videos = await getAllVideos();
    return videos.fold<int>(0, (sum, video) => sum + video.size);
  }

  /// Format bytes to human readable string
  String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }
}

class VideoFile {
  final String path;
  final String name;
  final int size;
  final DateTime createdAt;

  const VideoFile({
    required this.path,
    required this.name,
    required this.size,
    required this.createdAt,
  });

  String get formattedSize {
    final service = VideoStorageService();
    return service.formatBytes(size);
  }
}

class VideoPair {
  final String timestamp;
  final VideoFile? frontVideo;
  final VideoFile? backVideo;

  const VideoPair({
    required this.timestamp,
    this.frontVideo,
    this.backVideo,
  });

  bool get isComplete => frontVideo != null && backVideo != null;

  DateTime? get createdAt => frontVideo?.createdAt ?? backVideo?.createdAt;

  int get totalSize => (frontVideo?.size ?? 0) + (backVideo?.size ?? 0);

  VideoPair copyWith({
    String? timestamp,
    VideoFile? frontVideo,
    VideoFile? backVideo,
  }) {
    return VideoPair(
      timestamp: timestamp ?? this.timestamp,
      frontVideo: frontVideo ?? this.frontVideo,
      backVideo: backVideo ?? this.backVideo,
    );
  }
}
