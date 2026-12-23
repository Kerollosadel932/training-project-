import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:guidepath/core/app_services.dart';
import 'package:guidepath/data/models/ocr_result.dart';
import 'package:guidepath/screens/text_reader/text_result_screen.dart';
import 'package:guidepath/services/ocr_service.dart';
import 'package:guidepath/services/ocr_service_io.dart';
import 'package:guidepath/services/ocr_image_format.dart';
import 'package:guidepath/services/tts_service.dart';
import 'package:settings_screen/main.dart' show AppSettings;
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRecognitionEngine implements OcrRecognitionEngine {
  _FakeRecognitionEngine(this.recognize);

  final Future<List<String>> Function(String imagePath) recognize;
  bool closed = false;

  @override
  Future<List<String>> recognizeFile(String imagePath) => recognize(imagePath);

  @override
  Future<void> close() async => closed = true;
}

class _FakeOcrService implements OcrService {
  _FakeOcrService(this.resultOrThrow);

  final Future<OcrResult> Function(Uint8List bytes, String languageCode)
      resultOrThrow;
  String? lastLanguage;
  Uint8List? lastImageBytes;

  @override
  Future<OcrResult> recognizeText(
    Uint8List imageBytes, {
    String languageCode = 'en',
  }) {
    lastLanguage = languageCode;
    lastImageBytes = Uint8List.fromList(imageBytes);
    return resultOrThrow(imageBytes, languageCode);
  }
}

class _RecordingTtsService extends TtsService {
  _RecordingTtsService({required super.settings}) : super(tts: FlutterTts());

  final List<List<String>> spokenLines = [];

  @override
  Future<void> speakLines(List<String> lines, {int startIndex = 0}) async {
    spokenLines.add(List<String>.from(lines));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('OCR image MIME detection', () {
    test('detects JPEG, PNG, and WebP signatures', () {
      expect(
        ocrImageMimeType(Uint8List.fromList([0xff, 0xd8, 0xff, 0x00])),
        'image/jpeg',
      );
      expect(
        ocrImageMimeType(Uint8List.fromList(
            [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])),
        'image/png',
      );
      expect(
        ocrImageMimeType(Uint8List.fromList(
            [0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50])),
        'image/webp',
      );
    });

    test('rejects empty and unrecognized image bytes', () {
      expect(ocrImageMimeType(Uint8List(0)), isNull);
      expect(ocrImageMimeType(Uint8List.fromList([1, 2, 3])), isNull);
      expect(
        ocrImageMimeType(Uint8List.fromList([0xff, 0xd8])),
        isNull,
      );
    });
  });

  group('MobileOcrService', () {
    test('rejects an empty image without invoking the recognizer', () async {
      bool invoked = false;
      final MobileOcrService service = MobileOcrService(
        engineFactory: () => _FakeRecognitionEngine((_) async {
          invoked = true;
          return [];
        }),
      );

      final OcrResult result = await service.recognizeText(Uint8List(0));

      expect(result.hasText, isFalse);
      expect(result.errorMessage, contains('selected image is empty'));
      expect(result.isRetryable, isFalse);
      expect(invoked, isFalse);
    });

    test('recognizes text from a temporary image and closes the engine',
        () async {
      final Uint8List imageBytes = Uint8List.fromList([1, 2, 3]);
      late _FakeRecognitionEngine engine;
      final MobileOcrService service = MobileOcrService(
        engineFactory: () => engine = _FakeRecognitionEngine((path) async {
          expect(await File(path).readAsBytes(), imageBytes);
          return ['  First line ', '', 'Second line'];
        }),
      );

      final OcrResult result = await service.recognizeText(imageBytes);

      expect(result.isSupported, isTrue);
      expect(result.lines, ['First line', 'Second line']);
      expect(engine.closed, isTrue);
    });

    test('returns an empty result when the recognizer finds no text', () async {
      final MobileOcrService service = MobileOcrService(
        engineFactory: () => _FakeRecognitionEngine((_) async => []),
      );

      final OcrResult result =
          await service.recognizeText(Uint8List.fromList([4, 5]));

      expect(result.isSupported, isTrue);
      expect(result.hasText, isFalse);
      expect(result.errorMessage, isNull);
    });

    test('returns a safe error when native recognition fails', () async {
      final MobileOcrService service = MobileOcrService(
        engineFactory: () => _FakeRecognitionEngine((_) async {
          throw StateError('native plugin failure');
        }),
      );

      final OcrResult result =
          await service.recognizeText(Uint8List.fromList([6, 7]));

      expect(result.isSupported, isTrue);
      expect(result.hasText, isFalse);
      expect(result.errorMessage, contains('Text recognition failed'));
      expect(result.errorMessage, isNot(contains('native plugin failure')));
    });

    test('explains native Arabic limitation without invoking Latin OCR',
        () async {
      bool invoked = false;
      final MobileOcrService service = MobileOcrService(
        engineFactory: () => _FakeRecognitionEngine((_) async {
          invoked = true;
          return [];
        }),
      );

      final OcrResult result = await service.recognizeText(
        Uint8List.fromList([8, 9]),
        languageCode: 'ar',
      );

      expect(result.isSupported, isFalse);
      expect(result.errorMessage, contains('Arabic OCR is not supported'));
      expect(invoked, isFalse);
    });
  });

  group('TextResultScreen', () {
    late AppSettings settings;
    late _RecordingTtsService tts;

    Future<void> pumpScreen(WidgetTester tester, _FakeOcrService ocr,
        {bool settle = true}) async {
      SharedPreferences.setMockInitialValues({'lang': 'ar', 'rate': 3});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      settings = AppSettings(prefs);
      tts = _RecordingTtsService(settings: settings);
      final AppServices services =
          AppServices(tts: tts, ocr: ocr, settings: settings);
      await tester.pumpWidget(
        AppScope(
          services: services,
          child: MaterialApp(
            home: TextResultScreen(imageBytes: Uint8List.fromList([1, 2, 3])),
          ),
        ),
      );
      if (settle) await tester.pumpAndSettle();
    }

    tearDown(() {
      tts.dispose();
      settings.dispose();
    });

    testWidgets(
        'shows recognized lines using English-only OCR even if Arabic TTS is selected',
        (WidgetTester tester) async {
      final _FakeOcrService ocr =
          _FakeOcrService((_, __) async => const OcrResult(
                lines: ['Recognized heading', 'Recognized body'],
                isSupported: true,
              ));

      await pumpScreen(tester, ocr);

      expect(find.text('Recognized heading'), findsOneWidget);
      expect(find.text('Recognized body'), findsOneWidget);
      expect(ocr.lastLanguage, 'en');
      expect(ocr.lastImageBytes, [1, 2, 3]);
      expect(tts.spokenLines, [
        ['Recognized heading', 'Recognized body'],
      ]);
    });

    testWidgets('shows a clear empty-result state',
        (WidgetTester tester) async {
      final _FakeOcrService ocr = _FakeOcrService(
          (_, __) async => const OcrResult(lines: [], isSupported: true));

      await pumpScreen(tester, ocr);

      expect(find.text('No text found'), findsOneWidget);
      expect(tts.spokenLines, [
        ['No text found.'],
      ]);
    });

    testWidgets('shows service failures without remaining in a loading state',
        (WidgetTester tester) async {
      int attempts = 0;
      final _FakeOcrService ocr = _FakeOcrService((_, __) async {
        attempts++;
        throw StateError('test failure');
      });

      await pumpScreen(tester, ocr);

      expect(find.text('Analysis failed'), findsOneWidget);
      expect(find.text('Text recognition failed. Please try again.'),
          findsOneWidget);
      expect(attempts, 1);
      expect(tts.spokenLines, [
        ['Analysis failed.'],
      ]);
    });

    testWidgets('shows loading while recognition is pending',
        (WidgetTester tester) async {
      final Completer<OcrResult> result = Completer<OcrResult>();
      final _FakeOcrService ocr = _FakeOcrService((_, __) => result.future);

      await pumpScreen(tester, ocr, settle: false);
      await tester.pump();
      expect(find.text('Analyzing...'), findsOneWidget);
      expect(find.text('Running text recognition...'), findsOneWidget);

      result.complete(const OcrResult(lines: [], isSupported: true));
      await tester.pumpAndSettle();
      expect(find.text('No text found'), findsOneWidget);
    });

    testWidgets('retries recognition on the same image after an error',
        (WidgetTester tester) async {
      int attempts = 0;
      final _FakeOcrService ocr = _FakeOcrService((_, __) async {
        attempts++;
        if (attempts == 1) throw StateError('temporary OCR failure');
        return const OcrResult(lines: ['Recovered text'], isSupported: true);
      });

      await pumpScreen(tester, ocr);
      expect(find.text('Analysis failed'), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);
      expect(attempts, 1);

      await tester.tap(find.text('Try Again'));
      await tester.pumpAndSettle();

      expect(attempts, 2);
      expect(ocr.lastImageBytes, [1, 2, 3]);
      expect(find.text('Recovered text'), findsOneWidget);
      expect(tts.spokenLines, [
        ['Analysis failed.'],
        ['Recovered text'],
      ]);
    });

    testWidgets('displays recognized text even when Auto-read is disabled',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({'autoRead': false});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      settings = AppSettings(prefs);
      tts = _RecordingTtsService(settings: settings);
      final _FakeOcrService ocr = _FakeOcrService(
        (_, __) async => const OcrResult(
          lines: ['Exit door ahead'],
          isSupported: true,
        ),
      );
      final AppServices services =
          AppServices(tts: tts, ocr: ocr, settings: settings);

      await tester.pumpWidget(
        AppScope(
          services: services,
          child: MaterialApp(
            home: TextResultScreen(imageBytes: Uint8List.fromList([1, 2, 3])),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Exit door ahead'), findsOneWidget);
      expect(tts.spokenLines, isEmpty);
    });
  });
}
