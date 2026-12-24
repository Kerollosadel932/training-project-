import 'package:flutter/material.dart';

import '../core/constants/app_dimens.dart';
import '../core/constants/app_strings.dart';
import '../core/theme/app_theme.dart';
import 'google_logo.dart';

class SocialIconsRow extends StatelessWidget {
  const SocialIconsRow({
    super.key,
    required this.onTap,
    this.isLoading = false,
  });

  final ValueChanged<String> onTap;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isLight = theme.brightness == Brightness.light;
    final bool highContrast =
        theme.extension<AppThemeFlags>()?.highContrast ?? false;

    final Color dividerColor = isLight && !highContrast
        ? const Color(0xFFE2E6EF)
        : scheme.outlineVariant;
    final Color labelColor = isLight && !highContrast
        ? const Color(0xFF6B7792)
        : scheme.onSurfaceVariant;
    final Color borderColor = isLight && !highContrast
        ? const Color(0xFFCBD2DF)
        : scheme.outline;

    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Divider(color: dividerColor, thickness: 1)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(
                AppStrings.orContinueWith,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: labelColor,
                ),
              ),
            ),
            Expanded(child: Divider(color: dividerColor, thickness: 1)),
          ],
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: isLoading ? null : () => onTap('Google'),
          icon: isLoading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                )
              : const GoogleLogo(size: 22),
          label: const Text(
            AppStrings.continueWithGoogle,
            textAlign: TextAlign.center,
          ),
          style: ButtonStyle(
            foregroundColor: WidgetStatePropertyAll<Color>(scheme.onSurface),
            backgroundColor: WidgetStatePropertyAll<Color>(
              isLight && !highContrast ? Colors.white : scheme.surface,
            ),
            minimumSize: const WidgetStatePropertyAll<Size>(
              Size.fromHeight(AppDimens.buttonHeight),
            ),
            padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
              EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            textStyle: WidgetStatePropertyAll<TextStyle?>(
              theme.textTheme.titleMedium?.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            shape: const WidgetStatePropertyAll<OutlinedBorder>(
              StadiumBorder(),
            ),
            side: WidgetStateProperty.resolveWith<BorderSide?>((states) {
              if (states.contains(WidgetState.focused)) {
                return BorderSide(
                  color: highContrast ? scheme.onSurface : scheme.primary,
                  width: 3,
                );
              }
              return BorderSide(
                color: borderColor,
                width: highContrast ? 2 : 1.2,
              );
            }),
          ),
        ),
      ],
    );
  }
}
