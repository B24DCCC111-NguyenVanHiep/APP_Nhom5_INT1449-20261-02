// FILE NÀY ĐỂ LÀM GÌ: Lưu và đọc số bước theo ngày, mục tiêu bằng SQLite và đồng bộ Cloud Firestore.
// Người phụ trách: Người 2

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:sqflite/sqflite.dart';

import '../models/daily_steps.dart';
import 'app_database.dart';
import 'step_repository.dart';

/// NGƯỜI 2. Cài đặt StepRepository bằng SQLite kết hợp đồng bộ Cloud Firestore.
/// Hỗ trợ lưu trữ cục bộ khi offline và đồng bộ dữ liệu người dùng khi online.
class SqliteStepRepository implements StepRepository {
  SqliteStepRepository(
    this._db, {
    String? initialUserId,
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    bool enableCloudSync = true,
  })  : _currentUserId = initialUserId ?? 'local_user',
        _firestore = firestore,
        _auth = auth,
        _enableCloudSync = enableCloudSync;

  final AppDatabase _db;
  final FirebaseFirestore? _firestore;
  final FirebaseAuth? _auth;
  final bool _enableCloudSync;

  AppDatabase get db => _db;

  String _currentUserId;
  String get currentUserId => _currentUserId;

  static const String _tableDailySteps = AppDatabase.tableDailySteps;
  static const String _tableSettings = AppDatabase.tableSettings;

  void setCurrentUser(String? userId) {
    final clean = (userId ?? '').trim();
    _currentUserId = clean.isEmpty ? 'local_user' : clean;
  }

  String _resolveEffectiveUserId() {
    if (_enableCloudSync) {
      try {
        final fbUser = (_auth ?? FirebaseAuth.instance).currentUser;
        if (fbUser != null && fbUser.uid.isNotEmpty) {
          _currentUserId = fbUser.uid;
        }
      } catch (_) {}
    }
    return _currentUserId;
  }

  bool get _isAuthenticatedCloudUser {
    final uid = _resolveEffectiveUserId();
    return _enableCloudSync && uid.isNotEmpty && uid != 'local_user';
  }

  FirebaseFirestore get _fs => _firestore ?? FirebaseFirestore.instance;

  String _settingStorageKey(String rawSettingKey) =>
      '${_resolveEffectiveUserId()}_$rawSettingKey';

  DailySteps? _parseDailySteps(Map<String, Object?> row) {
    try {
      final dateVal = row['date'];
      final stepsVal = row['steps'];
      if (dateVal is! String || stepsVal is! int) return null;
      if (stepsVal < 0) return null;

      final rawDate =
          dateVal.contains('_') ? dateVal.split('_').last : dateVal;
      final parsedDate = DateTime.tryParse(rawDate);
      if (parsedDate == null) return null;
      return DailySteps(parsedDate, stepsVal);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveDay(DailySteps day) async {
    try {
      final uid = _resolveEffectiveUserId();
      final storageKey = '${uid}_${day.key}';

      await _db.database.insert(
        _tableDailySteps,
        {
          'date': storageKey,
          'steps': day.steps,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      if (_isAuthenticatedCloudUser) {
        try {
          await _fs
              .collection('users')
              .doc(uid)
              .collection('daily_steps')
              .doc(day.key)
              .set({
            'date': day.key,
            'steps': day.steps,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));

          final todayKey = DailySteps(DateTime.now(), 0).key;
          if (day.key == todayKey) {
            await _fs.collection('users').doc(uid).set({
              'todaySteps': day.steps,
              'lastUpdatedDate': day.key,
            }, SetOptions(merge: true));
          }
        } catch (_) {
          // Bỏ qua lỗi Cloud Firestore khi mất mạng để app tiếp tục hoạt động offline
        }
      }
    } catch (e) {
      if (e is StepRepositoryException) rethrow;
      throw StepRepositoryException('Lỗi khi lưu ngày ${day.key}: $e');
    }
  }

  @override
  Future<DailySteps?> getDay(DateTime date) async {
    try {
      final uid = _resolveEffectiveUserId();
      final rawKey = DailySteps(date, 0).key;
      final storageKey = '${uid}_$rawKey';

      final rows = await _db.database.query(
        _tableDailySteps,
        where: 'date = ?',
        whereArgs: [storageKey],
        limit: 1,
      );

      DailySteps? localDay =
          rows.isEmpty ? null : _parseDailySteps(rows.first);

      if (_isAuthenticatedCloudUser) {
        try {
          final snap = await _fs
              .collection('users')
              .doc(uid)
              .collection('daily_steps')
              .doc(rawKey)
              .get();
          if (snap.exists) {
            final cloudSteps = (snap.data()?['steps'] as num?)?.toInt();
            if (cloudSteps != null &&
                cloudSteps >= 0 &&
                (localDay == null || cloudSteps > localDay.steps)) {
              localDay = DailySteps(date, cloudSteps);
              await _db.database.insert(
                _tableDailySteps,
                {
                  'date': storageKey,
                  'steps': cloudSteps,
                },
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            }
          }
        } catch (_) {}
      }

      return localDay;
    } catch (e) {
      if (e is StepRepositoryException) rethrow;
      throw StepRepositoryException('Lỗi khi đọc ngày $date: $e');
    }
  }

  @override
  Future<List<DailySteps>> getRange(DateTime from, DateTime to) async {
    try {
      final uid = _resolveEffectiveUserId();
      final fromRaw = DailySteps(from, 0).key;
      final toRaw = DailySteps(to, 0).key;
      final fromKey = '${uid}_$fromRaw';
      final toKey = '${uid}_$toRaw';

      if (_isAuthenticatedCloudUser) {
        try {
          final cloudSnap = await _fs
              .collection('users')
              .doc(uid)
              .collection('daily_steps')
              .where('date', isGreaterThanOrEqualTo: fromRaw)
              .where('date', isLessThanOrEqualTo: toRaw)
              .get();

          for (final doc in cloudSnap.docs) {
            final data = doc.data();
            final dateStr = data['date'] as String? ?? doc.id;
            final cloudSteps = (data['steps'] as num?)?.toInt();
            if (cloudSteps != null && cloudSteps >= 0) {
              final storageKey = '${uid}_$dateStr';
              final existing = await _db.database.query(
                _tableDailySteps,
                where: 'date = ?',
                whereArgs: [storageKey],
                limit: 1,
              );
              final localSteps = existing.isNotEmpty
                  ? (existing.first['steps'] as int? ?? 0)
                  : -1;
              if (cloudSteps > localSteps) {
                await _db.database.insert(
                  _tableDailySteps,
                  {'date': storageKey, 'steps': cloudSteps},
                  conflictAlgorithm: ConflictAlgorithm.replace,
                );
              }
            }
          }
        } catch (_) {}
      }

      final rows = await _db.database.query(
        _tableDailySteps,
        where: 'date >= ? AND date <= ?',
        whereArgs: [fromKey, toKey],
        orderBy: 'date ASC',
      );

      final results = <DailySteps>[];
      for (final row in rows) {
        final parsed = _parseDailySteps(row);
        if (parsed != null) {
          results.add(parsed);
        }
      }
      return results;
    } catch (e) {
      if (e is StepRepositoryException) rethrow;
      throw StepRepositoryException(
          'Lỗi khi lấy khoảng ngày từ $from đến $to: $e');
    }
  }

  @override
  Future<int> getGoal() async {
    try {
      final uid = _resolveEffectiveUserId();
      final key = '${uid}_goal';
      final rows = await _db.database.query(
        _tableSettings,
        where: 'key = ?',
        whereArgs: [key],
        limit: 1,
      );

      int? localGoal;
      if (rows.isNotEmpty) {
        final val = rows.first['value'];
        if (val is String) {
          final parsed = int.tryParse(val);
          if (parsed != null && parsed > 0) localGoal = parsed;
        }
      }

      if (_isAuthenticatedCloudUser && localGoal == null) {
        try {
          final snap = await _fs.collection('users').doc(uid).get();
          final cloudGoal = (snap.data()?['dailyGoal'] as num?)?.toInt();
          if (cloudGoal != null && cloudGoal > 0) {
            await _db.database.insert(
              _tableSettings,
              {'key': key, 'value': cloudGoal.toString()},
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
            return cloudGoal;
          }
        } catch (_) {}
      }

      return localGoal ?? 8000;
    } catch (e) {
      if (e is StepRepositoryException) rethrow;
      throw StepRepositoryException('Lỗi khi đọc mục tiêu: $e');
    }
  }

  @override
  Future<void> setGoal(int goal) async {
    if (goal <= 0) {
      throw StepRepositoryException(
        'Mục tiêu số bước phải lớn hơn 0 (nhận $goal)',
      );
    }
    try {
      final uid = _resolveEffectiveUserId();
      await _db.database.insert(
        _tableSettings,
        {
          'key': '${uid}_goal',
          'value': goal.toString(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      if (_isAuthenticatedCloudUser) {
        try {
          await _fs.collection('users').doc(uid).set({
            'dailyGoal': goal,
          }, SetOptions(merge: true));
        } catch (_) {}
      }
    } catch (e) {
      if (e is StepRepositoryException) rethrow;
      throw StepRepositoryException('Lỗi khi lưu mục tiêu: $e');
    }
  }

  @override
  Future<int?> getLastSensorValue() async {
    try {
      final rows = await _db.database.query(
        _tableSettings,
        where: 'key = ?',
        whereArgs: [_settingStorageKey('last_sensor_value')],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      final val = rows.first['value'];
      if (val is! String) return null;
      return int.tryParse(val);
    } catch (e) {
      if (e is StepRepositoryException) rethrow;
      throw StepRepositoryException('Lỗi khi đọc số bước cảm biến cuối: $e');
    }
  }

  @override
  Future<void> setLastSensorValue(int value) async {
    try {
      await _db.database.insert(
        _tableSettings,
        {
          'key': _settingStorageKey('last_sensor_value'),
          'value': value.toString(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (e) {
      if (e is StepRepositoryException) rethrow;
      throw StepRepositoryException('Lỗi khi lưu số bước cảm biến cuối: $e');
    }
  }

  @override
  Future<DateTime?> getLastGoalNotifiedDay() async {
    try {
      final rows = await _db.database.query(
        _tableSettings,
        where: 'key = ?',
        whereArgs: [_settingStorageKey('last_goal_notified_day')],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      final val = rows.first['value'];
      if (val is! String) return null;
      final parsed = DateTime.tryParse(val);
      return parsed != null ? DailySteps.dayOf(parsed) : null;
    } catch (e) {
      if (e is StepRepositoryException) rethrow;
      throw StepRepositoryException('Lỗi khi đọc ngày đã gửi thông báo: $e');
    }
  }

  @override
  Future<void> setLastGoalNotifiedDay(DateTime day) async {
    try {
      final key = DailySteps(day, 0).key;
      await _db.database.insert(
        _tableSettings,
        {
          'key': _settingStorageKey('last_goal_notified_day'),
          'value': key,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (e) {
      if (e is StepRepositoryException) rethrow;
      throw StepRepositoryException('Lỗi khi lưu ngày đã gửi thông báo: $e');
    }
  }
}
