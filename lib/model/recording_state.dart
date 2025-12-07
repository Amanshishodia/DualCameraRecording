enum RecordingStatus {
  idle,
  initializing,
  ready,
  countdown,
  recording,
  stopping,
  completed,
  error
}

class RecordingState {
  final RecordingStatus status;
  final int? countdownSeconds;
  final Duration? recordingDuration;
  final String? errorMessage;
  final String? frontVideoPath;
  final String? backVideoPath;

  const RecordingState({
    this.status = RecordingStatus.idle,
    this.countdownSeconds,
    this.recordingDuration,
    this.errorMessage,
    this.frontVideoPath,
    this.backVideoPath,
  });

  RecordingState copyWith({
    RecordingStatus? status,
    int? countdownSeconds,
    Duration? recordingDuration,
    String? errorMessage,
    String? frontVideoPath,
    String? backVideoPath,
  }) {
    return RecordingState(
      status: status ?? this.status,
      countdownSeconds: countdownSeconds ?? this.countdownSeconds,
      recordingDuration: recordingDuration ?? this.recordingDuration,
      errorMessage: errorMessage ?? this.errorMessage,
      frontVideoPath: frontVideoPath ?? this.frontVideoPath,
      backVideoPath: backVideoPath ?? this.backVideoPath,
    );
  }
}
