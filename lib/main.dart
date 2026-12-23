import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:settings_screen/main.dart' show AppSettings;
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/app_services.dart';
import 'data/repositories/firebase_auth_repository.dart';
import 'firebase_options.dart';
import 'services/tts_service.dart';
import 'services/vision_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final AppSettings settings = AppSettings(prefs);
  final AppServices services = AppServices(
    tts: TtsService(settings: settings),
    auth: FirebaseAuthRepository(),
    vision: ConfigurableVisionService(
      tokenProvider: () async =>
          FirebaseAuth.instance.currentUser?.getIdToken(),
    ),
    settings: settings,
  );
  runApp(GuidePathApp(settings: settings, services: services));
}
