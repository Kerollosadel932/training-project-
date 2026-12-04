import 'package:flutter/material.dart';

import '../core/constants/app_strings.dart';

class PillBackButton extends StatelessWidget {
  const PillBackButton({
    super.key,
    this.onPressed,
    this.label = AppStrings.back,
  });

  final VoidCallback? onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    final Color navy = Theme.of(context).colorScheme.onSurface;
    final Color primary = Theme.of(context).colorScheme.primary;
    final Color surface = Theme.of(context).colorScheme.surface;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: OutlinedButton.icon(
        onPressed: onPressed ?? () => Navigator.maybePop(context),
        icon: Icon(Icons.arrow_back, size: 18, color: navy),
        label: Text(
          label,
          style: TextStyle(fontWeight: FontWeight.w600, color: navy),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: navy,
          backgroundColor: surface,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: const StadiumBorder(),
          side: BorderSide(color: primary, width: 1.5),
        ),
      ),
    );
  }
}
