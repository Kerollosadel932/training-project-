import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/auth_user.dart';
import 'auth_repository.dart';

/// Production [AuthService] backed by Firebase Authentication (Email/Password)
/// and Cloud Firestore (`users/{uid}` basic profile).
class FirebaseAuthRepository implements AuthService {
  FirebaseAuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  static const String _usersCollection = 'users';

  @override
  Stream<AuthUser?> get authStateChanges =>
      _auth.authStateChanges().map(_mapUser);

  @override
  Future<AuthUser?> getCurrentUser() async {
    return _mapUser(_auth.currentUser);
  }

  @override
  Future<bool> isLoggedIn() async => _auth.currentUser != null;

  @override
  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    final String normalizedEmail = email.trim().toLowerCase();
    try {
      final UserCredential credential = await _auth.signInWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );
      final User? user = credential.user;
      if (user == null) {
        return const AuthResult(
          success: false,
          message: 'Unable to sign in. Please try again.',
        );
      }

      String resolvedName = (user.displayName ?? '').trim();
      if (resolvedName.isEmpty) {
        try {
          final DocumentSnapshot<Map<String, dynamic>> profile =
              await _firestore.collection(_usersCollection).doc(user.uid).get();
          resolvedName = (profile.data()?['name'] as String? ?? '').trim();
        } on FirebaseException catch (e) {
          debugPrint(
            'Firestore profile lookup failed [${e.code}]: ${e.message}',
          );
        } catch (e) {
          debugPrint('Firestore profile lookup failed: $e');
        }
      }

      return AuthResult(
        success: true,
        user: AuthUser(
          id: user.uid,
          name: resolvedName.isNotEmpty
              ? resolvedName
              : _fallbackName(user.email ?? normalizedEmail),
          email: (user.email ?? normalizedEmail).toLowerCase(),
        ),
      );
    } on FirebaseAuthException catch (e) {
      return AuthResult(
        success: false,
        message: mapAuthErrorMessage(e),
      );
    } catch (_) {
      return const AuthResult(
        success: false,
        message: 'Could not sign in right now. Please try again.',
      );
    }
  }

  @override
  Future<AuthResult> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final String trimmedName = name.trim();
    final String normalizedEmail = email.trim().toLowerCase();

    try {
      final UserCredential credential =
          await _auth.createUserWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );
      final User? user = credential.user;
      if (user == null) {
        return const AuthResult(
          success: false,
          message: 'Unable to create your account. Please try again.',
        );
      }

      // Update Firebase Auth display name in its own try/catch so a failure
      // here never prevents creating the Firestore profile document.
      try {
        await user.updateDisplayName(trimmedName);
      } catch (e) {
        debugPrint('FirebaseAuth updateDisplayName warning: $e');
      }

      // Matches `firestore.rules` allowed keys for `users/{uid}`:
      // ['name', 'email', 'settings', 'createdAt', 'updatedAt'].
      try {
        await _firestore.collection(_usersCollection).doc(user.uid).set(
          {
            'name': trimmedName,
            'email': normalizedEmail,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      } on FirebaseException catch (e) {
        debugPrint(
          'Firestore profile save failed [${e.code}]: ${e.message}',
        );
        await _auth.signOut();
        return AuthResult(
          success: false,
          message:
              'Account was created, but saving your profile failed '
              '(${e.code}): ${e.message ?? 'Unknown Firestore error.'}',
        );
      } catch (e) {
        debugPrint('Firestore profile save failed: $e');
        await _auth.signOut();
        return AuthResult(
          success: false,
          message: 'Account was created, but saving your profile failed: $e',
        );
      }

      // Firebase signs in automatically on registration. Sign out so the
      // existing UI flow ("Account created, please login") stays consistent.
      await _auth.signOut();

      return AuthResult(
        success: true,
        user: AuthUser(
          id: user.uid,
          name: trimmedName,
          email: normalizedEmail,
        ),
      );
    } on FirebaseAuthException catch (e) {
      return AuthResult(
        success: false,
        message: mapAuthErrorMessage(e),
      );
    } catch (_) {
      return const AuthResult(
        success: false,
        message: 'Could not create your account right now. Please try again.',
      );
    }
  }

  @override
  Future<AuthResult> sendResetLink({required String email}) async {
    final String normalizedEmail = email.trim().toLowerCase();
    try {
      await _auth.sendPasswordResetEmail(email: normalizedEmail);
      return const AuthResult(success: true);
    } on FirebaseAuthException catch (e) {
      return AuthResult(
        success: false,
        message: mapAuthErrorMessage(e),
      );
    } catch (_) {
      return const AuthResult(
        success: false,
        message: 'Could not send reset email right now. Please try again.',
      );
    }
  }

  @override
  Future<void> logout() async {
    await _auth.signOut();
  }

  /// Maps Firebase Auth error codes to clear, accessible messages.
  static String mapAuthErrorMessage(FirebaseAuthException exception) {
    switch (exception.code) {
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'user-disabled':
        return 'This account has been disabled. Please contact support.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Incorrect email or password.';
      case 'email-already-in-use':
        return 'An account with this email already exists.';
      case 'weak-password':
        return 'Password is too weak. Please choose a stronger password.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      case 'network-request-failed':
        return 'No internet connection. Please check your network and try again.';
      case 'operation-not-allowed':
        return 'Email and password sign-in is not enabled.';
      default:
        return 'Authentication failed. Please try again.';
    }
  }

  static AuthUser? _mapUser(User? user) {
    if (user == null) return null;
    final String email = (user.email ?? '').trim().toLowerCase();
    final String displayName = (user.displayName ?? '').trim();
    return AuthUser(
      id: user.uid,
      name: displayName.isNotEmpty ? displayName : _fallbackName(email),
      email: email,
    );
  }

  static String _fallbackName(String email) {
    if (email.isEmpty) return 'User';
    return email.split('@').first;
  }
}
