import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:step_tracker/data/fake_step_sensor_service.dart';
import 'package:step_tracker/data/step_repository.dart';
import 'package:step_tracker/data/step_sensor_service.dart';
import 'package:step_tracker/logic/step_calculator.dart';
import 'package:step_tracker/logic/steps_controller.dart';
import 'package:step_tracker/models/daily_steps.dart';
import 'package:step_tracker/services/notification_service.dart';
import 'package:step_tracker/ui/goal_screen.dart';
import 'package:step_tracker/ui/home_screen.dart';
import 'package:step_tracker/ui/strings.dart';
import 'package:step_tracker/ui/widgets/state_views.dart';

class TestCalculator extends StepCalculator {
  const TestCalculator();

  @override
  int delta(int? last, int current) {
    if (last == null) return 0;
    if (current < last) return current;
    return current - last;
  }

  @override
  bool reachedGoal(int steps, int goal) => goal > 0 && steps >= goal;

  @override
  double progress(int steps, int goal) {
    if (goal <= 0) return 0;
    final p = steps / goal;
    return p > 1 ? 1.0 : p;
  }
}

class FakeSensor implements StepSensorService {
  FakeSensor({this.granted = true});

  bool granted;
  bool grantOnRequest = true;
  int requestCalls = 0;
  final StreamController<int> _controller = StreamController<int>.broadcast();

  bool get hasListener => _controller.hasListener;
  void emit(int value) => _controller.add(value);
  void emitError(Object error) => _controller.addError(error);

  @override
  Stream<int> get cumulativeSteps => _controller.stream;

  @override
  Future<bool> requestPermission() async {
    requestCalls++;
    if (grantOnRequest) granted = true;
    return granted;
  }

  @override
  Future<bool> hasPermission() async => granted;
}

class FakeRepository implements StepRepository {
  final Map<String, DailySteps> days = {};
  int goalValue = 8000;
  int? lastSensor;
  bool failReads = false;
  bool failWrites = false;

  void _check(bool fail) {
    if (fail) throw StepRepositoryException('Không đọc được dữ liệu (giả lập).');
  }

  @override
  Future<void> saveDay(DailySteps day) async {
    _check(failWrites);
    days[day.key] = day;
  }

  @override
  Future<DailySteps?> getDay(DateTime date) async {
    _check(failReads);
    return days[DailySteps(date, 0).key];
  }

  @override
  Future<List<DailySteps>> getRange(DateTime from, DateTime to) async {
    _check(failReads);
    final list = days.values
        .where((d) => !d.date.isBefore(DailySteps.dayOf(from)) &&
            !d.date.isAfter(DailySteps.dayOf(to)))
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    return list;
  }

  @override
  Future<int> getGoal() async {
    _check(failReads);
    return goalValue;
  }

  @override
  Future<void> setGoal(int goal) async {
    _check(failWrites);
    goalValue = goal;
  }

  @override
  Future<int?> getLastSensorValue() async {
    _check(failReads);
    return lastSensor;
  }

  @override
  Future<void> setLastSensorValue(int value) async {
    _check(failWrites);
    lastSensor = value;
  }
}

class Harness {
  Harness({int goal = 100, DateTime? now, GoalNotifier? notifier})
      : now = now ?? DateTime(2026, 11, 16, 9, 0) {
    repo.goalValue = goal;
    controller = StepsController(
      sensor: sensor,
      repository: repo,
      calculator: const TestCalculator(),
      clock: () => this.now,
      notifier: notifier,
    );
  }

  DateTime now;
  final sensor = FakeSensor();
  final repo = FakeRepository();
  late final StepsController controller;

  DateTime get day => DailySteps.dayOf(now);
}

void main() {
  group('StepsController', () {
    test('không có quyền thì ở trạng thái noPermission', () async {
      final h = Harness();
      h.sensor.granted = false;
      await h.controller.start();
      expect(h.controller.status, StepsStatus.noPermission);
      expect(h.sensor.hasListener, isFalse);
    });

    test('cấp quyền xong thì chuyển sang ready và bắt đầu nghe cảm biến', () async {
      final h = Harness();
      h.sensor.granted = false;
      await h.controller.start();
      await h.controller.requestPermissionAndStart();
      expect(h.sensor.requestCalls, 1);
      expect(h.controller.status, StepsStatus.ready);
      expect(h.sensor.hasListener, isTrue);
    });

    test('từ chối quyền thì ở lại noPermission kèm thông báo', () async {
      final h = Harness();
      h.sensor
        ..granted = false
        ..grantOnRequest = false;
      await h.controller.start();
      await h.controller.requestPermissionAndStart();
      expect(h.controller.status, StepsStatus.noPermission);
      expect(h.controller.errorMessage, AppStrings.permissionDenied);
    });

    test('start đọc mục tiêu và số bước đã lưu của hôm nay', () async {
      final h = Harness(goal: 9000);
      h.repo.days[DailySteps(h.now, 0).key] = DailySteps(h.now, 1234);
      await h.controller.start();
      expect(h.controller.status, StepsStatus.ready);
      expect(h.controller.goal, 9000);
      expect(h.controller.todaySteps, 1234);
    });

    test('cộng dồn bước theo hiệu số cảm biến và lưu lại', () async {
      final h = Harness();
      h.repo.lastSensor = 1000;
      await h.controller.start();
      h.sensor.emit(1010);
      h.sensor.emit(1030);
      await pumpEventQueue();
      expect(h.controller.todaySteps, 30);
      expect(h.repo.days[DailySteps(h.now, 0).key]?.steps, 30);
      expect(h.repo.lastSensor, 1030);
    });

    test('lần đọc đầu tiên (chưa có mốc) không cộng bước', () async {
      final h = Harness();
      await h.controller.start();
      h.sensor.emit(5000);
      await pumpEventQueue();
      expect(h.controller.todaySteps, 0);
      expect(h.controller.isEmptyToday, isTrue);
      expect(h.repo.lastSensor, 5000);
    });

    test('cảm biến reset (nhỏ hơn mốc cũ) vẫn cộng đúng', () async {
      final h = Harness();
      h.repo.lastSensor = 5000;
      await h.controller.start();
      h.sensor.emit(20);
      await pumpEventQueue();
      expect(h.controller.todaySteps, 20);
      expect(h.repo.lastSensor, 20);
    });

    test('mốc cũ cao hơn cảm biến một chút (lắc máy) thì không cộng cả số đếm', () async {
      final h = Harness();
      h.repo.lastSensor = 5030;
      await h.controller.start();
      h.sensor.emit(5000);
      await pumpEventQueue();
      expect(h.controller.todaySteps, 0);
      expect(h.repo.lastSensor, 5000);
    });

    test('bước đến dồn dập vẫn được xử lý tuần tự, không đếm sai', () async {
      final h = Harness(goal: 100000);
      h.repo.lastSensor = 0;
      await h.controller.start();
      for (var i = 1; i <= 10; i++) {
        h.sensor.emit(i * 10);
      }
      await pumpEventQueue();
      expect(h.controller.todaySteps, 100);
      expect(h.repo.lastSensor, 100);
    });

    test('UI được cập nhật ngay khi có bước, trước khi ghi xuống DB', () async {
      final h = Harness(goal: 100000);
      h.repo.lastSensor = 0;
      await h.controller.start();
      var notified = 0;
      h.controller.addListener(() => notified++);

      h.sensor.emit(1);
      await Future<void>.delayed(Duration.zero);
      expect(h.controller.todaySteps, 1);
      expect(notified, greaterThanOrEqualTo(1));

      await pumpEventQueue();
      expect(h.repo.days[DailySteps(h.now, 0).key]?.steps, 1);
      expect(h.repo.lastSensor, 1);
    });

    test('qua nửa đêm: bước tính vào ngày mới, ngày cũ giữ nguyên', () async {
      final h = Harness(goal: 100000, now: DateTime(2026, 11, 16, 23, 59));
      h.repo.lastSensor = 1000;
      await h.controller.start();
      h.sensor.emit(1100);
      await pumpEventQueue();
      expect(h.controller.todaySteps, 100);

      h.now = DateTime(2026, 11, 17, 0, 1);
      h.sensor.emit(1130);
      await pumpEventQueue();
      expect(h.controller.todaySteps, 30);
      expect(h.repo.days['2026-11-16']?.steps, 100);
      expect(h.repo.days['2026-11-17']?.steps, 30);
    });

    test('dừng phiên sau nửa đêm: không ghi tổng hôm qua vào hôm nay', () async {
      final h = Harness(goal: 100000, now: DateTime(2026, 11, 16, 23, 59));
      h.repo.lastSensor = 1000;
      await h.controller.start();
      h.sensor.emit(1100);
      await pumpEventQueue();

      h.now = DateTime(2026, 11, 17, 0, 1);
      await h.controller.stopAndSaveWalkingSession();
      await pumpEventQueue();
      expect(h.repo.days['2026-11-16']?.steps, 100);
      expect(h.repo.days['2026-11-17']?.steps, 0);
      expect(h.controller.todaySteps, 0);
    });

    test('bước đến ngay sau nửa đêm chỉ cộng vào ngày mới', () async {
      final h = Harness(goal: 100000, now: DateTime(2026, 11, 16, 23, 59));
      h.repo.lastSensor = 1000;
      await h.controller.start();
      h.sensor.emit(1100);
      h.now = DateTime(2026, 11, 17, 0, 0, 1);
      h.sensor.emit(1101);
      await pumpEventQueue();
      expect(h.repo.days['2026-11-16']?.steps, 100);
      expect(h.repo.days['2026-11-17']?.steps, 1);
    });

    test('lỗi repository khi start -> error rồi retry thành công', () async {
      final h = Harness();
      h.repo.failReads = true;
      await h.controller.start();
      expect(h.controller.status, StepsStatus.error);
      expect(h.controller.errorMessage, 'Không đọc được dữ liệu (giả lập).');

      h.repo.failReads = false;
      await h.controller.retry();
      expect(h.controller.status, StepsStatus.ready);
      expect(h.controller.errorMessage, isNull);
    });

    test('lỗi khi lưu bước -> error và ngừng nghe cảm biến', () async {
      final h = Harness();
      h.repo.lastSensor = 0;
      await h.controller.start();
      h.repo.failWrites = true;
      h.sensor.emit(10);
      await pumpEventQueue();
      expect(h.controller.status, StepsStatus.error);
      expect(h.sensor.hasListener, isFalse);
    });

    test('lỗi từ stream cảm biến -> error, thông báo không lộ chi tiết kỹ thuật', () async {
      final h = Harness();
      await h.controller.start();
      h.sensor.emitError(Exception('PlatformException(sensor, stack...)'));
      await pumpEventQueue();
      expect(h.controller.status, StepsStatus.error);
      expect(h.controller.errorMessage, AppStrings.errorSensor);
      expect(h.controller.errorMessage, isNot(contains('Exception')));
    });

    test('setGoal hợp lệ: lưu vào repository và cập nhật goal', () async {
      final h = Harness();
      await h.controller.start();
      var notified = 0;
      h.controller.addListener(() => notified++);
      await h.controller.setGoal(12000);
      expect(h.controller.goal, 12000);
      expect(h.repo.goalValue, 12000);
      expect(notified, 1);
    });

    test('setGoal nhỏ hơn 1 bị từ chối, không lưu gì', () async {
      final h = Harness(goal: 8000);
      await h.controller.start();
      for (final bad in [0, -5]) {
        await expectLater(
          h.controller.setGoal(bad),
          throwsA(isA<InvalidGoalException>()),
        );
      }
      expect(h.controller.goal, 8000);
      expect(h.repo.goalValue, 8000);
      await h.controller.setGoal(1);
      await h.controller.setGoal(500000);
      expect(h.controller.goal, 500000);
    });

    test('setGoal gặp lỗi lưu: ném StepRepositoryException, goal giữ nguyên, màn chính không lỗi', () async {
      final h = Harness(goal: 8000);
      await h.controller.start();
      h.repo.failWrites = true;
      await expectLater(
        h.controller.setGoal(9000),
        throwsA(isA<StepRepositoryException>()),
      );
      expect(h.controller.goal, 8000);
      expect(h.controller.status, StepsStatus.ready);
    });

    test('dispose huỷ stream và sự kiện đến muộn không gây lỗi', () async {
      final h = Harness();
      h.repo.lastSensor = 0;
      await h.controller.start();
      expect(h.sensor.hasListener, isTrue);
      h.sensor.emit(10);
      h.controller.dispose();
      await pumpEventQueue();
      expect(h.sensor.hasListener, isFalse);
    });

    test('getter hiển thị: phần trăm, còn lại, ước tính km/kcal/phút', () async {
      final h = Harness(goal: 10000);
      h.repo.days[DailySteps(h.now, 0).key] = DailySteps(h.now, 2500);
      await h.controller.start();
      final c = h.controller;
      expect(c.percent, 25);
      expect(c.remainingSteps, 7500);
      expect(c.isEmptyToday, isFalse);
      expect(c.estimatedKm, closeTo(1.75, 0.001));
      expect(c.estimatedMinutes, 25);
      expect(c.estimatedKcal, closeTo(100, 0.001));
    });

    test('remainingSteps không âm khi vượt mục tiêu', () async {
      final h = Harness(goal: 100);
      h.repo.days[DailySteps(h.now, 0).key] = DailySteps(h.now, 250);
      await h.controller.start();
      expect(h.controller.remainingSteps, 0);
      expect(h.controller.percent, 100);
    });

    group('thông báo khi đạt mục tiêu', () {
      test('báo đúng một lần lúc vừa vượt mục tiêu', () async {
        final n = FakeGoalNotifier();
        final h = Harness(goal: 100, notifier: n);
        h.repo.lastSensor = 1000;
        await h.controller.start();

        h.sensor.emit(1060);
        await pumpEventQueue();
        expect(n.shown, 0);

        h.sensor.emit(1100);
        await pumpEventQueue();
        expect(n.shown, 1);
        expect(n.lastNotifiedSteps, 100);

        h.sensor.emit(1150);
        await pumpEventQueue();
        expect(n.shown, 1);
      });

      test('mở app khi đã đạt mục tiêu từ trước thì không báo lại', () async {
        final n = FakeGoalNotifier();
        final h = Harness(goal: 100, notifier: n);
        h.repo.days[DailySteps(h.now, 0).key] = DailySteps(h.now, 120);
        h.repo.lastSensor = 1000;
        await h.controller.start();

        h.sensor.emit(1010);
        await pumpEventQueue();
        expect(h.controller.todaySteps, 130);
        expect(n.shown, 0);
      });

      test('nâng mục tiêu rồi đạt lại thì báo thêm một lần', () async {
        final n = FakeGoalNotifier();
        final h = Harness(goal: 100, notifier: n);
        h.repo.lastSensor = 1000;
        await h.controller.start();

        h.sensor.emit(1100);
        await pumpEventQueue();
        expect(n.shown, 1);

        await h.controller.setGoal(150);
        h.sensor.emit(1150);
        await pumpEventQueue();
        expect(n.shown, 2);
        expect(n.lastNotifiedSteps, 150);
      });

      test('hạ mục tiêu xuống dưới số bước hiện có thì không báo', () async {
        final n = FakeGoalNotifier();
        final h = Harness(goal: 100, notifier: n);
        h.repo.days[DailySteps(h.now, 0).key] = DailySteps(h.now, 50);
        h.repo.lastSensor = 1000;
        await h.controller.start();

        await h.controller.setGoal(30);
        h.sensor.emit(1010);
        await pumpEventQueue();
        expect(n.shown, 0);
      });

      test('sang ngày mới thì được báo lại', () async {
        final n = FakeGoalNotifier();
        final h = Harness(
          goal: 100,
          now: DateTime(2026, 11, 16, 23, 50),
          notifier: n,
        );
        h.repo.lastSensor = 1000;
        await h.controller.start();

        h.sensor.emit(1100);
        await pumpEventQueue();
        expect(n.shown, 1);

        h.now = DateTime(2026, 11, 17, 0, 5);
        h.sensor.emit(1200);
        await pumpEventQueue();
        expect(h.controller.todaySteps, 100);
        expect(n.shown, 2);
      });

      test('thông báo bị lỗi không làm app dừng', () async {
        final n = FakeGoalNotifier(failOnShow: true);
        final h = Harness(goal: 100, notifier: n);
        h.repo.lastSensor = 1000;
        await h.controller.start();

        h.sensor.emit(1100);
        await pumpEventQueue();
        expect(h.controller.status, StepsStatus.ready);
        expect(h.controller.todaySteps, 100);
        expect(h.repo.days[DailySteps(h.now, 0).key]?.steps, 100);
      });

      test('chỉ xin quyền thông báo khi bắt đầu đi bộ hoặc đặt mục tiêu', () async {
        final n = FakeGoalNotifier();
        final h = Harness(goal: 100, notifier: n);
        await h.controller.start();
        expect(n.permissionRequests, 0);

        await h.controller.startWalkingSession();
        await pumpEventQueue();
        expect(n.permissionRequests, 1);

        await h.controller.setGoal(200);
        await pumpEventQueue();
        expect(n.permissionRequests, 1);
      });
    });

    test('dừng phiên mà lưu lỗi: giữ trạng thái sẵn sàng và báo lỗi nhẹ', () async {
      final h = Harness();
      await h.controller.start();
      await h.controller.startWalkingSession();

      h.repo.failWrites = true;
      await h.controller.stopAndSaveWalkingSession();
      expect(h.controller.status, StepsStatus.ready);
      expect(h.controller.saveErrorMessage, AppStrings.errorSave);

      h.repo.failWrites = false;
      await h.controller.stopAndSaveWalkingSession();
      expect(h.controller.saveErrorMessage, isNull);
    });
  });

  group('Widget', () {
    Widget wrap(StepsController c, {Widget home = const HomeScreen()}) {
      return ChangeNotifierProvider<StepsController>.value(
        value: c,
        child: MaterialApp(home: home),
      );
    }

    void bigScreen(WidgetTester t) {
      t.view.physicalSize = const Size(800, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
    }

    testWidgets('màn chính: đang tải thì hiện LoadingView', (t) async {
      bigScreen(t);
      final h = Harness();
      addTearDown(h.controller.dispose);
      await t.pumpWidget(wrap(h.controller));
      expect(find.byType(LoadingView), findsOneWidget);
      expect(find.text(AppStrings.loading), findsOneWidget);
    });

    testWidgets('màn chính: chưa có bước thì hiện trạng thái trống', (t) async {
      bigScreen(t);
      final h = Harness();
      addTearDown(h.controller.dispose);
      await t.runAsync(h.controller.start);
      await t.pumpWidget(wrap(h.controller));
      expect(find.byType(EmptyView), findsOneWidget);
      expect(find.text(AppStrings.emptyTitle), findsOneWidget);
      expect(find.text(AppStrings.emptyHint), findsOneWidget);
    });

    testWidgets('màn chính: có bước thì thấy số bước và phần trăm', (t) async {
      bigScreen(t);
      final h = Harness(goal: 10000);
      addTearDown(h.controller.dispose);
      h.repo.days[DailySteps(h.now, 0).key] = DailySteps(h.now, 2500);
      await t.runAsync(h.controller.start);
      await t.pumpWidget(wrap(h.controller));
      expect(find.text('2.500'), findsOneWidget);
      expect(find.text('25% mục tiêu'), findsOneWidget);
      expect(find.byType(EmptyView), findsNothing);
    });

    testWidgets('màn chính: lỗi thì có nút Thử lại và bấm được', (t) async {
      bigScreen(t);
      final h = Harness();
      addTearDown(h.controller.dispose);
      h.repo.failReads = true;
      await t.runAsync(h.controller.start);
      await t.pumpWidget(wrap(h.controller));
      expect(find.text('Thử lại'), findsOneWidget);

      h.repo.failReads = false;
      await t.tap(find.text('Thử lại'));
      await t.pump();
      await t.pump();
      expect(find.text('Thử lại'), findsNothing);
      expect(find.text(AppStrings.emptyTitle), findsOneWidget);
    });

    testWidgets('màn chính: chưa có quyền thì có nút Cấp quyền', (t) async {
      bigScreen(t);
      final h = Harness();
      addTearDown(h.controller.dispose);
      h.sensor.granted = false;
      await t.runAsync(h.controller.start);
      await t.pumpWidget(wrap(h.controller));
      expect(find.text('Cấp quyền'), findsOneWidget);
    });

    testWidgets('màn chính: bấm "Đổi" mở màn mục tiêu', (t) async {
      bigScreen(t);
      final h = Harness(goal: 10000);
      addTearDown(h.controller.dispose);
      h.repo.days[DailySteps(h.now, 0).key] = DailySteps(h.now, 2500);
      await t.runAsync(h.controller.start);
      await t.pumpWidget(wrap(h.controller));
      await t.tap(find.text('Đổi'));
      await t.pumpAndSettle();
      expect(find.byType(GoalScreen), findsOneWidget);
    });

    testWidgets('màn chính: lưu mục tiêu xong thì hiện thông báo đã lưu', (t) async {
      bigScreen(t);
      final h = Harness(goal: 10000);
      addTearDown(h.controller.dispose);
      h.repo.days[DailySteps(h.now, 0).key] = DailySteps(h.now, 2500);
      await t.runAsync(h.controller.start);
      await t.pumpWidget(wrap(h.controller));
      await t.tap(find.text('Đổi'));
      await t.pumpAndSettle();
      await t.tap(find.text('7.500'));
      await t.pump();
      await t.tap(find.text(AppStrings.save));
      await t.pump();
      await t.pump();
      await t.pumpAndSettle();
      expect(find.byType(GoalScreen), findsNothing);
      expect(find.text(AppStrings.goalSavedSnack('7.500')), findsOneWidget);
    });

    testWidgets('màn chính: bấm thẻ biểu đồ thì gọi chuyển sang tab Thống kê', (t) async {
      bigScreen(t);
      final h = Harness(goal: 10000);
      addTearDown(h.controller.dispose);
      h.repo.days[DailySteps(h.now, 0).key] = DailySteps(h.now, 2500);
      await t.runAsync(h.controller.start);
      var opened = 0;
      await t.pumpWidget(
        wrap(h.controller, home: HomeScreen(onOpenStats: () => opened++)),
      );
      await t.ensureVisible(find.text(AppStrings.chartHintTitle));
      await t.tap(find.text(AppStrings.chartHintTitle));
      await t.pump();
      expect(opened, 1);
    });

    testWidgets('màn chính: vùng chạm đủ lớn và nút có nhãn', (t) async {
      bigScreen(t);
      final handle = t.ensureSemantics();
      final h = Harness(goal: 10000);
      addTearDown(h.controller.dispose);
      h.repo.days[DailySteps(h.now, 0).key] = DailySteps(h.now, 2500);
      await t.runAsync(h.controller.start);
      await t.pumpWidget(wrap(h.controller));
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('màn mục tiêu: nhập không hợp lệ thì báo lỗi', (t) async {
      bigScreen(t);
      final h = Harness();
      addTearDown(h.controller.dispose);
      await t.pumpWidget(wrap(h.controller, home: const GoalScreen()));

      await t.enterText(find.byType(TextField), '0');
      await t.tap(find.text(AppStrings.save));
      await t.pump();
      expect(find.text(AppStrings.goalOutOfRange), findsOneWidget);

      await t.enterText(find.byType(TextField), '');
      await t.tap(find.text(AppStrings.save));
      await t.pump();
      expect(find.text(AppStrings.goalEmpty), findsOneWidget);
      expect(h.repo.goalValue, 100);
    });

    testWidgets('màn mục tiêu: nhập đúng thì lưu và quay về', (t) async {
      bigScreen(t);
      final h = Harness();
      addTearDown(h.controller.dispose);
      await t.runAsync(h.controller.start);
      await t.pumpWidget(
        wrap(
          h.controller,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<bool>(builder: (_) => const GoalScreen()),
                  ),
                  child: const Text('mở'),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('mở'));
      await t.pumpAndSettle();
      await t.tap(find.text('7.500'));
      await t.pump();
      await t.tap(find.text(AppStrings.save));
      await t.pump();
      await t.pump();
      await t.pumpAndSettle();
      expect(h.repo.goalValue, 7500);
      expect(h.controller.goal, 7500);
      expect(find.byType(GoalScreen), findsNothing);
    });

    testWidgets('màn mục tiêu: lưu thất bại thì báo lỗi và ở lại màn', (t) async {
      bigScreen(t);
      final h = Harness();
      addTearDown(h.controller.dispose);
      await t.runAsync(h.controller.start);
      h.repo.failWrites = true;
      await t.pumpWidget(wrap(h.controller, home: const GoalScreen()));
      await t.enterText(find.byType(TextField), '9000');
      await t.tap(find.text(AppStrings.save));
      await t.pump();
      await t.pump();
      expect(find.text('Không đọc được dữ liệu (giả lập).'), findsOneWidget);
      expect(find.byType(GoalScreen), findsOneWidget);
    });

    testWidgets('chế độ demo: 1s +10 bước và nút +1.000 bước đạt mốc 8.000 để thông báo',
        (t) async {
      bigScreen(t);
      final demoSensor = FakeStepSensorService();
      expect(demoSensor.interval, const Duration(seconds: 1));
      expect(demoSensor.stepsPerTick, 10);

      final repo = FakeRepository()..goalValue = 8000;
      final notifier = FakeGoalNotifier();
      final ctrl = StepsController(
        sensor: demoSensor,
        repository: repo,
        notifier: notifier,
        clock: () => DateTime(2026, 11, 16, 10),
      );

      await ctrl.start();
      await t.pumpWidget(wrap(ctrl));

      expect(find.text(AppStrings.demoAdd1000Button), findsOneWidget);

      await t.pump(const Duration(seconds: 1));
      expect(demoSensor.currentSteps, 10);
      await t.pump(const Duration(seconds: 1));
      expect(ctrl.todaySteps, 10);

      await t.ensureVisible(find.text(AppStrings.demoAdd1000Button));
      for (var i = 0; i < 8; i++) {
        await t.tap(find.text(AppStrings.demoAdd1000Button));
        await t.pump();
      }

      expect(ctrl.todaySteps, 8010);
      expect(notifier.shown, 1);
      expect(notifier.lastNotifiedSteps, 8010);

      ctrl.dispose();
      await t.pump();
    });
  });
}
