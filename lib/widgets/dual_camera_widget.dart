import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../model/recording_state.dart';
import '../services/dual_camera_service.dart';
import 'recording_controls.dart';

class DualCameraWidget extends StatefulWidget {
  const DualCameraWidget({Key? key}) : super(key: key);

  @override
  State<DualCameraWidget> createState() => _DualCameraWidgetState();
}

class _DualCameraWidgetState extends State<DualCameraWidget> {
  final DualCameraService _cameraService = DualCameraService();
  RecordingState _recordingState = const RecordingState();

  int? _backCameraTextureId;
  int? _frontCameraTextureId;
  bool _isSupported = false;
  Timer? _recordingTimer;

  @override
  void initState() {
    super.initState();
    _checkSupportAndInitialize();
  }

  Future<void> _checkSupportAndInitialize() async {
    setState(() {
      _recordingState = _recordingState.copyWith(status: RecordingStatus.initializing);
    });

    try {
      _isSupported = await _cameraService.checkConcurrentCameraSupport();

      if (!_isSupported) {
        setState(() {
          _recordingState = _recordingState.copyWith(
            status: RecordingStatus.error,
            errorMessage: 'Device does not support concurrent cameras',
          );
        });
        return;
      }

      await _cameraService.initializeCameras();
      final textureIds = await _cameraService.getTextureIds();

      setState(() {
        _backCameraTextureId = textureIds['back'];
        _frontCameraTextureId = textureIds['front'];
        _recordingState = _recordingState.copyWith(status: RecordingStatus.ready);
      });

      _cameraService.startPreview();
    } catch (e) {
      setState(() {
        _recordingState = _recordingState.copyWith(
          status: RecordingStatus.error,
          errorMessage: e.toString(),
        );
      });
    }
  }

  Future<void> _startRecordingWithCountdown() async {
    // Countdown
    for (int i = 3; i > 0; i--) {
      setState(() {
        _recordingState = _recordingState.copyWith(
          status: RecordingStatus.countdown,
          countdownSeconds: i,
        );
      });
      await Future.delayed(const Duration(seconds: 1));
    }

    // Start recording
    await _startRecording();
  }

  Future<void> _startRecording() async {
    final String timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    final String frontPath = '/storage/emulated/0/DCIM/front_$timestamp.mp4';
    final String backPath = '/storage/emulated/0/DCIM/back_$timestamp.mp4';

    final success = await _cameraService.startRecording(frontPath, backPath);

    if (success) {
      setState(() {
        _recordingState = _recordingState.copyWith(
          status: RecordingStatus.recording,
          recordingDuration: Duration.zero,
        );
      });

      _recordingTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        setState(() {
          _recordingState = _recordingState.copyWith(
            recordingDuration: Duration(seconds: timer.tick),
          );
        });
      });
    }
  }

  Future<void> _stopRecording() async {
    _recordingTimer?.cancel();

    setState(() {
      _recordingState = _recordingState.copyWith(status: RecordingStatus.stopping);
    });

    try {
      final paths = await _cameraService.stopRecording();

      setState(() {
        _recordingState = _recordingState.copyWith(
          status: RecordingStatus.completed,
          frontVideoPath: paths['front'],
          backVideoPath: paths['back'],
        );
      });

      _showCompletionDialog();
    } catch (e) {
      setState(() {
        _recordingState = _recordingState.copyWith(
          status: RecordingStatus.error,
          errorMessage: 'Failed to stop recording: $e',
        );
      });
    }
  }

  void _showCompletionDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Recording Complete'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Front camera: ${_recordingState.frontVideoPath}'),
            const SizedBox(height: 8),
            Text('Back camera: ${_recordingState.backVideoPath}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              setState(() {
                _recordingState = _recordingState.copyWith(status: RecordingStatus.ready);
              });
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_recordingState.status == RecordingStatus.error) {
      return Center(
        child: Text(
          _recordingState.errorMessage ?? 'Unknown error',
          style: const TextStyle(color: Colors.red),
        ),
      );
    }

    if (_backCameraTextureId == null || _frontCameraTextureId == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return Scaffold(
      body: Stack(
        children: [
          // Back camera preview (full screen)
          Positioned.fill(
            child: Texture(textureId: _backCameraTextureId!),
          ),

          // Front camera preview (floating)
          Positioned(
            top: 40,
            left: 20,
            child: Container(
              width: 120,
              height: 160,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: BorderRadius.circular(12),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: Texture(textureId: _frontCameraTextureId!),
              ),
            ),
          ),

          // Countdown overlay
          if (_recordingState.status == RecordingStatus.countdown)
            Center(
              child: Text(
                '${_recordingState.countdownSeconds}',
                style: const TextStyle(
                  fontSize: 120,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),

          // Recording indicator
          if (_recordingState.status == RecordingStatus.recording)
            Positioned(
              top: 60,
              right: 20,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.red,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.circle, color: Colors.white, size: 12),
                    const SizedBox(width: 8),
                    Text(
                      _formatDuration(_recordingState.recordingDuration!),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),

          // Recording controls
          Positioned(
            bottom: 40,
            left: 0,
            right: 0,
            child: RecordingControls(
              recordingState: _recordingState,
              onStartRecording: _startRecordingWithCountdown,
              onStopRecording: _stopRecording,
            ),
          ),
        ],
      ),
    );
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    return '${twoDigits(duration.inMinutes)}:${twoDigits(duration.inSeconds.remainder(60))}';
  }

  @override
  void dispose() {
    _recordingTimer?.cancel();
    _cameraService.dispose();
    super.dispose();
  }
}
