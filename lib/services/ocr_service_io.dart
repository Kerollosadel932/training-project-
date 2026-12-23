import 'dart:io';
import 'dart:typed_data';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../data/models/ocr_result.dart';
import 'ocr_service.dart';

typedef OcrTempDirectoryFactory = Future<Directory> Function();

abstract interface class OcrRecognitionEngine {
  Future<List<String>> recognizeFile(String imagePath);
  Future<void> close();
}

class _MlKitOcrRecognitionEngine implements OcrRecognitionEngine {
  final TextRecognizer _recognizer =
      TextRecognizer(script: TextRecognitionScript.latin);

  @override
  Future<List<String>> recognizeFile(String imagePath) async {
    final RecognizedText recognized = await _recognizer.processImage(
      InputImage.fromFilePath(imagePath),
    );
    return recognized.blocks
        .expand((block) => block.lines)
        .map((line) => line.text.trim())
        .where((text) => text.isNotEmpty)
        .toList(growable: false);
  }

  @override
  Future<void> close() => _recognizer.close();
}

OcrService createPlatformOcrService() => MobileOcrService();

/// Native OCR adapter. The engine and temporary directory are injectable so
/// file handling and result/error behavior can be tested without native ML Kit.
class MobileOcrService implements OcrService {
  MobileOcrService({
    OcrRecognitionEngine Function()? engineFactory,
    OcrTempDirectoryFactory? tempDirectoryFactory,
  })  : _engineFactory = engineFactory ?? _MlKitOcrRecognitionEngine.new,
        _tempDirectoryFactory = tempDirectoryFactory ??
            (() => Directory.systemTemp.createTemp('guidepath_ocr_'));

  final OcrRecognitionEngine Function() _engineFactory;
  final OcrTempDirectoryFactory _tempDirectoryFactory;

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
    if (languageCode.toLowerCase().startsWith('ar')) {
      return const OcrResult(
        lines: [],
        isSupported: false,
        errorMessage:
            'Arabic OCR is not supported by the current Android/iOS OCR engine. Change the language to English or use the web version, which uses Tesseract Arabic and English models.',
      );
    }

    Directory? tempDir;
    OcrRecognitionEngine? engine;
    try {
      tempDir = await _tempDirectoryFactory();
      final File imageFile = File('${tempDir.path}/capture.image');
      await imageFile.writeAsBytes(imageBytes, flush: true);
      engine = _engineFactory();
      final List<String> lines = (await engine.recognizeFile(imageFile.path))
          .map((line) => line.trim())
          .where((text) => text.isNotEmpty)
          .toList(growable: false);

      return OcrResult(lines: lines, isSupported: true);
    } catch (_) {
      return const OcrResult(
        lines: [],
        isSupported: true,
        errorMessage: 'Text recognition failed. Check the image and try again.',
        isRetryable: true,
      );
    } finally {
      try {
        await engine?.close();
      } catch (_) {}
      try {
        if (tempDir != null && await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      } catch (_) {}
    }
  }
}
