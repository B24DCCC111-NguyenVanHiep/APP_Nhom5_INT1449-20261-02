import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pedometer/pedometer.dart';
import 'package:permission_handler/permission_handler.dart';

import 'step_sensor_service.dart';

class StepSensorException implements Exception {
  StepSensorException(this.message);

  final String message;

  @override
  String toString() => message;
}

class PedometerSensorService implements StepSensorService {
  PedometerSensorService({
    Stream<StepCount> Function()? stepCountStream,
    Stream<dynamic> Function()? instantStepStream,
    Stream<dynamic> Function()? nativeCounterStream,
    Future<PermissionStatus> Function()? checkPermission,
    Future<PermissionStatus> Function()? askPermission,
    bool? isSupported,
  })  : _stepCountStream = stepCountStream ?? _defaultStepCountStream,
        _instantStepStream = instantStepStream ?? _defaultInstantStepStream,
        _nativeCounterStream = nativeCounterStream ?? _defaultNativeCounterStream,
        _checkPermission = checkPermission ?? _defaultCheckPermission,
        _askPermission = askPermission ?? _defaultAskPermission,
        _isSupported = isSupported ?? !kIsWeb;

  static const EventChannel _instantStepChannel =
      EventChannel('com.example.step_tracker/step_detector');

  static const EventChannel _nativeCounterChannel =
      EventChannel('com.example.step_tracker/step_counter');

  final Stream<StepCount> Function() _stepCountStream;
  final Stream<dynamic> Function() _nativeCounterStream;
  final Stream<dynamic> Function() _instantStepStream;
  final Future<PermissionStatus> Function() _checkPermission;
  final Future<PermissionStatus> Function() _askPermission;
  final bool _isSupported;

  static Stream<StepCount> _defaultStepCountStream() =>
      Pedometer.stepCountStream;

  static Stream<dynamic> _defaultInstantStepStream() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const Stream<dynamic>.empty();
    }
    return _instantStepChannel.receiveBroadcastStream();
  }

  static Stream<dynamic> _defaultNativeCounterStream() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const Stream<dynamic>.empty();
    }
    return _nativeCounterChannel.receiveBroadcastStream();
  }

  static Permission get _permission =>
      defaultTargetPlatform == TargetPlatform.iOS
          ? Permission.sensors
          : Permission.activityRecognition;

  static Future<PermissionStatus> _defaultCheckPermission() =>
      _permission.status;

  static Future<PermissionStatus> _defaultAskPermission() =>
      _permission.request();

  @override
  Stream<int> get cumulativeSteps {
    if (!_isSupported) {
      return Stream<int>.error(
        StepSensorException(
          'Thiết bị này không có cảm biến bước chân. '
          'Hãy chạy chế độ demo hoặc dùng điện thoại Android.',
        ),
      );
    }

    late final StreamController<int> controller;
    StreamSubscription<StepCount>? counterSub;
    StreamSubscription<dynamic>? nativeCounterSub;
    StreamSubscription<dynamic>? detectorSub;

    int? currentEmittedTotal;

    void onCounterValue(int steps) {
      if (currentEmittedTotal == null || steps > currentEmittedTotal!) {
        currentEmittedTotal = steps;
        if (!controller.isClosed) controller.add(steps);
      }
    }

    controller = StreamController<int>(
      onListen: () {
        nativeCounterSub = _nativeCounterStream().listen(
          (dynamic value) {
            if (value is num) onCounterValue(value.toInt());
          },
          onError: (_) {
          },
        );

        counterSub = _stepCountStream().listen(
          (StepCount event) => onCounterValue(event.steps),
          onError: (Object error, StackTrace stackTrace) {
            if (!controller.isClosed) {
              controller.addError(
                StepSensorException(
                  'Không đọc được cảm biến bước chân. '
                  'Máy có thể không có cảm biến hoặc chưa cấp quyền.',
                ),
                stackTrace,
              );
            }
          },
        );

        detectorSub = _instantStepStream().listen(
          (dynamic stepIncrement) {
            if (stepIncrement is int &&
                stepIncrement > 0 &&
                !controller.isClosed) {
              final base = currentEmittedTotal;
              if (base == null) return;
              currentEmittedTotal = base + stepIncrement;
              controller.add(currentEmittedTotal!);
            }
          },
          onError: (_) {
          },
        );
      },
      onCancel: () async {
        await counterSub?.cancel();
        await nativeCounterSub?.cancel();
        await detectorSub?.cancel();
      },
    );

    return controller.stream;
  }

  @override
  Future<bool> requestPermission() async {
    if (!_isSupported) return false;
    try {
      final status = await _askPermission();
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> hasPermission() async {
    if (!_isSupported) return false;
    try {
      final status = await _checkPermission();
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isPermanentlyDenied() async {
    if (!_isSupported) return false;
    try {
      final status = await _checkPermission();
      return status.isPermanentlyDenied;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openSettings() async {
    if (!_isSupported) return false;
    try {
      return await openAppSettings();
    } catch (_) {
      return false;
    }
  }
}
