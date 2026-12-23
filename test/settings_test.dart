import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:guidepath/app.dart';
import 'package:guidepath/core/app_services.dart';
import 'package:guidepath/core/theme/app_theme.dart';
import 'package:guidepath/services/tts_service.dart';
import 'package:settings_screen/main.dart' show AppSettings, SettingsScreen;
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_audio_library_repository.dart';
import 'helpers/fake_document_repository.dart';
import 'helpers/fake_emergency_repository.dart';
import 'helpers/fake_medicine_repository.dart';

class _RecordingFlutterTts extends FlutterTts {
  final List<String> languages = [];
  final List<double> speechRates = [];
  final List<String> utterances = [];
  int stopCalls = 0;

  @override
  Future<dynamic> isLanguageAvailable(String language) async => true;

  @override
  Future<dynamic> stop() async {
    stopCalls++;
  }

  @override
  Future<dynamic> setLanguage(String language) async {
    languages.add(language);
  }

  @override
  Future<dynamic> setSpeechRate(double rate) async {
    speechRates.add(rate);
  }

  @override
  Future<dynamic> awaitSpeakCompletion(bool awaitCompletion) async {}

  @override
  Future<dynamic> speak(String text, {bool focus = false}) async {
    utterances.add(text);
  }
}

Future<void> _pumpSettings(
  WidgetTester tester, {
  required AppSettings settings,
  required FlutterTts tts,
}) async {
  await tester.pumpWidget(
    MaterialApp(home: SettingsScreen(settings: settings, tts: tts)),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpGuidePath(
  WidgetTester tester, {
  required AppSettings settings,
  required FlutterTts tts,
}) async {
  final AppServices services = AppServices(
    tts: TtsService(
      settings: settings,
      tts: tts,
      hapticFeedback: () async {},
    ),
    documentRepository: FakeDocumentRepository(),
    emergencyRepository: FakeEmergencyRepository(),
    medicineRepository: FakeMedicineRepository(),
    audioLibraryRepository: FakeAudioLibraryRepository(),
    settings: settings,
  );
  await tester.pumpWidget(GuidePathApp(settings: settings, services: services));
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Settings controls and persistence', () {
    testWidgets('speech rate controls all five levels and stop at boundaries',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final AppSettings settings = AppSettings(
        prefs,
        hapticFeedback: () async {},
      );
      final _RecordingFlutterTts tts = _RecordingFlutterTts();
      await _pumpSettings(tester, settings: settings, tts: tts);

      expect(settings.rate, 2);
      expect(find.text('Normal'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      expect(settings.rate, 3);
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      expect(settings.rate, 4);
      expect(find.text('Very fast'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      expect(settings.rate, 4);

      for (int i = 0; i < 4; i++) {
        await tester.tap(find.byIcon(Icons.remove));
        await tester.pumpAndSettle();
      }
      expect(settings.rate, 0);
      expect(find.text('Very slow'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.remove));
      await tester.pumpAndSettle();
      expect(settings.rate, 0);

      await tester.pumpWidget(const SizedBox.shrink());
      settings.dispose();
    });

    test('all five speech rate levels persist and restore', () async {
      SharedPreferences.setMockInitialValues({});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final AppSettings settings = AppSettings(
        prefs,
        hapticFeedback: () async {},
      );

      for (int rate = 0; rate < AppSettings.rateNames.length; rate++) {
        settings.setRate(rate);
        expect(prefs.getInt('rate'), rate);
        final AppSettings restored = AppSettings(
          prefs,
          hapticFeedback: () async {},
        );
        expect(restored.rate, rate);
        restored.dispose();
      }

      settings.dispose();
    });

    testWidgets('English and Arabic selection persist and restore',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final AppSettings settings = AppSettings(
        prefs,
        hapticFeedback: () async {},
      );
      await _pumpSettings(
        tester,
        settings: settings,
        tts: _RecordingFlutterTts(),
      );

      await tester.tap(find.text('العربية'));
      await tester.pumpAndSettle();
      expect(settings.lang, 'ar');
      expect(prefs.getString('lang'), 'ar');
      AppSettings restored = AppSettings(prefs, hapticFeedback: () async {});
      expect(restored.lang, 'ar');
      restored.dispose();

      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(settings.lang, 'en');
      expect(prefs.getString('lang'), 'en');
      restored = AppSettings(prefs, hapticFeedback: () async {});
      expect(restored.lang, 'en');
      restored.dispose();

      await tester.pumpWidget(const SizedBox.shrink());
      settings.dispose();
    });

    testWidgets('text sizes persist and restore Standard, Large, Extra large',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final AppSettings settings = AppSettings(
        prefs,
        hapticFeedback: () async {},
      );
      await _pumpSettings(
        tester,
        settings: settings,
        tts: _RecordingFlutterTts(),
      );

      for (final (String key, String label) in [
        ('standard', 'Standard'),
        ('large', 'Large'),
        ('xl', 'Extra large'),
      ]) {
        final Finder scrollable = find.descendant(
          of: find.byType(SettingsScreen),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.text(label),
          200,
          scrollable: scrollable,
        );
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(settings.size, key);
        expect(prefs.getString('size'), key);
        final AppSettings restored = AppSettings(
          prefs,
          hapticFeedback: () async {},
        );
        expect(restored.size, key);
        restored.dispose();
      }

      await tester.pumpWidget(const SizedBox.shrink());
      settings.dispose();
    });

    testWidgets('high contrast toggle persists and restores',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final AppSettings settings = AppSettings(
        prefs,
        hapticFeedback: () async {},
      );
      await _pumpSettings(
        tester,
        settings: settings,
        tts: _RecordingFlutterTts(),
      );

      await tester.scrollUntilVisible(
        find.text('High contrast'),
        200,
        scrollable: find.descendant(
          of: find.byType(SettingsScreen),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(find.text('High contrast'));
      await tester.pumpAndSettle();
      expect(settings.contrast, isTrue);
      expect(prefs.getBool('contrast'), isTrue);
      AppSettings restored = AppSettings(prefs, hapticFeedback: () async {});
      expect(restored.contrast, isTrue);
      restored.dispose();

      await tester.tap(find.text('High contrast'));
      await tester.pumpAndSettle();
      expect(settings.contrast, isFalse);
      expect(prefs.getBool('contrast'), isFalse);
      restored = AppSettings(prefs, hapticFeedback: () async {});
      expect(restored.contrast, isFalse);
      restored.dispose();

      await tester.pumpWidget(const SizedBox.shrink());
      settings.dispose();
    });

    testWidgets('vibration setting persists and invokes only enabled haptics',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      int hapticCalls = 0;
      final AppSettings settings = AppSettings(
        prefs,
        hapticFeedback: () async {
          hapticCalls++;
        },
      );
      await _pumpSettings(
        tester,
        settings: settings,
        tts: _RecordingFlutterTts(),
      );

      await tester.scrollUntilVisible(
        find.text('Vibration feedback'),
        200,
        scrollable: find.descendant(
          of: find.byType(SettingsScreen),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(find.text('Vibration feedback'));
      await tester.pumpAndSettle();
      expect(settings.vibe, isFalse);
      expect(prefs.getBool('vibe'), isFalse);
      expect(hapticCalls, 0);

      await tester.tap(find.text('Vibration feedback'));
      await tester.pumpAndSettle();
      expect(settings.vibe, isTrue);
      expect(prefs.getBool('vibe'), isTrue);
      expect(hapticCalls, 1);
      final AppSettings restored = AppSettings(
        prefs,
        hapticFeedback: () async {},
      );
      expect(restored.vibe, isTrue);
      restored.dispose();

      await tester.pumpWidget(const SizedBox.shrink());
      settings.dispose();
    });
  });

  testWidgets('Test voice passes selected language and rate to TTS',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final AppSettings settings = AppSettings(
      prefs,
      hapticFeedback: () async {},
    );
    final _RecordingFlutterTts tts = _RecordingFlutterTts();
    await _pumpSettings(tester, settings: settings, tts: tts);

    await tester.tap(find.text('العربية'));
    await tester.pumpAndSettle();
    settings.setRate(4);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test voice'));
    await tester.pumpAndSettle();

    expect(tts.stopCalls, 1);
    expect(tts.languages, ['ar-EG']);
    expect(tts.speechRates, [AppSettings.ttsRates[4]]);
    expect(tts.utterances, ['هذا اختبار للصوت']);

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    settings.setRate(0);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test voice'));
    await tester.pumpAndSettle();
    expect(tts.languages.last, 'en-US');
    expect(tts.speechRates.last, AppSettings.ttsRates[0]);
    expect(tts.utterances.last, 'This is a voice test');

    await tester.pumpWidget(const SizedBox.shrink());
    settings.dispose();
  });

  test(
      'TtsService applies all configured rates and languages with haptic gating',
      () async {
    SharedPreferences.setMockInitialValues({});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final AppSettings settings = AppSettings(
      prefs,
      hapticFeedback: () async {},
    );
    final _RecordingFlutterTts plugin = _RecordingFlutterTts();
    int hapticCalls = 0;
    final TtsService service = TtsService(
      settings: settings,
      tts: plugin,
      hapticFeedback: () async {
        hapticCalls++;
      },
    );

    for (int rate = 0; rate < AppSettings.ttsRates.length; rate++) {
      settings.setRate(rate);
      settings.setLang(rate.isEven ? 'en' : 'ar');
      await service.speak('Test $rate');
      expect(plugin.speechRates.last, AppSettings.ttsRates[rate]);
      expect(plugin.languages.last, rate.isEven ? 'en-US' : 'ar-EG');
    }
    expect(hapticCalls, AppSettings.ttsRates.length);

    settings.setVibe(false);
    await service.speak('No haptic');
    expect(hapticCalls, AppSettings.ttsRates.length);

    service.dispose();
    settings.dispose();
  });

  testWidgets('GuidePath applies persisted size and high-contrast theme',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'guidepath_current_user': jsonEncode({
        'id': 'settings-test-user',
        'name': 'Settings Tester',
        'email': 'settings@example.test',
      }),
      'size': 'xl',
      'contrast': true,
      'darkMode': true,
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final AppSettings settings = AppSettings(
      prefs,
      hapticFeedback: () async {},
    );
    await _pumpGuidePath(
      tester,
      settings: settings,
      tts: _RecordingFlutterTts(),
    );

    MaterialApp app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme, AppTheme.highContrast);
    expect(app.darkTheme, AppTheme.highContrastDark);
    expect(app.themeMode, ThemeMode.dark);
    expect(
      MediaQuery.textScalerOf(tester.element(find.byType(Scaffold))).scale(1),
      1.2,
    );

    settings.setSize('standard');
    settings.setContrast(false);
    settings.setDarkMode(false);
    await tester.pumpAndSettle();
    app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme, AppTheme.light);
    expect(app.themeMode, ThemeMode.light);
    expect(
      MediaQuery.textScalerOf(tester.element(find.byType(Scaffold))).scale(1),
      0.875,
    );
    expect(prefs.getString('size'), 'standard');
    expect(prefs.getBool('contrast'), isFalse);
    expect(prefs.getBool('darkMode'), isFalse);

    final AppSettings restored = AppSettings(
      prefs,
      hapticFeedback: () async {},
    );
    expect(restored.size, 'standard');
    expect(restored.contrast, isFalse);
    expect(restored.darkMode, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    settings.dispose();
    restored.dispose();
  });

  group('corrupted stored settings', () {
    test('unsupported or wrongly typed values fall back to safe defaults',
        () async {
      SharedPreferences.setMockInitialValues({
        'rate': 99,
        'lang': 'fr',
        'size': 'huge',
        'contrast': 'yes',
        'darkMode': 1,
      });
      final SharedPreferences prefs = await SharedPreferences.getInstance();

      final AppSettings settings =
          AppSettings(prefs, hapticFeedback: () async {});

      expect(settings.rate, 4);
      expect(settings.lang, 'en');
      expect(settings.size, 'large');
      expect(settings.contrast, isFalse);
      expect(settings.darkMode, isFalse);
      expect(settings.vibe, isTrue);
      expect(AppSettings.textScales[settings.size], isNotNull);
      settings.dispose();
    });

    test('resetToDefaults restores all preferences including autoRead',
        () async {
      SharedPreferences.setMockInitialValues({
        'rate': 4,
        'lang': 'ar',
        'size': 'xl',
        'contrast': true,
        'darkMode': true,
        'vibe': false,
        'autoRead': false,
      });
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final AppSettings settings =
          AppSettings(prefs, hapticFeedback: () async {});

      settings.resetToDefaults();
      expect(settings.rate, AppSettings.defaultRate);
      expect(settings.lang, AppSettings.defaultLang);
      expect(settings.size, AppSettings.defaultSize);
      expect(settings.contrast, AppSettings.defaultContrast);
      expect(settings.darkMode, AppSettings.defaultDarkMode);
      expect(settings.vibe, AppSettings.defaultVibe);
      expect(settings.autoRead, isTrue);
      expect(prefs.getBool('autoRead'), isTrue);
      settings.dispose();
    });

    test('setters ignore unsupported language and size values', () async {
      SharedPreferences.setMockInitialValues({});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final AppSettings settings =
          AppSettings(prefs, hapticFeedback: () async {});

      settings.setLang('fr');
      settings.setSize('huge');

      expect(settings.lang, 'en');
      expect(settings.size, 'large');
      expect(prefs.getString('lang'), isNull);
      settings.dispose();
    });

    testWidgets('Reset to Defaults confirms before restoring defaults',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'rate': 4,
        'autoRead': false,
        'contrast': true,
      });
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final AppSettings settings =
          AppSettings(prefs, hapticFeedback: () async {});
      await _pumpSettings(
        tester,
        settings: settings,
        tts: _RecordingFlutterTts(),
      );

      final Finder scrollable = find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('Reset to Defaults'),
        250,
        scrollable: scrollable,
      );
      await tester.tap(find.text('Reset to Defaults'));
      await tester.pumpAndSettle();

      expect(find.text('Reset settings to defaults?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(settings.rate, 4);
      expect(settings.autoRead, isFalse);

      await tester.tap(find.text('Reset to Defaults'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();

      expect(settings.rate, AppSettings.defaultRate);
      expect(settings.autoRead, isTrue);
      expect(settings.contrast, isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      settings.dispose();
    });
  });
}
