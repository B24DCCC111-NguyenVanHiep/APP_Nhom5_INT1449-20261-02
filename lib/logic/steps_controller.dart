import 'dart:async';

import 'package:flutter/widgets.dart';

import '../data/fake_step_sensor_service.dart';
import '../data/step_repository.dart';
import '../data/step_sensor_service.dart';
import '../models/daily_steps.dart';
import '../services/notification_service.dart';
import '../ui/strings.dart';
import 'step_calculator.dart';

enum StepsStatus { loading, noPermission, error, ready }

class InvalidGoalException implements Exception {
  InvalidGoalException(this.message);
  final String message;
  @override
  String toString() => message;
}

class StepsController extends ChangeNotifier with WidgetsBindingObserver {
  StepsController({
    required this.sensor,
    required this.repository,
    this.calculator = const StepCalculator(),
    DateTime Function()? clock,
    this.onStepsChanged,
    this.notifier,
  })  : _isTestClock = clock != null,
        _clock = clock ?? DateTime.now {
    _currentDate = _today();
    try {
      WidgetsBinding.instance.addObserver(this);
    } catch (_) {}
  }

  final StepSensorService sensor;
  final StepRepository repository;
  final StepCalculator calculator;
  final bool _isTestClock;
  final DateTime Function() _clock;
  final void Function(int todaySteps)? onStepsChanged;

  final GoalNotifier? notifier;

  static const int minGoal = 1;

  static const double kmPerStep = 0.0007;
  static const double kcalPerStep = 0.04;
  static const int stepsPerMinute = 100;

  StepsStatus status = StepsStatus.loading;
  String? errorMessage;

  String? saveErrorMessage;

  int todaySteps = 0;
  int sessionSteps = 0;
  bool isWalking = false;
  int goal = 8000;

  late DateTime _currentDate;
  Timer? _midnightTimer;
  StreamSubscription<int>? _sub;
  Future<void> _queue = Future<void>.value();
  bool _disposed = false;

  bool _goalReachedToday = false;
  bool _notifPermissionAsked = false;

  int? _lastSensor;
  final Map<DateTime, int> _dirtyDays = <DateTime, int>{};
  int? _dirtySensor;
  bool _flushScheduled = false;

  double get progress => calculator.progress(todaySteps, goal);
  int get percent => (progress * 100).round();
  int get remainingSteps => goal > todaySteps ? goal - todaySteps : 0;
  bool get isEmptyToday => todaySteps == 0;
  bool get isDemoMode => sensor is FakeStepSensorService;
  double get estimatedKm => todaySteps * kmPerStep;
  double get estimatedKcal => todaySteps * kcalPerStep;
  int get estimatedMinutes => (todaySteps / stepsPerMinute).round();

  static String? validateGoal(int value) =>
      value < minGoal ? AppStrings.goalOutOfRange : null;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkAndHandleDayRollover();
    }
  }

  bool _rollOverIfNeeded() {
    final today = _today();
    if (today == _currentDate) return false;
    _dirtyDays[_currentDate] = todaySteps;
    _currentDate = today;
    sessionSteps = 0;
    todaySteps = 0;
    _goalReachedToday = false;
    _scheduleMidnightReset();
    _scheduleFlush();
    return true;
  }

  void _scheduleMidnightReset() {
    _midnightTimer?.cancel();
    _midnightTimer = null;
    if (_disposed || _isTestClock) return;

    final now = _clock();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    final delay =
        nextMidnight.difference(now) + const Duration(milliseconds: 200);

    _midnightTimer = Timer(delay, () {
      if (_disposed) return;
      _checkAndHandleDayRollover();
      _scheduleMidnightReset();
    });
  }

  Future<void> _checkAndHandleDayRollover() async {
    if (_disposed) return;
    if (!_rollOverIfNeeded()) return;
    final actualToday = _currentDate;
    notifyListeners();
    try {
      await _queue;
      final savedNewDay = await repository.getDay(actualToday);
      if (todaySteps == 0 && savedNewDay != null) {
        todaySteps = savedNewDay.steps;
        _syncGoalFlag();
      }
      onStepsChanged?.call(todaySteps);
    } catch (_) {}
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> start() async {
    if (_disposed) return;
    await _stopListening();
    await _queue;
    if (_disposed) return;

    _currentDate = _today();
    _scheduleMidnightReset();

    isWalking = false;
    sessionSteps = 0;
    status = StepsStatus.loading;
    errorMessage = null;
    saveErrorMessage = null;
    notifyListeners();

    try {
      final loadedGoal = await repository.getGoal();
      final today = await repository.getDay(_currentDate);
      final lastSensor = await repository.getLastSensorValue();
      final granted = await sensor.hasPermission();
      if (_disposed) return;

      goal = loadedGoal;
      todaySteps = today?.steps ?? 0;
      _lastSensor = lastSensor;
      _syncGoalFlag();
      if (!granted) {
        status = StepsStatus.noPermission;
        notifyListeners();
        return;
      }

      _listen();
      status = StepsStatus.ready;
      notifyListeners();
    } on StepRepositoryException catch (e) {
      _fail(e.message);
    } catch (_) {
      _fail(AppStrings.errorLoad);
    }
  }

  Future<bool> startWalkingSession() async {
    if (_disposed) return false;

    bool granted;
    try {
      granted = await sensor.hasPermission();
      if (!granted) {
        granted = await sensor.requestPermission();
      }
    } catch (_) {
      _fail(AppStrings.errorSensor);
      return false;
    }

    if (_disposed) return false;
    if (!granted) {
      status = StepsStatus.noPermission;
      errorMessage = AppStrings.permissionDenied;
      notifyListeners();
      return false;
    }

    final newDay = _today();
    if (newDay != _currentDate) {
      _currentDate = newDay;
      final saved = await repository.getDay(newDay);
      todaySteps = saved?.steps ?? 0;
      _syncGoalFlag();
    }
    _scheduleMidnightReset();
    sessionSteps = 0;
    isWalking = true;
    status = StepsStatus.ready;
    errorMessage = null;
    saveErrorMessage = null;
    _askNotificationPermissionOnce();

    if (_sub == null) {
      try {
        _lastSensor ??= await repository.getLastSensorValue();
      } catch (_) {}
      if (_disposed) return false;
      _listen();
    }
    notifyListeners();
    return true;
  }

  Future<int> stopAndSaveWalkingSession() async {
    final addedInSession = sessionSteps;
    isWalking = false;

    try {
      _rollOverIfNeeded();
      await repository.saveDay(DailySteps(_currentDate, todaySteps));
      saveErrorMessage = null;
      onStepsChanged?.call(todaySteps);
    } catch (_) {
      saveErrorMessage = AppStrings.errorSave;
    }

    sessionSteps = 0;
    if (!_disposed) {
      notifyListeners();
    }
    return addedInSession;
  }

  Future<void> requestPermissionAndStart() async {
    if (_disposed) return;
    final granted = await sensor.requestPermission();
    if (!granted) {
      status = StepsStatus.noPermission;
      errorMessage = AppStrings.permissionDenied;
      notifyListeners();
      return;
    }
    await start();
  }

  Future<void> retry() => start();

  void addDemoSteps(int steps) {
    final s = sensor;
    if (_disposed || s is! FakeStepSensorService || steps <= 0) return;
    _askNotificationPermissionOnce();
    _lastSensor ??= s.currentSteps;
    s.addSteps(steps);
  }

  Future<void> setGoal(int value) async {
    final problem = validateGoal(value);
    if (problem != null) throw InvalidGoalException(problem);
    await repository.setGoal(value);
    goal = value;
    _syncGoalFlag();
    _askNotificationPermissionOnce();
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _midnightTimer?.cancel();
    try {
      WidgetsBinding.instance.removeObserver(this);
    } catch (_) {}
    final s = _sub;
    _sub = null;
    if (s != null) unawaited(s.cancel());
    super.dispose();
  }

  DateTime _today() => DailySteps.dayOf(_clock());

  void _listen() {
    _sub = sensor.cumulativeSteps.listen(
      _onSensorValue,
      onError: (Object _) {
        _queue = _queue.then((_) => _fail(AppStrings.errorSensor));
      },
    );
  }

  Future<void> _stopListening() async {
    final s = _sub;
    _sub = null;
    await s?.cancel();
  }

  void _onSensorValue(int value) {
    if (_disposed || _sub == null) return;

    _rollOverIfNeeded();
    final today = _currentDate;

    final d = calculator.delta(_lastSensor, value);
    _lastSensor = value;

    var changed = false;
    if (d > 0) {
      if (isWalking) sessionSteps += d;
      todaySteps += d;
      changed = true;
    }

    if (changed) notifyListeners();
    if (changed) _notifyIfGoalReached();

    if (changed) _dirtyDays[today] = todaySteps;
    _dirtySensor = value;
    _scheduleFlush();
  }

  void _scheduleFlush() {
    if (_flushScheduled) return;
    _flushScheduled = true;
    _queue = _queue.then((_) => _flush());
  }

  Future<void> _flush() async {
    try {
      while (_dirtyDays.isNotEmpty || _dirtySensor != null) {
        final days = Map<DateTime, int>.of(_dirtyDays);
        final sensorValue = _dirtySensor;
        _dirtyDays.clear();
        _dirtySensor = null;

        if (sensorValue != null) {
          await repository.setLastSensorValue(sensorValue);
        }
        for (final e in days.entries) {
          await repository.saveDay(DailySteps(e.key, e.value));
        }
        if (days.isNotEmpty) {
          final latest =
              days.keys.reduce((a, b) => a.isAfter(b) ? a : b);
          onStepsChanged?.call(days[latest]!);
        }
      }
      _flushScheduled = false;
      if (saveErrorMessage != null) {
        saveErrorMessage = null;
        notifyListeners();
      }
    } on StepRepositoryException catch (e) {
      _flushScheduled = false;
      _fail(e.message);
    } catch (_) {
      _flushScheduled = false;
      _fail(AppStrings.errorSave);
    }
  }

  void _syncGoalFlag() {
    _goalReachedToday = calculator.reachedGoal(todaySteps, goal);
  }

  void _notifyIfGoalReached() {
    if (_goalReachedToday) return;
    if (!calculator.reachedGoal(todaySteps, goal)) return;
    _goalReachedToday = true;
    final n = notifier;
    if (n == null) return;
    unawaited(_safeShowGoal(n, todaySteps));
  }

  Future<void> _safeShowGoal(GoalNotifier n, int steps) async {
    try {
      await n.showGoalReached(steps);
    } catch (_) {
    }
  }

  void _askNotificationPermissionOnce() {
    final n = notifier;
    if (n == null || _notifPermissionAsked) return;
    _notifPermissionAsked = true;
    unawaited(() async {
      try {
        await n.requestPermission();
      } catch (_) {}
    }());
  }

  void _fail(String message) {
    final s = _sub;
    _sub = null;
    isWalking = false;
    if (s != null) unawaited(s.cancel());
    if (_disposed) return;
    status = StepsStatus.error;
    errorMessage = message;
    notifyListeners();
  }
}
