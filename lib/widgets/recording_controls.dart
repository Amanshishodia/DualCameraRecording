import 'package:flutter/material.dart';
import '../model/recording_state.dart';


class RecordingControls extends StatelessWidget {
  final RecordingState recordingState;
  final VoidCallback onStartRecording;
  final VoidCallback onStopRecording;

  const RecordingControls({
    Key? key,
    required this.recordingState,
    required this.onStartRecording,
    required this.onStopRecording,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: GestureDetector(
        onTap: _handleTap,
        child: Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _getButtonColor(),
            border: Border.all(
              color: Colors.white,
              width: 4,
            ),
          ),
          child: _getButtonIcon(),
        ),
      ),
    );
  }

  void _handleTap() {
    if (recordingState.status == RecordingStatus.ready) {
      onStartRecording();
    } else if (recordingState.status == RecordingStatus.recording) {
      onStopRecording();
    }
  }

  Color _getButtonColor() {
    switch (recordingState.status) {
      case RecordingStatus.recording:
        return Colors.red;
      case RecordingStatus.ready:
        return Colors.white;
      default:
        return Colors.grey;
    }
  }

  Widget? _getButtonIcon() {
    if (recordingState.status == RecordingStatus.recording) {
      return const Center(
        child: Icon(Icons.stop, size: 40, color: Colors.white),
      );
    }
    return null;
  }
}
