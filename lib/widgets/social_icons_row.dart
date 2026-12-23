import 'package:flutter/material.dart';

import '../core/constants/app_strings.dart';
import '../core/theme/app_colors.dart';

class SocialIconsRow extends StatelessWidget {
  const SocialIconsRow({super.key, required this.onTap});

  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Divider(color: theme.colorScheme.primary)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                AppStrings.or,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            Expanded(child: Divider(color: theme.colorScheme.primary)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            IconButton(
              iconSize: 56,
              tooltip: 'Sign in with Google',
              onPressed: () => onTap('Google'),
              icon: const Icon(Icons.g_mobiledata, color: AppColors.google),
            ),
            IconButton(
              iconSize: 44,
              tooltip: 'Sign in with Facebook',
              onPressed: () => onTap('Facebook'),
              icon: const Icon(Icons.facebook, color: AppColors.facebook),
            ),
            IconButton(
              iconSize: 48,
              tooltip: 'Sign in with Apple',
              onPressed: () => onTap('Apple'),
              icon: Icon(Icons.apple, color: theme.colorScheme.onSurface),
            ),
          ],
        ),
      ],
    );
  }
}
