import 'package:flutter/widgets.dart';
import 'package:settings_screen/main.dart' show AppSettings;

import '../data/repositories/audio_library_repository.dart';
import '../data/repositories/auth_repository.dart';
import '../data/repositories/document_repository.dart';
import '../data/repositories/emergency_repository.dart';
import '../data/repositories/medicine_repository.dart';
import '../services/emergency_service.dart';
import '../services/ocr_service.dart';
import '../services/tts_service.dart';
import '../services/vision_service.dart';

class AppServices {
  AppServices({
    required this.tts,
    this.auth = const AuthRepository(),
    VisionService? vision,
    OcrService? ocr,
    this.emergencyRepository = const EmergencyRepository(),
    this.emergencyService = const EmergencyService(),
    this.documentRepository = const DocumentRepository(),
    MedicineRepository? medicineRepository,
    AudioLibraryRepository? audioLibraryRepository,
    this.settings,
  })  : vision = vision ?? ConfigurableVisionService(),
        ocr = ocr ?? createOcrService(),
        medicineRepository = medicineRepository ?? MedicineRepository(),
        audioLibraryRepository =
            audioLibraryRepository ?? AudioLibraryRepository();

  final TtsService tts;
  final AuthService auth;
  final VisionService vision;
  final OcrService ocr;
  final EmergencyRepository emergencyRepository;
  final EmergencyService emergencyService;
  final DocumentRepository documentRepository;
  final MedicineRepository medicineRepository;
  final AudioLibraryRepository audioLibraryRepository;
  AppSettings? settings;
}

class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.services,
    required super.child,
  });

  final AppServices services;

  static AppServices of(BuildContext context) {
    final AppScope? scope =
        context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope found in widget tree');
    return scope!.services;
  }

  static AppServices? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AppScope>()?.services;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => services != oldWidget.services;
}
