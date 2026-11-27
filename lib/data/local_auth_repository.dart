import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/app_user.dart';
import '../ui/strings.dart';
import 'auth_repository.dart';

abstract class SecureKeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecureKeyValueStore implements SecureKeyValueStore {
  FlutterSecureKeyValueStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class MemoryKeyValueStore implements SecureKeyValueStore {
  final Map<String, String> data = {};
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> write(String key, String value) async => data[key] = value;
  @override
  Future<void> delete(String key) async => data.remove(key);
}

class LocalAuthRepository implements AuthRepository {
  LocalAuthRepository({
    SecureKeyValueStore? store,
    this.iterations = 10000,
    Random? random,
    DateTime Function()? clock,
  })  : _store = store ?? FlutterSecureKeyValueStore(),
        _random = random ?? Random.secure(),
        _clock = clock ?? DateTime.now;

  final int iterations;
  final SecureKeyValueStore _store;
  final Random _random;
  final DateTime Function() _clock;
  final StreamController<AppUser?> _changes =
      StreamController<AppUser?>.broadcast();

  static const _accountsKey = 'auth.accounts.v1';
  static const _sessionKey = 'auth.session.v1';

  Stream<AppUser?> get authChanges => _changes.stream;

  void dispose() => _changes.close();

  @override
  Future<AppUser> register({
    required String name,
    required String email,
    required String password,
  }) =>
      _guard(() async {
        final key = _normalize(email);
        final accounts = await _readAccounts();
        if (accounts.containsKey(key)) {
          throw AuthException(AppStrings.authEmailTaken);
        }
        final salt = _randomBytes(16);
        final user = AppUser(
          id: base64Url.encode(_randomBytes(12)),
          name: name.trim(),
          email: key,
        );
        accounts[key] = {
          ...user.toJson(),
          'displayName': user.name,
          'createdAt': _clock().toIso8601String(),
          'salt': base64Encode(salt),
          'hash': base64Encode(pbkdf2(password, salt, iterations)),
          'iterations': iterations,
        };
        await _store.write(_accountsKey, jsonEncode(accounts));
        await _store.write(_sessionKey, key);
        _changes.add(user);
        return user;
      });

  Future<AppUser> signUp({
    required String displayName,
    required String email,
    required String password,
  }) =>
      register(name: displayName, email: email, password: password);

  @override
  Future<AppUser> login({required String email, required String password}) =>
      _guard(() async {
        final key = _normalize(email);
        final accounts = await _readAccounts();
        final record = accounts[key];
        if (record is! Map<String, dynamic>) {
          throw AuthException(AppStrings.authBadCredentials);
        }
        final actual = pbkdf2(
          password,
          base64Decode(record['salt'] as String),
          record['iterations'] as int,
        );
        final expected = base64Decode(record['hash'] as String);
        if (!_constantTimeEquals(actual, expected)) {
          throw AuthException(AppStrings.authBadCredentials);
        }
        final user = AppUser.fromJson(record);
        await _store.write(_sessionKey, key);
        _changes.add(user);
        return user;
      });

  Future<AppUser> signIn({required String email, required String password}) =>
      login(email: email, password: password);

  @override
  Future<void> logout() => _guard(() async {
        await _store.delete(_sessionKey);
        _changes.add(null);
      });

  Future<void> signOut() => logout();

  @override
  Future<AppUser?> getCurrentUser() => _guard(() async {
        final key = await _store.read(_sessionKey);
        if (key == null) return null;
        final record = (await _readAccounts())[key];
        if (record is! Map<String, dynamic>) {
          await _store.delete(_sessionKey);
          return null;
        }
        return AppUser.fromJson(record);
      });

  Future<AppUser?> currentUser() => getCurrentUser();

  static List<int> pbkdf2(String password, List<int> salt, int iterations) {
    final hmac = Hmac(sha256, utf8.encode(password));
    var u = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
    final result = List<int>.from(u);
    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < result.length; j++) {
        result[j] ^= u[j];
      }
    }
    return result;
  }

  String _normalize(String email) => email.trim().toLowerCase();

  List<int> _randomBytes(int n) => List<int>.generate(n, (_) => _random.nextInt(256));

  bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  Future<Map<String, dynamic>> _readAccounts() async {
    final raw = await _store.read(_accountsKey);
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(raw);
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  }

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on AuthException {
      rethrow;
    } catch (_) {
      throw AuthException(AppStrings.authStorageError);
    }
  }
}
