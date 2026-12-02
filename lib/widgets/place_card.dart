import 'package:flutter/material.dart';

import '../core/constants/app_dimens.dart';
import '../data/models/place.dart';

class PlaceCard extends StatelessWidget {
  const PlaceCard({super.key, required this.place, required this.onTap});

  final Place place;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Card(
      elevation: 1,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimens.radius),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: scheme.secondary,
          child: Icon(place.icon, color: scheme.onSecondary),
        ),
        title: Text(
          place.name,
          style: theme.textTheme.titleMedium?.copyWith(fontSize: 16),
        ),
        subtitle: Text(
          '${place.category} • ${place.distanceMeters} m',
          style: theme.textTheme.bodySmall,
        ),
        trailing: Icon(Icons.chevron_right, color: scheme.primary),
      ),
    );
  }
}
