import 'dart:async';

import '../models/app_user.dart';
import '../ui/strings.dart';
import 'auth_repository.dart';

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({AppUser? signedIn}) : _current = signedIn;

  final Map<String, _Entry> _accounts = {};
  final StreamController<AppUser?> _changes =
      StreamController<AppUser?>.broadcast();
  AppUser? _current;
  int _nextId = 1;

  int signUpCalls = 0;
  int signInCalls = 0;

  bool failWithStorageError = false;

  void dispose() => _changes.close();

  Stream<AppUser?> get authChanges => _changes.stream;

  @override
  Future<AppUser?> getCurrentUser() async {
    _maybeFail();
    return _current;
  }

  Future<AppUser?> currentUser() => getCurrentUser();

  @override
  Future<AppUser> register({
    required String name,
    required String email,
    required String password,
  }) async {
    signUpCalls++;
    _maybeFail();
    final key = email.trim().toLowerCase();
    if (_accounts.containsKey(key)) throw AuthException(AppStrings.authEmailTaken);
    final user = AppUser(
      id: 'fake-${_nextId++}',
      name: name.trim(),
      email: key,
    );
    _accounts[key] = _Entry(user, password);
    _current = user;
    _changes.add(user);
    return user;
  }

  Future<AppUser> signUp({
    required String displayName,
    required String email,
    required String password,
  }) =>
      register(name: displayName, email: email, password: password);

  @override
  Future<AppUser> login({
    required String email,
    required String password,
  }) async {
    signInCalls++;
    _maybeFail();
    final entry = _accounts[email.trim().toLowerCase()];
    if (entry == null || entry.password != password) {
      throw AuthException(AppStrings.authBadCredentials);
    }
    _current = entry.user;
    _changes.add(entry.user);
    return entry.user;
  }

  Future<AppUser> signIn({required String email, required String password}) =>
      login(email: email, password: password);


  @override
  Future<void> logout() async {
    _maybeFail();
    _current = null;
    _changes.add(null);
  }

  Future<void> signOut() => logout();

  void _maybeFail() {
    if (failWithStorageError) throw AuthException(AppStrings.authStorageError);
  }
}

class _Entry {
  _Entry(this.user, this.password);
  final AppUser user;
  final String password;
}
