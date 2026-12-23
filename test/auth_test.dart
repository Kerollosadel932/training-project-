import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guidepath/app.dart';
import 'package:guidepath/core/app_services.dart';
import 'package:guidepath/core/constants/app_strings.dart';
import 'package:guidepath/core/routes/app_routes.dart';
import 'package:guidepath/data/models/auth_user.dart';
import 'package:guidepath/data/repositories/auth_repository.dart';
import 'package:guidepath/data/repositories/firebase_auth_repository.dart';
import 'package:guidepath/screens/auth/auth_screen.dart';
import 'package:guidepath/screens/auth/forgot_password_screen.dart';
import 'package:guidepath/services/tts_service.dart';
import 'package:guidepath/widgets/app_text_field.dart';
import 'package:settings_screen/main.dart' show AppSettings;
import 'package:shared_preferences/shared_preferences.dart';
import 'helpers/fake_document_repository.dart';
import 'helpers/fake_emergency_repository.dart';

class _FakeAuthService implements AuthService {
  _FakeAuthService({
    this.resetResult = const AuthResult(success: true),
    this.registerResult = const AuthResult(success: true),
  });

  AuthUser? currentUser;
  AuthResult resetResult;
  AuthResult registerResult;
  String? lastResetEmail;

  @override
  Stream<AuthUser?> get authStateChanges =>
      Stream<AuthUser?>.value(currentUser);

  @override
  Future<AuthUser?> getCurrentUser() async => currentUser;

  @override
  Future<bool> isLoggedIn() async => currentUser != null;

  @override
  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    if (password != 'password123') {
      return const AuthResult(
        success: false,
        message: 'Incorrect email or password.',
      );
    }
    currentUser = AuthUser(id: 'uid-1', name: 'Test User', email: email);
    return AuthResult(success: true, user: currentUser);
  }

  @override
  Future<AuthResult> register({
    required String name,
    required String email,
    required String password,
  }) async {
    return registerResult;
  }

  @override
  Future<AuthResult> sendResetLink({required String email}) async {
    lastResetEmail = email;
    return resetResult;
  }

  @override
  Future<void> logout() async {
    currentUser = null;
  }
}

void main() {
  group('FirebaseAuthRepository error mapping', () {
    test('maps common FirebaseAuthException codes to clear messages', () {
      expect(
        FirebaseAuthRepository.mapAuthErrorMessage(
          FirebaseAuthException(code: 'invalid-email'),
        ),
        'Please enter a valid email address.',
      );
      expect(
        FirebaseAuthRepository.mapAuthErrorMessage(
          FirebaseAuthException(code: 'email-already-in-use'),
        ),
        'An account with this email already exists.',
      );
      expect(
        FirebaseAuthRepository.mapAuthErrorMessage(
          FirebaseAuthException(code: 'weak-password'),
        ),
        'Password is too weak. Please choose a stronger password.',
      );
      expect(
        FirebaseAuthRepository.mapAuthErrorMessage(
          FirebaseAuthException(code: 'wrong-password'),
        ),
        'Incorrect email or password.',
      );
      expect(
        FirebaseAuthRepository.mapAuthErrorMessage(
          FirebaseAuthException(code: 'invalid-credential'),
        ),
        'Incorrect email or password.',
      );
      expect(
        FirebaseAuthRepository.mapAuthErrorMessage(
          FirebaseAuthException(code: 'user-not-found'),
        ),
        'Incorrect email or password.',
      );
      expect(
        FirebaseAuthRepository.mapAuthErrorMessage(
          FirebaseAuthException(code: 'network-request-failed'),
        ),
        'No internet connection. Please check your network and try again.',
      );
      expect(
        FirebaseAuthRepository.mapAuthErrorMessage(
          FirebaseAuthException(code: 'too-many-requests'),
        ),
        'Too many attempts. Please wait a moment and try again.',
      );
      expect(
        FirebaseAuthRepository.mapAuthErrorMessage(
          FirebaseAuthException(code: 'user-disabled'),
        ),
        'This account has been disabled. Please contact support.',
      );
      expect(
        FirebaseAuthRepository.mapAuthErrorMessage(
          FirebaseAuthException(code: 'unknown-code'),
        ),
        'Authentication failed. Please try again.',
      );
    });
  });

  group('ForgotPasswordScreen DI & error handling', () {
    testWidgets('uses injected AuthService and displays error messages', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = AppSettings(prefs);
      final fakeAuth = _FakeAuthService(
        resetResult: const AuthResult(
          success: false,
          message:
              'No internet connection. Please check your network and try again.',
        ),
      );
      final services = AppServices(
        tts: TtsService(settings: settings),
        auth: fakeAuth,
        documentRepository: FakeDocumentRepository(),
        emergencyRepository: FakeEmergencyRepository(),
        settings: settings,
      );

      await tester.pumpWidget(
        AppScope(
          services: services,
          child: const MaterialApp(
            home: ForgotPasswordScreen(),
          ),
        ),
      );

      await tester.enterText(find.byType(TextFormField), 'sara@example.com');
      await tester.tap(find.text(AppStrings.sendResetLink));
      await tester.pumpAndSettle();

      expect(fakeAuth.lastResetEmail, 'sara@example.com');
      expect(
        find.text(
          'No internet connection. Please check your network and try again.',
        ),
        findsOneWidget,
      );
    });
  });

  group('Protected route guard', () {
    testWidgets('redirects unauthenticated navigation to AuthScreen', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = AppSettings(prefs);
      final fakeAuth = _FakeAuthService();
      final services = AppServices(
        tts: TtsService(settings: settings),
        auth: fakeAuth,
        documentRepository: FakeDocumentRepository(),
        emergencyRepository: FakeEmergencyRepository(),
        settings: settings,
      );

      await tester.pumpWidget(
        GuidePathApp(settings: settings, services: services),
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      expect(find.byType(AuthScreen), findsOneWidget);

      final NavigatorState nav = tester.state(find.byType(Navigator));
      nav.pushNamed(AppRoutes.home);
      await tester.pumpAndSettle();

      expect(find.byType(AuthScreen), findsOneWidget);
    });
  });

  group('AuthScreen registration error handling', () {
    testWidgets('shows duplicate email error from AuthService', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = AppSettings(prefs);
      final fakeAuth = _FakeAuthService(
        registerResult: const AuthResult(
          success: false,
          message: 'An account with this email already exists.',
        ),
      );
      final services = AppServices(
        tts: TtsService(settings: settings),
        auth: fakeAuth,
        documentRepository: FakeDocumentRepository(),
        emergencyRepository: FakeEmergencyRepository(),
        settings: settings,
      );

      await tester.pumpWidget(
        AppScope(
          services: services,
          child: const MaterialApp(
            home: AuthScreen(),
          ),
        ),
      );

      await tester.tap(find.text(AppStrings.register).first);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.descendant(
          of: find.widgetWithText(AppTextField, AppStrings.fullName),
          matching: find.byType(TextFormField),
        ),
        'Mina Adel',
      );
      await tester.enterText(
        find.descendant(
          of: find.widgetWithText(AppTextField, AppStrings.email),
          matching: find.byType(TextFormField),
        ),
        'mina@example.com',
      );
      await tester.enterText(
        find.descendant(
          of: find.widgetWithText(AppTextField, AppStrings.password),
          matching: find.byType(TextFormField),
        ),
        'password123',
      );

      await tester
          .tap(find.widgetWithText(ElevatedButton, AppStrings.register));
      await tester.pumpAndSettle();

      expect(
        find.text('An account with this email already exists.'),
        findsOneWidget,
      );
    });
  });
}
