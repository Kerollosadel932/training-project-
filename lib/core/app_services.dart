import 'package:flutter/widgets.dart';
import 'package:settings_screen/main.dart' show AppSettings;

import '../data/repositories/audio_library_repository.dart';
import '../data/repositories/auth_repository.dart';
import '../data/repositories/document_repository.dart';
import '../data/repositories/emergency_repository.dart';
import '../data/repositories/firebase_audio_library_repository.dart';
import '../data/repositories/firebase_medicine_repository.dart';
import '../data/repositories/medicine_repository.dart';
import '../data/repositories/places_repository.dart';
import '../services/emergency_service.dart';
import '../services/location_service.dart';
import '../services/ocr_service.dart';
import '../services/tts_service.dart';
import '../services/vision_service.dart';

class AppServices {
  AppServices({
    required this.tts,
    this.auth = const AuthRepository(),
    VisionService? vision,
    OcrService? ocr,
    EmergencyRepository? emergencyRepository,
    this.emergencyService = const EmergencyService(),
    DocumentRepository? documentRepository,
    MedicineRepository? medicineRepository,
    AudioLibraryRepository? audioLibraryRepository,
    PlacesRepository? places,
    LocationService? location,
    this.settings,
  })  : documentRepository = documentRepository ?? DocumentRepository(),
        emergencyRepository = emergencyRepository ?? EmergencyRepository(),
        vision = vision ?? ConfigurableVisionService(),
        places = places ?? OverpassPlacesRepository(),
        location = location ?? const GeolocatorLocationService(),
        ocr = ocr ?? createOcrService(),
        medicineRepository = medicineRepository ?? FirebaseMedicineRepository(),
        audioLibraryRepository =
            audioLibraryRepository ?? FirebaseAudioLibraryRepository();

  final TtsService tts;
  final AuthService auth;
  final VisionService vision;
  final OcrService ocr;
  final EmergencyRepository emergencyRepository;
  final EmergencyService emergencyService;
  final DocumentRepository documentRepository;
  final MedicineRepository medicineRepository;
  final AudioLibraryRepository audioLibraryRepository;
  final PlacesRepository places;
  final LocationService location;
  AppSettings? settings;

  /// Tracks whether the launch welcome and safety notice have been spoken in
  /// the current app session so they play once per launch.
  bool launchAnnouncementSpoken = false;

  /// Binds all user-scoped repositories to the authenticated user [uid].
  Future<void> bindUser(String? uid) async {
    await Future.wait<void>([
      documentRepository.bindUser(uid),
      emergencyRepository.bindUser(uid),
      medicineRepository.bindUser(uid),
      audioLibraryRepository.bindUser(uid),
    ]);
  }

  /// Clears active user listeners and cached user-scoped state on sign-out.
  Future<void> clearUser() async {
    await Future.wait<void>([
      documentRepository.clearUser(),
      emergencyRepository.clearUser(),
      medicineRepository.clearUser(),
      audioLibraryRepository.clearUser(),
    ]);
  }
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
