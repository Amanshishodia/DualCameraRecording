import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:device_info_plus/device_info_plus.dart';

class PlatformHelper {
  static final DeviceInfoPlugin _deviceInfo = DeviceInfoPlugin();

  /// Check if the current platform is Android
  static bool get isAndroid => Platform.isAndroid;

  /// Check if the current platform is iOS
  static bool get isIOS => Platform.isIOS;

  /// Check if the current platform is mobile (Android or iOS)
  static bool get isMobile => isAndroid || isIOS;

  /// Check if running in debug mode
  static bool get isDebugMode => kDebugMode;

  /// Check if running in release mode
  static bool get isReleaseMode => kReleaseMode;

  /// Get Android SDK version
  static Future<int?> getAndroidSdkVersion() async {
    if (!isAndroid) return null;

    try {
      final androidInfo = await _deviceInfo.androidInfo;
      return androidInfo.version.sdkInt;
    } catch (e) {
      print('Error getting Android SDK version: $e');
      return null;
    }
  }

  /// Check if device supports concurrent cameras (Android 11+ or iOS 13+)
  static Future<bool> supportsConcurrentCameras() async {
    if (isAndroid) {
      final sdkVersion = await getAndroidSdkVersion();
      // Android 11 (API 30) or higher supports concurrent cameras
      return sdkVersion != null && sdkVersion >= 30;
    } else if (isIOS) {
      final iosInfo = await _deviceInfo.iosInfo;
      // iOS 13+ supports multi-camera (on compatible devices)
      final version = iosInfo.systemVersion;
      final majorVersion = int.tryParse(version.split('.').first) ?? 0;
      return majorVersion >= 13;
    }
    return false;
  }

  /// Get device information
  static Future<DeviceInfo> getDeviceInfo() async {
    if (isAndroid) {
      final androidInfo = await _deviceInfo.androidInfo;
      return DeviceInfo(
        platform: 'Android',
        model: androidInfo.model,
        manufacturer: androidInfo.manufacturer,
        osVersion: androidInfo.version.release,
        sdkVersion: androidInfo.version.sdkInt.toString(),
        isPhysicalDevice: androidInfo.isPhysicalDevice,
      );
    } else if (isIOS) {
      final iosInfo = await _deviceInfo.iosInfo;
      return DeviceInfo(
        platform: 'iOS',
        model: iosInfo.model,
        manufacturer: 'Apple',
        osVersion: iosInfo.systemVersion,
        sdkVersion: iosInfo.systemVersion,
        isPhysicalDevice: iosInfo.isPhysicalDevice,
      );
    }
    return const DeviceInfo(
      platform: 'Unknown',
      model: 'Unknown',
      manufacturer: 'Unknown',
      osVersion: 'Unknown',
      sdkVersion: 'Unknown',
      isPhysicalDevice: false,
    );
  }

  /// Check if device is a tablet
  static Future<bool> isTablet() async {
    if (isAndroid) {
      // Simple heuristic based on smallest screen width
      // Tablets typically have > 600dp smallest width
      return false; // Would need additional logic
    } else if (isIOS) {
      final iosInfo = await _deviceInfo.iosInfo;
      return iosInfo.model.toLowerCase().contains('ipad');
    }
    return false;
  }

  /// Get a user-friendly device name
  static Future<String> getDeviceName() async {
    final info = await getDeviceInfo();
    return '${info.manufacturer} ${info.model}';
  }

  /// Check if the device meets minimum requirements
  static Future<DeviceCompatibility> checkDeviceCompatibility() async {
    final supportsCamera = await supportsConcurrentCameras();
    final deviceInfo = await getDeviceInfo();

    final List<String> issues = [];
    final List<String> warnings = [];

    if (!supportsCamera) {
      issues.add('Device does not support concurrent cameras');
      issues.add(
          isAndroid
              ? 'Requires Android 11 (API 30) or higher'
              : 'Requires iOS 13 or higher with compatible hardware'
      );
    }

    if (!deviceInfo.isPhysicalDevice) {
      warnings.add('Running on emulator - camera features may be limited');
    }

    return DeviceCompatibility(
      isCompatible: supportsCamera,
      issues: issues,
      warnings: warnings,
      deviceInfo: deviceInfo,
    );
  }

  /// Log device information for debugging
  static Future<void> logDeviceInfo() async {
    final info = await getDeviceInfo();
    final compatible = await checkDeviceCompatibility();

    print('=== Device Information ===');
    print('Platform: ${info.platform}');
    print('Model: ${info.model}');
    print('Manufacturer: ${info.manufacturer}');
    print('OS Version: ${info.osVersion}');
    print('SDK Version: ${info.sdkVersion}');
    print('Physical Device: ${info.isPhysicalDevice}');
    print('Concurrent Camera Support: ${compatible.isCompatible}');

    if (compatible.issues.isNotEmpty) {
      print('Issues: ${compatible.issues.join(", ")}');
    }
    if (compatible.warnings.isNotEmpty) {
      print('Warnings: ${compatible.warnings.join(", ")}');
    }
    print('========================');
  }
}

class DeviceInfo {
  final String platform;
  final String model;
  final String manufacturer;
  final String osVersion;
  final String sdkVersion;
  final bool isPhysicalDevice;

  const DeviceInfo({
    required this.platform,
    required this.model,
    required this.manufacturer,
    required this.osVersion,
    required this.sdkVersion,
    required this.isPhysicalDevice,
  });

  @override
  String toString() {
    return '$manufacturer $model ($platform $osVersion)';
  }
}

class DeviceCompatibility {
  final bool isCompatible;
  final List<String> issues;
  final List<String> warnings;
  final DeviceInfo deviceInfo;

  const DeviceCompatibility({
    required this.isCompatible,
    required this.issues,
    required this.warnings,
    required this.deviceInfo,
  });

  bool get hasIssues => issues.isNotEmpty;
  bool get hasWarnings => warnings.isNotEmpty;
}
