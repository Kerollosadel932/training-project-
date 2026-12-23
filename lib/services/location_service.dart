import 'dart:async';

import 'package:geolocator/geolocator.dart';

/// A device position expressed in WGS84 degrees.
class UserLocation {
  const UserLocation({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;
}

enum LocationFailure {
  servicesDisabled,
  permissionDenied,
  permissionDeniedForever,
  timeout,
  unavailable,
}

class LocationException implements Exception {
  const LocationException(this.failure);

  final LocationFailure failure;

  @override
  String toString() => 'LocationException($failure)';
}

abstract class LocationService {
  /// Resolves the current position, requesting permission when needed.
  /// Throws [LocationException] with a specific [LocationFailure].
  Future<UserLocation> currentLocation();

  /// Opens the system screen where the user can fix [failure]. Returns whether
  /// a settings screen was opened (always false on Web).
  Future<bool> openSettingsFor(LocationFailure failure);
}

class GeolocatorLocationService implements LocationService {
  const GeolocatorLocationService({
    this.timeout = const Duration(seconds: 15),
  });

  final Duration timeout;

  @override
  Future<UserLocation> currentLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const LocationException(LocationFailure.servicesDisabled);
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        throw const LocationException(LocationFailure.permissionDeniedForever);
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.unableToDetermine) {
        throw const LocationException(LocationFailure.permissionDenied);
      }

      final Position position = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: timeout,
        ),
      );
      return UserLocation(
        latitude: position.latitude,
        longitude: position.longitude,
      );
    } on LocationException {
      rethrow;
    } on TimeoutException {
      throw const LocationException(LocationFailure.timeout);
    } on PermissionDeniedException {
      throw const LocationException(LocationFailure.permissionDenied);
    } on LocationServiceDisabledException {
      throw const LocationException(LocationFailure.servicesDisabled);
    } catch (_) {
      throw const LocationException(LocationFailure.unavailable);
    }
  }

  @override
  Future<bool> openSettingsFor(LocationFailure failure) async {
    try {
      return switch (failure) {
        LocationFailure.servicesDisabled =>
          await Geolocator.openLocationSettings(),
        LocationFailure.permissionDeniedForever ||
        LocationFailure.permissionDenied =>
          await Geolocator.openAppSettings(),
        _ => false,
      };
    } catch (_) {
      return false;
    }
  }
}
