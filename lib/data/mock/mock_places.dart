import 'package:flutter/material.dart';

import '../models/place.dart';

const List<Place> mockPlaces = [
  Place(
    id: 1,
    name: 'Central Station',
    category: 'Transport',
    distanceMeters: 350,
    icon: Icons.directions_bus,
  ),
  Place(
    id: 2,
    name: 'City Library',
    category: 'Public',
    distanceMeters: 620,
    icon: Icons.local_library,
  ),
  Place(
    id: 3,
    name: 'Green Park Cafe',
    category: 'Food',
    distanceMeters: 780,
    icon: Icons.local_cafe,
  ),
  Place(
    id: 4,
    name: 'Pharmacy Plus',
    category: 'Health',
    distanceMeters: 900,
    icon: Icons.local_pharmacy,
  ),
  Place(
    id: 5,
    name: 'Main Bank',
    category: 'Services',
    distanceMeters: 1200,
    icon: Icons.account_balance,
  ),
];
