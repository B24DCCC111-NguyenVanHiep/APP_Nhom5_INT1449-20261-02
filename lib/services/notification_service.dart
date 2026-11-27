import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../ui/strings.dart';

abstract class GoalNotifier {
  Future<void> init();

  Future<bool> requestPermission();

  Future<void> showGoalReached(int steps);
}

class LocalGoalNotifier implements GoalNotifier {
  LocalGoalNotifier({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const int _goalNotificationId = 1001;
  static const String _channelId = 'step_tracker_goal_channel';

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  @override
  Future<void> init() async {
    if (_initialized) return;

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    await _plugin.initialize(
      const InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
      ),
    );
    _initialized = true;
  }

  @override
  Future<bool> requestPermission() async {
    await init();

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      return (await android.requestNotificationsPermission()) ?? false;
    }

    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      return (await ios.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          )) ??
          false;
    }

    return true;
  }

  @override
  Future<void> showGoalReached(int steps) async {
    await init();

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        AppStrings.notifChannelName,
        channelDescription: AppStrings.notifChannelDesc,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    await _plugin.show(
      _goalNotificationId,
      AppStrings.notifGoalTitle,
      AppStrings.notifGoalBody(_formatSteps(steps)),
      details,
    );
  }

  static String _formatSteps(int value) {
    final digits = value.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
      buffer.write(digits[i]);
    }
    return value < 0 ? '-$buffer' : buffer.toString();
  }
}

class FakeGoalNotifier implements GoalNotifier {
  FakeGoalNotifier({this.permissionGranted = true, this.failOnShow = false});

  bool permissionGranted;
  bool failOnShow;
  int permissionRequests = 0;
  int shown = 0;
  int? lastNotifiedSteps;

  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return permissionGranted;
  }

  @override
  Future<void> showGoalReached(int steps) async {
    if (failOnShow) throw StateError('Không hiện được thông báo (giả lập).');
    shown++;
    lastNotifiedSteps = steps;
  }
}
