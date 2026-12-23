import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:guidepath/core/app_services.dart';
import 'package:guidepath/core/routes/app_routes.dart';
import 'package:guidepath/data/models/place.dart';
import 'package:guidepath/data/repositories/places_repository.dart';
import 'package:guidepath/screens/places/places_screen.dart';
import 'package:guidepath/services/location_service.dart';
import 'package:guidepath/services/tts_service.dart';
import 'package:settings_screen/main.dart' show AppSettings;
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_places.dart';

class _RecordingTtsService extends TtsService {
  _RecordingTtsService({required super.settings}) : super(tts: FlutterTts());

  final List<String> spoken = <String>[];

  @override
  Future<void> speak(String text) async => spoken.add(text);

  @override
  Future<void> stop() async {}
}

const UserLocation _here = UserLocation(latitude: 30.0444, longitude: 31.2357);

const Place _pharmacy = Place(
  id: 'node/1',
  name: 'Pharmacy Plus',
  category: PlaceCategory.health,
  distanceMeters: 350,
  latitude: 30.047,
  longitude: 31.236,
);
const Place _cafe = Place(
  id: 'node/2',
  name: 'Green Park Cafe',
  category: PlaceCategory.food,
  distanceMeters: 1200,
  latitude: 30.05,
  longitude: 31.24,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppSettings settings;
  late _RecordingTtsService tts;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = AppSettings(await SharedPreferences.getInstance());
    tts = _RecordingTtsService(settings: settings);
  });

  tearDown(() {
    tts.dispose();
    settings.dispose();
  });

  Future<void> pumpScreen(
    WidgetTester tester, {
    required FakeLocationService location,
    required FakePlacesRepository places,
    UriLauncher? launcher,
    bool settle = true,
  }) async {
    await tester.pumpWidget(
      AppScope(
        services: AppServices(
          tts: tts,
          settings: settings,
          location: location,
          places: places,
        ),
        child: MaterialApp(
          home: launcher == null
              ? const PlacesScreen()
              : PlacesScreen(launcher: launcher),
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  testWidgets('lists nearby places, speaks a summary, and opens directions',
      (tester) async {
    final location = FakeLocationService([_here]);
    final places = FakePlacesRepository([
      [_pharmacy, _cafe],
    ]);
    Uri? launched;

    await pumpScreen(
      tester,
      location: location,
      places: places,
      launcher: (uri) async {
        launched = uri;
        return true;
      },
    );

    expect(find.text('Pharmacy Plus'), findsOneWidget);
    expect(find.text('Green Park Cafe'), findsOneWidget);
    expect(find.text('Health • 350 m'), findsOneWidget);
    expect(find.text('Food • 1.2 km'), findsOneWidget);
    expect(places.lastLatitude, _here.latitude);
    expect(places.lastLongitude, _here.longitude);
    expect(tts.spoken.single, contains('Found 2 places'));
    expect(tts.spoken.single, contains('Pharmacy Plus'));

    await tester.tap(find.text('Green Park Cafe'));
    await tester.pump();

    expect(launched, isNotNull);
    expect(launched!.queryParameters['destination'], '30.05,31.24');
    expect(launched!.queryParameters['travelmode'], 'walking');
  });

  testWidgets('passes the Arabic setting to the places lookup', (tester) async {
    SharedPreferences.setMockInitialValues({'lang': 'ar'});
    settings = AppSettings(await SharedPreferences.getInstance());
    tts = _RecordingTtsService(settings: settings);
    final places = FakePlacesRepository([
      [_pharmacy],
    ]);

    await pumpScreen(
      tester,
      location: FakeLocationService([_here]),
      places: places,
    );

    expect(places.lastLanguage, 'ar');
  });

  testWidgets('shows a progress indicator while locating', (tester) async {
    final completer = Completer<List<Place>>();
    final places = FakePlacesRepository([completer.future]);

    await pumpScreen(
      tester,
      location: FakeLocationService([_here]),
      places: places,
      settle: false,
    );
    await tester.pump(const Duration(milliseconds: 10));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Searching for places nearby...'), findsOneWidget);

    completer.complete([_pharmacy]);
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Pharmacy Plus'), findsOneWidget);
  });

  testWidgets('explains a denied permission and recovers on retry',
      (tester) async {
    final location =
        FakeLocationService([LocationFailure.permissionDenied, _here]);
    final places = FakePlacesRepository([
      [_pharmacy],
    ]);

    await pumpScreen(tester, location: location, places: places);

    expect(find.textContaining('Location permission was denied'),
        findsOneWidget);
    expect(find.text('Pharmacy Plus'), findsNothing);
    expect(places.calls, 0);
    expect(tts.spoken.single, contains('permission was denied'));

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Pharmacy Plus'), findsOneWidget);
    expect(location.calls, 2);
  });

  testWidgets('offers system settings when permission is blocked',
      (tester) async {
    final location =
        FakeLocationService([LocationFailure.permissionDeniedForever]);

    await pumpScreen(
      tester,
      location: location,
      places: FakePlacesRepository([<Place>[]]),
    );

    expect(find.textContaining('blocked'), findsOneWidget);
    await tester.tap(find.text('Open settings'));
    await tester.pump();

    expect(location.settingsOpenedFor,
        [LocationFailure.permissionDeniedForever]);
  });

  testWidgets('explains when location services are off', (tester) async {
    final location = FakeLocationService([LocationFailure.servicesDisabled]);

    await pumpScreen(
      tester,
      location: location,
      places: FakePlacesRepository([<Place>[]]),
    );

    expect(find.textContaining('Location services are turned off'),
        findsOneWidget);
    await tester.tap(find.text('Open settings'));
    await tester.pump();
    expect(location.settingsOpenedFor, [LocationFailure.servicesDisabled]);
  });

  testWidgets('shows a timeout message without a settings button',
      (tester) async {
    await pumpScreen(
      tester,
      location: FakeLocationService([LocationFailure.timeout]),
      places: FakePlacesRepository([<Place>[]]),
    );

    expect(find.textContaining('could not be found in time'), findsOneWidget);
    expect(find.text('Open settings'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('shows a places-service error and retries successfully',
      (tester) async {
    final places = FakePlacesRepository([
      PlacesFailure.network,
      [_pharmacy],
    ]);

    await pumpScreen(
      tester,
      location: FakeLocationService([_here]),
      places: places,
    );

    expect(find.textContaining('Could not reach the places service'),
        findsOneWidget);
    expect(find.text('Open settings'), findsNothing);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Pharmacy Plus'), findsOneWidget);
    expect(places.calls, 2);
  });

  testWidgets('shows a distinct message when the places service is busy',
      (tester) async {
    await pumpScreen(
      tester,
      location: FakeLocationService([_here]),
      places: FakePlacesRepository([PlacesFailure.rateLimited]),
    );

    expect(find.textContaining('busy right now'), findsOneWidget);
  });

  testWidgets('shows a distinct message for an unreadable service response',
      (tester) async {
    await pumpScreen(
      tester,
      location: FakeLocationService([_here]),
      places: FakePlacesRepository([PlacesFailure.invalidResponse]),
    );

    expect(find.textContaining('could not understand'), findsOneWidget);
  });

  testWidgets('shows an empty state when no places are found',
      (tester) async {
    await pumpScreen(
      tester,
      location: FakeLocationService([_here]),
      places: FakePlacesRepository([<Place>[]]),
    );

    expect(find.text('No places found'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(tts.spoken.single, contains('No places were found'));
  });

  testWidgets('tells the user when no maps app can be opened', (tester) async {
    await pumpScreen(
      tester,
      location: FakeLocationService([_here]),
      places: FakePlacesRepository([
        [_pharmacy],
      ]),
      launcher: (_) async => false,
    );

    await tester.tap(find.text('Pharmacy Plus'));
    await tester.pump();

    expect(find.text('Could not open a maps app or browser for directions.'),
        findsOneWidget);
  });

  testWidgets('always shows the safety notice', (tester) async {
    await pumpScreen(
      tester,
      location: FakeLocationService([LocationFailure.unavailable]),
      places: FakePlacesRepository([<Place>[]]),
    );

    expect(find.textContaining('OpenStreetMap'), findsOneWidget);
  });

  test('the Places screen is registered as a route', () {
    expect(AppRoutes.places, '/places');
    expect(AppRoutes.buildRoutes().containsKey(AppRoutes.places), isTrue);
  });
}
