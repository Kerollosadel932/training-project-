import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:guidepath/core/app_services.dart';
import 'package:guidepath/screens/help/help_screen.dart';
import 'package:guidepath/services/tts_service.dart';
import 'package:settings_screen/main.dart' show AppSettings;
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_audio_library_repository.dart';
import 'helpers/fake_document_repository.dart';
import 'helpers/fake_emergency_repository.dart';
import 'helpers/fake_medicine_repository.dart';

class _ControlledTtsService extends TtsService {
  _ControlledTtsService({required super.settings}) : super(tts: FlutterTts());

  final List<List<String>> requests = [];
  final List<Completer<void>> completions = [];
  int stopCalls = 0;
  bool failNextRequest = false;

  @override
  Future<void> speakLines(List<String> lines, {int startIndex = 0}) {
    requests.add(List<String>.of(lines));
    if (failNextRequest) {
      failNextRequest = false;
      return Future<void>.error(StateError('TTS unavailable'));
    }
    state.value = TtsPlaybackState.playing;
    final Completer<void> completion = Completer<void>();
    completions.add(completion);
    return completion.future;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    state.value = TtsPlaybackState.stopped;
  }
}

class _RecordingFlutterTts extends FlutterTts {
  final List<String> languages = [];
  final List<double> rates = [];
  final List<String> utterances = [];

  @override
  Future<dynamic> isLanguageAvailable(String language) async => true;

  @override
  Future<dynamic> stop() async {}

  @override
  Future<dynamic> setLanguage(String language) async {
    languages.add(language);
  }

  @override
  Future<dynamic> setSpeechRate(double rate) async {
    rates.add(rate);
  }

  @override
  Future<dynamic> awaitSpeakCompletion(bool awaitCompletion) async {}

  @override
  Future<dynamic> speak(String text, {bool focus = false}) async {
    utterances.add(text);
  }
}

Future<(AppSettings, _ControlledTtsService)> _pumpHelp(
  WidgetTester tester, {
  Map<String, Object> settingsValues = const {},
}) async {
  SharedPreferences.setMockInitialValues(settingsValues);
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final AppSettings settings = AppSettings(
    prefs,
    hapticFeedback: () async {},
  );
  final _ControlledTtsService tts = _ControlledTtsService(settings: settings);
  final AppServices services = AppServices(
    tts: tts,
    documentRepository: FakeDocumentRepository(),
    emergencyRepository: FakeEmergencyRepository(),
    medicineRepository: FakeMedicineRepository(),
    audioLibraryRepository: FakeAudioLibraryRepository(),
    settings: settings,
  );
  await tester.pumpWidget(
    AppScope(
      services: services,
      child: const MaterialApp(home: HelpScreen()),
    ),
  );
  addTearDown(settings.dispose);
  addTearDown(tts.dispose);
  return (settings, tts);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('all seven Help topics and their guidance are displayed',
      (WidgetTester tester) async {
    await _pumpHelp(tester);
    const List<(String, String)> topics = [
      (
        'Getting started',
        '1. Choose Describe Scene or Read Text from the SightPath home screen.'
      ),
      ('Describe a scene', '1. Open Describe Scene.'),
      ('Read text', '1. Open Read Text.'),
      ('Tips for good photos', '1. Use bright, even lighting when possible.'),
      (
        'Screen reader and settings tips',
        '1. All primary actions have clear accessibility labels for TalkBack and VoiceOver.'
      ),
      (
        'Common errors',
        '1. Camera permission denied: tap Open Settings to enable camera access, or choose an image from your device.'
      ),
      (
        'Limits and safety',
        '1. Descriptions and recognized results may be incomplete or incorrect. Do not use this application for safety decisions or navigation.'
      ),
    ];

    for (final (String title, String firstLine) in topics) {
      await tester.ensureVisible(find.text(title));
      expect(find.text(title), findsOneWidget);
      if (find.text(firstLine).evaluate().isEmpty) {
        await tester.tap(find.text(title));
        await tester.pumpAndSettle();
      }
      expect(find.text(firstLine), findsOneWidget, reason: title);
    }
  });

  testWidgets('full guide sends all seven topics and their lines in order',
      (WidgetTester tester) async {
    final (_, _ControlledTtsService tts) = await _pumpHelp(tester);
    await tester.tap(find.text('Listen to full guide'));
    await tester.pump();

    expect(tts.requests, hasLength(1));
    expect(tts.requests.single, [
      'Getting started',
      '1. Choose Describe Scene or Read Text from the SightPath home screen.',
      '2. Allow camera permission when prompted so the app can capture photos.',
      '3. Use Settings anytime to adjust speech rate, language, text size, Auto-read results, high contrast, or vibration.',
      'Describe a scene',
      '1. Open Describe Scene.',
      '2. Point the phone forward.',
      '3. Tap Capture and listen.',
      '4. Use Replay, Stop, Describe Again, or Home on the results screen.',
      'Read text',
      '1. Open Read Text.',
      '2. Hold steady above the printed English page.',
      '3. Tap Capture Text (English OCR only).',
      '4. Use Play, Pause, Resume, Stop, Replay from start, or Read Another.',
      'Tips for good photos',
      '1. Use bright, even lighting when possible.',
      '2. Keep the camera lens clean and hold steady for one second before tapping Capture.',
      '3. Turn on Flash in dim rooms if your device supports it.',
      'Screen reader and settings tips',
      '1. All primary actions have clear accessibility labels for TalkBack and VoiceOver.',
      '2. Open Settings to adjust 5 speech-rate levels, test voice, Auto-read results, text size, high contrast, dark mode, or vibration.',
      '3. Use Reset to Defaults in Settings if you want to restore all default options.',
      'Common errors',
      '1. Camera permission denied: tap Open Settings to enable camera access, or choose an image from your device.',
      '2. No text found: hold the camera steadier above clear printed English text in brighter light and try again.',
      '3. Analysis failed: check your internet connection and tap Try Again or return Home.',
      'Limits and safety',
      '1. Descriptions and recognized results may be incomplete or incorrect. Do not use this application for safety decisions or navigation.',
      '2. SightPath does not replace a white cane or guide dog.',
    ]);
    expect(find.text('Stop full guide'), findsOneWidget);

    await tester.tap(find.text('Stop full guide'));
    await tester.pump();
    expect(tts.stopCalls, 1);
    expect(find.text('Listen to full guide'), findsOneWidget);
  });

  testWidgets('section playback toggles to stop and can be stopped',
      (WidgetTester tester) async {
    final (_, _ControlledTtsService tts) = await _pumpHelp(tester);
    await tester.ensureVisible(find.text('Play this section'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play this section'));
    await tester.pump();
    expect(tts.requests.single, [
      'Describe a scene',
      '1. Open Describe Scene.',
      '2. Point the phone forward.',
      '3. Tap Capture and listen.',
      '4. Use Replay, Stop, Describe Again, or Home on the results screen.',
    ]);
    expect(find.text('Stop'), findsOneWidget);

    await tester.tap(find.text('Stop'));
    await tester.pump();
    expect(tts.stopCalls, 1);
    expect(find.text('Play this section'), findsOneWidget);
  });

  testWidgets('switching sections does not let old completion reset new state',
      (WidgetTester tester) async {
    final (_, _ControlledTtsService tts) = await _pumpHelp(tester);
    await tester.ensureVisible(find.text('Play this section'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play this section'));
    await tester.pump();

    await tester.ensureVisible(find.text('Read text'));
    await tester.tap(find.text('Read text'));
    await tester.pump();
    await tester.ensureVisible(find.text('Play this section'));
    await tester.tap(find.text('Play this section'));
    await tester.pump();
    expect(tts.requests, hasLength(2));

    tts.completions.first.complete();
    await tester.pump();
    expect(find.text('Stop'), findsOneWidget);
    expect(tts.state.value, TtsPlaybackState.playing);
  });

  testWidgets('TTS failure restores the play action without crashing',
      (WidgetTester tester) async {
    final (_, _ControlledTtsService tts) = await _pumpHelp(tester);
    tts.failNextRequest = true;
    await tester.ensureVisible(find.text('Play this section'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play this section'));
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Play this section'), findsOneWidget);
  });

  testWidgets('Help playback uses the selected TTS language and rate',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'lang': 'ar', 'rate': 4});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final AppSettings settings =
        AppSettings(prefs, hapticFeedback: () async {});
    final _RecordingFlutterTts plugin = _RecordingFlutterTts();
    final TtsService tts = TtsService(
      settings: settings,
      tts: plugin,
      hapticFeedback: () async {},
    );
    final AppServices services = AppServices(
      tts: tts,
      documentRepository: FakeDocumentRepository(),
      emergencyRepository: FakeEmergencyRepository(),
      medicineRepository: FakeMedicineRepository(),
      audioLibraryRepository: FakeAudioLibraryRepository(),
      settings: settings,
    );
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: const MaterialApp(home: HelpScreen()),
      ),
    );
    addTearDown(settings.dispose);
    addTearDown(tts.dispose);

    await tester.ensureVisible(find.text('Play this section'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play this section'));
    await tester.pumpAndSettle();
    expect(plugin.languages, ['ar-EG']);
    expect(plugin.rates, [AppSettings.ttsRates[4]]);
    expect(plugin.utterances, [
      'Describe a scene',
      '1. Open Describe Scene.',
      '2. Point the phone forward.',
      '3. Tap Capture and listen.',
      '4. Use Replay, Stop, Describe Again, or Home on the results screen.',
    ]);
  });
}
