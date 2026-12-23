import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:guidepath/data/models/place.dart';
import 'package:guidepath/data/repositories/places_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const double lat = 30.0444;
  const double lon = 31.2357;

  Map<String, dynamic> node(
    int id,
    double dLat,
    double dLon,
    Map<String, String> tags,
  ) =>
      {
        'type': 'node',
        'id': id,
        'lat': lat + dLat,
        'lon': lon + dLon,
        'tags': tags
      };

  String body(List<Map<String, dynamic>> elements) =>
      jsonEncode({'version': 0.6, 'elements': elements});

  OverpassPlacesRepository repoWith(
    Future<http.Response> Function(http.Request) handler, {
    Duration timeout = const Duration(seconds: 5),
    int maxResults = 30,
  }) =>
      OverpassPlacesRepository(
        client: MockClient(handler),
        endpoint: 'https://overpass.example.test/api/interpreter',
        timeout: timeout,
        maxResults: maxResults,
      );

  group('parsing', () {
    test('maps tags to categories and sorts nearest first', () async {
      final repo = repoWith((_) async => http.Response(
            body([
              node(1, 0.004, 0, {'amenity': 'bank', 'name': 'Main Bank'}),
              node(2, 0.001, 0,
                  {'amenity': 'pharmacy', 'name': 'Pharmacy Plus'}),
              node(3, 0.002, 0, {'amenity': 'cafe', 'name': 'Green Park Cafe'}),
              node(4, 0.003, 0, {'amenity': 'library', 'name': 'City Library'}),
              node(5, 0.0015, 0,
                  {'railway': 'station', 'name': 'Central Station'}),
            ]),
            200,
          ));

      final places = await repo.nearbyPlaces(latitude: lat, longitude: lon);

      expect(places.map((p) => p.name).toList(), [
        'Pharmacy Plus',
        'Central Station',
        'Green Park Cafe',
        'City Library',
        'Main Bank',
      ]);
      expect(places[0].category, PlaceCategory.health);
      expect(places[1].category, PlaceCategory.transport);
      expect(places[2].category, PlaceCategory.food);
      expect(places[3].category, PlaceCategory.publicService);
      expect(places[4].category, PlaceCategory.services);
      // 0.001 degrees of latitude is about 111 m.
      expect(places[0].distanceMeters, inInclusiveRange(105, 118));
      expect(places[0].id, 'node/2');
    });

    test('uses center coordinates for ways and skips unusable elements',
        () async {
      final repo = repoWith((_) async => http.Response(
            body([
              {
                'type': 'way',
                'id': 77,
                'center': {'lat': lat + 0.002, 'lon': lon},
                'tags': {'amenity': 'hospital', 'name': 'General Hospital'},
              },
              node(8, 0.001, 0, {'amenity': 'cafe'}), // unnamed
              node(9, 0.001, 0, {'shop': 'bakery', 'name': 'Not a category'}),
              {
                'type': 'node',
                'id': 10,
                'tags': {'amenity': 'bank', 'name': 'No coords'}
              },
              {'type': 'node', 'id': 11, 'lat': lat, 'lon': lon},
            ]),
            200,
          ));

      final places = await repo.nearbyPlaces(latitude: lat, longitude: lon);

      expect(places, hasLength(1));
      expect(places.single.id, 'way/77');
      expect(places.single.category, PlaceCategory.health);
    });

    test('falls back to brand or operator when a place has no name', () async {
      final repo = repoWith((_) async => http.Response(
            body([
              node(1, 0.001, 0, {'amenity': 'atm', 'operator': 'City Bank'}),
              node(2, 0.002, 0, {'amenity': 'cafe', 'brand': 'Bean Co'}),
            ]),
            200,
          ));

      final places = await repo.nearbyPlaces(latitude: lat, longitude: lon);

      expect(places.map((p) => p.name), ['City Bank', 'Bean Co']);
    });

    test('prefers the Arabic name only when Arabic is requested', () async {
      final json = body([
        node(1, 0.001, 0, {
          'amenity': 'pharmacy',
          'name': 'Pharmacy',
          'name:ar': 'صيدلية',
        }),
      ]);
      final repo = repoWith(
        (_) async => http.Response(
          json,
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        ),
      );

      final ar = await repo.nearbyPlaces(
          latitude: lat, longitude: lon, languageCode: 'ar');
      final en = await repo.nearbyPlaces(latitude: lat, longitude: lon);

      expect(ar.single.name, 'صيدلية');
      expect(en.single.name, 'Pharmacy');
    });

    test('builds an address when street tags exist and de-duplicates ids',
        () async {
      final element = node(1, 0.001, 0, {
        'amenity': 'bank',
        'name': 'Main Bank',
        'addr:street': 'Tahrir St',
        'addr:housenumber': '12',
      });
      final repo =
          repoWith((_) async => http.Response(body([element, element]), 200));

      final places = await repo.nearbyPlaces(latitude: lat, longitude: lon);

      expect(places, hasLength(1));
      expect(places.single.address, '12 Tahrir St');
    });

    test('limits the number of results to maxResults', () async {
      final repo = repoWith(
        (_) async => http.Response(
          body([
            for (int i = 1; i <= 5; i++)
              node(i, i * 0.001, 0, {'amenity': 'cafe', 'name': 'Cafe $i'}),
          ]),
          200,
        ),
        maxResults: 3,
      );

      final places = await repo.nearbyPlaces(latitude: lat, longitude: lon);

      expect(places.map((p) => p.name), ['Cafe 1', 'Cafe 2', 'Cafe 3']);
    });

    test('returns an empty list when nothing is nearby', () async {
      final repo = repoWith((_) async => http.Response(body([]), 200));

      expect(await repo.nearbyPlaces(latitude: lat, longitude: lon), isEmpty);
    });
  });

  group('request', () {
    test('posts a bounded Overpass query for the given point', () async {
      http.Request? captured;
      final repo = repoWith((request) async {
        captured = request;
        return http.Response(body([]), 200);
      });

      await repo.nearbyPlaces(latitude: lat, longitude: lon, radiusMeters: 750);

      expect(captured!.method, 'POST');
      expect(captured!.url.host, 'overpass.example.test');
      expect(captured!.headers.keys.map((k) => k.toLowerCase()),
          isNot(contains('authorization')));
      final data = captured!.bodyFields['data']!;
      expect(data, contains('[out:json]'));
      expect(data, contains('around:750,$lat,$lon'));
      expect(data, contains('pharmacy'));
      expect(data, contains('"railway"="station"'));
      expect(data, contains('out center'));
    });
  });

  group('failures', () {
    Future<PlacesFailure> failureOf(
      Future<http.Response> Function(http.Request) handler, {
      Duration timeout = const Duration(seconds: 5),
    }) async {
      final repo = repoWith(handler, timeout: timeout);
      try {
        await repo.nearbyPlaces(latitude: lat, longitude: lon);
      } on PlacesException catch (e) {
        return e.failure;
      }
      fail('expected a PlacesException');
    }

    test('maps a connection error to network', () async {
      expect(
        await failureOf((_) async => throw http.ClientException('socket')),
        PlacesFailure.network,
      );
    });

    test('maps a slow response to timeout', () async {
      expect(
        await failureOf(
          (_) => Completer<http.Response>().future,
          timeout: const Duration(milliseconds: 20),
        ),
        PlacesFailure.timeout,
      );
    });

    test('maps HTTP 429 to rateLimited', () async {
      expect(await failureOf((_) async => http.Response('', 429)),
          PlacesFailure.rateLimited);
    });

    test('maps HTTP 504 to timeout', () async {
      expect(await failureOf((_) async => http.Response('', 504)),
          PlacesFailure.timeout);
    });

    test('maps other HTTP errors to server', () async {
      expect(await failureOf((_) async => http.Response('boom', 500)),
          PlacesFailure.server);
      expect(await failureOf((_) async => http.Response('nope', 400)),
          PlacesFailure.server);
    });

    test('maps non-JSON and wrong-shaped bodies to invalidResponse', () async {
      expect(await failureOf((_) async => http.Response('<html/>', 200)),
          PlacesFailure.invalidResponse);
      expect(await failureOf((_) async => http.Response('[]', 200)),
          PlacesFailure.invalidResponse);
      expect(
          await failureOf((_) async => http.Response('{"elements": "x"}', 200)),
          PlacesFailure.invalidResponse);
    });
  });

  group('helpers', () {
    test('haversineMeters matches known distances', () {
      expect(
        OverpassPlacesRepository.haversineMeters(lat, lon, lat, lon),
        0,
      );
      // One degree of latitude is ~111.2 km.
      expect(
        OverpassPlacesRepository.haversineMeters(0, 0, 1, 0),
        closeTo(111195, 200),
      );
    });

    test('distanceLabel uses meters below 1 km and kilometers above', () {
      Place at(int m) => Place(
            id: 'node/1',
            name: 'X',
            category: PlaceCategory.food,
            distanceMeters: m,
            latitude: 0,
            longitude: 0,
          );
      expect(at(350).distanceLabel, '350 m');
      expect(at(1200).distanceLabel, '1.2 km');
    });

    test('directionsUri targets the place with walking mode and no key', () {
      const place = Place(
        id: 'node/1',
        name: 'X',
        category: PlaceCategory.food,
        distanceMeters: 10,
        latitude: 30.5,
        longitude: 31.25,
      );

      final uri = directionsUri(place);

      expect(uri.scheme, 'https');
      expect(uri.queryParameters['destination'], '30.5,31.25');
      expect(uri.queryParameters['travelmode'], 'walking');
      expect(uri.queryParameters.keys, isNot(contains('key')));
    });
  });
}
