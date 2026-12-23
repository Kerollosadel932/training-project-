import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/place.dart';

enum PlacesFailure { network, timeout, rateLimited, server, invalidResponse }

class PlacesException implements Exception {
  const PlacesException(this.failure);

  final PlacesFailure failure;

  @override
  String toString() => 'PlacesException($failure)';
}

abstract class PlacesRepository {
  /// Returns named places near the coordinates, nearest first.
  /// Throws [PlacesException] on service failures.
  Future<List<Place>> nearbyPlaces({
    required double latitude,
    required double longitude,
    int radiusMeters = 1000,
    String languageCode = 'en',
  });
}

/// Places from OpenStreetMap via the public Overpass API. No API key or
/// billing account is needed; the public instance is rate limited and has no
/// uptime guarantee, so [endpoint] can point at a self-hosted instance.
class OverpassPlacesRepository implements PlacesRepository {
  OverpassPlacesRepository({
    http.Client? client,
    String? endpoint,
    Duration timeout = const Duration(seconds: 25),
    this.maxResults = 30,
  })  : _client = client ?? http.Client(),
        _endpoint = endpoint ??
            const String.fromEnvironment(
              'OVERPASS_URL',
              defaultValue: 'https://overpass-api.de/api/interpreter',
            ),
        _timeout = timeout;

  final http.Client _client;
  final String _endpoint;
  final Duration _timeout;
  final int maxResults;

  static const String _amenities =
      'pharmacy|hospital|clinic|doctors|bank|atm|cafe|restaurant|fast_food|'
      'library|post_office|police|townhall|bus_station';

  /// Builds the Overpass QL query for [radiusMeters] around the point.
  @visibleForTesting
  static String buildQuery(double lat, double lon, int radiusMeters) {
    final String around = 'around:$radiusMeters,$lat,$lon';
    return '[out:json][timeout:20];('
        'nwr($around)["amenity"~"^($_amenities)\$"];'
        'nwr($around)["railway"="station"];'
        'nwr($around)["highway"="bus_stop"]["name"];'
        ');out center 120;';
  }

  @override
  Future<List<Place>> nearbyPlaces({
    required double latitude,
    required double longitude,
    int radiusMeters = 1000,
    String languageCode = 'en',
  }) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse(_endpoint),
            headers: const {
              'Content-Type': 'application/x-www-form-urlencoded',
            },
            body: {'data': buildQuery(latitude, longitude, radiusMeters)},
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw const PlacesException(PlacesFailure.timeout);
    } catch (_) {
      throw const PlacesException(PlacesFailure.network);
    }

    if (response.statusCode == 429) {
      throw const PlacesException(PlacesFailure.rateLimited);
    }
    if (response.statusCode == 504) {
      throw const PlacesException(PlacesFailure.timeout);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw const PlacesException(PlacesFailure.server);
    }

    return parseResponse(
      response.body,
      originLat: latitude,
      originLon: longitude,
      languageCode: languageCode,
      maxResults: maxResults,
    );
  }

  /// Parses an Overpass JSON body into places sorted by distance.
  @visibleForTesting
  static List<Place> parseResponse(
    String body, {
    required double originLat,
    required double originLon,
    String languageCode = 'en',
    int maxResults = 30,
  }) {
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      throw const PlacesException(PlacesFailure.invalidResponse);
    }
    if (decoded is! Map<String, dynamic> || decoded['elements'] is! List) {
      throw const PlacesException(PlacesFailure.invalidResponse);
    }

    final Map<String, Place> byId = <String, Place>{};
    for (final Object? element in decoded['elements'] as List<dynamic>) {
      if (element is! Map<String, dynamic>) continue;
      final Place? place =
          _placeFromElement(element, originLat, originLon, languageCode);
      if (place != null) byId[place.id] = place;
    }

    final List<Place> places = byId.values.toList()
      ..sort((Place a, Place b) {
        final int byDistance = a.distanceMeters.compareTo(b.distanceMeters);
        return byDistance != 0 ? byDistance : a.name.compareTo(b.name);
      });
    return places.length > maxResults ? places.sublist(0, maxResults) : places;
  }

  static Place? _placeFromElement(
    Map<String, dynamic> element,
    double originLat,
    double originLon,
    String languageCode,
  ) {
    final Object? tagsRaw = element['tags'];
    if (tagsRaw is! Map<String, dynamic>) return null;
    final Map<String, String> tags = <String, String>{
      for (final MapEntry<String, dynamic> e in tagsRaw.entries)
        if (e.value is String) e.key: (e.value as String).trim(),
    };

    final PlaceCategory? category = _categoryFor(tags);
    if (category == null) return null;

    final double? lat = _coordinate(element, 'lat');
    final double? lon = _coordinate(element, 'lon');
    if (lat == null || lon == null) return null;

    final String? name = _displayName(tags, languageCode);
    if (name == null) return null;

    final Object? type = element['type'];
    final Object? id = element['id'];
    if (type is! String || id is! num) return null;

    final String? street = tags['addr:street'];
    final String? number = tags['addr:housenumber'];
    final String? address = street == null || street.isEmpty
        ? null
        : (number == null || number.isEmpty ? street : '$number $street');

    return Place(
      id: '$type/${id.toInt()}',
      name: name,
      category: category,
      distanceMeters: haversineMeters(originLat, originLon, lat, lon).round(),
      latitude: lat,
      longitude: lon,
      address: address,
    );
  }

  static double? _coordinate(Map<String, dynamic> element, String key) {
    final Object? direct = element[key];
    if (direct is num) return direct.toDouble();
    final Object? center = element['center'];
    if (center is Map<String, dynamic> && center[key] is num) {
      return (center[key] as num).toDouble();
    }
    return null;
  }

  static String? _displayName(Map<String, String> tags, String languageCode) {
    final List<String?> candidates = <String?>[
      if (languageCode == 'ar') tags['name:ar'],
      tags['name'],
      tags['name:en'],
      tags['brand'],
      tags['operator'],
    ];
    for (final String? c in candidates) {
      if (c != null && c.isNotEmpty) return c;
    }
    return null;
  }

  static PlaceCategory? _categoryFor(Map<String, String> tags) {
    switch (tags['amenity']) {
      case 'pharmacy' || 'hospital' || 'clinic' || 'doctors':
        return PlaceCategory.health;
      case 'bank' || 'atm':
        return PlaceCategory.services;
      case 'cafe' || 'restaurant' || 'fast_food':
        return PlaceCategory.food;
      case 'library' || 'post_office' || 'police' || 'townhall':
        return PlaceCategory.publicService;
      case 'bus_station':
        return PlaceCategory.transport;
    }
    if (tags['railway'] == 'station' || tags['highway'] == 'bus_stop') {
      return PlaceCategory.transport;
    }
    return null;
  }

  /// Great-circle distance in meters between two WGS84 points.
  @visibleForTesting
  static double haversineMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double earthRadius = 6371000;
    double rad(double deg) => deg * math.pi / 180;
    final double dLat = rad(lat2 - lat1);
    final double dLon = rad(lon2 - lon1);
    double sq(double x) => x * x;
    final double a = sq(math.sin(dLat / 2)) +
        math.cos(rad(lat1)) * math.cos(rad(lat2)) * sq(math.sin(dLon / 2));
    return 2 * earthRadius * math.asin(math.min(1, math.sqrt(a)));
  }
}

/// Builds a walking-directions URL that opens in any maps app or browser.
/// Uses the keyless Google Maps URL scheme, which needs no API key or billing.
Uri directionsUri(Place place) => Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '${place.latitude},${place.longitude}',
      'travelmode': 'walking',
    });
