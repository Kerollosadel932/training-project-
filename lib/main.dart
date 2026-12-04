import 'package:flutter/material.dart';
import 'package:settings_screen/main.dart' show AppSettings;
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/app_services.dart';
import 'services/tts_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final AppSettings settings = AppSettings(prefs);
  final AppServices services = AppServices(
    tts: TtsService(settings: settings),
    settings: settings,
  );
  runApp(GuidePathApp(settings: settings, services: services));
}
