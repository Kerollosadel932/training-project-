import 'dart:typed_data';

import '../data/models/ocr_result.dart';
import 'ocr_service_io.dart'
    if (dart.library.js_interop) 'ocr_service_web.dart';

abstract class OcrService {
  /// Extracts printed English text from [imageBytes].
  /// OCR is English-only; Arabic OCR is intentionally not supported.
  Future<OcrResult> recognizeText(
    Uint8List imageBytes, {
    String languageCode = 'en',
  });
}

OcrService createOcrService() => createPlatformOcrService();
