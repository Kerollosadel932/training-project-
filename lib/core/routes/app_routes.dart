import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:settings_screen/main.dart' show AppSettings, SettingsScreen;

import '../../screens/audio/audio_book_player_screen.dart';
import '../../screens/audio/audio_browse_screen.dart';
import '../../screens/audio/audio_library_screen.dart';
import '../../screens/auth/auth_screen.dart';
import '../../screens/auth/forgot_password_screen.dart';
import '../../screens/documents/document_detail_screen.dart';
import '../../screens/documents/document_manager_screen.dart';
import '../../screens/emergency/emergency_screen.dart';
import '../../screens/help/help_screen.dart';
import '../../screens/home/home_screen.dart';
import '../../screens/medicine/add_edit_medicine_screen.dart';
import '../../screens/medicine/medicine_details_screen.dart';
import '../../screens/medicine/medicine_organizer_screen.dart';
import '../../screens/medicine/medicine_reminder_screen.dart';
import '../../screens/places/places_screen.dart';
import '../../screens/scene/scene_capture_screen.dart';
import '../../screens/scene/scene_description_screen.dart';
import '../../screens/splash/splash_screen.dart';
import '../../screens/text_reader/text_capture_screen.dart';
import '../../screens/text_reader/text_result_screen.dart';
import '../../widgets/app_nav_bar.dart';

class AppRoutes {
  const AppRoutes._();

  static const String splash = '/';
  static const String auth = '/auth';
  static const String forgotPassword = '/forgot-password';
  static const String home = '/home';
  static const String sceneCapture = '/scene-capture';
  static const String sceneDescription = '/scene-description';
  static const String textCapture = '/text-capture';
  static const String textResult = '/text-result';
  static const String emergency = '/emergency';
  static const String documents = '/documents';
  static const String documentDetail = '/document-detail';
  static const String settings = '/settings';
  static const String help = '/help';
  static const String medicineOrganizer = '/medicine-organizer';
  static const String addMedicine = '/add-medicine';
  static const String medicineDetails = '/medicine-details';
  static const String medicineReminder = '/medicine-reminder';
  static const String audioLibrary = '/audio-library';
  static const String audioBrowse = '/audio-browse';
  static const String audioPlayer = '/audio-player';
  static const String places = '/places';

  static Map<String, WidgetBuilder> get routes => buildRoutes();

  static Map<String, WidgetBuilder> buildRoutes([
    AppSettings? appSettings,
    WidgetBuilder? fallbackSettingsBuilder,
  ]) =>
      {
        splash: (_) => const SplashScreen(),
        auth: (_) => const AuthScreen(),
        forgotPassword: (_) => const ForgotPasswordScreen(),
        home: (_) => const HomeScreen(),
        sceneCapture: (_) => const SceneCaptureScreen(),
        sceneDescription: (context) => SceneDescriptionScreen(
              imageBytes:
                  ModalRoute.of(context)?.settings.arguments as Uint8List?,
            ),
        textCapture: (_) => const TextCaptureScreen(),
        textResult: (context) => TextResultScreen(
              imageBytes:
                  ModalRoute.of(context)?.settings.arguments as Uint8List?,
            ),
        emergency: (_) => const EmergencyScreen(),
        documents: (_) => const DocumentManagerScreen(),
        documentDetail: (context) => DocumentDetailScreen(
              documentId:
                  ModalRoute.of(context)?.settings.arguments as String?,
            ),
        settings: appSettings != null
            ? (_) => SettingsScreen(
                  settings: appSettings,
                  bottomNavigationBar:
                      const AppNavBar(currentTab: AppNavTab.settings),
                )
            : (fallbackSettingsBuilder ?? (_) => const SizedBox.shrink()),
        help: (_) => const HelpScreen(),
        medicineOrganizer: (_) => const MedicineOrganizerScreen(),
        addMedicine: (context) => AddEditMedicineScreen(
              medicineId:
                  ModalRoute.of(context)?.settings.arguments as String?,
            ),
        medicineDetails: (context) => MedicineDetailsScreen(
              medicineId:
                  ModalRoute.of(context)?.settings.arguments as String?,
            ),
        medicineReminder: (context) => MedicineReminderScreen(
              medicineId:
                  ModalRoute.of(context)?.settings.arguments as String?,
            ),
        audioLibrary: (_) => const AudioLibraryScreen(),
        audioBrowse: (context) => AudioBrowseScreen(
              args: ModalRoute.of(context)?.settings.arguments
                  as AudioBrowseArgs?,
            ),
        places: (_) => const PlacesScreen(),
        audioPlayer: (context) => AudioBookPlayerScreen(
              bookId: ModalRoute.of(context)?.settings.arguments as String?,
            ),
      };
}
