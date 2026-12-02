import '../mock/mock_places.dart';
import '../models/place.dart';

class PlacesRepository {
  const PlacesRepository();

  Future<List<Place>> getPlaces() async {
    await Future<void>.delayed(const Duration(milliseconds: 700));
    return mockPlaces;
  }
}
