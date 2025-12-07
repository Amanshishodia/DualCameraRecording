import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';

class DualCameraService {
  // FIXED: Match the channel name from DualCameraPlugin.kt
  static const MethodChannel _channel = MethodChannel('com.yourapp/dual_camera');
  static const EventChannel _previewChannel = EventChannel('com.yourapp/dual_camera_preview');

  Stream<Map<String, dynamic>>? _previewStream;

  // Check if device supports concurrent cameras
  Future<bool> checkConcurrentCameraSupport() async {
    print('🔍 DualCameraService: Checking concurrent camera support...');
    try {
      print('📞 Calling native method: checkSupport');
      final bool isSupported = await _channel.invokeMethod('checkSupport');
      print('✅ Native response: isSupported = $isSupported');
      return isSupported;
    } catch (e, stackTrace) {
      print('❌ Error checking support: $e');
      print('📋 Stack trace: $stackTrace');
      return false;
    }
  }

  // Initialize both cameras
  Future<Map<String, dynamic>> initializeCameras() async {
    print('🎥 DualCameraService: Initializing cameras...');
    try {
      print('📞 Calling native method: initializeCameras');
      final result = await _channel.invokeMethod('initializeCameras');
      print('✅ Cameras initialized: $result');
      return Map<String, dynamic>.from(result);
    } catch (e, stackTrace) {
      print('❌ Failed to initialize cameras: $e');
      print('📋 Stack trace: $stackTrace');
      throw Exception('Failed to initialize cameras: $e');
    }
  }

  // Start preview for both cameras
  Stream<Map<String, dynamic>> startPreview() {
    print('📹 DualCameraService: Starting preview stream...');
    _previewStream ??= _previewChannel
        .receiveBroadcastStream()
        .map((event) {
      print('📺 Preview event received: $event');
      return Map<String, dynamic>.from(event);
    });
    return _previewStream!;
  }

  // Start recording on both cameras
  Future<bool> startRecording(String frontPath, String backPath) async {
    print('🎬 DualCameraService: Starting recording...');
    print('   Front path: $frontPath');
    print('   Back path: $backPath');
    try {
      final result = await _channel.invokeMethod('startRecording', {
        'frontCameraPath': frontPath,
        'backCameraPath': backPath,
      });
      print('✅ Recording started: $result');
      return result as bool;
    } catch (e, stackTrace) {
      print('❌ Error starting recording: $e');
      print('📋 Stack trace: $stackTrace');
      return false;
    }
  }

  // Stop recording
  Future<Map<String, String>> stopRecording() async {
    print('⏹️ DualCameraService: Stopping recording...');
    try {
      final result = await _channel.invokeMethod('stopRecording');
      print('✅ Recording stopped: $result');
      return Map<String, String>.from(result);
    } catch (e, stackTrace) {
      print('❌ Failed to stop recording: $e');
      print('📋 Stack trace: $stackTrace');
      throw Exception('Failed to stop recording: $e');
    }
  }

  // Get texture IDs for rendering
  Future<Map<String, int>> getTextureIds() async {
    print('🖼️ DualCameraService: Getting texture IDs...');
    try {
      final result = await _channel.invokeMethod('getTextureIds');
      print('✅ Texture IDs: $result');
      return Map<String, int>.from(result);
    } catch (e, stackTrace) {
      print('❌ Failed to get texture IDs: $e');
      print('📋 Stack trace: $stackTrace');
      throw Exception('Failed to get texture IDs: $e');
    }
  }

  // Release resources
  Future<void> dispose() async {
    print('🗑️ DualCameraService: Disposing resources...');
    try {
      await _channel.invokeMethod('dispose');
      print('✅ Resources disposed');
    } catch (e, stackTrace) {
      print('❌ Error disposing cameras: $e');
      print('📋 Stack trace: $stackTrace');
    }
  }
}
