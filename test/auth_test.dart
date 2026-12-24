import 'dart:async';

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
import 'package:guidepath/screens/home/home_screen.dart';
import 'package:guidepath/services/tts_service.dart';
import 'package:guidepath/widgets/app_text_field.dart';
import 'package:guidepath/widgets/google_logo.dart';
import 'package:settings_screen/main.dart' show AppSettings;
import 'package:shared_preferences/shared_preferences.dart';
import 'helpers/fake_document_repository.dart';
import 'helpers/fake_emergency_repository.dart';

class _FakeAuthService implements AuthService {
  _FakeAuthService({
    this.resetResult = const AuthResult(success: true),
    this.registerResult = const AuthResult(success: true),
    this.googleResult = const AuthResult(
      success: false,
      message:
          'Google sign-in is not configured for this local build. Please use email and password.',
    ),
  });

  AuthUser? currentUser;
  AuthResult resetResult;
  AuthResult registerResult;
  AuthResult googleResult;
  String? lastResetEmail;
  int googleSignInCalls = 0;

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
  Future<AuthResult> signInWithGoogle() async {
    googleSignInCalls++;
    if (googleResult.success && googleResult.user != null) {
      currentUser = googleResult.user;
    }
    return googleResult;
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
          FirebaseAuthException(code: 'account-exists-with-different-credential'),
        ),
        'An account already exists with this email using a different sign-in method.',
      );
      expect(
        FirebaseAuthRepository.mapAuthErrorMessage(
          FirebaseAuthException(code: 'popup-blocked'),
        ),
        'Sign-in popup was blocked by your browser. Please allow popups and try again.',
      );
      expect(
        FirebaseAuthRepository.mapAuthErrorMessage(
          FirebaseAuthException(code: 'unauthorized-domain'),
        ),
        'This domain is not authorized for Google sign-in.',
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
    testWidgets(
        'redirects unauthenticated launch and protected routes to AuthScreen',
        (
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
      expect(find.text('Back to Home'), findsNothing);

      final NavigatorState nav = tester.state(find.byType(Navigator));
      for (final String route in [
        AppRoutes.home,
        AppRoutes.sceneCapture,
        AppRoutes.textCapture,
        AppRoutes.settings,
        AppRoutes.help,
        AppRoutes.documents,
      ]) {
        nav.pushNamed(route);
        await tester.pumpAndSettle();
        expect(
          find.byType(AuthScreen),
          findsOneWidget,
          reason: '$route must redirect unauthenticated users to AuthScreen',
        );
      }
    });

    testWidgets(
        'immediately returns to AuthScreen when authStateChanges emits sign-out',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = AppSettings(prefs);
      final StreamController<AuthUser?> authStream =
          StreamController<AuthUser?>.broadcast();
      addTearDown(authStream.close);
      final _FakeAuthService fakeAuth = _FakeAuthService();
      fakeAuth.currentUser = const AuthUser(
        id: 'uid-signed-in',
        name: 'Signed In',
        email: 'signedin@example.com',
      );
      final AuthService streamingAuth = _StreamingAuthAdapter(
        delegate: fakeAuth,
        stream: authStream.stream,
      );
      final services = AppServices(
        tts: TtsService(settings: settings),
        auth: streamingAuth,
        documentRepository: FakeDocumentRepository(),
        emergencyRepository: FakeEmergencyRepository(),
        settings: settings,
      );

      await tester.pumpWidget(
        GuidePathApp(settings: settings, services: services),
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);

      authStream.add(fakeAuth.currentUser);
      await tester.pump();
      fakeAuth.currentUser = null;
      authStream.add(null);
      await tester.pumpAndSettle();

      expect(find.byType(AuthScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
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
          of: find.widgetWithText(AppTextField, AppStrings.emailAddress),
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

      final Finder registerButton =
          find.widgetWithText(ElevatedButton, AppStrings.register);
      await tester.ensureVisible(registerButton);
      await tester.tap(registerButton);
      await tester.pumpAndSettle();

      expect(
        find.text('An account with this email already exists.'),
        findsOneWidget,
      );
    });
  });

  group('AuthScreen social sign-in', () {
    testWidgets(
        'shows only Continue with Google button on Login and Register tabs and handles error',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = AppSettings(prefs);
      final fakeAuth = _FakeAuthService(
        googleResult: const AuthResult(
          success: false,
          message: 'Could not sign in with Google right now. Please try again.',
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

      for (final String tab in [AppStrings.logIn, AppStrings.register]) {
        await tester.tap(find.text(tab).first);
        await tester.pumpAndSettle();

        expect(find.text(AppStrings.continueWithGoogle), findsOneWidget);
        expect(find.byType(GoogleLogo), findsOneWidget);
        expect(find.byIcon(Icons.g_mobiledata), findsNothing);
        expect(find.byIcon(Icons.facebook), findsNothing);
        expect(find.byIcon(Icons.apple), findsNothing);
        expect(find.byTooltip('Sign in with Facebook'), findsNothing);
        expect(find.byTooltip('Sign in with Apple'), findsNothing);
      }

      await tester.ensureVisible(find.text(AppStrings.continueWithGoogle));
      await tester.tap(find.text(AppStrings.continueWithGoogle));
      await tester.pumpAndSettle();

      expect(fakeAuth.googleSignInCalls, 1);
      expect(
        find.text('Could not sign in with Google right now. Please try again.'),
        findsOneWidget,
      );
    });

    testWidgets('cancelling Google sign-in stays on AuthScreen without error', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = AppSettings(prefs);
      final fakeAuth = _FakeAuthService(
        googleResult: const AuthResult(success: false, cancelled: true),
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

      await tester.ensureVisible(find.text(AppStrings.continueWithGoogle));
      await tester.tap(find.text(AppStrings.continueWithGoogle));
      await tester.pumpAndSettle();

      expect(fakeAuth.googleSignInCalls, 1);
      expect(find.byType(AuthScreen), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('successful Google sign-in navigates to HomeScreen', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = AppSettings(prefs);
      const googleUser = AuthUser(
        id: 'google-uid-1',
        name: 'Google User',
        email: 'user@gmail.com',
      );
      final fakeAuth = _FakeAuthService(
        googleResult: const AuthResult(success: true, user: googleUser),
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
          child: MaterialApp(
            home: const AuthScreen(),
            routes: {
              AppRoutes.home: (_) => const HomeScreen(),
            },
          ),
        ),
      );

      await tester.ensureVisible(find.text(AppStrings.continueWithGoogle));
      await tester.tap(find.text(AppStrings.continueWithGoogle));
      await tester.pumpAndSettle();

      expect(fakeAuth.googleSignInCalls, 1);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text(AppStrings.welcomeBack), findsOneWidget);
    });

    testWidgets(
        'renders redesigned header, remember me, switch link, and voice guidance',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = AppSettings(prefs);
      final services = AppServices(
        tts: TtsService(settings: settings),
        auth: _FakeAuthService(),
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

      expect(find.text('Welcome Back'), findsNothing);
      expect(find.text(AppStrings.signInSubtitle), findsOneWidget);
      expect(find.text(AppStrings.orContinueWith), findsOneWidget);
      expect(find.text(AppStrings.rememberMe), findsOneWidget);
      expect(find.text(AppStrings.voiceGuidanceAvailable), findsOneWidget);
      expect(find.text(AppStrings.createAnAccount), findsOneWidget);

      await tester.ensureVisible(find.text(AppStrings.createAnAccount));
      await tester.tap(find.text(AppStrings.createAnAccount));
      await tester.pumpAndSettle();

      expect(find.text('Create Account'), findsNothing);
      expect(find.text(AppStrings.createAccountSubtitle), findsOneWidget);
      expect(find.widgetWithText(AppTextField, AppStrings.fullName),
          findsOneWidget);
      expect(find.text(AppStrings.rememberMe), findsNothing);
    });
  });
}

class _StreamingAuthAdapter implements AuthService {
  const _StreamingAuthAdapter({
    required this.delegate,
    required this.stream,
  });

  final AuthService delegate;
  final Stream<AuthUser?> stream;

  @override
  Stream<AuthUser?> get authStateChanges => stream;

  @override
  Future<AuthUser?> getCurrentUser() => delegate.getCurrentUser();

  @override
  Future<bool> isLoggedIn() => delegate.isLoggedIn();

  @override
  Future<AuthResult> login({
    required String email,
    required String password,
  }) =>
      delegate.login(email: email, password: password);

  @override
  Future<AuthResult> register({
    required String name,
    required String email,
    required String password,
  }) =>
      delegate.register(name: name, email: email, password: password);

  @override
  Future<AuthResult> sendResetLink({required String email}) =>
      delegate.sendResetLink(email: email);

  @override
  Future<AuthResult> signInWithGoogle() => delegate.signInWithGoogle();

  @override
  Future<void> logout() => delegate.logout();
}
