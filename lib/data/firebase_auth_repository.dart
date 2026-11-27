import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/app_user.dart';
import 'auth_repository.dart';

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    FlutterSecureStorage? storage,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance,
        _storage = storage ?? const FlutterSecureStorage();

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final FlutterSecureStorage _storage;

  static const String _sessionKey = 'active_device_session_id';

  String _generateSessionId() {
    final rand = Random.secure().nextInt(999999999);
    return '${DateTime.now().microsecondsSinceEpoch}_$rand';
  }

  Future<void> _claimExclusiveSession(String uid) async {
    final sessionId = _generateSessionId();
    await _storage.write(key: _sessionKey, value: sessionId);
    await _firestore.collection('users').doc(uid).set({
      'activeSessionId': sessionId,
      'lastLoginAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Stream<bool> watchSessionKicked(String uid) async* {
    final localSessionId = await _storage.read(key: _sessionKey);
    if (localSessionId == null || localSessionId.isEmpty) return;

    yield* _firestore
        .collection('users')
        .doc(uid)
        .snapshots()
        .map((snap) {
      if (!snap.exists) return false;
      final remoteSessionId = snap.data()?['activeSessionId'] as String?;
      return remoteSessionId != null &&
          remoteSessionId.isNotEmpty &&
          remoteSessionId != localSessionId;
    });
  }

  @override
  Future<AppUser> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final cleanName = name.trim();
    final cleanEmail = email.trim().toLowerCase();

    if (cleanName.isEmpty) {
      throw AuthException('Vui lòng nhập tên hiển thị.');
    }
    if (cleanEmail.isEmpty) {
      throw AuthException('Vui lòng nhập email.');
    }
    if (password.length < 6) {
      throw AuthException('Mật khẩu cần ít nhất 6 ký tự.');
    }

    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );

      final user = credential.user;
      if (user == null) {
        throw AuthException('Không thể tạo tài khoản lúc này.');
      }

      await user.updateDisplayName(cleanName);

      await _firestore.collection('users').doc(user.uid).set({
        'id': user.uid,
        'name': cleanName,
        'email': cleanEmail,
        'todaySteps': 0,
        'lastUpdatedDate': '',
        'friends': <String>[],
      }, SetOptions(merge: true));

      await _claimExclusiveSession(user.uid);

      return AppUser(
        id: user.uid,
        name: cleanName,
        email: cleanEmail,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseError(e));
    } catch (e) {
      if (e is AuthException) rethrow;
      throw AuthException('Đăng ký thất bại: $e');
    }
  }

  @override
  Future<AppUser> login({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );

      final user = credential.user;
      if (user == null) {
        throw AuthException('Đăng nhập thất bại.');
      }


      final docRef = _firestore.collection('users').doc(user.uid);
      final snap = await docRef.get();
      final resolvedName = (snap.data()?['name'] as String?) ??
          user.displayName ??
          cleanEmail.split('@').first;

      if (!snap.exists) {
        await docRef.set({
          'id': user.uid,
          'name': resolvedName,
          'email': cleanEmail,
          'todaySteps': 0,
          'lastUpdatedDate': '',
          'friends': <String>[],
        });
      }

      await _claimExclusiveSession(user.uid);

      return AppUser(
        id: user.uid,
        name: resolvedName,
        email: user.email ?? cleanEmail,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseError(e));
    } catch (e) {
      if (e is AuthException) rethrow;
      throw AuthException('Đăng nhập thất bại: $e');
    }
  }


  @override
  Future<AppUser?> getCurrentUser() async {
    final user = _auth.currentUser;
    if (user != null) {
      final snap = await _firestore.collection('users').doc(user.uid).get();
      final data = snap.data();

      final localSessionId = await _storage.read(key: _sessionKey);
      final remoteSessionId = data?['activeSessionId'] as String?;
      if (localSessionId != null &&
          remoteSessionId != null &&
          remoteSessionId.isNotEmpty &&
          remoteSessionId != localSessionId) {
        await _storage.delete(key: _sessionKey);
        await _auth.signOut();
        return null;
      }

      final name = (data?['name'] as String?) ??
          user.displayName ??
          (user.email?.split('@').first ?? 'Người dùng');
      return AppUser(
        id: user.uid,
        name: name,
        email: user.email ?? '',
      );
    }
    return null;
  }

  @override
  Future<void> logout() async {
    final user = _auth.currentUser;
    if (user != null) {
      try {
        final localSessionId = await _storage.read(key: _sessionKey);
        final docRef = _firestore.collection('users').doc(user.uid);
        final snap = await docRef.get();
        if (snap.data()?['activeSessionId'] == localSessionId) {
          await docRef.update({'activeSessionId': null});
        }
      } catch (_) {}
    }
    await _storage.delete(key: _sessionKey);
    await _auth.signOut();
  }

  String _mapFirebaseError(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return 'Email này đã được đăng ký tài khoản.';
      case 'invalid-email':
        return 'Địa chỉ email không hợp lệ.';
      case 'weak-password':
        return 'Mật khẩu quá yếu (cần ít nhất 6 ký tự).';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Email hoặc mật khẩu không chính xác.';
      case 'network-request-failed':
        return 'Không có kết nối mạng. Vui lòng kiểm tra Internet.';
      default:
        return e.message ?? 'Lỗi xác thực Firebase (${e.code}).';
    }
  }
}
