import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/auth_user.dart';

class AuthResult {
  const AuthResult({
    required this.success,
    this.user,
    this.message,
    this.cancelled = false,
  });

  final bool success;
  final AuthUser? user;
  final String? message;
  final bool cancelled;
}

abstract class AuthService {
  Stream<AuthUser?> get authStateChanges =>
      Stream<AuthUser?>.fromFuture(getCurrentUser());
  Future<AuthUser?> getCurrentUser();
  Future<bool> isLoggedIn();
  Future<AuthResult> login({required String email, required String password});
  Future<AuthResult> register({
    required String name,
    required String email,
    required String password,
  });
  Future<AuthResult> sendResetLink({required String email});
  Future<AuthResult> signInWithGoogle();
  Future<void> logout();
}

typedef LocalAuthRepository = AuthRepository;

/// Local development [AuthService] backed by [SharedPreferences].
///
/// Replace this implementation with a remote auth provider (e.g., Firebase Auth
/// or REST API) when backend credentials are configured.
class AuthRepository implements AuthService {
  const AuthRepository();

  static const String _usersKey = 'guidepath_auth_users';
  static const String _currentUserKey = 'guidepath_current_user';

  @override
  Stream<AuthUser?> get authStateChanges =>
      Stream<AuthUser?>.fromFuture(getCurrentUser());

  @override
  Future<AuthUser?> getCurrentUser() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_currentUserKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return AuthUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> isLoggedIn() async => (await getCurrentUser()) != null;

  @override
  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    final String normalizedEmail = email.trim().toLowerCase();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final Map<String, Map<String, dynamic>> users = _readUsers(prefs);

    final Map<String, dynamic>? existing = users[normalizedEmail];
    if (existing != null) {
      if (existing['password'] != password) {
        return const AuthResult(
          success: false,
          message: 'Incorrect email or password',
        );
      }
      final AuthUser user = AuthUser(
        id: existing['id'] as String? ?? normalizedEmail,
        name: existing['name'] as String? ?? normalizedEmail.split('@').first,
        email: normalizedEmail,
      );
      await prefs.setString(_currentUserKey, jsonEncode(user.toJson()));
      return AuthResult(success: true, user: user);
    }

    // Local development fallback when no backend is configured.
    final AuthUser devUser = AuthUser(
      id: normalizedEmail,
      name: normalizedEmail.split('@').first,
      email: normalizedEmail,
    );
    await prefs.setString(_currentUserKey, jsonEncode(devUser.toJson()));
    return AuthResult(success: true, user: devUser);
  }

  @override
  Future<AuthResult> register({
    required String name,
    required String email,
    required String password,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    final String normalizedEmail = email.trim().toLowerCase();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final Map<String, Map<String, dynamic>> users = _readUsers(prefs);

    if (users.containsKey(normalizedEmail)) {
      return const AuthResult(
        success: false,
        message: 'An account with this email already exists',
      );
    }

    final AuthUser user = AuthUser(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.trim(),
      email: normalizedEmail,
    );
    users[normalizedEmail] = {
      ...user.toJson(),
      'password': password,
    };
    await prefs.setString(_usersKey, jsonEncode(users));
    return AuthResult(success: true, user: user);
  }

  @override
  Future<AuthResult> sendResetLink({required String email}) async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    return const AuthResult(success: true);
  }

  @override
  Future<AuthResult> signInWithGoogle() async {
    return const AuthResult(
      success: false,
      message:
          'Google sign-in is not configured for this local build. Please use email and password.',
    );
  }

  @override
  Future<void> logout() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(_currentUserKey);
  }

  Map<String, Map<String, dynamic>> _readUsers(SharedPreferences prefs) {
    final String? raw = prefs.getString(_usersKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final Map<String, dynamic> decoded =
          jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map(
        (key, value) => MapEntry(key, value as Map<String, dynamic>),
      );
    } catch (_) {
      return {};
    }
  }
}
