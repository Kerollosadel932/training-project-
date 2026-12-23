import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_services.dart';
import '../../core/constants/app_dimens.dart';
import '../../core/constants/app_strings.dart';
import '../../data/models/place.dart';
import '../../data/repositories/places_repository.dart';
import '../../services/location_service.dart';
import '../../widgets/app_nav_bar.dart';
import '../../widgets/pill_back_button.dart';
import '../../widgets/place_card.dart';
import '../../widgets/safety_banner.dart';

/// Opens [uri] outside the app. Returns whether it was launched.
typedef UriLauncher = Future<bool> Function(Uri uri);

Future<bool> _defaultLauncher(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

enum _Status { locating, loading, ready, empty, error }

class PlacesScreen extends StatefulWidget {
  const PlacesScreen({super.key, this.launcher = _defaultLauncher});

  /// Injectable for tests; opens walking directions for a tapped place.
  final UriLauncher launcher;

  @override
  State<PlacesScreen> createState() => _PlacesScreenState();
}

class _PlacesScreenState extends State<PlacesScreen> {
  _Status _status = _Status.locating;
  List<Place> _places = const <Place>[];
  LocationFailure? _locationFailure;
  String _message = '';
  bool _started = false;
  int _requestId = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _requestId++; // Invalidate any in-flight request.
    super.dispose();
  }

  Future<void> _load() async {
    final int requestId = ++_requestId;
    final AppServices services = AppScope.of(context);
    final String lang = services.settings?.lang ?? 'en';

    setState(() {
      _status = _Status.locating;
      _locationFailure = null;
    });

    final UserLocation location;
    try {
      location = await services.location.currentLocation();
    } on LocationException catch (e) {
      if (!mounted || requestId != _requestId) return;
      _fail(_locationMessage(e.failure), locationFailure: e.failure);
      return;
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      _fail(_locationMessage(LocationFailure.unavailable),
          locationFailure: LocationFailure.unavailable);
      return;
    }
    if (!mounted || requestId != _requestId) return;

    setState(() => _status = _Status.loading);
    final List<Place> places;
    try {
      places = await services.places.nearbyPlaces(
        latitude: location.latitude,
        longitude: location.longitude,
        languageCode: lang,
      );
    } on PlacesException catch (e) {
      if (!mounted || requestId != _requestId) return;
      _fail(_placesMessage(e.failure));
      return;
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      _fail(_placesMessage(PlacesFailure.network));
      return;
    }
    if (!mounted || requestId != _requestId) return;

    if (places.isEmpty) {
      setState(() {
        _status = _Status.empty;
        _places = const <Place>[];
        _message = AppStrings.noPlaces;
      });
      unawaited(_speak('No places were found near you.'));
      return;
    }

    setState(() {
      _status = _Status.ready;
      _places = places;
    });
    final Place nearest = places.first;
    unawaited(_speak(
      'Found ${places.length} places nearby. The nearest is ${nearest.name}, '
      '${nearest.category.label}, ${nearest.distanceLabel} away.',
    ));
  }

  void _fail(String message, {LocationFailure? locationFailure}) {
    setState(() {
      _status = _Status.error;
      _message = message;
      _locationFailure = locationFailure;
    });
    unawaited(_speak(message));
  }

  Future<void> _speak(String text) async {
    if (!mounted) return;
    try {
      await AppScope.of(context).tts.speak(text);
    } catch (_) {
      // The text stays on screen if speech is unavailable.
    }
  }

  Future<void> _stop() async {
    try {
      await AppScope.maybeOf(context)?.tts.stop();
    } catch (_) {}
  }

  Future<void> _openDirections(Place place) async {
    bool opened = false;
    try {
      opened = await widget.launcher(directionsUri(place));
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(AppStrings.placesNoMapsApp)),
      );
    }
  }

  Future<void> _openSettings() async {
    final LocationFailure? failure = _locationFailure;
    if (failure == null) return;
    await AppScope.of(context).location.openSettingsFor(failure);
  }

  String _locationMessage(LocationFailure failure) => switch (failure) {
        LocationFailure.servicesDisabled =>
          'Location services are turned off. Turn them on in your device settings to find places near you.',
        LocationFailure.permissionDenied =>
          'Location permission was denied. GuidePath needs your location to find places near you.',
        LocationFailure.permissionDeniedForever =>
          'Location permission is blocked. Allow location for GuidePath in your device settings to find places near you.',
        LocationFailure.timeout =>
          'Your location could not be found in time. Move to an open area and try again.',
        LocationFailure.unavailable =>
          'Your location is not available right now. Please try again.',
      };

  String _placesMessage(PlacesFailure failure) => switch (failure) {
        PlacesFailure.network =>
          'Could not reach the places service. Check your connection and try again.',
        PlacesFailure.timeout =>
          'The places service took too long to respond. Please try again.',
        PlacesFailure.rateLimited =>
          'The places service is busy right now. Please wait a moment and try again.',
        PlacesFailure.server =>
          'The places service had a problem. Please try again later.',
        PlacesFailure.invalidResponse =>
          'The places service sent a response the app could not understand. Please try again later.',
      };

  bool get _canOpenSettings =>
      _locationFailure == LocationFailure.servicesDisabled ||
      _locationFailure == LocationFailure.permissionDenied ||
      _locationFailure == LocationFailure.permissionDeniedForever;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: AppDimens.maxContentWidth),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: PillBackButton(
                      onPressed: () async {
                        await _stop();
                        if (mounted) Navigator.maybePop(context);
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    header: true,
                    child: Text(
                      AppStrings.placesTitle,
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _buildBody(theme),
                  const SizedBox(height: 16),
                  const SafetyBanner(message: AppStrings.placesSafetyNotice),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: const AppNavBar(),
    );
  }

  Widget _buildBody(ThemeData theme) {
    final ColorScheme scheme = theme.colorScheme;
    switch (_status) {
      case _Status.locating:
      case _Status.loading:
        final String label = _status == _Status.locating
            ? AppStrings.placesLocating
            : AppStrings.placesLoading;
        return Semantics(
          liveRegion: true,
          label: label,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Row(
              children: [
                const CircularProgressIndicator(),
                const SizedBox(width: 14),
                Expanded(child: Text(label)),
              ],
            ),
          ),
        );
      case _Status.empty:
      case _Status.error:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                _message,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.4,
                  color: scheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: const Text(AppStrings.placesRetry),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
            ),
            if (_status == _Status.error && _canOpenSettings) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _openSettings,
                icon: const Icon(Icons.settings),
                label: const Text(AppStrings.placesOpenSettings),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                ),
              ),
            ],
          ],
        );
      case _Status.ready:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final Place place in _places) ...[
              PlaceCard(place: place, onTap: () => _openDirections(place)),
              const SizedBox(height: 10),
            ],
          ],
        );
    }
  }
}
