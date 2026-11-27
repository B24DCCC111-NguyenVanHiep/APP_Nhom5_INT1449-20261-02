import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'app.dart';
import 'data/app_database.dart';
import 'data/auth_repository.dart';
import 'data/fake_step_sensor_service.dart';
import 'data/firebase_auth_repository.dart';
import 'data/firebase_friends_repository.dart';
import 'data/friends_repository.dart';
import 'data/in_memory_auth_repository.dart';
import 'data/in_memory_step_repository.dart';
import 'data/pedometer_sensor_service.dart';
import 'data/sqlite_step_repository.dart';
import 'data/step_repository.dart';
import 'data/step_sensor_service.dart';
import 'firebase_options.dart';
import 'services/notification_service.dart';

const bool _useDemo = bool.fromEnvironment('DEMO');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  StepSensorService sensor;
  StepRepository repository;
  FriendsRepository friendsRepository;
  AuthRepository authRepository;

  try {
    // Demo chỉ mô phỏng cảm biến bước chân. Firebase và SQLite vẫn là thật.
    // Firebase được khởi tạo trước khi tạo các repository cần Firebase.
    var firebaseReady = false;
    if (!kIsWeb) {
      try {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
        firebaseReady = true;
      } catch (error) {
        if (_useDemo) rethrow;
      }
    }

    if (_useDemo) {
      if (!firebaseReady) {
        throw StateError('Không thể khởi tạo Firebase. Hãy kiểm tra cấu hình Firebase Android.');
      }

      final database = await AppDatabase.open();
      sensor = FakeStepSensorService();
      repository = SqliteStepRepository(
        database,
        auth: FirebaseAuth.instance,
        firestore: FirebaseFirestore.instance,
        enableCloudSync: true,
      );
      friendsRepository = FirebaseFriendsRepository();
      authRepository = FirebaseAuthRepository();
    } else {
      repository = InMemoryStepRepository();
      if (!kIsWeb) {
        try {
          repository = SqliteStepRepository(await AppDatabase.open());
        } catch (_) {}
      }

      sensor = kIsWeb ? FakeStepSensorService() : PedometerSensorService();
      if (firebaseReady) {
        friendsRepository = FirebaseFriendsRepository();
        authRepository = FirebaseAuthRepository();
      } else {
        friendsRepository = FakeFriendsRepository();
        authRepository = InMemoryAuthRepository();
      }
    }

    runApp(
      StepTrackerApp(
        sensor: sensor,
        repository: repository,
        friendsRepository: friendsRepository,
        authRepository: authRepository,
        notifier: LocalGoalNotifier(),
      ),
    );
  } catch (error) {
    runApp(_StartupErrorApp(message: error.toString()));
  }
}

class _StartupErrorApp extends StatelessWidget {
  const _StartupErrorApp({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off, size: 48, color: Colors.red),
                const SizedBox(height: 16),
                const Text(
                  'Không thể khởi động chế độ Demo',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Chế độ Demo cần Firebase và SQLite. Hãy kiểm tra cấu hình Firebase Android và thử mở lại ứng dụng.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                SelectableText(message, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
