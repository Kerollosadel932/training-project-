# GuidePath

GuidePath is an accessibility-focused Flutter application intended to help blind and low-vision users with common information tasks. It brings camera capture, text recognition, scene-description UI, emergency information, document organization, medicine schedules, spoken reading, and accessibility settings into one app.

The project combines Firebase Authentication and selected Firestore data with local, account-scoped Hive storage. Some features still use sample data or require additional configuration; their current status is listed below.

## Features and current status

| Feature | Current implementation | Status and limitations |
| --- | --- | --- |
| Authentication | Firebase email/password registration, login, logout, password reset, and a basic Firestore profile at `users/{uid}`. Protected routes check sign-in state. | Implemented in the production entry point. Live Firebase behavior requires valid project configuration. |
| Home and navigation | Requires Firebase email/password authentication (`Splash -> Auth -> Home`). All app features (Home, Describe Scene, Read Text, Settings, Help, Places, Documents, Medicine, Audio, Emergency) are protected by route guards; signing out immediately returns the user to Auth. Speaks welcome message and exact Phase 1 safety notice once per launch on Home. | Implemented and tested. |
| Camera and gallery | Camera capture and image-picker fallback feed images to Text Reader or Scene Description. Explains camera permission visually and by speech, offers Open Settings when denied, handles unavailable/error states with Try Again and Home, and speaks camera ready/captured/unavailable status. | Implemented in source and covered by fake-based tests. Physical-device behavior has not been verified. |
| OCR / Text Reader | **English-only OCR** on all platforms: native Android/iOS uses Google ML Kit Latin-script recognition; Web uses Tesseract.js with `'eng'` only. No Arabic OCR or Arabic OCR models are loaded. Displays recognized text at ≥ 22sp, respects Auto-read Results, and provides Play, Pause, Resume, Stop, Replay from start, Read Another, Home, and Back controls. | Implemented and tested with fakes. Web OCR needs network access for Tesseract.js CDN resources. Recognition accuracy on real images is not guaranteed. |
| Scene Description | The screen and `ConfigurableVisionService` send the captured photo to a server-side proxy (`backend/vision-proxy`) that holds the provider key. Displays description at ≥ 22sp, respects Auto-read Results, announces status, and provides Replay, Stop, Describe Again, Try Again, and Home controls. | **Not configured by default.** `VISION_API_URL` is empty until you deploy the proxy and supply its URL. Live descriptions have not been verified because no provider key or deployed proxy exists in this repository. |
| Documents | Document metadata is stored in Hive; page images are stored separately in the application’s local document storage on native platforms and in a local Hive image store on Web. Supports document/page create, rename, reorder, rotate, and delete. | Implemented as local persistence, scoped by Firebase UID. Firebase Storage is not used for Documents. |
| Medicine | Medicine records and dose states are stored in Hive per UID. Supports CRUD and taken, skipped, and snoozed states. | Implemented. Reminders are **in-app only**: the app does not schedule operating-system notifications or alarms, and the Medicine screen says so. A taken, skipped or snoozed state now returns to upcoming on the next calendar day, and "last taken" shows Today / Yesterday / the date. A medicine has one reminder time and one status; the "Twice daily" and "3 times" labels do not create separate per-dose schedules. |
| Audio | A bundled sample catalog supports browsing, favorites, chapter/line position, and progress. The player reads chapter text using text-to-speech. User-specific state is stored in Hive per UID. | This is sample text narrated by TTS, not playback of recorded audiobook files. |
| Settings | Speech rate (5 levels), speech language (English/Arabic TTS when voice is installed on device; OCR stays English-only), text size, high contrast, dark mode, Auto-read Results, vibration feedback, test voice button, and Reset to Defaults with confirmation dialog. Stored in SharedPreferences. | Implemented and tested. Preferences are shared on the device rather than separated by Firebase UID. Language selection configures speech output only. |
| Help | Seven accessible guidance topics covering Getting started, Describe Scene, Read Text (English-only), photo tips, screen reader & settings tips, common errors, and limits & safety, with full-guide and section TTS actions. | Implemented and tested. Speech output depends on the device/browser TTS engine and selected voice. |
| Places | The Places screen asks for location permission, queries OpenStreetMap through the public Overpass API (no API key, no billing), lists named pharmacies, hospitals, cafes, banks, libraries, transport stops and similar places nearest first, speaks a summary, and opens walking directions in the device's maps app or browser. | Implemented. Needs network access and location permission. Handles denied, permanently denied, services-off, timeout, network, rate-limit, server, invalid-response and empty states. Overpass is a community service with no uptime guarantee; OpenStreetMap data can be incomplete. Not verified on a physical device. |

## Technologies

- Flutter and Dart (the project requires Dart SDK `>=3.4.0 <4.0.0`).
- Firebase Core, Firebase Authentication, and Cloud Firestore.
- Hive / `hive_flutter` for local persistent data.
- SharedPreferences for app settings.
- `camera` and `image_picker` for camera and gallery input.
- `google_mlkit_text_recognition` for native Latin-script OCR.
- Tesseract.js from a CDN for Web OCR; its script, worker/runtime resources, and language data are external to the Flutter package dependencies.
- `flutter_tts` for speech output.
- `http` for the Scene Description proxy and the OpenStreetMap Overpass lookup.
- `geolocator` for device location (Android, iOS, Web).
- `url_launcher` for external walking-directions links and emergency `sms:` composition.
- `path_provider` for native document image storage.
- Node.js 20+ (no npm dependencies) for the optional `backend/vision-proxy` server.

Firebase Storage is not used: the `firebase_storage` dependency was removed, `storage.rules` denies all access, and Documents store images locally.

## Architecture and project structure

The app uses screens/widgets for presentation, services for platform and API integration, and repositories for data access. `AppServices` provides the repositories and services through `AppScope`, with repository/service injection available for tests.

```text
lib/
  app.dart                 App setup, routes, auth guard, theme and text scaling
  core/                    App services, routes, theme, constants, validators
  data/
    models/                Auth, document, emergency, medicine, audio, OCR models
    repositories/          Firebase and local persistence implementations
    mock/                  Sample Audio catalog data
  screens/                 Auth, Home, Camera, OCR, Scene, Documents, Medicine,
                           Audio, Places, Emergency, Settings and Help screens
  services/                Camera, OCR, Scene Description, Emergency and TTS
  widgets/                 Shared controls and feature widgets
settings_screen/           Local Settings package and AppSettings state
test/                      Unit and widget tests; includes fake services/repositories
integration_test/           Firebase emulator integration tests
backend/vision-proxy/       Optional Node 20+ proxy for Scene Description
android/, ios/, web/        Platform projects and Web entry point
firestore.rules             Local Firestore rules
storage.rules               Local Storage rules
firebase.json               Firebase CLI rule-file configuration
.firebaserc                 Default Firebase project selection
```

## Firebase and user data

The production entry point initializes Firebase using `lib/firebase_options.dart` and injects `FirebaseAuthRepository`. Firebase Authentication is used for email/password accounts. Basic profile data is stored at `users/{uid}` in Firestore. Emergency contacts and emergency medical information are also stored in owner-specific Firestore paths under `users/{uid}`.

Documents, Medicine, and Audio state use local Hive storage rather than Firestore:

- Each repository binds to the currently authenticated Firebase UID and validates it before reads and writes.
- Documents and Medicine use UID-specific Hive boxes. Document page images are stored separately from metadata; the native image files are under the app’s documents directory, while Web uses a local Hive image store.
- Audio’s catalog is bundled sample content; favorites, recent-item state, and listening position/progress are stored in UID-specific Hive state.
- Switching accounts detaches the previous user’s in-memory state; signing out clears active repository state. Persisted records remain in that account’s namespace.
- Settings are stored in SharedPreferences and are not UID-scoped.

`firestore.rules` allows only the signed-in owner to read or write `users/{uid}`, `users/{uid}/emergencyContacts/*` and `users/{uid}/meta/emergencyInfo`, validates field names, types and lengths (the Emergency form limits input to the same lengths), and denies everything else. Rules for collections the app does not use (medicines, documents, audio) were removed so those paths are denied. `storage.rules` denies all access. **Deploying is a manual step:** run `firebase deploy --only firestore:rules,storage` from the project root after `firebase login`. The presence of these files does not prove what is currently deployed in the Firebase Console. Do not put private service credentials in the Flutter client or commit secrets.

## Windows setup

Install Flutter for Windows and a supported development environment, then open PowerShell in the project directory. If Flutter is not on `PATH`, use the full path to `flutter.bat` as shown below.

```powershell
cd C:\path\to\training-project--main
C:\src\flutter\bin\flutter.bat doctor -v
C:\src\flutter\bin\flutter.bat pub get
C:\src\flutter\bin\flutter.bat run
```

The app’s Firebase setup uses the checked-in FlutterFire options and Android Google Services configuration. If using a different Firebase project, configure the Android, iOS, and Web app registrations and regenerate/update the platform options and Android configuration using the project’s Firebase setup process. Do not replace valid configuration with invented values. Firebase Auth and Firestore must be enabled for the configured project.

### Run on Web

```powershell
C:\src\flutter\bin\flutter.bat run -d chrome
```

Web camera access generally requires HTTPS or localhost and browser permission. Web OCR depends on external Tesseract.js resources being reachable.

### Android prerequisites

1. Install **Android Studio**. In *Settings > Languages & Frameworks > Android SDK* install the newest *Android SDK Platform*, *Android SDK Build-Tools*, *Android SDK Command-line Tools (latest)* and *Platform-Tools*.
2. Use a **JDK 17 or newer** (the JDK bundled with Android Studio works). Flutter's tooling requires at least 17.
3. Point Flutter at the SDK and accept licenses:

```powershell
C:\src\flutter\bin\flutter.bat config --android-sdk "$env:LOCALAPPDATA\Android\Sdk"
C:\src\flutter\bin\flutter.bat doctor --android-licenses
C:\src\flutter\bin\flutter.bat doctor -v
C:\src\flutter\bin\flutter.bat pub get
C:\src\flutter\bin\flutter.bat build apk --debug
C:\src\flutter\bin\flutter.bat build apk --release
```

The debug APK is written to `build\app\outputs\flutter-apk\app-debug.apk`, and the release APK is written to `build\app\outputs\flutter-apk\app-release.apk` (release distribution builds require an Android signing keystore configured in `android/`). The Gradle files (Gradle 9.5.0, Android Gradle Plugin 9.3.1, Kotlin 2.4.20, Java 17) match the templates in Flutter's current stable source. The one version not covered by that template is the Google Services plugin (`com.google.gms.google-services` 4.3.15 in `android/settings.gradle.kts`); if Gradle reports an Android Gradle Plugin incompatibility from that plugin, change its version to the newest 4.4.x release.

The main Android manifest declares `INTERNET` (previously present only in debug/profile manifests, which would have blocked network access in release builds), camera, and location permissions, and `<queries>` entries so `url_launcher` can open https links and SMS on Android 11+. The camera plugin requests runtime access and the app provides a gallery fallback. A successful APK build has not been verified by the assistant; see the Windows steps in the completion report.

Building for iOS requires macOS and Xcode. `ios/Runner/Info.plist` includes camera and photo-library usage descriptions.

## Places

Places needs no API key or billing account.

- **Data:** OpenStreetMap through the public Overpass API (`https://overpass-api.de/api/interpreter`). To use your own Overpass server, build with `--dart-define=OVERPASS_URL=https://your-host/api/interpreter`.
- **Location:** `geolocator`. Android declares `ACCESS_COARSE_LOCATION` and `ACCESS_FINE_LOCATION`; iOS declares `NSLocationWhenInUseUsageDescription`. The app asks for permission when the Places screen opens and offers a button to open system settings if it is denied.
- **Directions:** tapping a place opens `https://www.google.com/maps/dir/?api=1&destination=lat,lon&travelmode=walking` in the maps app or browser. This keyless URL scheme is not the paid Maps API. Navigation is handled by the external app, not by GuidePath.
- The Overpass public instance is rate limited; heavy use should move to a self-hosted instance.

## Scene Description configuration

Scene Description is **not configured by default**. The app never contains a provider API key. Instead it calls a small proxy that you deploy; the proxy holds the key, checks the user's Firebase ID token, validates the request, enforces the model, rate-limits per user and forwards the call. The proxy is in [`backend/vision-proxy`](backend/vision-proxy/README.md) (Node 20+, no dependencies, 12 automated tests).

1. Deploy `backend/vision-proxy` to a host you control and set the server environment variables (see [`backend/vision-proxy/.env.example`](backend/vision-proxy/.env.example)). Never commit real secrets or put provider keys in the Flutter client.

| Variable | Required | Default / Example | Purpose |
| --- | --- | --- | --- |
| `UPSTREAM_API_KEY` | Yes | — | Vision provider API key (kept server-side only) |
| `FIREBASE_PROJECT_ID` | Yes (when `REQUIRE_AUTH=true`) | `guidepath-9b356` | Firebase project ID used to verify ID tokens |
| `UPSTREAM_URL` | No | `https://api.openai.com/v1/chat/completions` | OpenAI-compatible vision chat-completions endpoint |
| `VISION_MODEL` | No | `gpt-4o-mini` | Model enforced server-side (client choices ignored) |
| `REQUIRE_AUTH` | No | `true` | Requires a valid Firebase ID token (`Bearer`) |
| `ALLOWED_ORIGINS` | Web only | — | Comma-separated allowed origins for browser CORS |
| `RATE_LIMIT_PER_MINUTE` | No | `10` | Per-user request limit per minute |
| `UPSTREAM_TIMEOUT_MS` | No | `25000` | Upstream request timeout in milliseconds |
| `PORT` | No | `8787` | HTTP listen port |

2. Build or run the app with the proxy URL, which is not a secret:

```powershell
C:\src\flutter\bin\flutter.bat run -d chrome --dart-define=VISION_API_URL=https://YOUR-PROXY-HOST/describe
```

Until a proxy is deployed, the screen shows a clear "not configured" message and does not pretend to describe the photo.

## Tests and verification

The automated tests use fakes for platform-dependent services and local repositories where appropriate.

### Verified in the assistant's environment (no Flutter SDK available)

These were executed, with real output:

| Check | Result |
| --- | --- |
| Dart 3.14.4 parser over every `.dart` file in `lib`, `test`, `integration_test`, `settings_screen/lib` | No syntax errors |
| `dart analyze --fatal-infos` on the pure-Dart files that were changed (Place, Places repository, vision service, Scene result, Medicine model, emergency service) | No issues |
| `vision_service_test.dart` run on the Dart VM with a minimal `http`/`flutter_test` shim | 21 passed, 0 failed |
| `places_repository_test.dart` (same shim) | 17 passed, 0 failed |
| `medicine_model_test.dart` (same shim) | 9 passed, 0 failed |
| `emergency_service_test.dart` (same shim) | 3 passed, 0 failed |
| Vision proxy `npm test` (Node) | 12 passed, 0 failed |
| Firebase token check against a real X.509 certificate (OpenSSL) | Passed |

The shim is a stand-in for `flutter_test` and `http`; those results prove the logic, **not** that `flutter test` passes.

### Not verified (needs Flutter on your machine)

`flutter pub get`, `flutter analyze`, `flutter test` (including widget tests, `places_screen_test.dart`, `medicine_repository_test.dart` additions and `settings_test.dart` additions), `flutter build web --debug`, `flutter build apk --debug`, and the Firebase emulator integration test have **not** been run since the changes in `CHANGES_LOG.md`. The last results the project owner reported, before any of these changes, were: 101 tests passed; `flutter analyze` exited 1 with 51 informational findings and no warnings or errors; web debug build passed; APK build blocked by a missing Android SDK.

Useful local commands:

```powershell
C:\src\flutter\bin\flutter.bat pub get
C:\src\flutter\bin\flutter.bat analyze
C:\src\flutter\bin\flutter.bat test
C:\src\flutter\bin\flutter.bat build web --debug
C:\src\flutter\bin\flutter.bat build apk --debug
C:\src\flutter\bin\flutter.bat build apk --release
```

The Emergency emulator integration test is separate from `flutter test`:

```powershell
firebase emulators:start --only auth,firestore
```

In another terminal, run `integration_test/emergency_repository_emulator_test.dart` on a connected Android/iOS simulator or device using Flutter’s integration-test tooling. The emulator test has not been executed as part of the results above.

## Known limitations

- Medicine reminders are in-app only and a medicine has a single reminder time/status per day.
- Scene Description needs a deployed proxy and provider key (not included); live behavior is unverified.
- No OS-level medicine notifications are scheduled.
- Audio playback is TTS narration of bundled sample text, not recorded audiobook audio.
- OCR is intentionally **English-only** across Android, iOS, and Web. Arabic OCR is not implemented and no Arabic OCR models are loaded (Arabic TTS speech remains available when an Arabic voice is installed on the device).
- Places depends on the public Overpass service and OpenStreetMap coverage; it lists places and opens external directions but does not provide turn-by-turn navigation inside the app.
- Settings are stored per device, not per account.
- Firebase emulator integration tests have not been run.
- Physical camera, real-image OCR accuracy, device TTS/vibration, and real endpoint behavior have not been verified on physical devices.
- An Android debug APK has not been built; the Android SDK must be installed on your machine first.
- Dependency versions changed (added `geolocator`, removed `firebase_storage`); `pubspec.lock` must be regenerated with `flutter pub get`.
