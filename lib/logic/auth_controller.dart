import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/auth_repository.dart';
import '../data/firebase_auth_repository.dart';
import '../models/app_user.dart';
import '../ui/strings.dart';

enum AuthStatus { loading, unauthenticated, authenticated, error }

class AuthController extends ChangeNotifier {
  AuthController({required this.repository});

  final AuthRepository repository;

  AuthStatus status = AuthStatus.loading;
  AppUser? user;
  String? errorMessage;
  String? formError;
  String? kickOutMessage;
  bool busy = false;

  bool _disposed = false;
  StreamSubscription<bool>? _sessionSub;

  static const int minPasswordLength = 8;
  static final RegExp _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  static String? validateName(String? v) =>
      (v == null || v.trim().length < 2) ? AppStrings.authNameEmpty : null;

  static String? validateEmail(String? v) {
    final text = v?.trim() ?? '';
    if (text.isEmpty) return AppStrings.authEmailEmpty;
    return _emailPattern.hasMatch(text) ? null : AppStrings.authEmailInvalid;
  }

  static String? validatePassword(String? v) =>
      (v == null || v.length < minPasswordLength)
          ? AppStrings.authPasswordShort
          : null;

  static String? validateConfirm(String? password, String? confirm) =>
      password == confirm ? null : AppStrings.authConfirmMismatch;

  Future<void> start() async {
    if (_disposed) return;
    await Future<void>.value();
    if (_disposed) return;
    status = AuthStatus.loading;
    errorMessage = null;
    notifyListeners();
    try {
      final current = await repository.getCurrentUser();
      if (_disposed) return;
      _apply(current);
    } on AuthException catch (e) {
      _startFailed(e.message);
    } catch (_) {
      _startFailed(AppStrings.authGenericError);
    }
  }

  Future<bool> signIn({required String email, required String password}) {
    final problem = validateEmail(email) ??
        (password.isEmpty ? AppStrings.authPasswordEmpty : null);
    if (problem != null) return _reject(problem);
    return _run(
        () => repository.login(email: email.trim(), password: password));
  }

  Future<bool> signUp({
    required String displayName,
    required String email,
    required String password,
    required String confirmPassword,
  }) {
    final problem = validateName(displayName) ??
        validateEmail(email) ??
        validatePassword(password) ??
        validateConfirm(password, confirmPassword);
    if (problem != null) return _reject(problem);
    return _run(
      () => repository.register(
        name: displayName.trim(),
        email: email.trim(),
        password: password,
      ),
    );
  }

  Future<void> signOut({String? reason}) async {
    await _sessionSub?.cancel();
    _sessionSub = null;
    try {
      await repository.logout();
      kickOutMessage = reason;
      _apply(null);
    } on AuthException catch (e) {
      formError = e.message;
      notifyListeners();
    } catch (_) {
      formError = AppStrings.authGenericError;
      notifyListeners();
    }
  }

  void clearError() {
    if (formError == null) return;
    formError = null;
    notifyListeners();
  }

  void clearKickOutMessage() {
    kickOutMessage = null;
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sessionSub?.cancel();
    super.dispose();
  }

  void _watchSingleSession(AppUser? account) {
    _sessionSub?.cancel();
    _sessionSub = null;

    if (account == null) return;
    final repo = repository;
    if (repo is! FirebaseAuthRepository) return;

    _sessionSub = repo.watchSessionKicked(account.id).listen((kicked) {
      if (kicked && !_disposed && user?.id == account.id) {
        signOut(
          reason: 'Tài khoản đã được đăng nhập trên thiết bị khác.',
        );
      }
    });
  }

  Future<bool> _reject(String message) async {
    formError = message;
    notifyListeners();
    return false;
  }

  Future<bool> _run(Future<AppUser> Function() action) async {
    if (busy) return false;
    busy = true;
    formError = null;
    kickOutMessage = null;
    notifyListeners();
    try {
      final account = await action();
      busy = false;
      _apply(account);
      return true;
    } on AuthException catch (e) {
      busy = false;
      formError = e.message;
      notifyListeners();
      return false;
    } catch (_) {
      busy = false;
      formError = AppStrings.authGenericError;
      notifyListeners();
      return false;
    }
  }

  void _apply(AppUser? account) {
    user = account;
    status =
        account == null ? AuthStatus.unauthenticated : AuthStatus.authenticated;
    if (account != null) {
      formError = null;
      kickOutMessage = null;
    }
    notifyListeners();
    _watchSingleSession(account);
  }

  void _startFailed(String message) {
    status = AuthStatus.error;
    errorMessage = message;
    notifyListeners();
  }
}
