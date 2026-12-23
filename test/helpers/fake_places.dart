import 'package:guidepath/data/models/place.dart';
import 'package:guidepath/data/repositories/places_repository.dart';
import 'package:guidepath/services/location_service.dart';

/// Scripted [LocationService]. Each call consumes the next outcome; the last
/// outcome repeats.
class FakeLocationService implements LocationService {
  FakeLocationService(this.outcomes);

  final List<Object> outcomes; // UserLocation or LocationFailure
  int calls = 0;
  final List<LocationFailure> settingsOpenedFor = <LocationFailure>[];

  @override
  Future<UserLocation> currentLocation() async {
    final Object outcome =
        outcomes[calls < outcomes.length ? calls : outcomes.length - 1];
    calls++;
    if (outcome is LocationFailure) throw LocationException(outcome);
    return outcome as UserLocation;
  }

  @override
  Future<bool> openSettingsFor(LocationFailure failure) async {
    settingsOpenedFor.add(failure);
    return true;
  }
}

/// Scripted [PlacesRepository]. Each outcome is a `List<Place>`,
/// a [PlacesFailure], or a `Future<List<Place>>`.
class FakePlacesRepository implements PlacesRepository {
  FakePlacesRepository(this.outcomes);

  final List<Object> outcomes;
  int calls = 0;
  double? lastLatitude;
  double? lastLongitude;
  String? lastLanguage;

  @override
  Future<List<Place>> nearbyPlaces({
    required double latitude,
    required double longitude,
    int radiusMeters = 1000,
    String languageCode = 'en',
  }) async {
    lastLatitude = latitude;
    lastLongitude = longitude;
    lastLanguage = languageCode;
    final Object outcome =
        outcomes[calls < outcomes.length ? calls : outcomes.length - 1];
    calls++;
    if (outcome is PlacesFailure) throw PlacesException(outcome);
    if (outcome is Future<List<Place>>) return outcome;
    return outcome as List<Place>;
  }
}
