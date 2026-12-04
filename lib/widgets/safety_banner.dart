import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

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
    final Color onSurface = Theme.of(context).colorScheme.onSurface;
    final bool highContrast = onSurface == AppColors.black;

    if (!outlined) {
      final Color textColor =
          highContrast ? onSurface : const Color(0xFF555E7A);
      return Semantics(
        label: 'Safety notice: $message',
        excludeSemantics: true,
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
      );
    }

    return Semantics(
      label: 'Safety warning: $message',
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.softYellow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: highContrast ? AppColors.black : AppColors.yellow,
            width: 1.5,
          ),
        ),
        child: Row(
          children: [
            const CircleAvatar(
              radius: 16,
              backgroundColor: AppColors.yellow,
              child: Icon(Icons.priority_high, color: AppColors.navy, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: highContrast ? AppColors.black : AppColors.navy,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
