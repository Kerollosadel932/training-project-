import 'dart:io';
import 'dart:typed_data';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../data/models/ocr_result.dart';
import 'ocr_service.dart';

OcrService createPlatformOcrService() => _MobileOcrService();

class _MobileOcrService implements OcrService {
  @override
  Future<OcrResult> recognizeText(
    Uint8List imageBytes, {
    String languageCode = 'en',
  }) async {
    Directory? tempDir;
    final TextRecognizer recognizer = TextRecognizer();
    try {
      tempDir = await Directory.systemTemp.createTemp('guidepath_ocr_');
      final File imageFile = File('${tempDir.path}/capture.jpg');
      await imageFile.writeAsBytes(imageBytes, flush: true);

      final InputImage inputImage = InputImage.fromFilePath(imageFile.path);
      final RecognizedText recognized = await recognizer.processImage(inputImage);
      final List<String> lines = recognized.blocks
          .expand((block) => block.lines)
          .map((line) => line.text.trim())
          .where((text) => text.isNotEmpty)
          .toList();

      return OcrResult(lines: lines, isSupported: true);
    } catch (e) {
      return OcrResult(
        lines: const [],
        isSupported: false,
        errorMessage: 'Text recognition failed on this device: $e',
      );
    } finally {
      await recognizer.close();
      try {
        if (tempDir != null && await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      } catch (_) {}
    }
  }
}
