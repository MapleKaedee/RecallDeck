import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum MicrophonePermissionStatus {
  granted,
  notDetermined,
  denied,
  permanentlyDenied,
  unsupported;

  bool get isGranted => this == MicrophonePermissionStatus.granted;
}

class AudioRecordStartResult {
  const AudioRecordStartResult({
    required this.started,
    this.permissionDenied = false,
    this.path,
    this.errorMessage,
  });

  final bool started;
  final bool permissionDenied;
  final String? path;
  final String? errorMessage;
}

abstract class AudioPlatformBridge {
  bool get isSupported;

  Stream<String> get onPlaybackCompleted;

  Future<MicrophonePermissionStatus> getPermissionStatus();

  Future<MicrophonePermissionStatus> requestPermission();

  Future<void> openAppSettings();

  Future<AudioRecordStartResult> startRecording({bool temporary = false});

  Future<String?> stopRecording();

  Future<bool> startPlayback(String path);

  Future<void> stopPlayback();

  Future<void> deleteAudioFile(String path);
}

class AndroidAudioPlatformBridge implements AudioPlatformBridge {
  AndroidAudioPlatformBridge({
    this.channel = const MethodChannel('com.maplekaedee.recalldeck/audio'),
  }) {
    if (isSupported) {
      channel.setMethodCallHandler(_handleMethodCall);
    }
  }

  final MethodChannel channel;
  final StreamController<String> _playbackCompletedController =
      StreamController<String>.broadcast();

  Future<Object?> _handleMethodCall(MethodCall call) async {
    if (call.method == 'onPlaybackCompleted') {
      final args = call.arguments;
      if (args is Map) {
        final path = args['path'];
        if (path is String && !_playbackCompletedController.isClosed) {
          _playbackCompletedController.add(path);
        }
      }
    }
    return null;
  }

  @override
  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Stream<String> get onPlaybackCompleted => _playbackCompletedController.stream;

  MicrophonePermissionStatus _parseStatus(String? raw) {
    return switch (raw) {
      'granted' => MicrophonePermissionStatus.granted,
      'not_determined' => MicrophonePermissionStatus.notDetermined,
      'denied' => MicrophonePermissionStatus.denied,
      'permanently_denied' => MicrophonePermissionStatus.permanentlyDenied,
      _ => MicrophonePermissionStatus.unsupported,
    };
  }

  @override
  Future<MicrophonePermissionStatus> getPermissionStatus() async {
    if (!isSupported) {
      return MicrophonePermissionStatus.unsupported;
    }
    final status = await channel.invokeMethod<String>(
      'getMicrophonePermissionStatus',
    );
    return _parseStatus(status);
  }

  @override
  Future<MicrophonePermissionStatus> requestPermission() async {
    if (!isSupported) {
      return MicrophonePermissionStatus.unsupported;
    }
    final status = await channel.invokeMethod<String>(
      'requestMicrophonePermission',
    );
    return _parseStatus(status);
  }

  @override
  Future<void> openAppSettings() async {
    if (!isSupported) {
      return;
    }
    await channel.invokeMethod<bool>('openAppSettings');
  }

  @override
  Future<AudioRecordStartResult> startRecording({
    bool temporary = false,
  }) async {
    if (!isSupported) {
      return const AudioRecordStartResult(
        started: false,
        errorMessage: 'Audio recording is only supported on Android.',
      );
    }
    final result = await channel.invokeMapMethod<String, dynamic>(
      'startRecording',
      <String, Object?>{'temporary': temporary},
    );
    final status = (result?['status'] as String?) ?? '';
    final path = result?['path'] as String?;
    if (status == 'recording' && path != null && path.isNotEmpty) {
      return AudioRecordStartResult(started: true, path: path);
    }
    if (status == 'permission_denied') {
      return const AudioRecordStartResult(
        started: false,
        permissionDenied: true,
        errorMessage:
            'Microphone permission is required to record audio.',
      );
    }
    final detail = status.startsWith('error:') ? status.substring(6) : null;
    return AudioRecordStartResult(
      started: false,
      errorMessage: detail ?? 'Unable to start audio recording.',
    );
  }

  @override
  Future<String?> stopRecording() async {
    if (!isSupported) {
      return null;
    }
    return channel.invokeMethod<String>('stopRecording');
  }

  @override
  Future<bool> startPlayback(String path) async {
    if (!isSupported || path.isEmpty) {
      return false;
    }
    final started = await channel.invokeMethod<bool>(
      'startPlayback',
      <String, Object?>{'path': path},
    );
    return started ?? false;
  }

  @override
  Future<void> stopPlayback() async {
    if (!isSupported) {
      return;
    }
    await channel.invokeMethod<bool>('stopPlayback');
  }

  @override
  Future<void> deleteAudioFile(String path) async {
    if (!isSupported || path.isEmpty) {
      return;
    }
    await channel.invokeMethod<bool>(
      'deleteAudioFile',
      <String, Object?>{'path': path},
    );
  }
}

class AppAudioService {
  AppAudioService({AudioPlatformBridge? bridge})
    : bridge = bridge ?? AndroidAudioPlatformBridge();

  final AudioPlatformBridge bridge;

  bool get isSupported => bridge.isSupported;

  Stream<String> get onPlaybackCompleted => bridge.onPlaybackCompleted;

  Future<MicrophonePermissionStatus> getPermissionStatus() {
    if (!isSupported) {
      return Future<MicrophonePermissionStatus>.value(
        MicrophonePermissionStatus.unsupported,
      );
    }
    return bridge.getPermissionStatus();
  }

  Future<MicrophonePermissionStatus> requestPermission() {
    if (!isSupported) {
      return Future<MicrophonePermissionStatus>.value(
        MicrophonePermissionStatus.unsupported,
      );
    }
    return bridge.requestPermission();
  }

  Future<void> openAppSettings() {
    if (!isSupported) {
      return Future<void>.value();
    }
    return bridge.openAppSettings();
  }

  Future<AudioRecordStartResult> startRecording({
    bool temporary = false,
    bool requestPermissionIfNeeded = true,
  }) async {
    if (!isSupported) {
      return const AudioRecordStartResult(
        started: false,
        errorMessage: 'Audio recording is only supported on Android.',
      );
    }
    var status = await getPermissionStatus();
    if (!status.isGranted) {
      if (requestPermissionIfNeeded &&
          (status == MicrophonePermissionStatus.notDetermined ||
              status == MicrophonePermissionStatus.denied)) {
        status = await requestPermission();
      }
      if (!status.isGranted) {
        return const AudioRecordStartResult(
          started: false,
          permissionDenied: true,
          errorMessage: 'Microphone permission is required to record audio.',
        );
      }
    }
    return bridge.startRecording(temporary: temporary);
  }

  Future<String?> stopRecording() {
    if (!isSupported) {
      return Future<String?>.value(null);
    }
    return bridge.stopRecording();
  }

  Future<bool> startPlayback(String path) {
    if (!isSupported || path.isEmpty) {
      return Future<bool>.value(false);
    }
    return bridge.startPlayback(path);
  }

  Future<void> stopPlayback() {
    if (!isSupported) {
      return Future<void>.value();
    }
    return bridge.stopPlayback();
  }

  Future<void> deleteAudioFile(String path) {
    if (!isSupported || path.isEmpty) {
      return Future<void>.value();
    }
    return bridge.deleteAudioFile(path);
  }
}
