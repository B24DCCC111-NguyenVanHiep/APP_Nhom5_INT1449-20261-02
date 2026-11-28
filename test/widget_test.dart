import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:step_tracker/app.dart';
import 'package:step_tracker/data/fake_auth_repository.dart';
import 'package:step_tracker/data/fake_step_sensor_service.dart';
import 'package:step_tracker/data/friends_repository.dart';
import 'package:step_tracker/data/in_memory_step_repository.dart';
import 'package:step_tracker/logic/auth_controller.dart';
import 'package:step_tracker/ui/home_screen.dart';

void main() {
  testWidgets('Khởi động StepTrackerApp và hiển thị màn hình chính', (WidgetTester tester) async {
    final authRepo = FakeAuthRepository();
    final authCtrl = AuthController(repository: authRepo);
    await authCtrl.signUp(
      displayName: 'Người dùng',
      email: 'user@example.com',
      password: 'password123',
      confirmPassword: 'password123',
    );

    await tester.pumpWidget(
      StepTrackerApp(
        sensor: FakeStepSensorService(),
        repository: InMemoryStepRepository(),
        friendsRepository: FakeFriendsRepository(),
        authRepository: authRepo,
        authController: authCtrl,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(HomeScreen), findsOneWidget);
  });
}
