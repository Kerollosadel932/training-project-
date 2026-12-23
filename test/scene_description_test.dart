import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:guidepath/core/app_services.dart';
import 'package:guidepath/screens/scene/scene_description_screen.dart';
import 'package:guidepath/services/tts_service.dart';
import 'package:guidepath/services/vision_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:settings_screen/main.dart' show AppSettings;
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingTtsService extends TtsService {
  _RecordingTtsService({required super.settings}) : super(tts: FlutterTts());

  String? spokenText;

  @override
  Future<void> speak(String text) async {
    spokenText = text;
  }

  @override
  Future<void> stop() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final Uint8List imageBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgR9awAAAABJRU5ErkJggg==',
  );

  testWidgets('shows mocked live response and reads it with configured TTS',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'lang': 'ar', 'rate': 3});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final AppSettings settings = AppSettings(prefs);
    final _RecordingTtsService tts = _RecordingTtsService(settings: settings);
    String? requestBody;
    final ConfigurableVisionService vision = ConfigurableVisionService(
      apiUrl: 'https://vision.example.test/describe',
      client: MockClient((http.Request request) async {
        requestBody = request.body;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': jsonEncode({
                    'description': 'A desk is in front of you.',
                    'items': ['desk', 'chair'],
                  }),
                },
              },
            ],
          }),
          200,
        );
      }),
    );
    await tester.pumpWidget(
      AppScope(
        services: AppServices(tts: tts, vision: vision, settings: settings),
        child: MaterialApp(
          home: SceneDescriptionScreen(imageBytes: imageBytes),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('A desk is in front of you.'), findsOneWidget);
    expect(find.text('desk'), findsOneWidget);
    expect(find.text('chair'), findsOneWidget);
    expect(requestBody, contains('Arabic'));
    expect(tts.spokenText, 'A desk is in front of you.');

    await tester.pumpWidget(const SizedBox.shrink());
    tts.dispose();
    settings.dispose();
  });

  testWidgets('retries the same captured image after a transient HTTP error',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final AppSettings settings = AppSettings(prefs);
    final _RecordingTtsService tts = _RecordingTtsService(settings: settings);
    int requestCount = 0;
    final ConfigurableVisionService vision = ConfigurableVisionService(
      apiUrl: 'https://vision.example.test/describe',
      client: MockClient((http.Request request) async {
        requestCount++;
        if (requestCount == 1) {
          return http.Response('temporary failure details', 503);
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': jsonEncode({
                    'description': 'A red door is ahead.',
                    'items': ['door'],
                  }),
                },
              },
            ],
          }),
          200,
        );
      }),
    );

    await tester.pumpWidget(
      AppScope(
        services: AppServices(tts: tts, vision: vision, settings: settings),
        child: MaterialApp(
          home: SceneDescriptionScreen(imageBytes: imageBytes),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(requestCount, 1);
    expect(find.textContaining('HTTP 503'), findsOneWidget);
    expect(find.text('Try Again'), findsOneWidget);

    await tester.tap(find.text('Try Again'));
    await tester.pumpAndSettle();

    expect(requestCount, 2);
    expect(find.text('A red door is ahead.'), findsOneWidget);
    expect(tts.spokenText, 'A red door is ahead.');

    await tester.pumpWidget(const SizedBox.shrink());
    tts.dispose();
    settings.dispose();
  });

  testWidgets('does not auto-read when Auto-read results is disabled',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'autoRead': false});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final AppSettings settings = AppSettings(prefs);
    final _RecordingTtsService tts = _RecordingTtsService(settings: settings);
    final ConfigurableVisionService vision = ConfigurableVisionService(
      apiUrl: 'https://vision.example.test/describe',
      client: MockClient((http.Request request) async {
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': jsonEncode({
                    'description': 'A bright hallway with a chair.',
                    'items': ['chair'],
                  }),
                },
              },
            ],
          }),
          200,
        );
      }),
    );

    await tester.pumpWidget(
      AppScope(
        services: AppServices(tts: tts, vision: vision, settings: settings),
        child: MaterialApp(
          home: SceneDescriptionScreen(imageBytes: imageBytes),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('A bright hallway with a chair.'), findsOneWidget);
    expect(tts.spokenText, isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    tts.dispose();
    settings.dispose();
  });
}
