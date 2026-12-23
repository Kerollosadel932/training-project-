import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import '../data/models/ocr_result.dart';
import 'ocr_service.dart';
import 'ocr_image_format.dart';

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
    if (imageBytes.isEmpty) {
      return const OcrResult(
        lines: [],
        isSupported: true,
        errorMessage: 'The selected image is empty. Choose another image.',
      );
    }
    final String? mimeType = ocrImageMimeType(imageBytes);
    if (mimeType == null) {
      return const OcrResult(
        lines: [],
        isSupported: false,
        errorMessage:
            'This image format is not supported by Web OCR. Choose a JPEG, PNG, or WebP image.',
      );
    }
    if (!globalContext.has('Tesseract')) {
      return const OcrResult(
        lines: [],
        isSupported: false,
        errorMessage:
            'Web OCR (Tesseract.js) has not loaded yet. Check your connection and retry. Native mobile OCR supports Latin text; Arabic-script OCR is unavailable in this build.',
        isRetryable: true,
      );
    }

    try {
      final String dataUrl =
          'data:$mimeType;base64,${base64Encode(imageBytes)}';
      final String tessLang =
          languageCode.toLowerCase().startsWith('ar') ? 'ara+eng' : 'eng';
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
    } catch (_) {
      return const OcrResult(
        lines: [],
        isSupported: true,
        errorMessage:
            'Web text recognition failed. Check your connection and try again.',
        isRetryable: true,
      );
    }
  }
}
