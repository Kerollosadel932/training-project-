import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import '../data/models/ocr_result.dart';
import 'ocr_service.dart';

OcrService createPlatformOcrService() => _WebOcrService();

@JS('Tesseract.recognize')
external JSPromise<JSObject> _tesseractRecognize(
  JSString imageDataUrl,
  JSString lang,
);

class _WebOcrService implements OcrService {
  @override
  Future<OcrResult> recognizeText(
    Uint8List imageBytes, {
    String languageCode = 'en',
  }) async {
    if (!globalContext.has('Tesseract')) {
      return const OcrResult(
        lines: [],
        isSupported: false,
        errorMessage:
            'Web OCR engine (Tesseract.js) is not loaded. Check your internet connection or use an Android device for offline ML Kit OCR.',
      );
    }

    try {
      final String dataUrl =
          'data:image/jpeg;base64,${base64Encode(imageBytes)}';
      final String tessLang = languageCode == 'ar' ? 'ara+eng' : 'eng';
      final JSObject result =
          await _tesseractRecognize(dataUrl.toJS, tessLang.toJS).toDart;
      final JSObject? data = result['data'] as JSObject?;
      final JSAny? textVal = data?['text'];
      final String rawText = (textVal as JSString?)?.toDart ?? '';
      final List<String> lines = rawText
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toList();

      return OcrResult(lines: lines, isSupported: true);
    } catch (e) {
      return OcrResult(
        lines: const [],
        isSupported: true,
        errorMessage: 'Web text recognition failed: $e',
      );
    }
  }
}
