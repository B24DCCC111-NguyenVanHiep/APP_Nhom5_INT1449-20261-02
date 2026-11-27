import 'dart:async';

import 'step_sensor_service.dart';

class FakeStepSensorService implements StepSensorService {
  FakeStepSensorService({
    this.interval = const Duration(seconds: 1),
    this.stepsPerTick = 10,
    int initialSteps = 0,
    this.permissionGranted = true,
  })  : assert(stepsPerTick > 0, 'stepsPerTick phải lớn hơn 0'),
        assert(initialSteps >= 0, 'initialSteps không được âm'),
        _scripted = null,
        _total = initialSteps;

  FakeStepSensorService.scripted(
    List<int> values, {
    this.permissionGranted = true,
  })  : interval = Duration.zero,
        stepsPerTick = 0,
        _scripted = List<int>.unmodifiable(values),
        _total = 0;

  final Duration interval;
  final int stepsPerTick;
  final bool permissionGranted;
  final List<int>? _scripted;

  int _total;
  StreamController<int>? _controller;
  Timer? _timer;

  int get currentSteps => _total;

  void simulateReboot() => _total = 0;

  void addSteps(int steps) {
    if (_scripted != null || steps <= 0) return;
    _total += steps;
    final controller = _controller;
    if (controller != null && !controller.isClosed && controller.hasListener) {
      controller.add(_total);
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(interval, (_) {
      _total += stepsPerTick;
      final controller = _controller;
      if (controller != null && !controller.isClosed) {
        controller.add(_total);
      }
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  Stream<int> get cumulativeSteps {
    final values = _scripted;
    if (values != null) return Stream<int>.fromIterable(values);
    _controller ??= StreamController<int>.broadcast(
      onListen: _startTimer,
      onCancel: _stopTimer,
    );
    return _controller!.stream;
  }

  @override
  Future<bool> requestPermission() async => permissionGranted;

  @override
  Future<bool> hasPermission() async => permissionGranted;
}
