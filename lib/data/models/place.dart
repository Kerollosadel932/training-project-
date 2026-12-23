import 'package:flutter/material.dart';

/// Broad place categories shown in the Places list.
enum PlaceCategory {
  transport('Transport', Icons.directions_bus),
  health('Health', Icons.local_pharmacy),
  food('Food', Icons.local_cafe),
  services('Services', Icons.account_balance),
  publicService('Public', Icons.local_library);

  const PlaceCategory(this.label, this.icon);

  final String label;
  final IconData icon;
}

class Place {
  const Place({
    required this.id,
    required this.name,
    required this.category,
    required this.distanceMeters,
    required this.latitude,
    required this.longitude,
    this.address,
  });

  /// Stable identifier from the data source, e.g. `node/123`.
  final String id;
  final String name;
  final PlaceCategory category;
  final int distanceMeters;
  final double latitude;
  final double longitude;
  final String? address;

  IconData get icon => category.icon;

  /// Human-readable distance, e.g. `350 m` or `1.2 km`.
  String get distanceLabel {
    if (distanceMeters < 1000) return '$distanceMeters m';
    final double km = distanceMeters / 1000;
    return '${km.toStringAsFixed(1)} km';
  }
}
