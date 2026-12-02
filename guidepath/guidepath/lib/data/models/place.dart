import 'package:flutter/widgets.dart';

class Place {
  const Place({
    required this.id,
    required this.name,
    required this.category,
    required this.distanceMeters,
    required this.icon,
  });

  final int id;
  final String name;
  final String category;
  final int distanceMeters;
  final IconData icon;
}
