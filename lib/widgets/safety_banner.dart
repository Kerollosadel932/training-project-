import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';

class SafetyBanner extends StatelessWidget {
  const SafetyBanner({
    super.key,
    required this.message,
    this.outlined = true,
  });

  final String message;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color onSurface = scheme.onSurface;
    final bool isDark = theme.brightness == Brightness.dark;
    final bool highContrast =
        (theme.extension<AppThemeFlags>()?.highContrast ?? false) ||
            MediaQuery.highContrastOf(context);

    if (!outlined) {
      final Color textColor = scheme.onSurfaceVariant;
      return Semantics(
        container: true,
        label: 'Safety notice: $message',
        child: ExcludeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, color: textColor, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  message,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: textColor,
                        height: 1.35,
                      ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Semantics(
      container: true,
      label: 'Safety warning: $message',
      child: ExcludeSemantics(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSoftYellow : AppColors.softYellow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: highContrast ? onSurface : AppColors.yellow,
              width: 1.5,
            ),
          ),
          child: Row(
            children: [
              const CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.yellow,
                child:
                    Icon(Icons.priority_high, color: AppColors.navy, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    color: onSurface,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
