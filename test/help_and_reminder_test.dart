import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:guidepath/core/app_services.dart';
import 'package:guidepath/data/models/medicine.dart';
import 'package:guidepath/screens/help/help_screen.dart';
import 'package:guidepath/screens/medicine/medicine_reminder_screen.dart';
import 'package:guidepath/services/tts_service.dart';
import 'package:guidepath/widgets/pill_back_button.dart';
import 'package:settings_screen/main.dart' show AppSettings;
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_medicine_repository.dart';

class _TestFlutterTts extends FlutterTts {
  int stopCalls = 0;
  final List<String> spoken = <String>[];
  bool _hold = false;
  Completer<void>? _pendingSpeak;

  void holdSpeech() {
    _hold = true;
  }

  void releaseSpeech() {
    _hold = false;
    if (_pendingSpeak != null && !_pendingSpeak!.isCompleted) {
      _pendingSpeak!.complete();
    }
  }

  @override
  Future<dynamic> stop() async {
    stopCalls++;
    if (_pendingSpeak != null && !_pendingSpeak!.isCompleted) {
      _hold = false;
      _pendingSpeak!.complete();
    }
    return 1;
  }

  @override
  Future<dynamic> setLanguage(String language) async => 1;

  @override
  Future<dynamic> setSpeechRate(double rate) async => 1;

  @override
  Future<dynamic> awaitSpeakCompletion(bool awaitCompletion) async => 1;

  @override
  Future<dynamic> speak(String text, {bool focus = false}) async {
    spoken.add(text);
    if (_hold) {
      _pendingSpeak = Completer<void>();
      await _pendingSpeak!.future;
    }
    return 1;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppSettings settings;
  late _TestFlutterTts flutterTts;
  late TtsService tts;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = AppSettings(
      await SharedPreferences.getInstance(),
      hapticFeedback: () async {},
    );
    flutterTts = _TestFlutterTts();
    tts = TtsService(
      settings: settings,
      tts: flutterTts,
      hapticFeedback: () async {},
    );
  });

  tearDown(() {
    flutterTts.releaseSpeech();
    tts.dispose();
    settings.dispose();
  });

  testWidgets('HelpScreen stops TTS when tapping Back during playback',
      (WidgetTester tester) async {
    flutterTts.holdSpeech();
    await tester.pumpWidget(
      AppScope(
        services: AppServices(tts: tts, settings: settings),
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => const HelpScreen()),
                ),
                child: const Text('Open Help'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Help'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Listen to full guide'));
    await tester.pump();
    expect(tts.state.value, TtsPlaybackState.playing);

    await tester.tap(find.byType(PillBackButton));
    await tester.pumpAndSettle();

    expect(flutterTts.stopCalls, greaterThanOrEqualTo(1));
    expect(tts.state.value, TtsPlaybackState.stopped);
    expect(find.text('Open Help'), findsOneWidget);
  });

  testWidgets(
      'MedicineReminderScreen shows PillBackButton and stops TTS on Back',
      (WidgetTester tester) async {
    final Medicine med = Medicine(
      id: 'med-1',
      name: 'Vitamin D',
      dose: '1000 IU',
      frequency: MedicineFrequency.onceDaily,
      hour: 9,
      minute: 0,
      addedAt: DateTime(2026, 1, 1),
    );
    final FakeMedicineRepository repo =
        FakeMedicineRepository(medicines: [med]);

    await tester.pumpWidget(
      AppScope(
        services: AppServices(
          tts: tts,
          settings: settings,
          medicineRepository: repo,
        ),
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => MedicineReminderScreen(medicineId: med.id),
                  ),
                ),
                child: const Text('Open Reminder'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Reminder'));
    await tester.pumpAndSettle();

    expect(find.byType(PillBackButton), findsOneWidget);
    expect(find.text('Vitamin D'), findsOneWidget);

    await tester.tap(find.byType(PillBackButton));
    await tester.pumpAndSettle();

    expect(flutterTts.stopCalls, greaterThanOrEqualTo(1));
    expect(find.text('Open Reminder'), findsOneWidget);
  });
}
