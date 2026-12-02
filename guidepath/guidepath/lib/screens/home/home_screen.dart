import 'package:flutter/material.dart';

import '../../core/constants/app_dimens.dart';
import '../../core/constants/app_strings.dart';
import '../../core/routes/app_routes.dart';
import '../../data/models/place.dart';
import '../../data/repositories/places_repository.dart';
import '../../widgets/place_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final Future<List<Place>> _placesFuture;

  @override
  void initState() {
    super.initState();
    _placesFuture = const PlacesRepository().getPlaces();
  }

  void _showPlace(Place place) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(place.name)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.nearbyPlaces),
        actions: [
          IconButton(
            tooltip: AppStrings.logout,
            icon: const Icon(Icons.logout),
            onPressed: () => Navigator.pushNamedAndRemoveUntil(
              context,
              AppRoutes.auth,
              (route) => false,
            ),
          ),
        ],
      ),
      body: FutureBuilder<List<Place>>(
        future: _placesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return const Center(child: Text(AppStrings.loadError));
          }
          final List<Place> places = snapshot.data ?? [];
          if (places.isEmpty) {
            return const Center(child: Text(AppStrings.noPlaces));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(AppDimens.padding),
            itemCount: places.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) => PlaceCard(
              place: places[index],
              onTap: () => _showPlace(places[index]),
            ),
          );
        },
      ),
    );
  }
}
