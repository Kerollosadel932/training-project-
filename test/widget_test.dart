import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guidepath/app.dart';
import 'package:guidepath/core/app_services.dart';
import 'package:guidepath/core/constants/app_strings.dart';
import 'package:guidepath/core/utils/validators.dart';
import 'package:guidepath/data/models/audio_book.dart';
import 'package:guidepath/data/models/medicine.dart';
import 'package:guidepath/data/models/ocr_result.dart';
import 'package:guidepath/data/models/scanned_document.dart';
import 'package:guidepath/data/models/scene_description_result.dart';
import 'package:guidepath/data/repositories/audio_library_repository.dart';
import 'package:guidepath/data/repositories/auth_repository.dart';
import 'package:guidepath/data/repositories/medicine_repository.dart';
import 'package:guidepath/screens/audio/audio_book_player_screen.dart';
import 'package:guidepath/screens/audio/audio_browse_screen.dart';
import 'package:guidepath/screens/audio/audio_library_screen.dart';
import 'package:guidepath/screens/home/home_screen.dart';
import 'package:guidepath/screens/documents/document_detail_screen.dart';
import 'package:guidepath/screens/medicine/medicine_details_screen.dart';
import 'package:guidepath/screens/medicine/medicine_organizer_screen.dart';
import 'package:guidepath/screens/medicine/medicine_reminder_screen.dart';
import 'package:guidepath/screens/scene/scene_description_screen.dart';
import 'package:guidepath/screens/text_reader/text_result_screen.dart';
import 'package:guidepath/services/ocr_service.dart';
import 'package:guidepath/services/tts_service.dart';
import 'package:guidepath/services/vision_service.dart';
import 'package:guidepath/widgets/app_text_field.dart';
import 'package:settings_screen/main.dart' show AppSettings, SettingsScreen;
import 'package:shared_preferences/shared_preferences.dart';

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
      of: find.widgetWithText(AppTextField, AppStrings.email),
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
  await tester.tap(find.widgetWithText(ElevatedButton, AppStrings.login));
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
    expect(find.text('Login'), findsWidgets);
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
      settings: settings,
    );

    await tester.pumpWidget(GuidePathApp(settings: settings, services: services));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.sightPath), findsOneWidget);
    expect(find.text(AppStrings.describeScene), findsOneWidget);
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
      settings: settings,
    );

    await _loginToHome(tester, services);
    expect(find.text(AppStrings.sightPath), findsOneWidget);

    await tester.tap(find.text(AppStrings.settings));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    await tester.tap(find.text('Extra large'));
    await tester.pumpAndSettle();
    expect(prefs.getString('size'), 'xl');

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

  testWidgets('Emergency Assistance: SOS confirmation & contact CRUD persist', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettings(prefs);
    final services = AppServices(
      tts: TtsService(settings: settings),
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

  testWidgets('Document Manager persists documents and manages pages', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettings(prefs);
    final services = AppServices(
      tts: TtsService(settings: settings),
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
        () {
      final repo = MedicineRepository();
      expect(repo.getAll().length, 3);
      expect(repo.getNextDose()?.name, 'Vitamin D');

      final added = repo.add(
        name: 'Omega 3',
        dose: '1000 mg',
        frequency: MedicineFrequency.onceDaily,
        hour: 10,
        minute: 30,
        notes: 'With water',
      );
      expect(repo.getAll().length, 4);
      expect(repo.getNextDose()?.id, added.id);

      repo.snooze(added.id, minutes: 10);
      expect(repo.getById(added.id)?.status, DoseStatus.snoozed);
      expect(repo.getById(added.id)?.formattedEffectiveTime, '10:40 AM');

      repo.markTaken(added.id, now: DateTime(2026, 12, 4, 10, 42));
      expect(repo.getById(added.id)?.status, DoseStatus.taken);
      expect(repo.getById(added.id)?.lastTakenLabel, 'Today, 10:42 AM');

      repo.skip('med-metformin');
      expect(repo.getById('med-metformin')?.status, DoseStatus.skipped);

      repo.delete(added.id);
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
    test('AudioLibraryRepository supports search, favorites, and progress', () {
      final repo = AudioLibraryRepository();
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

      repo.toggleFavorite('book-quiet-garden');
      expect(
        repo.getFavorites().any((b) => b.id == 'book-quiet-garden'),
        isTrue,
      );
      repo.toggleFavorite('book-quiet-garden');
      expect(
        repo.getFavorites().any((b) => b.id == 'book-quiet-garden'),
        isFalse,
      );

      repo.updateChapterProgress('book-sunrise-nile', chapter: 3);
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
          tts: TtsService(settings: settings),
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
          tts: TtsService(settings: settings),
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
            await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
            await expectLater(tester, meetsGuideline(textContrastGuideline));
          }
        } finally {
          semanticsHandle.dispose();
        }
      },
    );
  });
}
