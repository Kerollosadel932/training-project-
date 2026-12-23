# Change log – completion pass

None of the Dart changes below have been compiled or tested by Flutter (no Flutter SDK was available
to the assistant). See README "Tests and verification" for exactly what was and was not run.

## Created
- lib/screens/places/places_screen.dart
- lib/services/location_service.dart
- test/places_repository_test.dart, test/places_screen_test.dart, test/helpers/fake_places.dart
- backend/vision-proxy/{server.mjs, firebase_token.mjs, package.json, README.md, .env.example, test/proxy.test.mjs}
- CHANGES_LOG.md

## Modified
- lib/data/models/place.dart, lib/data/repositories/places_repository.dart (real Overpass data, replaces mock)
- lib/widgets/place_card.dart, lib/core/app_services.dart, lib/core/routes/app_routes.dart
- lib/core/constants/app_strings.dart, lib/screens/home/home_screen.dart (Places card)
- lib/services/vision_service.dart, lib/data/models/scene_description_result.dart,
  lib/screens/scene/scene_description_screen.dart, lib/main.dart (typed failures, timeout/network/invalid-response, Bearer ID token)
- lib/screens/emergency/emergency_screen.dart (input length limits matching Firestore rules)
- test/vision_service_test.dart (11 added tests)
- android/app/src/main/AndroidManifest.xml (INTERNET, location, queries for https/sms)
- ios/Runner/Info.plist (NSLocationWhenInUseUsageDescription)
- pubspec.yaml (+geolocator, -firebase_storage), firestore.rules (pruned), storage.rules (deny all)
- README.md, .gitignore

## Deleted
- lib/data/mock/mock_places.dart (replaced by the real implementation)

## Not touched (noted)
- Empty stray files `mm`, `kk`; stray `analyze.txt`; nested duplicate project folder and older outer README.


# Second pass (validation and remaining features)

## Verified this pass
- Every Dart file parses with Dart 3.14.4; `dart analyze --fatal-infos` is clean on the pure-Dart files changed.
- Logic tests run on the Dart VM under a shim: vision 21/21, places repository 17/17, medicine model 9/9, emergency service 3/3.
- Vision proxy: 12/12 Node tests; Firebase token verification confirmed against a real X.509 certificate.
- Android Gradle 9.5.0 / AGP 9.3.1 / Kotlin 2.4.20 / Java 17 match Flutter stable's own templates (read from Flutter's source).
- Camera, OCR, Documents, Audio, Emergency repositories, SOS and Firestore rules were read against actual code paths: no defects
  in Camera lifecycle/permissions, OCR language handling (Arabic clearly unsupported on mobile), Documents or UID isolation.

## Defects found and fixed
- Medicine: dose status never reset (a daily medicine stayed "Taken"/"Skipped" forever and "Today" never aged). Added
  `statusDate`/`lastTakenAt`, `Medicine.rolledOver`, and an injectable clock in `LocalMedicineRepository`.
- Medicine: UI implied reminders without saying the app sends no notifications. Wording corrected.
- Emergency: SOS text body was encoded with `+` for spaces, which Android SMS apps show literally. Now `%20`.
- Settings: unsupported stored language/size/rate values could crash text scaling. Values are validated; setters reject bad values.
- Audio: sample/bundled content is now labeled in the Audio Library.
- Vision proxy: unbounded rate-limit map is now pruned.

## Files changed in this pass
- lib/data/models/medicine.dart, lib/data/repositories/medicine_repository.dart
- lib/screens/medicine/medicine_organizer_screen.dart, lib/screens/audio/audio_library_screen.dart
- lib/core/constants/app_strings.dart, lib/services/emergency_service.dart, settings_screen/lib/main.dart
- backend/vision-proxy/server.mjs, backend/vision-proxy/test/proxy.test.mjs
- test/medicine_repository_test.dart (injected clock, 2 new tests), test/settings_test.dart (2 new)
- NEW: test/medicine_model_test.dart, test/emergency_service_test.dart
- README.md, CHANGES_LOG.md

## Not changed, on purpose
- Medicine single time/status per medicine (multi-dose scheduling is a larger model change not required by the original spec).
- Legacy medicine records saved before this change have no date and keep their stored status until next acted on.
- `com.google.gms.google-services` 4.3.15 left as is (cannot verify a newer version here).
