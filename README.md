# Settings Screen (S5) – Flutter

A settings screen built with Flutter.

## Features
- Speech rate (5 levels) with +/- buttons
- Test voice (flutter_tts)
- Speech language: English / العربية
- Text size: Standard / Large / Extra large
- High contrast mode
- Vibration (haptic) feedback toggle
- Settings are saved with shared_preferences

## Run
```bash
flutter create .          # generates android/ ios/ web/ folders (first time only)
flutter pub get
flutter run
```

## Structure
- `lib/main.dart` – state (`AppSettings`), app theme and `SettingsScreen`
- `pubspec.yaml` – dependencies
