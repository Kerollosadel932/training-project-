import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guidepath/app.dart';
import 'package:guidepath/core/app_services.dart';
import 'package:guidepath/core/constants/app_strings.dart';
import 'package:guidepath/core/routes/app_routes.dart';
import 'package:guidepath/core/theme/app_colors.dart';
import 'package:guidepath/core/theme/app_theme.dart';
import 'package:guidepath/core/utils/validators.dart';
import 'package:guidepath/data/models/audio_book.dart';
import 'package:guidepath/data/models/auth_user.dart';
import 'package:guidepath/data/models/medicine.dart';
import 'package:guidepath/data/models/ocr_result.dart';
import 'package:guidepath/data/models/scanned_document.dart';
import 'package:guidepath/data/models/scene_description_result.dart';
import 'package:guidepath/data/repositories/auth_repository.dart';
import 'package:guidepath/screens/audio/audio_book_player_screen.dart';
import 'package:guidepath/screens/audio/audio_browse_screen.dart';
import 'package:guidepath/screens/audio/audio_library_screen.dart';
import 'package:guidepath/screens/auth/auth_screen.dart';
import 'package:guidepath/screens/documents/document_detail_screen.dart';
import 'package:guidepath/screens/documents/document_manager_screen.dart';
import 'package:guidepath/screens/emergency/emergency_screen.dart';
import 'package:guidepath/screens/help/help_screen.dart';
import 'package:guidepath/screens/home/home_screen.dart';
import 'package:guidepath/screens/medicine/medicine_details_screen.dart';
import 'package:guidepath/screens/medicine/medicine_organizer_screen.dart';
import 'package:guidepath/screens/medicine/medicine_reminder_screen.dart';
import 'package:guidepath/screens/scene/scene_capture_screen.dart';
import 'package:guidepath/screens/scene/scene_description_screen.dart';
import 'package:guidepath/screens/text_reader/text_capture_screen.dart';
import 'package:guidepath/screens/text_reader/text_result_screen.dart';
import 'package:guidepath/services/ocr_service.dart';
import 'package:guidepath/services/tts_service.dart';
import 'package:guidepath/services/vision_service.dart';
import 'package:guidepath/widgets/app_nav_bar.dart';
import 'package:guidepath/widgets/app_text_field.dart';
import 'package:settings_screen/main.dart' show AppSettings, SettingsScreen;
import 'package:shared_preferences/shared_preferences.dart';
import 'helpers/fake_document_repository.dart';
import 'helpers/fake_emergency_repository.dart';
import 'helpers/fake_medicine_repository.dart';
import 'helpers/fake_audio_library_repository.dart';
import 'helpers/fake_tts_service.dart';

class _ControlledAuthService implements AuthService {
  _ControlledAuthService(this.user);

  final StreamController<AuthUser?> _changes =
      StreamController<AuthUser?>.broadcast();
  AuthUser? user;

  @override
  Stream<AuthUser?> get authStateChanges async* {
    yield user;
    yield* _changes.stream;
  }

  void signOut() {
    user = null;
    _changes.add(null);
  }

  @override
  Future<AuthUser?> getCurrentUser() async => user;

  @override
  Future<bool> isLoggedIn() async => user != null;

  @override
  Future<AuthResult> login(
          {required String email, required String password}) async =>
      AuthResult(success: false);

  @override
  Future<AuthResult> register(
          {required String name,
          required String email,
          required String password}) async =>
      AuthResult(success: false);

  @override
  Future<AuthResult> sendResetLink({required String email}) async =>
      AuthResult(success: false);

  @override
  Future<AuthResult> signInWithGoogle() async => AuthResult(success: false);

  @override
  Future<void> logout() async => signOut();
}

class _FakeVisionService implements VisionService {
  _FakeVisionService({required this.result});
  final SceneDescriptionResult result;

  @override
  bool get isConfigured => result.isConfigured;

  @override
  Future<SceneDescriptionResult> describeScene(
    Uint8List imageBytes, {
    String languageCode = 'en',
  }) async =>
      result;
}

class _FakeOcrService implements OcrService {
  _FakeOcrService({required this.result});
  final OcrResult result;

  @override
  Future<OcrResult> recognizeText(
    Uint8List imageBytes, {
    String languageCode = 'en',
  }) async =>
      result;
}

Future<void> _scrollAndTap(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(
    tester.element(finder),
    alignment: 0.5,
  );
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _loginToHome(WidgetTester tester, AppServices services) async {
  await tester.pumpWidget(GuidePathApp(
    settings: services.settings,
    services: services,
  ));
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();

  await tester.enterText(
    find.descendant(
      of: find.widgetWithText(AppTextField, AppStrings.emailAddress),
      matching: find.byType(TextFormField),
    ),
    'user@example.com',
  );
  await tester.enterText(
    find.descendant(
      of: find.widgetWithText(AppTextField, AppStrings.password),
      matching: find.byType(TextFormField),
    ),
    'password123',
  );
  final Finder submitButton =
      find.widgetWithText(ElevatedButton, AppStrings.logIn);
  await tester.ensureVisible(submitButton);
  await tester.tap(submitButton);
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

void main() {
  group('Validators', () {
    test('validates phone numbers properly', () {
      expect(Validators.phone(''), isNotNull);
      expect(Validators.phone('123'), isNotNull);
      expect(Validators.phone('+20 100 123 4567'), isNull);
    });
  });

  group('AuthRepository', () {
    test('registers user, validates password, and persists session', () async {
      SharedPreferences.setMockInitialValues({});
      const AuthRepository repo = AuthRepository();

      expect(await repo.isLoggedIn(), isFalse);
      final AuthResult reg = await repo.register(
        name: 'Ahmed Ali',
        email: 'ahmed@example.com',
        password: 'secret123',
      );
      expect(reg.success, isTrue);

      final AuthResult badLogin = await repo.login(
        email: 'ahmed@example.com',
        password: 'wrong',
      );
      expect(badLogin.success, isFalse);

      final AuthResult okLogin = await repo.login(
        email: 'ahmed@example.com',
        password: 'secret123',
      );
      expect(okLogin.success, isTrue);
      expect(await repo.isLoggedIn(), isTrue);

      await repo.logout();
      expect(await repo.isLoggedIn(), isFalse);
    });
  });

  testWidgets('shows login screen after splash when logged out', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const GuidePathApp());
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(find.text(AppStrings.logIn), findsWidgets);
    expect(find.byType(HomeScreen), findsNothing);
  });

  testWidgets('navigates directly to SightPath Home when already logged in', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'guidepath_current_user': jsonEncode({
        'id': '1',
        'name': 'User',
        'email': 'user@example.com',
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettings(prefs);
    final services = AppServices(
      tts: TtsService(settings: settings),
      documentRepository: FakeDocumentRepository(),
      emergencyRepository: FakeEmergencyRepository(),
      medicineRepository: FakeMedicineRepository(),
      audioLibraryRepository: FakeAudioLibraryRepository(),
      settings: settings,
    );

    await tester
        .pumpWidget(GuidePathApp(settings: settings, services: services));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.sightPath), findsOneWidget);
    expect(find.byType(AppNavBar), findsOneWidget);
    expect(find.text(AppStrings.describeScene), findsNWidgets(2));
    expect(find.text(AppStrings.readText), findsOneWidget);
  });

  testWidgets('Home -> Settings & Help navigation and persistence', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettings(prefs);
    final services = AppServices(
      tts: TtsService(settings: settings),
      documentRepository: FakeDocumentRepository(),
      emergencyRepository: FakeEmergencyRepository(),
      medicineRepository: FakeMedicineRepository(),
      audioLibraryRepository: FakeAudioLibraryRepository(),
      settings: settings,
    );

    await _loginToHome(tester, services);
    expect(find.text(AppStrings.sightPath), findsOneWidget);

    await tester.tap(find.text(AppStrings.settings));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    final Finder settingsList = find.descendant(
      of: find.byType(SettingsScreen),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Extra large'),
      200,
      scrollable: settingsList,
    );
    await _scrollAndTap(tester, find.text('Extra large'));
    expect(prefs.getString('size'), 'xl');

    await tester.scrollUntilVisible(
      find.text('Back'),
      -200,
      scrollable: find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.sightPath), findsOneWidget);

    await tester.ensureVisible(find.text(AppStrings.help));
    await tester.tap(find.text(AppStrings.help));
    await tester.pumpAndSettle();
    expect(find.text('Listen to full guide'), findsOneWidget);
    expect(find.text('Play this section'), findsOneWidget);

    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.sightPath), findsOneWidget);
  });

  testWidgets('Settings Dark mode button toggles theme and persists', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettings(prefs);
    final services = AppServices(
      tts: TtsService(settings: settings),
      documentRepository: FakeDocumentRepository(),
      emergencyRepository: FakeEmergencyRepository(),
      medicineRepository: FakeMedicineRepository(),
      audioLibraryRepository: FakeAudioLibraryRepository(),
      settings: settings,
    );

    await _loginToHome(tester, services);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.light,
    );
    expect(
      Theme.of(tester.element(find.byType(HomeScreen))).brightness,
      Brightness.light,
    );

    await tester.tap(find.text(AppStrings.settings));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);

    final Finder settingsScrollable = find.descendant(
      of: find.byType(SettingsScreen),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Dark mode'),
      200,
      scrollable: settingsScrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('Dark mode'), findsOneWidget);

    await tester.tap(find.text('Dark mode'));
    await tester.pumpAndSettle();
    expect(settings.darkMode, isTrue);
    expect(prefs.getBool('darkMode'), isTrue);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    final BoxDecoration darkCardDecoration = tester
        .widget<Container>(
          find
              .ancestor(
                of: find.text('Dark mode'),
                matching: find.byType(Container),
              )
              .first,
        )
        .decoration! as BoxDecoration;
    expect(darkCardDecoration.color, const Color(0xFF162238));

    await tester.scrollUntilVisible(
      find.text('Back'),
      -200,
      scrollable: settingsScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(
      Theme.of(tester.element(find.byType(HomeScreen))).brightness,
      Brightness.dark,
    );
    expect(
      Theme.of(tester.element(find.byType(HomeScreen))).scaffoldBackgroundColor,
      AppColors.darkSurface,
    );

    await _scrollAndTap(tester, find.text(AppStrings.settings));
    await tester.scrollUntilVisible(
      find.text('Dark mode'),
      200,
      scrollable: find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    final Finder darkModeSwitch = find.descendant(
      of: find
          .ancestor(
            of: find.text('Dark mode'),
            matching: find.byType(Row),
          )
          .first,
      matching: find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString() == 'Switch',
      ),
    );
    await tester.tap(darkModeSwitch);
    await tester.pumpAndSettle();
    expect(settings.darkMode, isFalse);
    expect(prefs.getBool('darkMode'), isFalse);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.light,
    );
  });

  testWidgets('Emergency Assistance: SOS confirmation & contact CRUD persist', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettings(prefs);
    final services = AppServices(
      tts: TtsService(settings: settings),
      documentRepository: FakeDocumentRepository(),
      emergencyRepository: FakeEmergencyRepository(),
      medicineRepository: FakeMedicineRepository(),
      audioLibraryRepository: FakeAudioLibraryRepository(),
      settings: settings,
    );

    await _loginToHome(tester, services);
    await tester.ensureVisible(find.text(AppStrings.emergencyAssistance));
    await tester.tap(find.text(AppStrings.emergencyAssistance));
    await tester.pumpAndSettle();

    expect(find.text('Send emergency alert now?'), findsNothing);
    await tester.tap(find.text('SOS'));
    await tester.pumpAndSettle();
    expect(find.text('Send emergency alert now?'), findsOneWidget);

    await tester.ensureVisible(find.text('Cancel'));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Send emergency alert now?'), findsNothing);

    await tester.ensureVisible(find.text('Add Contact'));
    await tester.tap(find.text('Add Contact'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Contact name'),
      'Mona Ahmed',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Phone number'),
      '+20 100 123 4567',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Mona Ahmed'), findsOneWidget);
    final savedContacts = await services.emergencyRepository.getContacts();
    expect(savedContacts.length, 1);
    expect(savedContacts.first.name, 'Mona Ahmed');

    await tester.ensureVisible(find.text('Delete'));
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete contact?'), findsOneWidget);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Mona Ahmed'), findsNothing);
  });

  testWidgets('signing out clears displayed account documents', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettings(prefs);
    final repository = FakeDocumentRepository();
    await repository.createDocument(name: 'Account private document');
    final auth = _ControlledAuthService(
      AuthUser(id: 'user-a', name: 'User A', email: 'a@example.test'),
    );
    final services = AppServices(
      tts: TtsService(settings: settings),
      settings: settings,
      auth: auth,
      documentRepository: repository,
      emergencyRepository: FakeEmergencyRepository(),
      medicineRepository: FakeMedicineRepository(),
      audioLibraryRepository: FakeAudioLibraryRepository(),
    );

    await tester.pumpWidget(
      AppScope(
        services: services,
        child: const MaterialApp(home: DocumentManagerScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Account private document'), findsOneWidget);

    auth.signOut();
    await tester.pumpAndSettle();
    expect(find.text('Account private document'), findsNothing);
    await auth._changes.close();
  });

  testWidgets('Document Manager persists documents and manages pages', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettings(prefs);
    final services = AppServices(
      tts: TtsService(settings: settings),
      documentRepository: FakeDocumentRepository(),
      emergencyRepository: FakeEmergencyRepository(),
      medicineRepository: FakeMedicineRepository(),
      audioLibraryRepository: FakeAudioLibraryRepository(),
      settings: settings,
    );

    final doc = await services.documentRepository.createDocument(
      name: 'Electricity Bill',
      initialPages: [
        DocumentPage(
          id: 'p1',
          imageBase64: '',
          addedAt: DateTime(2026, 12, 1),
        ),
        DocumentPage(
          id: 'p2',
          imageBase64: '',
          addedAt: DateTime(2026, 12, 1),
        ),
      ],
    );

    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(
          home: DocumentDetailScreen(documentId: doc.id),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Electricity Bill · 2 pages'), findsOneWidget);
    expect(find.text('Page 1'), findsOneWidget);
    expect(find.text('Page 2'), findsOneWidget);

    await tester.tap(find.text('Rotate').first);
    await tester.pumpAndSettle();
    final updated = await services.documentRepository.getDocumentById(doc.id);
    expect(updated!.pages.first.rotationQuarterTurns, 1);

    await tester.tap(find.text('Down').first);
    await tester.pumpAndSettle();
    final reordered = await services.documentRepository.getDocumentById(doc.id);
    expect(reordered!.pages.first.id, 'p2');
  });

  testWidgets('SceneDescriptionScreen shows honest unconfigured state', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettings(prefs);
    final services = AppServices(
      tts: TtsService(settings: settings),
      documentRepository: FakeDocumentRepository(),
      emergencyRepository: FakeEmergencyRepository(),
      medicineRepository: FakeMedicineRepository(),
      audioLibraryRepository: FakeAudioLibraryRepository(),
      settings: settings,
      vision: _FakeVisionService(
        result: const SceneDescriptionResult(
          description: '',
          detectedItems: [],
          isConfigured: false,
          errorMessage: 'No AI vision service is configured.',
        ),
      ),
    );

    final Uint8List validPng = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
    );
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(
          home: SceneDescriptionScreen(imageBytes: validPng),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No AI vision service is configured.'), findsOneWidget);
  });

  testWidgets('TextResultScreen displays recognized OCR lines', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettings(prefs);
    final services = AppServices(
      tts: TtsService(settings: settings),
      documentRepository: FakeDocumentRepository(),
      emergencyRepository: FakeEmergencyRepository(),
      medicineRepository: FakeMedicineRepository(),
      audioLibraryRepository: FakeAudioLibraryRepository(),
      settings: settings,
      ocr: _FakeOcrService(
        result: const OcrResult(
          lines: ['Opening hours', 'Monday to Friday'],
          isSupported: true,
        ),
      ),
    );

    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(
          home: TextResultScreen(
            imageBytes: Uint8List.fromList([1, 2, 3]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Text recognized'), findsOneWidget);
    expect(find.text('Opening hours'), findsOneWidget);
    expect(find.text('Monday to Friday'), findsOneWidget);
  });

  group('Medicine Organizer', () {
    test('MedicineRepository supports add, update, snooze, take, skip, delete',
        () async {
      final repo = FakeMedicineRepository();
      expect(repo.getAll().length, 3);
      expect(repo.getNextDose()?.name, 'Vitamin D');

      final added = await repo.add(
        name: 'Omega 3',
        dose: '1000 mg',
        frequency: MedicineFrequency.onceDaily,
        hour: 10,
        minute: 30,
        notes: 'With water',
      );
      expect(repo.getAll().length, 4);
      expect(repo.getNextDose()?.id, added.id);

      await repo.snooze(added.id, minutes: 10);
      expect(repo.getById(added.id)?.status, DoseStatus.snoozed);
      expect(repo.getById(added.id)?.formattedEffectiveTime, '10:40 AM');

      await repo.markTaken(added.id, now: DateTime(2026, 12, 4, 10, 42));
      expect(repo.getById(added.id)?.status, DoseStatus.taken);
      expect(repo.getById(added.id)?.lastTakenLabel, 'Today, 10:42 AM');

      await repo.skip('med-metformin');
      expect(repo.getById('med-metformin')?.status, DoseStatus.skipped);

      await repo.delete(added.id);
      expect(repo.getById(added.id), isNull);
    });

    testWidgets(
      'Home -> Medicine Organizer -> Add -> Details -> Edit -> Reminder flow',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final settings = AppSettings(prefs);
        final services = AppServices(
          tts: TtsService(settings: settings),
          documentRepository: FakeDocumentRepository(),
          emergencyRepository: FakeEmergencyRepository(),
          medicineRepository: FakeMedicineRepository(),
          audioLibraryRepository: FakeAudioLibraryRepository(),
          settings: settings,
        );

        await _loginToHome(tester, services);
        await tester.ensureVisible(find.text(AppStrings.medicineOrganizer));
        await tester.tap(find.text(AppStrings.medicineOrganizer));
        await tester.pumpAndSettle();

        expect(find.byType(MedicineOrganizerScreen), findsOneWidget);
        expect(find.text('Aspirin 100 mg'), findsOneWidget);
        expect(find.text('Vitamin D'), findsWidgets);
        expect(find.text('Metformin 500 mg'), findsOneWidget);

        // Open S14 Add Medicine and add a medicine
        await _scrollAndTap(tester, find.text('Add Medicine'));

        await tester.enterText(
          find.byType(TextFormField).at(0),
          'Magnesium',
        );
        await tester.enterText(
          find.byType(TextFormField).at(1),
          '400 mg · 1 capsule',
        );
        await tester.tap(find.text('Twice daily'));
        await tester.pumpAndSettle();
        await _scrollAndTap(tester, find.text('Save Medicine'));

        expect(find.byType(MedicineOrganizerScreen), findsOneWidget);
        expect(find.text('Magnesium'), findsOneWidget);

        // Open S15 Medicine Details -> Edit -> Reminder -> Delete
        await _scrollAndTap(tester, find.text('Magnesium'));
        expect(find.byType(MedicineDetailsScreen), findsOneWidget);
        expect(find.text('Twice daily · 1:00 PM'), findsOneWidget);

        await _scrollAndTap(tester, find.text('Next dose'));
        expect(find.byType(MedicineReminderScreen), findsOneWidget);
        expect(find.text('Time for your medicine'), findsOneWidget);

        await _scrollAndTap(tester, find.text('Mark as Taken'));
        expect(find.byType(MedicineDetailsScreen), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        await _scrollAndTap(tester, find.text('Delete'));
        await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
        await tester.pumpAndSettle();

        expect(find.byType(MedicineOrganizerScreen), findsOneWidget);
        expect(find.text('Magnesium'), findsNothing);
      },
    );
  });

  group('Audio Library', () {
    test('AudioLibraryRepository supports search, favorites, and progress',
        () async {
      final repo = FakeAudioLibraryRepository();
      expect(repo.getAll().length, greaterThanOrEqualTo(4));
      expect(repo.getRecentlyPlayed()?.title, 'The Quiet Garden');
      expect(
        repo.getFavorites().map((b) => b.title),
        ['Sunrise on the Nile', 'Calm Mind, Steady Steps'],
      );

      final byAuthor = repo.search(query: 'Karim');
      expect(byAuthor.length, 1);
      expect(byAuthor.first.title, 'Sunrise on the Nile');

      final learning = repo.search(category: AudioCategory.learning);
      expect(learning, isNotEmpty);
      expect(
        learning.every((b) => b.category == AudioCategory.learning),
        isTrue,
      );

      await repo.toggleFavorite('book-quiet-garden');
      expect(
        repo.getFavorites().any((b) => b.id == 'book-quiet-garden'),
        isTrue,
      );
      await repo.toggleFavorite('book-quiet-garden');
      expect(
        repo.getFavorites().any((b) => b.id == 'book-quiet-garden'),
        isFalse,
      );

      await repo.updateChapterProgress('book-sunrise-nile', chapter: 3);
      expect(repo.getRecentlyPlayed()?.id, 'book-sunrise-nile');
      expect(repo.getById('book-sunrise-nile')?.currentChapter, 3);
    });

    testWidgets(
      'Home -> Audio Library -> Search, Category filter, Browse, and Player flow',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final settings = AppSettings(prefs);
        final services = AppServices(
          tts: FakeTtsService(settings: settings),
          documentRepository: FakeDocumentRepository(),
          emergencyRepository: FakeEmergencyRepository(),
          medicineRepository: FakeMedicineRepository(),
          audioLibraryRepository: FakeAudioLibraryRepository(),
          settings: settings,
        );

        await _loginToHome(tester, services);
        await _scrollAndTap(tester, find.text(AppStrings.audioLibrary));

        expect(find.byType(AudioLibraryScreen), findsOneWidget);
        expect(find.text('Audio Library'), findsOneWidget);
        expect(find.text('Search books or authors'), findsOneWidget);
        expect(find.text('Speak'), findsOneWidget);
        expect(find.text('Recently played'), findsOneWidget);
        expect(find.text('The Quiet Garden'), findsOneWidget);
        expect(find.text('Chapter 4 of 12 · 23 min left'), findsOneWidget);
        expect(find.text('Resume'), findsOneWidget);
        expect(find.text('Categories'), findsOneWidget);
        expect(find.text('Novels'), findsOneWidget);
        expect(find.text('Health & Wellness'), findsOneWidget);
        expect(find.text('Learning'), findsOneWidget);
        expect(find.text('News & Stories'), findsOneWidget);
        expect(find.text('Favorites'), findsOneWidget);
        expect(find.text('Sunrise on the Nile'), findsOneWidget);
        expect(find.text('Karim Fahmy · 9 h 40 min'), findsOneWidget);
        expect(find.text('Calm Mind, Steady Steps'), findsOneWidget);
        expect(find.text('Dr. Laila Mansour · 3 h 15 min'), findsOneWidget);
        expect(find.text('Browse all books'), findsOneWidget);

        // Search filters books inline
        await tester.enterText(find.byType(TextField), 'Everyday');
        await tester.pumpAndSettle();
        expect(find.text('Everyday Science Explained'), findsOneWidget);
        await tester.tap(find.byTooltip('Clear search'));
        await tester.pumpAndSettle();

        // Category pill filters inline and toggles off when tapped again
        await _scrollAndTap(tester, find.text('Learning'));
        expect(find.text('Practical English Conversations'), findsOneWidget);
        await _scrollAndTap(tester, find.text('Learning'));
        expect(find.text('Practical English Conversations'), findsNothing);

        // Speak triggers TTS summary without error
        await _scrollAndTap(tester, find.text('Speak'));

        // Browse all books lets user toggle a favorite and reflect back on library
        await _scrollAndTap(tester, find.text('Browse all books'));
        expect(find.byType(AudioBrowseScreen), findsOneWidget);
        await _scrollAndTap(
          tester,
          find.byTooltip('Add Everyday Science Explained to favorites'),
        );
        await _scrollAndTap(tester, find.text(AppStrings.back));
        expect(find.byType(AudioLibraryScreen), findsOneWidget);
        expect(find.text('Everyday Science Explained'), findsOneWidget);

        // Resume opens player and updates chapter progress
        await _scrollAndTap(tester, find.text('Resume'));
        expect(find.byType(AudioBookPlayerScreen), findsOneWidget);
        expect(find.textContaining('Chapter 4 of 12'), findsOneWidget);
        await _scrollAndTap(tester, find.text('Next'));
        expect(find.textContaining('Chapter 5 of 12'), findsOneWidget);

        await _scrollAndTap(tester, find.text(AppStrings.back));
        expect(find.byType(AudioLibraryScreen), findsOneWidget);
        expect(find.text('Chapter 5 of 12 · 23 min left'), findsOneWidget);
      },
    );

    testWidgets(
      'Audio screens render cleanly on narrow XL text scale and pass a11y guidelines',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({
          'size': 'xl',
          'contrast': true,
        });
        final prefs = await SharedPreferences.getInstance();
        final settings = AppSettings(prefs);
        final services = AppServices(
          tts: FakeTtsService(settings: settings),
          documentRepository: FakeDocumentRepository(),
          emergencyRepository: FakeEmergencyRepository(),
          medicineRepository: FakeMedicineRepository(),
          audioLibraryRepository: FakeAudioLibraryRepository(),
          settings: settings,
        );

        final SemanticsHandle semanticsHandle = tester.ensureSemantics();
        try {
          for (final Widget screen in const [
            HomeScreen(),
            AudioLibraryScreen(),
            AudioBrowseScreen(),
            AudioBookPlayerScreen(
              bookId: 'book-quiet-garden',
              autoPlay: false,
            ),
          ]) {
            await tester.pumpWidget(
              AppScope(
                services: services,
                child: MaterialApp(
                  theme: AppTheme.highContrast,
                  home: MediaQuery(
                    data: const MediaQueryData(
                      size: Size(360, 720),
                      textScaler: TextScaler.linear(1.2),
                    ),
                    child: screen,
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            await expectLater(
                tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
            await expectLater(
                tester, meetsGuideline(labeledTapTargetGuideline));
            await expectLater(tester, meetsGuideline(textContrastGuideline));
          }
        } finally {
          semanticsHandle.dispose();
        }
      },
    );
  });

  group('Dark mode accessibility', () {
    testWidgets(
      'Dark mode and high-contrast dark mode render screens with valid contrast',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(420, 840);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final SemanticsHandle semanticsHandle = tester.ensureSemantics();
        try {
          for (final bool highContrast in [false, true]) {
            SharedPreferences.setMockInitialValues({
              'darkMode': true,
              'contrast': highContrast,
            });
            final prefs = await SharedPreferences.getInstance();
            final settings = AppSettings(prefs);
            final services = AppServices(
              tts: TtsService(settings: settings),
              documentRepository: FakeDocumentRepository(),
              emergencyRepository: FakeEmergencyRepository(),
              medicineRepository: FakeMedicineRepository(),
              audioLibraryRepository: FakeAudioLibraryRepository(),
              settings: settings,
            );
            final ThemeData activeDarkTheme =
                highContrast ? AppTheme.highContrastDark : AppTheme.dark;

            await tester.pumpWidget(
              AppScope(
                services: services,
                child: MaterialApp(
                  theme: AppTheme.light,
                  darkTheme: activeDarkTheme,
                  themeMode: ThemeMode.dark,
                  home: SettingsScreen(settings: settings),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            await expectLater(
                tester, meetsGuideline(labeledTapTargetGuideline));

            for (final Widget screen in const [
              HomeScreen(),
              HelpScreen(),
              EmergencyScreen(),
              DocumentManagerScreen(),
              MedicineOrganizerScreen(),
              AudioLibraryScreen(),
              AudioBrowseScreen(),
              AudioBookPlayerScreen(
                bookId: 'book-quiet-garden',
                autoPlay: false,
              ),
            ]) {
              await tester.pumpWidget(
                AppScope(
                  services: services,
                  child: MaterialApp(
                    theme: AppTheme.light,
                    darkTheme: activeDarkTheme,
                    themeMode: ThemeMode.dark,
                    home: screen,
                  ),
                ),
              );
              await tester.pumpAndSettle();

              expect(tester.takeException(), isNull);
              await expectLater(tester, meetsGuideline(textContrastGuideline));
              await expectLater(
                tester,
                meetsGuideline(labeledTapTargetGuideline),
              );
            }
          }
        } finally {
          semanticsHandle.dispose();
        }
      },
    );
  });

  group('HomeScreen redesign & accessibility', () {
    testWidgets(
      'All 4 themes on narrow XL scale have active tap semantics and pass a11y',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final List<({String name, ThemeData theme, bool dark, bool hc})>
            themes = [
          (name: 'light', theme: AppTheme.light, dark: false, hc: false),
          (
            name: 'highContrast',
            theme: AppTheme.highContrast,
            dark: false,
            hc: true,
          ),
          (name: 'dark', theme: AppTheme.dark, dark: true, hc: false),
          (
            name: 'highContrastDark',
            theme: AppTheme.highContrastDark,
            dark: true,
            hc: true,
          ),
        ];

        final SemanticsHandle semanticsHandle = tester.ensureSemantics();
        try {
          for (final entry in themes) {
            SharedPreferences.setMockInitialValues({
              'darkMode': entry.dark,
              'contrast': entry.hc,
              'size': 'xl',
            });
            final prefs = await SharedPreferences.getInstance();
            final settings = AppSettings(prefs);
            final services = AppServices(
              tts: TtsService(settings: settings),
              documentRepository: FakeDocumentRepository(),
              emergencyRepository: FakeEmergencyRepository(),
              medicineRepository: FakeMedicineRepository(),
              audioLibraryRepository: FakeAudioLibraryRepository(),
              settings: settings,
            );

            await tester.pumpWidget(
              AppScope(
                services: services,
                child: MaterialApp(
                  theme: entry.theme,
                  home: const MediaQuery(
                    data: MediaQueryData(
                      size: Size(360, 720),
                      textScaler: TextScaler.linear(1.2),
                    ),
                    child: HomeScreen(),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(
              tester.takeException(),
              isNull,
              reason: 'Unexpected exception in ${entry.name}',
            );

            for (final Finder target in [
              find.byTooltip(AppStrings.logout),
              find.text(AppStrings.readyPrompt),
              find.descendant(
                of: find.byType(SingleChildScrollView),
                matching: find.text(AppStrings.describeScene),
              ),
              find.text(AppStrings.readText),
              find.text(AppStrings.documentManager),
              find.text(AppStrings.medicineOrganizer),
              find.text(AppStrings.audioLibrary),
              find.text(AppStrings.emergencyAssistance),
              find.descendant(
                of: find.byType(AppNavBar),
                matching: find.text(AppStrings.home),
              ),
              find.descendant(
                of: find.byType(AppNavBar),
                matching: find.text(AppStrings.describeScene),
              ),
              find.descendant(
                of: find.byType(AppNavBar),
                matching: find.text(AppStrings.settings),
              ),
              find.text(AppStrings.help),
            ]) {
              final SemanticsNode node = tester.getSemantics(target);
              expect(
                node.getSemanticsData().hasAction(SemanticsAction.tap),
                isTrue,
                reason: 'Missing tap semantics on $target in ${entry.name}',
              );
            }

            await expectLater(
                tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
            await expectLater(
                tester, meetsGuideline(labeledTapTargetGuideline));
            await expectLater(tester, meetsGuideline(textContrastGuideline));
          }
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'Renders at 2.0x text scale on 320x640 without overflow',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final settings = AppSettings(prefs);
        final services = AppServices(
          tts: TtsService(settings: settings),
          documentRepository: FakeDocumentRepository(),
          emergencyRepository: FakeEmergencyRepository(),
          medicineRepository: FakeMedicineRepository(),
          audioLibraryRepository: FakeAudioLibraryRepository(),
          settings: settings,
        );

        await tester.pumpWidget(
          AppScope(
            services: services,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(320, 640),
                  textScaler: TextScaler.linear(2.0),
                ),
                child: HomeScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text(AppStrings.sightPath), findsOneWidget);
        expect(find.byType(AppNavBar), findsOneWidget);
        expect(find.text(AppStrings.describeScene), findsNWidgets(2));
        expect(find.text(AppStrings.readText), findsOneWidget);
      },
    );

    testWidgets(
      'Shows contextual summaries and confirms before logging out',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({
          'guidepath_current_user': jsonEncode({
            'id': '42',
            'name': 'Sara Hassan',
            'email': 'sara@example.com',
          }),
        });
        final prefs = await SharedPreferences.getInstance();
        final settings = AppSettings(prefs);
        final services = AppServices(
          tts: TtsService(settings: settings),
          documentRepository: FakeDocumentRepository(),
          emergencyRepository: FakeEmergencyRepository(),
          medicineRepository: FakeMedicineRepository(),
          audioLibraryRepository: FakeAudioLibraryRepository(),
          settings: settings,
        );

        await tester.pumpWidget(
          AppScope(
            services: services,
            child: MaterialApp(
              theme: AppTheme.dark,
              routes: {
                '/': (_) => const HomeScreen(),
                '/auth': (_) => const AuthScreen(),
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Welcome back, Sara'), findsOneWidget);
        expect(find.textContaining('Next: Vitamin D'), findsOneWidget);
        expect(find.text('Resume: The Quiet Garden'), findsOneWidget);

        await tester.tap(find.byTooltip(AppStrings.logout));
        await tester.pumpAndSettle();
        expect(find.text('Log out of SightPath?'), findsOneWidget);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);

        await tester.tap(find.byTooltip(AppStrings.logout));
        await tester.pumpAndSettle();
        await tester
            .tap(find.widgetWithText(ElevatedButton, AppStrings.logout));
        await tester.pump(const Duration(milliseconds: 250));
        await tester.pumpAndSettle();

        expect(find.byType(AuthScreen), findsOneWidget);
        expect(await services.auth.isLoggedIn(), isFalse);
      },
    );
  });

  group('AppNavBar navigation & accessibility', () {
    setUp(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/camera'),
        (MethodCall call) async {
          if (call.method == 'availableCameras') {
            return <Map<String, dynamic>>[];
          }
          return null;
        },
      );
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/camera'),
        null,
      );
    });

    Finder navItem(String label) => find.descendant(
          of: find.byType(AppNavBar),
          matching: find.text(label),
        );

    bool isNavSelected(WidgetTester tester, String label) {
      final SemanticsNode node = tester.getSemantics(navItem(label));
      return node.getSemanticsData().flagsCollection.isSelected ==
          Tristate.isTrue;
    }

    testWidgets(
      'Renders 3 buttons (Home, Describe Scene, Settings) and navigates between tabs cleanly',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final settings = AppSettings(prefs);
        final services = AppServices(
          tts: TtsService(settings: settings),
          documentRepository: FakeDocumentRepository(),
          emergencyRepository: FakeEmergencyRepository(),
          medicineRepository: FakeMedicineRepository(),
          audioLibraryRepository: FakeAudioLibraryRepository(),
          settings: settings,
        );

        await tester.pumpWidget(GuidePathApp(
          settings: settings,
          services: services,
        ));
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();

        // Splash & Auth should not render the app navbar.
        expect(find.byType(AuthScreen), findsOneWidget);
        expect(find.byType(AppNavBar), findsNothing);

        await tester.enterText(
          find.descendant(
            of: find.widgetWithText(AppTextField, AppStrings.emailAddress),
            matching: find.byType(TextFormField),
          ),
          'user@example.com',
        );
        await tester.enterText(
          find.descendant(
            of: find.widgetWithText(AppTextField, AppStrings.password),
            matching: find.byType(TextFormField),
          ),
          'password123',
        );
        final Finder submitButton =
            find.widgetWithText(ElevatedButton, AppStrings.logIn);
        await tester.ensureVisible(submitButton);
        await tester.tap(submitButton);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        final SemanticsHandle semanticsHandle = tester.ensureSemantics();
        try {
          // Home is active on HomeScreen.
          expect(find.byType(HomeScreen), findsOneWidget);
          expect(find.byType(AppNavBar), findsOneWidget);
          expect(navItem(AppStrings.home), findsOneWidget);
          expect(navItem(AppStrings.describeScene), findsOneWidget);
          expect(navItem(AppStrings.settings), findsOneWidget);
          expect(isNavSelected(tester, AppStrings.home), isTrue);
          expect(isNavSelected(tester, AppStrings.describeScene), isFalse);
          expect(isNavSelected(tester, AppStrings.settings), isFalse);

          // Tapping Home while on Home is a no-op.
          await tester.tap(navItem(AppStrings.home));
          await tester.pumpAndSettle();
          expect(find.byType(HomeScreen), findsOneWidget);

          // Tap Describe Scene -> SceneCaptureScreen.
          await tester.tap(navItem(AppStrings.describeScene));
          await tester.pumpAndSettle();
          expect(find.byType(SceneCaptureScreen), findsOneWidget);
          expect(find.byType(AppNavBar), findsOneWidget);
          expect(isNavSelected(tester, AppStrings.home), isFalse);
          expect(isNavSelected(tester, AppStrings.describeScene), isTrue);
          expect(isNavSelected(tester, AppStrings.settings), isFalse);

          // Tap Settings from SceneCaptureScreen -> SettingsScreen.
          await tester.tap(navItem(AppStrings.settings));
          await tester.pumpAndSettle();
          expect(find.byType(SettingsScreen), findsOneWidget);
          expect(find.byType(AppNavBar), findsOneWidget);
          expect(isNavSelected(tester, AppStrings.home), isFalse);
          expect(isNavSelected(tester, AppStrings.describeScene), isFalse);
          expect(isNavSelected(tester, AppStrings.settings), isTrue);

          // Back from Settings should return directly to HomeScreen.
          await tester.tap(find.text('Back'));
          await tester.pumpAndSettle();
          expect(find.byType(HomeScreen), findsOneWidget);
          expect(isNavSelected(tester, AppStrings.home), isTrue);

          // Open Help (a sub-screen where none of the 3 tabs is selected),
          // then use navbar to jump to Settings and back to Home.
          await _scrollAndTap(tester, find.text(AppStrings.help));
          expect(find.byType(HelpScreen), findsOneWidget);
          expect(find.byType(AppNavBar), findsOneWidget);
          expect(isNavSelected(tester, AppStrings.home), isFalse);
          expect(isNavSelected(tester, AppStrings.describeScene), isFalse);
          expect(isNavSelected(tester, AppStrings.settings), isFalse);

          await tester.tap(navItem(AppStrings.settings));
          await tester.pumpAndSettle();
          expect(find.byType(SettingsScreen), findsOneWidget);

          await tester.tap(navItem(AppStrings.home));
          await tester.pumpAndSettle();
          expect(find.byType(HomeScreen), findsOneWidget);
          expect(isNavSelected(tester, AppStrings.home), isTrue);
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'SceneDescriptionScreen navbar switches back to SceneCaptureScreen or Home',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final settings = AppSettings(prefs);
        final services = AppServices(
          tts: TtsService(settings: settings),
          documentRepository: FakeDocumentRepository(),
          emergencyRepository: FakeEmergencyRepository(),
          medicineRepository: FakeMedicineRepository(),
          audioLibraryRepository: FakeAudioLibraryRepository(),
          settings: settings,
          vision: _FakeVisionService(
            result: const SceneDescriptionResult(
              description: 'A wooden desk with a lamp.',
              detectedItems: ['desk', 'lamp'],
              isConfigured: true,
            ),
          ),
        );

        await tester.pumpWidget(
          AppScope(
            services: services,
            child: MaterialApp(
              onGenerateInitialRoutes: (_) => [
                MaterialPageRoute<void>(
                  settings: const RouteSettings(name: AppRoutes.home),
                  builder: (_) => const HomeScreen(),
                ),
              ],
              routes: AppRoutes.buildRoutes(settings),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final NavigatorState nav = tester.state(find.byType(Navigator));
        nav.pushNamed(
          AppRoutes.sceneDescription,
          arguments: Uint8List.fromList([1, 2, 3]),
        );
        await tester.pumpAndSettle();

        expect(find.byType(SceneDescriptionScreen), findsOneWidget);
        expect(find.byType(AppNavBar), findsOneWidget);

        // Tap Describe Scene while on SceneDescriptionScreen -> SceneCaptureScreen.
        await tester.tap(navItem(AppStrings.describeScene));
        await tester.pumpAndSettle();
        expect(find.byType(SceneCaptureScreen), findsOneWidget);

        // Tap Home -> back to HomeScreen.
        await tester.tap(navItem(AppStrings.home));
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
      },
    );

    testWidgets(
      'AppNavBar passes all a11y guidelines across all 4 themes and scales without overflow at 2.0x on 320x640',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final List<({String name, ThemeData theme, bool dark, bool hc})>
            themes = [
          (name: 'light', theme: AppTheme.light, dark: false, hc: false),
          (
            name: 'highContrast',
            theme: AppTheme.highContrast,
            dark: false,
            hc: true,
          ),
          (name: 'dark', theme: AppTheme.dark, dark: true, hc: false),
          (
            name: 'highContrastDark',
            theme: AppTheme.highContrastDark,
            dark: true,
            hc: true,
          ),
        ];

        final SemanticsHandle semanticsHandle = tester.ensureSemantics();
        try {
          for (final entry in themes) {
            SharedPreferences.setMockInitialValues({
              'darkMode': entry.dark,
              'contrast': entry.hc,
            });
            final prefs = await SharedPreferences.getInstance();
            final settings = AppSettings(prefs);
            final services = AppServices(
              tts: TtsService(settings: settings),
              documentRepository: FakeDocumentRepository(),
              emergencyRepository: FakeEmergencyRepository(),
              medicineRepository: FakeMedicineRepository(),
              audioLibraryRepository: FakeAudioLibraryRepository(),
              settings: settings,
            );

            for (final Widget screen in [
              const SceneCaptureScreen(),
              const SceneDescriptionScreen(),
              const TextCaptureScreen(),
              SettingsScreen(
                settings: settings,
                bottomNavigationBar:
                    const AppNavBar(currentTab: AppNavTab.settings),
              ),
            ]) {
              await tester.pumpWidget(
                AppScope(
                  services: services,
                  child: MaterialApp(
                    theme: entry.theme,
                    home: MediaQuery(
                      data: const MediaQueryData(
                        size: Size(320, 640),
                        textScaler: TextScaler.linear(2.0),
                      ),
                      child: screen,
                    ),
                  ),
                ),
              );
              await tester.pumpAndSettle();

              expect(
                tester.takeException(),
                isNull,
                reason: 'Overflow or error on $screen in ${entry.name}',
              );
              expect(find.byType(AppNavBar), findsOneWidget);
              await expectLater(
                tester,
                meetsGuideline(androidTapTargetGuideline),
              );
              await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
              await expectLater(
                tester,
                meetsGuideline(labeledTapTargetGuideline),
              );
              await expectLater(tester, meetsGuideline(textContrastGuideline));
            }
          }
        } finally {
          semanticsHandle.dispose();
        }
      },
    );
  });
}
